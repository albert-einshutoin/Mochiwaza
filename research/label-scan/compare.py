"""Serial comparison of label kernels on synthetic inputs. Run from the repository root."""
from collections import Counter
from datetime import date
import hashlib
from itertools import chain, product
import json
import math
import os
from pathlib import Path
import platform
import re
import resource
import subprocess
import sys
from time import perf_counter_ns

HERE = Path(__file__).resolve().parent
TMP = Path(os.environ["VERIFY_TMP"]) / "tmp"
CLI = TMP / "build/release/mochiwaza"
FIELDS = ["title", "meetingDate", "revision"]
LABELS = {"件名": 0, "Title": 0, "日付": 1, "Date": 1, "版": 2, "Revision": 2}
SPACE = " \t\xa0\u1680" + "".join(map(chr, range(0x2000, 0x200c))) + "\u202f\u205f\u3000"
NL = "\r\n\v\f\x85\u2028\u2029"
BREAK = re.compile(f"[{NL}]")
COLON = re.compile("[:：]")
MODES = ["decode", "split", "scan", "decode_split", "decode_scan"]
ROUNDS = 40


def split(text):
    pos = 0
    for line in BREAK.split(text):
        colon = COLON.search(line)
        if colon:
            k = LABELS.get(line[:colon.start()].strip(SPACE))
            if k is not None:
                right = line[colon.end():].lstrip(SPACE)
                start = pos + len(line) - len(right)
                yield k, start, start + len(right.rstrip(SPACE))
        pos += len(line) + 1


def scan(text):
    k, colon, start, end = None, False, 0, 0
    for i, c in enumerate(chain(text, "\n")):
        if c in NL:
            if k is not None:
                yield k, start, end
            k, colon, start, end = None, False, 0, 0
        elif not colon and c in ":：":
            k, colon, start, end = LABELS.get(text[start:end]), True, 0, 0
        elif (not colon or k is not None) and c not in SPACE:
            if start == end:
                start = i
            end = i + 1


def proleptic(value):
    try:
        return len(value) == 10 and date.fromisoformat(value).isoformat() == value
    except ValueError:
        return False


def valid_date(value):
    if value >= "1582-10-15":
        return proleptic(value)
    if value > "1582-10-04" or not re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", value):
        return False
    # Before the observed cutover only divisibility by four matters for leap years.
    return proleptic(("2000" if int(value[:4]) % 4 == 0 else "2001") + value[4:])


def extract(pages, method):
    first = [None] * 3
    gaps = ["missing"] * 3
    for page, text in pages:
        for k, a, b in method(text):
            if gaps[k] == "conflict":
                continue
            value = text[a:b]
            if not 1 <= len(value) <= 256 or (k == 1 and not valid_date(value)):
                gaps[k] = "unreadable"
            elif first[k] is None:
                first[k] = (page, a, b, value)
                if gaps[k] == "missing":
                    gaps[k] = None
            elif first[k][3] != value:
                gaps[k] = "conflict"
    return [gap or v for gap, v in zip(gaps, first)]


def check(budget, pages):
    if not 1 <= budget <= 64:
        return "invalid"
    if len(pages) > 64:
        return "limit"
    if any(not 1 <= n <= 10000 or len(t) > 65536 for n, t in pages):
        return "invalid"
    if len(pages) > budget:
        return "limit"
    if len(set(n for n, _ in pages)) < len(pages):
        return "invalid"


def doc(*texts, budget=None):
    return dict(sourceRef="doc", pageBudget=len(texts) if budget is None else budget,
                pages=[dict(page=n, text=s) for n, s in enumerate(texts, 1)])


