"""E8. Run from package root. No network. Use only the public/synthetic fixtures below."""
from calendar import day_name, month_name
from collections import Counter
from datetime import date
from hashlib import sha256
import json
from math import ceil
from pathlib import Path
import re
from subprocess import run
import sys
from time import perf_counter_ns as now

from .textfsm_wheel import load_template, WHEEL

DATA = Path(__file__).with_name("public-meetings.json")
# Scope of this comparison: one page per request, horizontal spaces, LF or CRLF.
PREFIX = r'[ \t　]*(?:(?:Date|日付)[ \t　]*[:：]|(?:開催日|Meeting [Dd]ate)(?:[ \t　]*[:：]|[ \t　]+))[ \t　]*'
RULES = ('Value Prefix (' + PREFIX + ')\nValue Literal (.*)\n\nStart\n'
         r'  ^$Prefix$Literal$$ -> Record' + '\n')


def fsm_rows(fsm, pages):
    for page in pages:
        fsm.Reset()
        lines = iter(zip_with_offsets(page))
        rows = []
        for prefix, value in fsm.ParseText(page):
            offset = next(i for i, line in lines if line == prefix + value)
            rows.append((offset + len(prefix), value.rstrip()))
        yield rows


def zip_with_offsets(page):
    offset = 0
    for line in page.splitlines(keepends=True):
        yield offset, line.rstrip('\r\n')
        offset += len(line)


def rg_rows(executable, pages):
    # -n reports 1-based line numbers. Retain the page and original scalar base for each.
    positions = [(i, pos) for i, page in enumerate(pages) for pos, _ in zip_with_offsets(page)]
    raw = ('\n'.join(pages) + '\n').encode()
    result = run([executable, '--no-config', '-j1', '--json', '-n', '-e', '^' + PREFIX + r'[^\r\n]*', '-'],
                 input=raw, capture_output=True, timeout=10)
    if result.returncode not in (0, 1):
        result.check_returncode()
    rows = [[] for _ in pages]
    for event in map(json.loads, result.stdout.splitlines()):
        if event['type'] != 'match':
            continue
        d = event['data']
        i, offset = positions[d['line_number']-1]
        sub, = d['submatches']
        line = sub['match']['text']
        prefix = re.match(PREFIX, line)
        rows[i].append((offset + prefix.end(), line[prefix.end():].rstrip()))
    return rows


def parse(raw):
    """Independent adapter for both OSS row emitters. English names in the C locale."""
    if m := re.fullmatch(r'([0-9]{4})年([0-9]{1,2})月([0-9]{1,2})日(?:（([月火水木金土日])(?:曜日?)?）)?', raw):
        day = date(int(m[1]), int(m[2]), int(m[3]))
        if m[4] and m[4] != '月火水木金土日'[day.weekday()]:
            raise ValueError
    elif m := re.fullmatch(r'(?:([A-Za-z]+),? )?([0-9]{1,2}) ([A-Za-z]+) ([0-9]{4})', raw):
        day = date(int(m[4]), list(month_name).index(m[3]), int(m[2]))
        if m[1] and m[1] != day_name[day.weekday()]:
            raise ValueError
    elif re.fullmatch(r'[0-9]{4}-[0-9]{2}-[0-9]{2}', raw):
        day = date.fromisoformat(raw)
    else:
        raise ValueError
    return day.isoformat()


def candidate(iso, literal, start):
    return ['candidate', iso, literal, '1', str(start), str(start + len(literal))]


def project(rows):
    days, bad = {}, False
    for start, raw in rows:
        try:
            iso = parse(raw)
        except ValueError:
            bad = True
        else:
            days.setdefault(iso, candidate(iso, raw, start))
    if len(days) > 1:
        return ['conflict']
    if bad:
        return ['unreadable']
    return next(iter(days.values()), ['missing'])


def worker(mode, path, count):
    if mode == 'fsm':
        fsm = load_template(path, RULES)
    payload = sys.stdin.buffer.read()
    for _ in range(int(count)):
        start = now()
        pages = [json.loads(q)['input']['pages'][0]['text'] for q in payload.splitlines()]
        rows = fsm_rows(fsm, pages) if mode == 'fsm' else rg_rows(path, pages)
        out = json.dumps([project(r) for r in rows], ensure_ascii=False, separators=(',', ':')).encode()
        elapsed = now() - start
        print(elapsed, out.decode())


