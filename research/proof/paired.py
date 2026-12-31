"""Check for drift by alternating two idle CLI processes, with one request in flight."""
from contextlib import ExitStack
import json
import os
from pathlib import Path
import select
import subprocess
import sys
from time import perf_counter_ns

from apply import HERE, LOG, inputs, e3, e4


def ask(p, raw):
    t = perf_counter_ns()
    p.stdin.write(raw)
    p.stdin.flush()
    if not select.select([p.stdout], [], [], 5)[0]:
        raise TimeoutError(p.args)
    line = p.stdout.readline()
    elapsed = perf_counter_ns() - t
    return json.loads(line), elapsed


def main(before):
    folder = Path(os.environ["R"])
    report = json.loads((folder/"apply.json").read_bytes())
    paths = [before, e3.CLI]
    for exe in paths:
        if report["artifacts"][exe.name] != e4.digest(exe):
            raise ValueError("expected the same executables as apply.py")
    cases, dates = inputs()
    names = [*dates, "short", "long"]
    raw = {n:e3.encode(dict(e4.HEADER, revision="v1", input=cases[n])) for n in names}
    times = {n:[[],[]] for n in names}
    with ExitStack() as stack:
        procs = [stack.enter_context(subprocess.Popen([exe], stdin=subprocess.PIPE,
                                                    stdout=subprocess.PIPE)) for exe in paths]
        try:
            for r in range(104):
                for i in range(len(names)):
                    name = names[(r+i)%len(names)]
                    j = (r+i//2)%2
                    a, t = ask(procs[j],raw[name])
                    b, u = ask(procs[1-j],raw[name])
                    if a != b or "output" not in a:
                        raise ValueError(name)
                    if r >= 4:
                        times[name][j].append(t)
                        times[name][1-j].append(u)
            for p in procs:
                p.stdin.close()
                if p.wait(timeout=5):
                    raise ValueError(p.args)
        finally:
            for p in procs:
                if p.poll() is None:
                    p.kill()
    proof = (LOG/"final-rules.log").read_text()
    if "Evidence.repeatValid" not in proof or "Rejected conflict" not in proof:
        raise ValueError("proof checks missing")
    summary = {n:[e4.quantiles(old),e4.quantiles(new),sum(x<y for x,y in zip(new,old))]
               for n,(old,new) in times.items()}
    data = dict(parent=e4.digest(folder/"apply.json"), samples_ns=times, summary=summary, proof=proof,
                hashes={f:e4.digest(HERE/f) for f in ["paired.py","verify_rules.py","Repeat.lean"]})
    with (folder/"paired.json").open("xb") as f:
        f.write(e3.encode(data))
    print(json.dumps(summary), e4.digest(folder/"paired.json"))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
