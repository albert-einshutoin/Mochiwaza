"""Time one independently built JSON Lines executable with its first golden case on macOS."""
import json
from pathlib import Path
import resource
import sys
import time

from cli_io import decode, exchange, session


def bench(cli, compare_metrics=False):
    base = Path(__file__).resolve().parent / 'contracts/v1'
    schema = json.loads((base / 'schema.json').read_text())
    case = json.loads((base / 'cases.json').read_text())[0]
    tag = schema['$defs']['Request']['properties']['schema']['const']
    header = dict(schema=tag, requestId=case['name'], scopeRef='scope', workId='work')
    expected = dict(header, expectedRevision='v1', output=case['output'])
    request = (json.dumps(dict(header, revision='v1', input=case['input']),
                          ensure_ascii=False, separators=(',', ':')) + '\n').encode()
    times = []
    events = []
    paired = [[], []]
    with session(cli) as child:
        for i in range(808 if compare_metrics else 10001):
            # Alternate AB and BA pairs. Only the optional event encoding is timed.
            record = compare_metrics and i % 4 in (1, 2)
            start = time.perf_counter_ns()
            reply = exchange(child, request)[0]
            if record:
                events.append(json.dumps({'operation': tag, 'ns': time.perf_counter_ns() - start}))
            elapsed = time.perf_counter_ns() - start
            if decode(reply) != expected:
                raise ValueError(f'{tag}: unexpected response')
            if compare_metrics:
                if i >= 8:
                    paired[int(record)].append(elapsed)
            else:
                times.append(elapsed)
    if compare_metrics:
        if len(events) != 404 or any(set(json.loads(e)) != {'operation', 'ns'} for e in events):
            raise ValueError('unexpected metrics')
        print(json.dumps(dict(pairs=400, eventBytes=sum(len(e) for e in events[4:]),
                              p50_p95_ns=[[sorted(sample)[i] for i in (199, 379)] for sample in paired],
                              samples_ns=paired)))
        return
    first = times.pop(0)
    times.sort()
    rss = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
    print(f'cli-{tag.split("/")[0]}', first, times[4999], times[9499], times[9899],
          10**13 // sum(times), rss, sep=',')


if __name__ == '__main__':
    if len(sys.argv) < 2 or sys.argv[2:] not in ([], ['--compare-metrics']):
        raise SystemExit('usage: bench.py CLI [--compare-metrics]')
    bench(sys.argv[1], len(sys.argv) == 3)