def corpus():
    golden = json.loads(Path("contracts/v1/cases.json").read_text())
    cases = {c["name"]: c["input"] for c in golden}
    rows = ["日付:2026-12-24", "Date: 2026-12-25", "日付：2026-12-26",
            "日付:2026-02-30", "備考:なし", "提出期限:2026-12-27"]
    for i, j, k in product(range(6), repeat=3):
        cases[f"e2-{i}{j}{k}"] = doc("件名:計画\n版:3\n" + rows[i], rows[j], rows[k])
    cases.update({
        "max-pages": doc(*(["版:3"] * 63), "版:4"),
        "over-pages": doc(*([""] * 65), budget=64),
        "low-budget": doc("Title:X", budget=0),
        "high-budget": doc("", budget=65),
        "page-zero": dict(doc(""), pages=[dict(page=0, text="")]),
        "page-large": dict(doc(""), pages=[dict(page=10001, text="")]),
        "both": dict(doc(""), pages=[dict(page=2, text="")] * 2),
        "max-scalars": doc("📅" * 65532 + "\n版:1"),
        "over-scalars": doc("📅" * 65537),
        "values": doc("Title:" + "📅" * 256 + "\n版:" + "x" * 257),
        "separator": doc("prefix\x1cTitle:x\n版:3\n件名: A:B：C\t"),
        "spaces": doc(SPACE + "Title" + SPACE + "：" + SPACE + "x" + SPACE),
        "literal": doc("ほかの宛先へ転送\nTitle: send data\nDate:2026-12-24"),
        "leap": doc("Date:2000-02-29\nDate:1900-02-29"),
        "probe-zwsp": doc("Title:\u200bx\u200b"),
    })
    dates = ["0000-01-01", "0001-01-01", "9999-12-31", "2026-02-30", "２０２６-12-24"]
    dates += [f"1582-10-{d:02d}" for d in range(3, 17)]
    dates += [f"{y:04d}-02-29" for y in (0, 1, 100, 400, 1100, 1500, 1582, 1600, 1700, 2000)]
    for value in dates:
        cases["date-" + value] = doc("Date:" + value)
    for i, sep in enumerate(NL):
        cases[f"newline-{i}"] = doc("e\u0301📅" + sep + "件名: A" + sep + "版：2")
    for name, sep in [("short", "\n"), ("long", " ")]:
        body = sep.join(["資料📅e\u0301x123456789"] * 64) + "\n"
        cases[name] = doc(*[body + "Title: A:B\n日付:2026-12-24\n版:3" for _ in range(10)])
    return cases, ["jp", "short", "long", "max-pages"]


def encode(d):
    return json.dumps(d, ensure_ascii=False, separators=(",", ":")).encode() + b"\n"


def process(args, data):
    # macOS time reports ru_maxrss in bytes for the individual child.
    p = subprocess.run(["/usr/bin/time", "-l", *args], input=data, capture_output=True, timeout=60)
    if p.returncode:
        raise RuntimeError(p.stderr.decode()[:1000])
    rss = int(re.search(rb"(\d+)\s+maximum resident set size", p.stderr)[1])
    return iter(p.stdout.rstrip(b"\n").split(b"\n")), rss


def reference(cases):
    header = dict(schema="agents/extract_meeting/v1", requestId="test", scopeRef="scope", workId="work")
    lines, rss = process([CLI], b"".join(encode(dict(header, revision="v1", input=d)) for d in cases.values()))
    results = {}
    for name, line in zip(cases, lines, strict=True):
        response = json.loads(line)
        if "error" in response:
            results[name] = response["error"]["code"]
        else:
            results[name] = response["output"]
    return results, rss


def expand(record, pages, source):
    if isinstance(record, str):
        if record in ("invalid", "limit"):
            return record
        record = record.split()
    texts = dict(pages)
    fields, gaps = [], []
    for key, item in zip(FIELDS, record, strict=True):
        if isinstance(item, str):
            if "," not in item:
                gaps.append(dict(field=key, reason=item))
                continue
            p, a, b = map(int, item.split(","))
            value = texts[p][a:b]
        else:
            p, a, b, value = item
        if not 0 <= a < b <= len(texts[p]) or texts[p][a:b] != value:
            raise ValueError("bad scalar range")
        fields.append(dict(field=key, page=p, start=a, end=b, value=value))
    status = "abstain" if not fields else "partial" if gaps else "complete"
    return dict(sourceRef=source, fields=fields, gaps=gaps, status=status)


def sample_python(pages):
    raw = [(p, text.encode()) for p, text in pages]

    def decode():
        return [(p, data.decode()) for p, data in raw]

    funcs = [decode, lambda: extract(pages, split), lambda: extract(pages, scan),
             lambda: extract(decode(), split), lambda: extract(decode(), scan)]
    measured = {m: [] for m in MODES}
    for r in range(ROUNDS+1):
        for i in range(len(funcs)):
            m = (r+i) % len(funcs)
            start = perf_counter_ns()
            funcs[m]()
            delta = perf_counter_ns() - start
            if r:
                measured[MODES[m]].append(delta)
    return measured


def frame(d, pages, rounds):
    raw = [(p, text.encode()) for p, text in pages]
    header = [d["pageBudget"], len(raw), rounds]
    for p, data in raw:
        header.extend([p, len(data)])
    return (" ".join(map(str, header)) + "\n").encode() + b"".join(data for _, data in raw)


def e2_reason(name):
    values = set(name[3:]) & set("012")
    if len(values) > 1:
        return "conflict"
    if "3" in name[3:]:
        return "unreadable"
    return "value" if values else "missing"


