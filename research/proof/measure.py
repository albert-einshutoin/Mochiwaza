"""Run from the product root after building the four local CLI conditions."""
from collections import Counter
import hashlib
import json
import math
import os
from pathlib import Path
import re
import select
import subprocess
import sys
from time import perf_counter_ns

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "label-scan"))
import compare as e3

D = Path(os.environ["D"])
LOG = Path(os.environ["VERIFY_LOGS"])
ENGINES = ["release", "swift", "lazy", "scan"]
HEADER = dict(schema="agents/extract_meeting/v1", requestId="test", scopeRef="scope", workId="work")
CASES, TIMED = e3.corpus()
CASES["different-then-bad"] = e3.doc("件名：資料\r\nDate:2028-02-29", "日付:2028-03-01\n日付:?\n版:2")
CASES["offsets"] = e3.doc("📅\r\n\u200bTitle：\t👩‍💻 e\u0301:X　\u2029日付:2028-02-29\vRevision: ①")
CASES["dense"] = e3.doc(*["📅\r\n" + "Date:2028-02-29\n" * 31 + "件名:春\n版:3\n"
                           + ("日付:2028-03-01\n日付:?" if i == 9 else "") for i in range(10)])
TIMED.append("dense")
RAW = {name: e3.encode(dict(HEADER, revision="v1", input=d)) for name, d in CASES.items()}


def command(engine):
    return e3.CLI if engine == "release" else D/"trial"


def responses(engine):
    p = subprocess.run([command(engine)], input=b"".join(RAW.values()), capture_output=True,
                       env=dict(os.environ, MOCHI_LAB=engine), timeout=30, check=True)
    return {n: json.loads(line) for n, line in zip(RAW, p.stdout.rstrip(b"\n").split(b"\n"), strict=True)}


def run(engine, order, oracle):
    started = perf_counter_ns()
    with subprocess.Popen(["/usr/bin/time", "-l", command(engine)], env=dict(os.environ, MOCHI_LAB=engine),
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE) as p:
        def request(n):
            before = perf_counter_ns()
            p.stdin.write(RAW[n])
            p.stdin.flush()
            if not select.select([p.stdout], [], [], 5)[0]:
                raise TimeoutError(n)
            line = p.stdout.readline()
            end = perf_counter_ns()
            if json.loads(line) != oracle[n]:
                raise ValueError((engine, n))
            return end-before, end

        try:
            cold = request("jp")[1] - started
            samples = {}
            for n in order:
                for _ in range(3):
                    request(n)
                samples[n] = [request(n)[0] for _ in range(25)]
            p.stdin.close()
            if p.wait(timeout=5):
                raise ValueError(engine)
            rss = int(re.search(rb"(\d+)\s+maximum resident set size", p.stderr.read())[1])
        finally:
            if p.poll() is None:
                p.kill()
    return dict(cold_ns=cold, samples_ns=samples, peak_bytes=rss)


def quantiles(samples):
    return [sorted(samples)[math.ceil(len(samples)*q)-1] for q in (0.5, 0.95)]


def summarize(batches):
    return dict(cold_ns=[b["cold_ns"] for b in batches], max_rss=max(b["peak_bytes"] for b in batches),
                p50_p95_ns={n: quantiles(sum((b["samples_ns"][n] for b in batches), [])) for n in TIMED},
                p95_by_run_ns={n: [quantiles(b["samples_ns"][n])[1] for b in batches] for n in TIMED})


def prepared(d, oracle):
    # Independent line boundaries, literal value IDs and UTF-16 endpoints, before any aggregation.
    pages = sorted(d["pages"], key=lambda p: p["page"])
    rows = [[], [], []]
    ids = [{}, {}, {}]
    for i, page in enumerate(pages):
        t = page["text"]
        for k, a, b in e3.split(t):
            value = t[a:b]
            valid = 1 <= len(value) <= 256 and (k != 1 or e3.valid_date(value))
            code = ids[k].setdefault(value, len(ids[k])+2) if valid else 1
            u, v = (len(t[:x].encode("utf-16-le")) // 2 for x in (a, b))
            rows[k].append([code, i, u, v])
    return dict(pages=pages, rows=rows, sourceRef=d["sourceRef"], expected=oracle["output"])


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    ref = responses("release")
    for engine in ENGINES[1:]:
        result = responses(engine)
        for n in CASES:
            if result[n] != ref[n]:
                raise ValueError((engine, n, ref[n], result[n]))
    errors = Counter(r["error"]["code"] for r in ref.values() if "error" in r)
    assert errors == {"limit": 3, "invalid": 6}
    batches = {e: [] for e in ENGINES}
    for r in range(4):
        for e in ENGINES[r:] + ENGINES[:r]:
            batches[e].append(run(e, TIMED[r:] + TIMED[:r], ref))
    summary = {e: summarize(b) for e,b in batches.items()}
    data = {n: prepared(CASES[n], r) for n, r in ref.items() if "output" in r}
    js = subprocess.run(["node", "--single-threaded", HERE/"measure.mjs"], input=e3.encode(data),
                        stdout=subprocess.PIPE, check=True, timeout=60)
    partial = json.loads(js.stdout)
    logs = {f: (LOG/f).read_text() for f in ["lean.log", "broken.log", *[e+".log" for e in ENGINES]]}
    assert logs["lean.log"].count("Evidence.") == 3 and "sorryAx" not in logs["lean.log"]
    assert "Type mismatch" in logs["broken.log"] and "State.conflict" in logs["broken.log"]
    assert all("12 cases + 11 transport checks" in logs[e+".log"] for e in ENGINES)
    src = [*sorted(Path("Sources").glob("*/*.swift")), *sorted(Path("contracts/v1").glob("*.json")),
           Path("verify.py"), Path(e3.__file__), HERE.parent/"label-scan/kernel.rs",
           *sorted(p for p in HERE.iterdir() if p.is_file() and p.suffix != ".md")]
    files = [D/"lab.wasm", D/"bend.mjs", D/"trial", e3.CLI]
    report = dict(cases=len(ref), errors=errors, workloads={n: len(RAW[n]) for n in TIMED},
                  inputs_sha256=hashlib.sha256(b"".join(RAW.values())).hexdigest(),
                  reference_sha256=hashlib.sha256(json.dumps(ref, sort_keys=True).encode()).hexdigest(),
                  hashes={str(p.resolve().relative_to(Path.cwd())): digest(p) for p in src},
                  artifacts={p.name: [p.stat().st_size,digest(p)] for p in files},
                  validation=logs, summary=summary, trials=batches, kernels=partial)
    out = Path(os.environ["R"])
    out.mkdir(parents=True, exist_ok=False)
    (out/"evidence.json").write_bytes(e3.encode(report))
    print(json.dumps(dict(cases=len(ref), errors=errors, summary=summary, counts=partial["counts"],
                          artifacts=report["artifacts"], sha256=digest(out/"evidence.json"))))


if __name__ == "__main__":
    main()
