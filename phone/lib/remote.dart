import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'playback_progress.dart';

typedef Json = Map<String, dynamic>;
Json object(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : {};
List<Json> objects(dynamic value) =>
    value is List ? value.map(object).toList() : [];
String textValue(dynamic value) => value is String ? value : '';

abstract interface class RemoteBridge {
  Stream<dynamic> get events;
  Future<dynamic> call(String method, [Json args = const {}]);
}

class NativeBridge implements RemoteBridge {
  static const _commands = MethodChannel('org.dx340.remote/commands');
  static const _events = EventChannel('org.dx340.remote/events');
  @override
  Stream<dynamic> get events => _events.receiveBroadcastStream();
  @override
  Future<dynamic> call(String method, [Json args = const {}]) =>
      _commands.invokeMethod(method, args);
}

/// Presentation state only. Native code owns BLE, request IDs, epochs and recovery.
class Remote extends ChangeNotifier {
  Remote(this.bridge, {PlaybackProgress? progress})
    : progress = progress ?? PlaybackProgress();
  final RemoteBridge bridge;
  final PlaybackProgress progress;
  StreamSubscription<dynamic>? _subscription;
  String status = 'Preparing Bluetooth remote…';
  String? error;
  bool authorized = false;
  bool mutationPending = false;
  bool exportingDiagnostics = false;
  String? diagnosticsNotice;
  bool controlRequestAvailable = false;
  bool _dispatchingControl = false;
  bool _cancelling = false;
  Json connectionSetup = {};
  bool _dispatchingConnection = false;
  int _connectionGeneration = 0;
  int _nativeEvents = 0;
  String get connectionPhase {
    if (authorized) return 'connected';
    if (controlRequestAvailable) return 'busy';
    if (_dispatchingConnection) return 'preparing';
    final phase = textValue(connectionSetup['phase']);
    // Older bridges stay busy while waiting for the reply. A consumed
    // proposal must never turn into a second Take control action.
    if (phase == 'busy' || _dispatchingControl && phase.isEmpty) {
      return 'switching';
    }
    return phase.isEmpty ? 'idle' : phase;
  }

  bool get connectionInProgress => {
    'preparing',
    'searching',
    'connecting',
    'retrying',
    'waiting',
    'approval',
    'switching',
  }.contains(connectionPhase);
  bool get hasSavedPlayer => connectionSetup['hasSavedPlayer'] == true;
  bool get resumeOnOpen => connectionSetup['resumeOnOpen'] == true;
  String get sourceName {
    final id = state['source'];
    for (final entry in sources) {
      if (entry['id'] == id && textValue(entry['name']).isNotEmpty) {
        return textValue(entry['name']);
      }
    }
    return switch (id) {
      'com.ibasso.music' => 'Mango Player',
      'com.apple.android.music' => 'Apple Music',
      _ => '',
    };
  }

  String get savedPlayerName => textValue(connectionSetup['savedName']).isEmpty
      ? 'player'
      : textValue(connectionSetup['savedName']);
  bool get canRequestControl =>
      controlRequestAvailable && !authorized && !busy && !_dispatchingControl;
  bool _dispatchingMutation = false;

  // A visual receipt for the accepted tap, never a request to send later.
  ({bool queue, String revision, String id})? _selection;
  bool waitingForRow({required bool queue, required String id}) =>
      authorized &&
      !_cancelling &&
      busy &&
      id.isNotEmpty &&
      _selection ==
          (
            queue: queue,
            revision: queue ? queueRevision : textValue(library['revision']),
            id: id,
          );

  bool _disposed = false;
  Json state = {}, library = {};
  List<Json> sources = [], queue = [], devices = [];
  String queueRevision = '';
  Json queuePage = {};
  bool _nativeQueueLoading = false;
  bool _dispatchingQueue = false;
  bool get queueLoading => _nativeQueueLoading || _dispatchingQueue;
  int get queueOffset => queuePage['offset'] is int ? queuePage['offset'] : 0;
  int? get queueNextOffset =>
      queuePage['nextOffset'] is int ? queuePage['nextOffset'] : null;
  int? get queueTotal => queuePage['total'] is int ? queuePage['total'] : null;
  Uint8List? artwork;
  final List<String> _parents = [];
  String get scope =>
      '${state['source']}:${state['sourceEpoch']}:${caps['browseMode']}';
  Json get caps => object(state['capabilities']);
  bool get busy => mutationPending || _dispatchingMutation || _cancelling;
  bool can(String capability) =>
      authorized && !_cancelling && caps[capability] == true;
  bool action(String capability) => can(capability) && !busy;
  bool get canSeekBackward =>
      action('canSeek') &&
      progress.hasCurrentPosition &&
      ((state['playbackState'] == 2 && state['playing'] == false) ||
          (state['playbackState'] == 3 &&
              state['playing'] == true &&
              progress.estimated));

  Future<void> seekBackward() async {
    // Recheck at activation: an old gesture callback may outlive a foreground sample.
    if (!canSeekBackward) return;
    final position = progress.positionMs!;
    // Do not derive another seek from the sample already used by this request.
    progress.invalidate();
    await command('SEEK', {
      'position': (position - 10000).clamp(0, progress.durationMs!),
    }, 'canSeek');
  }

  Json get volume => object(state['volume']);
  bool volumeStepAvailable(int delta) {
    if (!action('canAdjustVolume') ||
        volume['verified'] != true ||
        !{-1, 1}.contains(delta) ||
        textValue(volume['profileId']).isEmpty) {
      return false;
    }
    final current = volume['current'],
        low = volume['verifiedMinimum'],
        high = volume['verifiedMaximum'];
    return current is int &&
        low is int &&
        high is int &&
        low <= current &&
        current <= high &&
        current + delta >= low &&
        current + delta <= high;
  }

  Future<void> adjustVolume(int delta) async {
    if (!volumeStepAvailable(delta)) return;
    await command('ADJUST_VOLUME', {
      'delta': delta,
      'expectedVolume': volume['current'],
      'profileId': volume['profileId'],
    }, 'canAdjustVolume');
  }

  bool get assisted =>
      library['uiAssisted'] == true || caps['browseMode'] == 'ui-assisted';
  bool get assistedReady => can(
    caps['browseMode'] == 'ui-assisted' ? 'canBrowse' : 'canBrowseFolders',
  );
  String get browseExplanation =>
      textValue(caps['uiBrowseReason'] ?? caps['reason']);
  bool _dispatchingBrowse = false;
  bool get libraryLoading => _dispatchingBrowse || library['loading'] == true;
  bool get libraryInvalidated => library['invalidated'] == true;
  bool _mangoStopped = false;
  bool get offerLocalFolders =>
      _mangoStopped &&
      can('canBrowse') &&
      can('canBrowseFolders') &&
      state['source'] == 'com.ibasso.music' &&
      {1, 7}.contains(state['playbackState']) &&
      !assisted &&
      !libraryInvalidated;
  Future<void> localFolders(String expectedScope) async {
    if (!offerLocalFolders ||
        scope != expectedScope ||
        libraryLoading ||
        busy) {
      return;
    }
    _parents.clear();
    await _browse({'parent': 'mango-ui:root'});
  }

  String get libraryRecovery =>
      libraryInvalidated ? 'Page expired. Tap Browse source library.' : '';
  String? get currentParent => textValue(library['requestedParent']).isEmpty
      ? null
      : textValue(library['requestedParent']);
  bool get canGoBack =>
      assisted ? textValue(library['backId']).isNotEmpty : _parents.isNotEmpty;
  int get page => library['page'] is num ? (library['page'] as num).toInt() : 0;
  int? get nextPage =>
      library['nextPage'] is num ? (library['nextPage'] as num).toInt() : null;

  Future<void> start() async {
    final before = _nativeEvents;
    _subscription = bridge.events.listen(
      accept,
      onError: (Object issue) => _bridgeFailed(issue),
    );
    try {
      final initial = await bridge.call('snapshot');
      if (_nativeEvents == before) accept(initial);
    } catch (issue) {
      if (_nativeEvents == before) _bridgeFailed(issue);
    }
  }

  void accept(dynamic raw) {
    if (_disposed) return;
    _nativeEvents++;
    try {
      final data = object(raw is String ? jsonDecode(raw) : raw);
      if (data['bridgeVersion'] != 1 ||
          data['authorized'] is! bool ||
          data['status'] is! String) {
        throw const FormatException('Incompatible native bridge');
      }
      final previousScope = scope;
      final wasAuthorized = authorized;
      state = object(data['state']);
      authorized = data['authorized'] == true;
      controlRequestAvailable =
          !authorized &&
          !_cancelling &&
          data['controlRequestAvailable'] == true;
      connectionSetup = object(data['connectionSetup']);
      mutationPending = data['mutationPending'] == true;
      status = data['status'];
      sources = objects(data['sources']);
      devices = objects(data['devices']);
      library = object(data['library']);
      _mangoStopped = data['mangoStopped'] == true;
      // A lost/restored connection cannot retain a live loading operation.
      if (!authorized && library['loading'] == true) library = {};
      queue = objects(data['queue']);
      queueRevision = textValue(data['queueRevision']);
      queuePage = object(data['queuePage']);
      _nativeQueueLoading = data['queueLoading'] == true;
      final selection = _selection;
      if (selection != null &&
          (!mutationPending ||
              !authorized ||
              previousScope != scope ||
              (selection.queue
                  ? queueRevision != selection.revision
                  : libraryInvalidated ||
                        textValue(library['revision']) !=
                            selection.revision))) {
        _selection = null;
      }
      if (previousScope != scope || (wasAuthorized && !authorized)) {
        _parents.clear();
      }
      final encoded = textValue(data['artworkBase64']);
      artwork = encoded.isEmpty || encoded.length > 65536
          ? null
          : base64Decode(encoded);
      error = null;
      progress.accept(
        state: state,
        sampleId: textValue(data['stateSampleId']),
        ageMs: data['stateAgeMs'],
        authorized: authorized,
      );
      notifyListeners();
    } catch (issue) {
      _bridgeFailed(issue);
    }
  }

  void _bridgeFailed(Object issue) {
    if (_disposed) return;
    _nativeEvents++;
    authorized = false;
    controlRequestAvailable = false;
    _connectionGeneration++;
    _dispatchingConnection = false;
    _dispatchingControl = false;
    connectionSetup = {...connectionSetup, 'phase': 'failed'};
    progress.invalidate();
    mutationPending = false;
    _selection = null;
    _nativeQueueLoading = false;
    _parents.clear();
    error = issue is PlatformException
        ? issue.message
        : 'Connection data could not be read. Reopen the remote.';
    notifyListeners();
  }

  Future<bool> invoke(String method, [Json args = const {}]) async {
    try {
      await bridge.call(method, args);
      if (!_disposed) {
        error = null;
        notifyListeners();
      }
      return true;
    } catch (issue) {
      if (!_disposed) {
        error = issue is PlatformException
            ? issue.message
            : 'Action interrupted. Refresh before retrying.';
        notifyListeners();
      }
      return false;
    }
  }

  /// Explicit troubleshooting action; never changes playback or connection state.
  Future<void> exportDiagnostics() async {
    if (_disposed || exportingDiagnostics) return;
    exportingDiagnostics = true;
    diagnosticsNotice = null;
    notifyListeners();
    try {
      final message = await bridge.call('exportDiagnostics');
      if (message is! String || message.trim().isEmpty) {
        throw StateError('Missing export result');
      }
      if (!_disposed) diagnosticsNotice = message;
    } catch (issue) {
      if (!_disposed) {
        diagnosticsNotice = issue is PlatformException && issue.message != null
            ? issue.message
            : 'Could not prepare the connection report. Try again.';
      }
    } finally {
      exportingDiagnostics = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> requestControl() async {
    if (_disposed || !canRequestControl) return;
    // Consume the proposal before waiting for the bridge. Only a fresh
    // native event can confirm control or present another offer.
    final ticket = ++_connectionGeneration;
    _dispatchingConnection = false;
    final before = _nativeEvents;
    controlRequestAvailable = false;
    _dispatchingControl = true;
    error = null;
    notifyListeners();
    try {
      await bridge.call('requestControl');
    } catch (_) {
      if (!_disposed &&
          ticket == _connectionGeneration &&
          before == _nativeEvents) {
        connectionSetup = {...connectionSetup, 'phase': 'failed'};
        error = 'Switch interrupted. Tap Connect to check who has control.';
      }
    } finally {
      if (!_disposed && ticket == _connectionGeneration) {
        _dispatchingControl = false;
        notifyListeners();
      }
    }
  }

  void setForeground(bool value) {
    progress.setForeground(value);
    if (!_disposed) notifyListeners();
  }

  Future<void> requestPermissions({required bool apple}) async {
    try {
      final granted = await bridge.call('permissions');
      if (!_disposed) {
        error = granted == true
            ? null
            : apple
            ? 'Allow Bluetooth access for DX340 Remote in iPhone Settings, then return to Setup.'
            : 'Allow Nearby Devices access in Android Settings, then return to Setup.';
        notifyListeners();
      }
    } catch (issue) {
      if (!_disposed) {
        error =
            'Permission request interrupted. Return to Setup and try again.';
        notifyListeners();
      }
    }
  }

  Future<void> connectPlayer({required bool apple, bool choose = false}) async {
    if (_disposed ||
        _cancelling ||
        _dispatchingConnection ||
        connectionInProgress ||
        controlRequestAvailable ||
        busy ||
        (authorized && !choose)) {
      return;
    }
    final ticket = ++_connectionGeneration;
    final wasAuthorized = authorized;
    final initialPhase = connectionSetup['phase'];
    _dispatchingConnection = true;
    error = null;
    notifyListeners();
    try {
      final granted = await bridge.call('permissions');
      if (_disposed || ticket != _connectionGeneration) return;
      if (authorized != wasAuthorized ||
          controlRequestAvailable ||
          busy ||
          (connectionSetup['phase'] != initialPhase &&
              !{
                'permission',
                'idle',
                'failed',
              }.contains(connectionSetup['phase']))) {
        return;
      }
      if (granted != true) {
        connectionSetup = {...connectionSetup, 'phase': 'permission'};
        error = apple
            ? 'Allow Bluetooth access in Settings, then tap Connect.'
            : 'Allow Nearby Devices access in Settings, then tap Connect.';
        return;
      }
      await bridge.call(choose ? 'searchPlayers' : 'connectPlayer');
    } catch (issue) {
      if (!_disposed && ticket == _connectionGeneration) {
        connectionSetup = {...connectionSetup, 'phase': 'failed'};
        error = issue is PlatformException
            ? issue.message
            : 'Connection interrupted. Tap Connect to try again.';
      }
    } finally {
      if (!_disposed && ticket == _connectionGeneration) {
        _dispatchingConnection = false;
        notifyListeners();
      }
    }
  }

  Future<void> selectDiscovered(String id) async {
    if (_disposed ||
        _cancelling ||
        _dispatchingConnection ||
        authorized ||
        controlRequestAvailable ||
        !{'searching', 'choosing'}.contains(connectionPhase) ||
        id.isEmpty ||
        !devices.any((device) => device['id'] == id)) {
      return;
    }
    final ticket = ++_connectionGeneration;
    _dispatchingConnection = true;
    notifyListeners();
    try {
      await invoke('connect', {'id': id});
    } finally {
      if (!_disposed && ticket == _connectionGeneration) {
        _dispatchingConnection = false;
        notifyListeners();
      }
    }
  }

  Future<void> cancelConnection() async {
    if (_disposed || _cancelling) return;
    _connectionGeneration++;
    _dispatchingConnection = false;
    _dispatchingControl = false;
    _cancelling = true;
    _selection = null;
    controlRequestAvailable = false;
    connectionSetup = {...connectionSetup, 'phase': 'idle'};
    notifyListeners();
    try {
      await invoke('disconnect');
    } finally {
      _cancelling = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> command(
    String type, [
    Json args = const {},
    String? capability,
  ]) async {
    if (!authorized ||
        _cancelling ||
        (capability != null && !can(capability))) {
      return false;
    }
    final mutation = !{'GET_STATE', 'GET_QUEUE'}.contains(type);
    if (mutation && busy) return false;
    if (mutation) {
      _dispatchingMutation = true;
      _selection = null;
      if (type == 'PLAY_ITEM' || type == 'PLAY_QUEUE_ITEM') {
        _selection = (
          queue: type == 'PLAY_QUEUE_ITEM',
          revision: textValue(args['revision']),
          id: textValue(args['item']),
        );
      }
      notifyListeners();
    }
    try {
      return await invoke('send', {'type': type, 'args': args});
    } finally {
      if (mutation) {
        _dispatchingMutation = false;
        // The method reply can arrive before its event-channel snapshot.
        // Hide the marker while idle. The next idle snapshot or new command
        // retires its identity even if the player never starts this request.
        if (error != null) _selection = null;
        if (!_disposed) notifyListeners();
      }
    }
  }

  /// One deliberate tab tap may read an empty native view. Never launch an
  /// assisted source, replay a browse on reconnect, or replace an open page.
  Future<void> enterTab(int index) async {
    if (!authorized || busy) return;
    if (index == 1 && library.isEmpty && caps['browseMode'] == 'direct') {
      await root();
    } else if (index == 2 &&
        queue.isEmpty &&
        queuePage.isEmpty &&
        queueRevision.isEmpty) {
      await readQueue();
    }
  }

  Future<bool> _browse([Json args = const {}]) async {
    if (_dispatchingBrowse) return false;
    _dispatchingBrowse = true;
    notifyListeners();
    try {
      return await invoke('browse', args);
    } finally {
      _dispatchingBrowse = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> root() async {
    if (!can('canBrowse') || libraryLoading || busy) return;
    _parents.clear();
    await _browse();
  }

  Future<void> open(Json item, {String? revision, String? sourceScope}) async {
    if (!can('canBrowse') ||
        libraryLoading ||
        libraryInvalidated ||
        busy ||
        item['browsable'] != true) {
      return;
    }
    final id = textValue(item['id']);
    if (id.isEmpty) return;
    if (revision != null &&
        (sourceScope != scope ||
            revision != textValue(library['revision']) ||
            !objects(library['items']).any(
              (current) =>
                  current['id'] == id &&
                  current['title'] == item['title'] &&
                  current['browsable'] == true,
            ))) {
      return;
    }
    if ((assisted || item['uiAssisted'] == true) && !assistedReady) return;
    if (!assisted && item['uiAssisted'] != true) {
      _parents.add(currentParent ?? '');
    }
    await _browse({'parent': id});
  }

  Future<void> back() async {
    if (!canGoBack ||
        !can('canBrowse') ||
        libraryLoading ||
        libraryInvalidated ||
        busy ||
        (assisted && !assistedReady)) {
      return;
    }
    final parent = assisted
        ? textValue(library['backId'])
        : _parents.removeLast();
    await _browse({'parent': parent.isEmpty ? null : parent});
  }

  Future<void> more(int page) async {
    if (!can('canBrowse') ||
        libraryLoading ||
        libraryInvalidated ||
        busy ||
        page < 0 ||
        (assisted && !assistedReady)) {
      return;
    }
    await _browse({
      'parent': assisted ? library['parent'] : currentParent,
      'page': page,
    });
  }

  Future<void> playItem(
    Json item, {
    required String revision,
    required String sourceScope,
  }) async {
    if (libraryLoading ||
        libraryInvalidated ||
        revision.isEmpty ||
        revision != textValue(library['revision']) ||
        sourceScope != scope ||
        !objects(library['items']).any(
          (current) =>
              current['id'] == item['id'] &&
              current['title'] == item['title'] &&
              current['playable'] == true,
        ) ||
        item['playable'] != true ||
        ((assisted || item['uiAssisted'] == true) && !assistedReady)) {
      return;
    }
    await command('PLAY_ITEM', {
      'item': item['id'],
      'revision': revision,
    }, 'canPlayItem');
  }

  Future<void> playQueue(Json item, {required String revision}) async {
    if (queueLoading ||
        queueRevision.isEmpty ||
        revision != queueRevision ||
        !queue.any(
          (current) =>
              current['id'] == item['id'] && current['title'] == item['title'],
        )) {
      return;
    }
    await command('PLAY_QUEUE_ITEM', {
      'item': item['id'],
      'revision': revision,
    }, 'canPlayQueueItem');
  }

  Future<bool> readQueue([int offset = 0]) async {
    if (!can('canReadQueue') ||
        busy ||
        queueLoading ||
        offset < 0 ||
        (offset != 0 && (offset != queueNextOffset || queueRevision.isEmpty))) {
      return false;
    }
    _dispatchingQueue = true;
    notifyListeners();
    try {
      return await command('GET_QUEUE', {
        'offset': offset,
        if (offset != 0) 'revision': queueRevision,
      }, 'canReadQueue');
    } finally {
      _dispatchingQueue = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _selection = null;
    _subscription?.cancel();
    super.dispose();
  }
}
