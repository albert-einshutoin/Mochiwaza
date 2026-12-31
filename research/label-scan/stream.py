"""Isolate the line array cost, then measure a separate, complete Swift JSONL round trip."""
import hashlib
import math
import json
from pathlib import Path
import select
import subprocess
import sys
from time import perf_counter_ns

from compare import CLI, HERE, ROUNDS, TMP, MODES, corpus, encode, expand, frame, process, reference


def build_lazy():
    # Compile exactly one expression change in memory, keeping the first experiment reproducible.
    source = (HERE / "kernel.rs").read_bytes()
    original = b"let lines: Vec<_> = t.split(|&c| newline(c)).collect();"
    if source.count(original) != 1:
        raise ValueError("check the split implementation before repeating the comparison")
    lazy = source.replace(original, b"let lines = t.split(|&c| newline(c));")
    subprocess.run(["rustc", "--edition=2024", "-C", "opt-level=3", "-C", "codegen-units=1",
                    "-", "-o", TMP/"lazy"], input=lazy, timeout=30, check=True)
    return hashlib.sha256(lazy).hexdigest()


def swift_roundtrips(cases, timed, ref):
    header = dict(schema="agents/extract_meeting/v1", requestId="test", scopeRef="scope", workId="work")
    times = {n: [] for n in timed}
    with subprocess.Popen([CLI], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as child:
        try:
            for n in timed:
                request = encode(dict(header, revision="v1", input=cases[n]))
                expected = dict(header, expectedRevision="v1", output=ref[n])
                for r in range(ROUNDS+1):
                    start = perf_counter_ns()
                    child.stdin.write(request)
                    child.stdin.flush()
                    if not select.select([child.stdout], [], [], 5)[0]:
                        raise TimeoutError(n)
                    line = child.stdout.readline()
                    elapsed = perf_counter_ns() - start
                    if json.loads(line) != expected:
                        raise ValueError(n)
                    if r:
                        times[n].append(elapsed)
            child.stdin.close()
            if child.wait(timeout=5):
                raise ValueError("Swift CLI failure")
        finally:
            if child.poll() is None:
                child.kill()
    return times


def compare_streams():
    cases, timed = corpus()
    out = Path(sys.argv[1])
    base = json.loads((out / "comparison.json").read_bytes())
    if base["corpus_sha256"] != hashlib.sha256(encode(cases)).hexdigest():
        raise ValueError("changed corpus")
    for path, digest in base["hashes"].items():
        if hashlib.sha256(Path(path).read_bytes()).hexdigest() != digest:
            raise ValueError(path)
    lazy_hash = build_lazy()
    ref, _ = reference(cases)
    pages = {n: sorted((p["page"], p["text"]) for p in d["pages"]) for n, d in cases.items()}
    stream = b"".join(frame(d, pages[n], ROUNDS if n in timed else 0) for n, d in cases.items())
    times = {}
    peak = {}
    for binary in ["kernel", "lazy"]:
        lines, peak[binary] = process([TMP/binary], stream)
        for n, d in cases.items():
            split, scan = next(lines).decode().split("|")
            if any(expand(record, pages[n], d["sourceRef"]) != ref[n] for record in (split, scan)):
                raise ValueError((binary, n))
            if n in timed:
                rows = [list(map(int, next(lines).split())) for _ in range(ROUNDS)]
                for m, samples in zip(MODES, zip(*rows, strict=True), strict=True):
                    times.setdefault(binary+"."+m, {})[n] = samples
        if next(lines, None) is not None:
            raise ValueError("extra result")
    times["swift.jsonl"] = swift_roundtrips(cases, timed, ref)
    stats = {k: {n: [sorted(s)[math.ceil(ROUNDS*q)-1] for q in (0.5, 0.95)] for n, s in t.items()} for k, t in times.items()}
    report = dict(input_sha256=hashlib.sha256((out / "comparison.json").read_bytes()).hexdigest(),
                  driver_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                  lazy_sha256=lazy_hash, peak_bytes=peak, cases=len(cases), samples_ns=times, p50_p95_ns=stats)
    with (out / "stream.json").open("xb") as f:
        f.write(encode(report))
    print(stats, peak)


if __name__ == "__main__":
    compare_streams()
