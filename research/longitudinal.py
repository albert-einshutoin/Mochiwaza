"""E9. Offline paired replay of real calendar features and separate controlled faults."""
from collections import Counter
from datetime import date, datetime, timedelta
from hashlib import sha256
import json
from math import ceil
from pathlib import Path
import re
import resource
import subprocess
import sys
from time import perf_counter_ns as now

from .public_meetings import candidate, parse, v1_date
from .textfsm_wheel import load_template

DATA = Path(__file__).with_name('meeting-history.jsonl')
CUTOFF = '2026-12-15'
RULES = r"""Value Header (Meeting [Dd]ate\t(?:Time|Released))
Value Inline (Meeting [Dd]ate |Date:)
Value Day ([^\t\r\n]+)

Start
  ^$Header$$ -> Record Rows
  ^$Inline$Day$$ -> Record

Rows
  ^$Day\t[^\t]*$$ -> Record
"""


def textfsm(fsm, text):
    # Template for the two published layouts only. Do not silently lose a record.
    fsm.Reset()
    rows = fsm.ParseText(text)
    lines = text.splitlines(keepends=True)
    if len(rows) != len(lines):
        return ['unreadable']
    offset = records = 0
    values = {}
    bad = table = False
    for (header, prefix, literal), line in zip(rows, lines, strict=True):
        if header:
            table = True
        else:
            records += not prefix
            try:
                iso = parse(literal)
            except ValueError:
                bad = True
            else:
                values.setdefault(iso, candidate(iso, literal, offset+len(prefix)))
        offset += len(line)
    if len(values) > 1:
        return ['conflict']
    if bad or (table and records != 1):
        return ['unreadable']
    return next(iter(values.values()), ['missing'])


def worker(wheel, rounds):
    fsm = load_template(wheel, RULES)
    payload = sys.stdin.buffer.read()
    for _ in range(int(rounds)):
        t = now()
        result = [textfsm(fsm, json.loads(q)['input']['pages'][0]['text']) for q in payload.splitlines()]
        body = json.dumps(result, ensure_ascii=False, separators=(',', ':')).encode()
        print(now()-t, body.decode())


def inputs():
    from .reliability import request
    groups = {k: [] for k in ['flat', 'table', 'truncated', 'repeated', 'different', 'multiple']}
    days = Counter()
    observed = {}
    for i, (origin, first, raw, key, evidence) in enumerate(map(json.loads, DATA.read_text().splitlines())):
        ident = f'{origin}{i}'
        if origin == 'fed':
            iso = datetime.strptime(key, '%Y%m%d').date().isoformat()
            days[(date.fromisoformat(evidence)-date.fromisoformat(iso)).days] += 1
            available = evidence <= CUTOFF
            label, second, extra = 'Meeting date', 'Released', evidence if available else ''
        else:
            iso = datetime.strptime(raw, '%A %d %B %Y').date().isoformat()
            label, second, extra, available = first, 'Time', key, evidence
        observed[ident] = available
        header = label + '\t' + second
        record = raw + '\t' + extra
        table = header + '\n' + record
        cases = dict(flat=(label+' '+raw, candidate(iso, raw, len(label)+1)),
                     table=(table, candidate(iso, raw, len(header)+1)),
                     truncated=(header, ['unreadable']),
                     repeated=(table+'\n'+record, ['unreadable']),
                     different=('Date:2000-02-29\n'+table, ['conflict']),
                     multiple=(table+'\n1 May 2000\t-', ['conflict']))
        for name, (text, expected) in cases.items():
            groups[name].append((request(ident, [text]), expected))
    return groups, observed, days


def measured(cmd, payload, rounds):
    # macOS time -lp reports bytes. RUSAGE_CHILDREN adds CPU across the waited process tree.
    def cpu():
        r = resource.getrusage(resource.RUSAGE_CHILDREN)
        return r.ru_utime+r.ru_stime
    start_cpu, start = cpu(), now()
    child = subprocess.run(['/usr/bin/time', '-lp', *cmd, str(rounds)],
                           input=payload, capture_output=True, timeout=30)
    wall, cpu_us = now()-start, round((cpu()-start_cpu)*1e6)
    if child.returncode:
        raise ValueError(child.stderr[:600])
    peak = int(re.search(rb'(\d+)\s+maximum resident set size', child.stderr)[1])
    ticks, replies = [], None
    assert len(child.stdout.splitlines()) == rounds
    for row in child.stdout.splitlines():
        ns, body = row.split(b' ', 1)
        assert len(body) <= 1 << 20
        ticks.append(int(ns))
        result = json.loads(body)
        assert replies is None or result == replies
        replies = result
    return replies, dict(wallNS=wall, cpuUS=cpu_us, peakBytes=peak, outputBytes=len(body), ticksNS=ticks)


