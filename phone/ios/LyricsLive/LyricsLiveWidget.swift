import ActivityKit
import SwiftUI
import WidgetKit

private typealias Context = ActivityViewContext<LyricAttributes>

private struct LyricLines: View {
    let context: Context

    var body: some View {
        let state = context.state
        VStack(alignment: .leading, spacing: 3) {
            if context.isStale {
                Label("Open Remote to refresh lyrics", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
            } else {
                Text(state.primary.isEmpty ? "•••" : state.primary)
                    .font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                if !state.translation.isEmpty {
                    Text(state.translation).font(.subheadline.weight(.medium))
                        .foregroundStyle(Color(red: 0.65, green: 0.91, blue: 1)).lineLimit(1)
                } else if !state.next.isEmpty {
                    Text(state.next).font(.subheadline).opacity(0.75).lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .privacySensitive()
    }
}

private struct SongHeader: View {
    let context: Context
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol(context)).foregroundStyle(.cyan)
            Text(context.attributes.title).fontWeight(.semibold).lineLimit(1)
            if !context.attributes.artist.isEmpty {
                Text(context.attributes.artist).lineLimit(1).opacity(0.8)
            }
            Spacer(minLength: 0)
            if context.state.paused && !context.isStale { Text("Paused") }
        }
        .font(.caption).foregroundStyle(.white).privacySensitive()
    }
}

private func symbol(_ context: Context) -> String {
    context.isStale ? "arrow.clockwise" : context.state.paused ? "pause.fill" : "waveform"
}

@main
struct LyricsLiveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LyricAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                SongHeader(context: context)
                LyricLines(context: context)
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            .activityBackgroundTint(Color(red: 0.065, green: 0.105, blue: 0.185))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) { SongHeader(context: context) }
                DynamicIslandExpandedRegion(.bottom) { LyricLines(context: context).padding(.horizontal, 5) }
            } compactLeading: {
                Image(systemName: symbol(context)).foregroundStyle(.cyan)
            } compactTrailing: {
                Text(context.isStale ? "Refresh" : context.state.primary.isEmpty ? "•••" : context.state.primary)
                    .font(.caption2.weight(.semibold)).lineLimit(1).frame(maxWidth: 82).privacySensitive()
            } minimal: {
                Image(systemName: symbol(context)).foregroundStyle(.cyan)
            }
            .keylineTint(.cyan)
        }
    }
}