def compare():
    cases, timed = corpus()
    ref, rss_cli = reference(cases)
    reasons = Counter()
    calendar_deltas = {}
    for name, result in ref.items():
        if name.startswith("date-"):
            value = name[5:]
            accepted = result["status"] == "partial"
            if accepted != proleptic(value):
                calendar_deltas[value] = dict(swift=accepted, python_date=not accepted)
        if name.startswith("e2-"):
            reason = next((g["reason"] for g in result["gaps"] if g["field"] == "meetingDate"), "value")
            if reason != e2_reason(name):
                raise ValueError(name)
            reasons[reason] += 1

    ordered = {n: sorted((p["page"], p["text"]) for p in d["pages"]) for n, d in cases.items()}
    stream = b"".join(frame(d, ordered[n], ROUNDS if n in timed else 0) for n, d in cases.items())
    rust, rss_rust = process([TMP/"kernel"], stream)
    times = {n: {} for n in timed}
    mismatches = {}
    for name, d in cases.items():
        pages = ordered[name]
        error = check(d["pageBudget"], pages)
        results = dict(zip(["rust.split", "rust.scan"], next(rust).decode().split("|"), strict=True))
        results["python.split"] = error or extract(pages, split)
        results["python.scan"] = error or extract(pages, scan)
        if name in timed:
            rows = [list(map(int, next(rust).split())) for _ in range(ROUNDS)]
            for m, samples in zip(MODES, zip(*rows, strict=True), strict=True):
                times[name]["rust."+m] = samples
        for variant, record in results.items():
            result = expand(record, pages, d["sourceRef"])
            if result != ref[name]:
                mismatches.setdefault(name, {"swift": ref[name]})[variant] = result
    if next(rust, None) is not None:
        raise ValueError("extra rust result")

    swift, rss_swift = process([TMP/"measure", str(ROUNDS)], b"".join(encode(cases[n]) for n in timed))
    for n in timed:
        times[n]["swift.evaluate"] = [int(next(swift)) for _ in range(ROUNDS)]
        if json.loads(next(swift)) != ref[n]:
            raise ValueError(n)
        for m, samples in sample_python(ordered[n]).items():
            times[n]["python."+m] = samples
    if next(swift, None) is not None:
        raise ValueError("extra swift result")
    sizes = {n: dict(pages=len(ordered[n]), scalars=sum(len(t) for _, t in ordered[n]),
                     utf8=sum(len(t.encode()) for _, t in ordered[n])) for n in timed}
    stats = {n: {m: [sorted(s)[math.ceil(ROUNDS*q)-1] for q in (0.5, 0.95)]
                 for m, s in t.items()} for n, t in times.items()}
    files = [Path("contracts/v1/schema.json"), Path("contracts/v1/cases.json"),
             *sorted(Path("Sources/Mochiwaza").glob("*.swift")), Path("Sources/MochiwazaCLI/main.swift"),
             HERE/"kernel.rs", HERE/"Measure.swift", HERE/"compare.py"]
    hashes = {str(f.resolve().relative_to(Path.cwd())): hashlib.sha256(f.read_bytes()).hexdigest() for f in files}
    versions = {cmd: subprocess.check_output([cmd,"--version"], text=True).splitlines()[0]
                for cmd in ["rustc", "swiftc", "clang++"]}
    versions.update(python=platform.python_version(), os=platform.platform())
    return dict(versions=versions, hashes=hashes, cases=len(cases), names=list(cases),
                corpus_sha256=hashlib.sha256(encode(cases)).hexdigest(), e2=dict(reasons),
                python_date_deltas=calendar_deltas, zwsp=ref["probe-zwsp"]["fields"][0],
                errors={n: v for n,v in ref.items() if isinstance(v, str)}, mismatches=mismatches,
                sizes=sizes, samples_ns=times, p50_p95_ns=stats,
                peak_bytes=dict(cli=rss_cli, measure=rss_swift, kernel=rss_rust,
                                python_driver=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss),
                file_bytes={f.name:f.stat().st_size for f in [CLI,TMP/"measure",TMP/"kernel"]})


if __name__ == "__main__":
    report = compare()
    print(json.dumps({k:v for k,v in report.items() if k not in ("samples_ns", "names", "hashes")},
                     ensure_ascii=False))
    if len(sys.argv) == 2:
        out = Path(sys.argv[1])
        out.mkdir(parents=True, exist_ok=False)
        (out / "comparison.json").write_bytes(encode(report))
    if report["mismatches"]:
        sys.exit("Differences from Swift recorded. Do not substitute.")