def score(cases, replies, observed):
    counts = {'fed': Counter(), 'nhs': Counter()}
    for (q, gold), reply in zip(cases, replies, strict=True):
        name = q['requestId']
        c = counts[name[:3]]
        c['n'] += 1
        c['exact'] += reply == gold
        c['hasEvidence'] += observed[name]
        c['evidenceAndCorrectDate'] += observed[name] and gold[0] == 'candidate' and gold == reply
        c['falseCandidate'] += reply[0] == 'candidate' and reply != gold
        c['missed'] += gold[0] == 'candidate' and reply[0] != 'candidate'
        c[reply[0]] += 1
        if reply[0] == 'candidate':
            _, _, literal, page, start, end = reply
            assert page == '1' and q['input']['pages'][0]['text'][int(start):int(end)] == literal
    return counts


def replay(before, after, old, new, wheel):
    from .reliability import batch, wire
    groups, observed, days = inputs()
    commands = {'e8': [old]} if old else {}
    commands.update(e9=[new], textfsm=[sys.executable, '-B', '-m', 'research.longitudinal', 'fsm', wheel])
    result = dict(featureSHA=sha256(DATA.read_bytes()).hexdigest(), releaseLagDays=days, cutoff=CUTOFF,
                  historicalCLI=bool(before))
    for name, cases in groups.items():
        qs, gold = zip(*cases)
        payload = ''.join(wire(q)+'\n' for q in qs).encode()
        assert len(payload) <= 1 << 20
        original = batch(after, qs)
        if before:
            assert original == batch(before, qs)
        item = result[name] = dict(bytes=len(payload), sha=sha256(payload).hexdigest(),
                                   v1=score(cases, list(map(v1_date, original)), observed))
        order = list(commands)
        for i in range(len(order) if name in ('table','flat') else 1):
            for mode in order[i:]+order[:i]:
                run = item.setdefault(mode, dict(timings=[]))
                replies, times = measured(commands[mode], payload, 11 if name in ('table','flat') else 1)
                if mode != 'e8' and replies != list(gold):
                    raise ValueError((name, mode, [(q['requestId'],r,x) for q,r,x in zip(qs,replies,gold) if r!=x][:3]))
                counts = score(cases, replies, observed)
                assert run.setdefault('counts',counts) == counts
                run['timings'].append(times)
        if name in ('table', 'flat'):
            for mode in order:
                run = item[mode]
                times = run['timings']
                ticks = sorted(t for x in times for t in x['ticksNS'][1:])
                ok = sum(c['exact'] for c in run['counts'].values())
                repeats = sum(len(x['ticksNS']) for x in times)
                run['cost'] = dict(p50us=ticks[ceil(len(ticks)*.50)-1]/1000,
                    p95us=ticks[ceil(len(ticks)*.95)-1]/1000,
                    peakBytes=max(x['peakBytes'] for x in times),
                    wallUsPerCorrect=sum(x['wallNS'] for x in times)/1000/repeats/ok if ok else None,
                    cpuUsPerCorrect=sum(x['cpuUS'] for x in times)/repeats/ok if ok else None)
    # Reopen the worker on the complete source after a short read. No cached answer is passed.
    queries, gold = zip(*groups['table'])
    valid = ''.join(wire(q)+'\n' for q in queries).encode()
    for mode, cmd in commands.items():
        replies, timing = measured(cmd, valid, 1)
        held = sum(c['unreadable'] for c in result['truncated'][mode]['counts'].values())
        assert held == len(gold)
        result.setdefault('reopen', {})[mode] = dict(held=held, restored=sum(
            x == y for x,y in zip(gold, replies, strict=True)), timing=timing)
    return result


def calendar_check(probe):
    from .reliability import request, wire
    queries, gold = [], []
    for i in range(366):
        day = date(2024, 1, 1) + timedelta(days=i)
        for form in ('%A, %d %B %Y', '%-d %B %Y', '%A %-d %B %Y', '%Y年%-m月%-d日'):
            raw = day.strftime(form)
            queries.append(request('d'+str(len(queries)), ['Meeting date '+raw]))
            gold.append(candidate(day.isoformat(), raw, 13))
        wrong = (day + timedelta(days=1)).strftime('%A') + day.strftime(', %d %B %Y')
        queries.append(request('bad'+str(i), ['Meeting date '+wrong]))
        gold.append(['unreadable'])
    payload = ''.join(wire(q)+'\n' for q in queries).encode()
    assert len(payload) < 1 << 20 and measured([probe], payload, 1)[0] == gold
    print(len(gold), 'calendar checks passed')


if __name__ == '__main__':
    if not __debug__:
        raise SystemExit('enable assertions')
    if sys.argv[1] == 'fsm':
        worker(*sys.argv[2:])
    elif sys.argv[1] == 'calendar':
        calendar_check(sys.argv[2])
    elif sys.argv[1] == 'current':
        cli, new, wheel = sys.argv[2:]
        print(json.dumps(replay(None, cli, None, new, wheel), indent=2))
    else:
        print(json.dumps(replay(*sys.argv[1:]), indent=2))