def fixtures():
    from .reliability import request
    table = json.loads(DATA.read_text())
    for n, (source, lang, kind, prefix, literal, gold) in enumerate(table['rows']):
        assert source in table['sources']
        line = prefix + literal
        valid = gold[0].isdigit()
        expected = candidate(gold, literal, len(prefix)) if valid else [gold]
        yield kind, lang, request(f'p{n}', [line]), expected
        # Additional dates below are synthetic, never observations from the public sources.
        if gold == 'missing':
            continue
        title = '📅e\u0301\r\nTitle: Plan\r\nRevision: 2\r\n'
        other = 'Date: 2000-02-29'
        for order, text in enumerate((other + '\r\n' + line, line + '\n' + other)):
            yield 'different', lang, request(f'd{n}-{order}', [title + text]), ['conflict' if valid else 'unreadable']
        if valid:
            yield 'same', lang, request(f's{n}', [title + line + '\nDate:' + gold]), candidate(
                gold, literal, len(title) + len(prefix))
    for n, (prefix, literal, reason) in enumerate([
        ('Date:', '2024-02-29', '2024-02-29'), ('日付：', '2024年2月29日', '2024-02-29'),
        ('開催日 ', '2023年2月29日', 'unreadable'), ('Meeting Date: ', 'Monday 1 July 2026', 'unreadable'),
        ('Meeting date: ', '31 April 2024', 'unreadable'), ('日付：', '2024年9月6日（木曜）', 'unreadable'),
        ('締切:', '2024-02-29', 'missing'), ('Date of issue: ', '2024-02-29', 'missing')
    ]):
        yield 'control', '-', request(f'c{n}', [prefix + literal]), (
            candidate(reason, literal, len(prefix)) if reason[0].isdigit() else [reason])


def v1_date(reply):
    out = reply['output']
    for f in out['fields']:
        if f['field'] == 'meetingDate':
            return ['candidate', f['value'], f['value'], str(f['page']), str(f['start']), str(f['end'])]
    return [next(x['reason'] for x in out['gaps'] if x['field'] == 'meetingDate')]


def score(cases, replies):
    counts = {}
    for (kind, lang, q, gold), result in zip(cases, replies, strict=True):
        c = counts.setdefault(kind + '/' + lang, Counter())
        c['n'] += 1
        c['exact'] += result == gold
        c[result[0]] += 1
        if result[0] == 'candidate':
            _, iso, raw, page, start, end = result
            assert page == '1' and q['input']['pages'][0]['text'][int(start):int(end)] == raw
            c['wrongDay'] += gold[0] != 'candidate' or iso != gold[1]
    return counts


def compare(before, current, swift, wheel, rg):
    from .reliability import batch, wire
    version = run([rg, '--version'], capture_output=True, check=True, text=True, timeout=10).stdout.splitlines()[0]
    if version != 'ripgrep 15.1.0':
        raise ValueError(version)
    cases = list(fixtures())
    qs = [q for _, _, q, _ in cases]
    answers = batch(before, qs)
    assert answers == batch(current, qs)
    report = dict(sources=sha256(DATA.read_bytes()).hexdigest(), textfsm=WHEEL, rg=version,
                  unchangedV1=len(qs), v1=score(cases, list(map(v1_date, answers))))
    workers = {'review': [swift], 'fsm': [sys.executable, '-B', '-m', 'research.public_meetings', 'fsm', wheel],
               'rg': [sys.executable, '-B', '-m', 'research.public_meetings', 'rg', rg]}
    for group, part in [('public', [x for x in cases if x[0] in ('line', 'cell')]),
                        ('generated', [x for x in cases if x[0] not in ('line', 'cell')])]:
        payload = b''.join((wire(q) + '\n').encode() for _, _, q, _ in part)
        assert len(payload) < 1 << 20
        summary = report[group] = dict(count=len(part), bytes=len(payload), sha256=sha256(payload).hexdigest())
        pages = [q['input']['pages'][0]['text'] for _, _, q, _ in part]
        rows = list(fsm_rows(load_template(wheel, RULES), pages))
        assert rows == rg_rows(rg, pages)
        summary['sharedRows'] = sum(map(len, rows))
        for text, matches in zip(pages, rows, strict=True):
            for offset, literal in matches:
                assert text[offset:offset+len(literal)] == literal
        names = list(workers)
        for i in range(3):
            for name in names[i:] + names[:i]:
                item = summary.setdefault(name, dict(cold=[], warm=[]))
                for rounds in (1, 11):
                    start = now()
                    child = run([*workers[name], str(rounds)], input=payload, capture_output=True, timeout=20)
                    wall = now() - start
                    if child.returncode:
                        raise RuntimeError(child.stderr[:800])
                    rows = child.stdout.splitlines()
                    assert len(rows) == rounds
                    for j, row in enumerate(rows):
                        ns, data = row.split(b' ', 1)
                        assert len(data) < 1 << 20
                        replies = json.loads(data)
                        assert replies == [x[3] for x in part], (name, [(x[2]['requestId'], x[3], y)
                            for x, y in zip(part, replies) if x[3] != y][:5])
                        item['results'] = score(part, replies)
                        if rounds == 1:
                            item['cold'].append(wall)
                        elif j:
                            item['warm'].append(int(ns))
        for name in names:
            item = summary[name]
            times = sorted(item['warm'])
            item['batch_us'] = dict(coldMedian=sorted(item['cold'])[1]/1000, p50=times[14]/1000,
                                    p95=times[ceil(len(times)*.95)-1]/1000)
    return report


if __name__ == '__main__':
    if not __debug__:
        raise SystemExit('assertions required')
    if sys.argv[1] in ('rg', 'fsm'):
        worker(*sys.argv[1:])
    else:
        print(json.dumps(compare(*sys.argv[1:]), indent=2))
