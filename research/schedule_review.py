"""Exercise the local review against E8/E9 and E10. No OCR is part of the CLI."""
from hashlib import sha256
import json
from pathlib import Path
import sys

from PIL import Image

from .longitudinal import inputs, measured
from .public_meetings import fixtures, v1_date
from .reliability import batch, request, wire
from .schedule_eval import FILES, GRID, score
from .schedule_ocr import agreed_number, days, transcribe


def boundaries(root):
    page = Image.new('L', (250, 200), 255)
    for image, region in [(page, (-1,0,10,10)), (page, (0,0,0,12)),
                          (Image.new('L', (3001,1)), None), (Image.new('L', (2000,2001)), None)]:
        try:
            transcribe(image, root, 'pairs', region)
        except ValueError:
            continue
        raise AssertionError('invalid region or size accepted')
    for mode in ('pairs', 'checked', 'blank-aware'):
        report = transcribe(page, root, mode)
        assert report['layout'].startswith('unsupported-') and not list(days(report))
    assert agreed_number([('7', 95), ('17\n', 85)], 31, 2) == '17\n'
    assert agreed_number([('7', 95), ('17', 49)], 31, 2) is None
    assert agreed_number([('17', 90), ('27', 91)], 31, 2) is None
    assert agreed_number([('17', 90)], 12, 2) is None
    for value in ('', '0', '32', '120', '1 2', 'x'):
        assert agreed_number([(value, 95)], 31, 1) is None
    token = dict(row=1, field='day', box=[1,2,9,20], span=[4,7])
    report = dict(layout='schedule', transcript='📅e\u0301\n12\n', cells=[token])
    assert score(report, page, [(12,4,10)], 0)['unique'] == 1
    assert score(report, page, [(12,9,10)], 0)['matched'] == 0
    assert score(report, page, [(12,4,10),(13,4,15)], 0)['unique'] == 0
    assert not list(days(dict(report, layout='unknown-header')))
    token['span'] = [4,8]
    try:
        score(report, page, [], 0)
    except AssertionError:
        return
    raise AssertionError('invalid scalar range accepted')


def rows(report):
    assert report['layout'] == 'schedule'
    lines = {}
    for cell in report['cells']:
        # A synthetic TSV for diagnostics. Never feed these coordinates back as OCR offsets.
        line = lines.setdefault(cell['row'], [''] * 5)
        a, b = cell['span']
        line[cell['columns'][0]] = ' '.join(report['transcript'][a:b].split())
    return '\n'.join('\t'.join(line) for line in lines.values())


def replay(root, cli, current, previous=None):
    for file in [*GRID, 'jpn.traineddata', 'eng.traineddata']:
        if sha256((root/file).read_bytes()).hexdigest() != FILES[file]:
            raise ValueError(file)
    boundaries(root)
    cases = [(q, expected) for _, _, q, expected in fixtures()]
    cases.extend(case for group in inputs()[0].values() for case in group)
    regression = len(cases)
    for i, name in enumerate(GRID):
        with Image.open(root/name) as image:
            text = rows(transcribe(image, root, 'blank-aware'))
        for label, doc, result in [
            ('alone', text, 'unreadable'),
            ('prefix', 'Date:2000-02-29\n'+text, 'unreadable'),
            ('both', text+'\nDate:2000-02-29\n日付:2000-03-01', 'conflict'),
        ]:
            cases.append((request(f'{label}{i}', [doc]), [result]))
    cases.append((request('collision', ['Date:2025-09-02\n開催日\t会議名\t回\n2025-09-03\t月\t日']), ['conflict']))
    qs, gold = zip(*cases)
    payload = ''.join(wire(q)+'\n' for q in qs).encode()
    assert len(payload) < 1 << 20
    output = dict(priorCases=regression, payload=sha256(payload).hexdigest())
    for label, exe in [('new',current), ('previous',previous)]:
        if exe:
            answers, _ = measured([exe], payload, 1)
            assert answers[:regression] == list(gold[:regression])
            if label == 'new':
                assert answers == list(gold)
            output[label] = [a[0] for a in answers[regression:]]
    output['v1'] = [v1_date(r)[0] for r in batch(cli, qs[regression:])]
    return output


if __name__ == '__main__':
    if not __debug__:
        raise SystemExit('enable assertions')
    print(json.dumps(replay(Path(sys.argv[1]), *sys.argv[2:]), indent=2))
