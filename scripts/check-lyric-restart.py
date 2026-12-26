"""Verify two ordinary reader interactions in the isolated iOS capture target."""
import hashlib
import json
from pathlib import Path
import re
import sys
import time


ROWS = [
    {'ms': 0, 'text': 'Studio lights'}, {'ms': 390000, 'text': 'First light'},
    {'ms': 400000, 'text': 'Blue water'},
    {'ms': 410000, 'text': 'Saved version', 'translation': '燈火'},
    {'ms': 505000, 'text': 'Open channel'}, {'ms': 593000, 'text': 'Last marker'},
]


def verify(folder, mode, root):
    if mode not in ('lyrics-save', 'lyrics-reopen') or not re.fullmatch(
            r'dx340-lyrics-[0-9a-fA-F-]{36}', folder.name):
        raise ValueError('Expected a temporary simulator fixture folder')
    receipt = root / 'artifacts/flutter-lyric-restart.json'
    output = root / 'work/lyric-offer.bin'
    message = folder / 'offer.bin'
    for _ in range(60):
        files = list(folder.glob('*.json'))
        if files and (mode == 'lyrics-save' or message.is_file()):
            break
        time.sleep(.25)
    if len(files) != 1 or not re.fullmatch(r'[a-f0-9]{64}\.json', files[0].name):
        raise ValueError('Missing or ambiguous offline recording')
    saved = files[0].read_bytes()
    document = json.loads(saved)
    if (document.get('key') != files[0].stem or document.get('lines') != ROWS
            or document.get('offset') != 0 or document.get('source') != 'import'
            or document.get('version') != 1):
        raise ValueError('Unexpected saved document')
    digest = hashlib.sha256(saved).hexdigest()
    if mode == 'lyrics-save':
        if message.exists():
            raise ValueError('The choice must not send to Watch')
        result = {'status': 'saved', 'documentSha256': digest}
    else:
        previous = json.loads(receipt.read_text())
        if previous != {'status': 'saved', 'documentSha256': digest}:
            raise ValueError('The second launch changed the saved document')
        data = message.read_bytes()
        lines = ROWS.copy()
        lines[3] = {'ms': 410000, 'text': 'Saved version\n燈火'}
        if len(data) > 60 * 1024 or json.loads(data) != {'key': 'd' * 64, 'lines': lines, 'offset': 0}:
            raise ValueError('Wrong version, clock, cue, translation or offset')
        output.write_bytes(data)
        result = {'status': 'reopened', 'documentSha256': digest, 'rows': len(lines),
                  'offerSha256': hashlib.sha256(data).hexdigest(), 'watchConnectivity': 'not tested'}
    receipt.write_text(json.dumps(result, indent=2) + '\n')
    print('Synthetic saved lyric check', result['status'])


if __name__ == '__main__':
    verify(Path(sys.argv[1]), sys.argv[2], Path(__file__).resolve().parents[1])
