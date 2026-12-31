"""Compare candidate extraction on identical E6 pages. No network or model."""
from bisect import bisect_right
from collections import Counter
import json
import re
from subprocess import run
import sys

from .reliability import A, B, X, batch, fixtures, labels, request, v
from .textfsm_wheel import load_template

KEYS = ['title', 'meetingDate', 'revision']
NAMES = {name: key for group in labels.values() for key, name in zip(KEYS, group)}
LABELS = '|'.join(NAMES)


def template(path):
    return load_template(path,
        'Value Label (' + LABELS + ')\nValue Text (.+?)\n\nStart\n'
        r'  ^\s*$Label\s*[:：]\s*$Text\s*$$ -> Record' + '\n')


def matches(fsm, rg, docs):
    # Batch rg on complete pages. LF between pages is framing, never part of a match.
    starts = {}
    raw = bytearray()
    records, spans = [], []
    for i, q in enumerate(docs):
        for p in q['input']['pages']:
            page, s = p['page'], p['text']
            fsm.Reset()
            for name, value in fsm.ParseText(s):
                records.append((i, page, NAMES[name], value))
            starts[len(raw)] = (i, page, s)
            raw.extend(s.encode() + b'\n')
    pat = r'^[ \t]*(?:' + LABELS + r')[ \t]*[:：][ \t]*[^\r\n]+'
    proc = run([rg, '--no-config', '-j1', '--json', '-e', pat, '-'],
               input=raw, capture_output=True, timeout=20, check=True)
    offsets = list(starts)
    for event in map(json.loads, proc.stdout.splitlines()):
        if event['type'] != 'match':
            continue
        data = event['data']
        offset = data['absolute_offset']
        base = offsets[bisect_right(offsets, offset)-1]
        i, page, text = starts[base]
        sub, = data['submatches']
        line = sub['match']['text']
        name, value = re.split('[:：]', line, maxsplit=1)
        value = value.strip()
        byte = offset + sub['start'] - base + len(line[:line.index(value, len(name)+1)].encode())
        start = len(text.encode()[:byte].decode())
        assert text[start:start+len(value)] == value
        spans.append((i, page, NAMES[name.strip()], value, start, byte))
    return records, spans


def compare(cli, wheel, rg):
    version = run([rg, '--version'], check=True, capture_output=True, text=True).stdout.splitlines()[0]
    if version != 'ripgrep 15.1.0':
        raise ValueError(version)
    fsm = template(wheel)
    docs, expected, *_ = fixtures()
    docs = docs[:len(expected)]
    assert batch(cli, docs) == expected
    rows, spans = matches(fsm, rg, docs)
    gold = []
    for i, q in enumerate(docs):
        gold.extend([(i, 1, 'title', 'Cafe\u0301'), (i, 1, 'revision', '3')])
        gold.extend((i, p, 'meetingDate', v[c]) for p, c in enumerate(q['requestId'][2:], 1) if c != 'n')
    assert rows == gold == [s[:4] for s in spans]
    positions = {s[:4]:s[4] for s in spans}
    accepted = 0
    for i, reply in enumerate(expected):
        for f in reply['output']['fields']:
            assert positions[i, f['page'], f['field'], f['value']] == f['start']
            accepted += 1
    dates = [{x[3] for x in rows if x[0]==i and x[2]=='meetingDate'} for i in range(len(docs))]
    # Date flags are our analysis of raw rows, not TextFSM or rg classifications.
    counters = Counter('both' if {A,B} <= ds else 'invalidOnlyOrMixed' if X in ds else
                       'single' if ds else 'empty' for ds in dates)
    separators = ['\n','\r\n','\r','\v','\f','\x85','\u2028','\u2029']
    probes = [request(str(i),[sep.join(['Title:Plan','Date:'+A,'Revision:3'])])
              for i,sep in enumerate(separators)]
    data, loc = matches(fsm, rg, probes)
    answers = batch(cli, probes)
    fields = list(zip(KEYS, ['Plan', A, '3']))
    counts = {}
    for name, source in [('TextFSM',data),('rg',loc)]:
        counts[name] = [i for i in range(len(probes)) if [r[2:4] for r in source if r[0]==i]==fields]
    counts['Mochiwaza'] = [i for i,y in enumerate(answers)
                           if [(f['field'],f['value']) for f in y['output']['fields']]==fields]
    return dict(textfsm='2.1.2', rg=version, docs=len(docs), rawRows=len(rows), dateSets=counters,
                sharedPositions=accepted, byteDiff=sum(s[4]!=s[5] for s in spans),
                allFieldsAtSeparatorIndex=counts)


if __name__ == '__main__':
    if not __debug__:
        raise SystemExit('assertions are required')
    print(json.dumps(compare(*sys.argv[1:]), indent=2))
