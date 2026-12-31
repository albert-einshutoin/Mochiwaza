"""Local E5 replay. See README for toolchain setup. No project dependencies are installed."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess

import measure as e4
from measure import D, HERE, LOG, e3


def inputs():
    cases = dict(e4.CASES)
    density = {}
    for n in [0, 1, 80, 320]:
        density[f"d{n}"] = ["2028-02-29"]*n
    density["invalid"] = ["2028-02-30"]*320
    density["late"] = ["2028-02-29"]*318 + ["2028-03-01", "2028-02-30"]
    for name, dates in density.items():
        lines = ["Date:"+v for v in dates] + ["Note:2028-02-29"]*(320-len(dates))
        pages = ["📅e\u0301\r\nTitle：春\n版:3\n" + "\n".join(lines[i:i+32]) for i in range(0,320,32)]
        cases[name] = e3.doc(*pages)
    for k, (label, a, b, bad) in enumerate([("Title","Café","Cafe\u0301",""),
                                          ("日付","2028-02-29","2028-03-01","2027-02-29"),
                                          ("版","3","4","x"*257)]):
        lines = ["Other:"+a, label+":"+bad, label+":"+a, label+":"+b]
        for i in range(64):
            doc = e3.doc(*["📅\r\n"+lines[(i >> shift) % 4] for shift in [4,2,0]])
            doc["pages"].reverse()
            cases[f"fold-{k}-{i}"] = doc
    return cases, density


def run(args):
    cases, dates = inputs()
    e4.RAW = {k:e3.encode(dict(e4.HEADER, revision="v1", input=v)) for k,v in cases.items()}
    e4.TIMED = list(dates)
    if len({len(e4.RAW[k]) for k in dates}) != 1:
        raise ValueError("non-constant request length")
    current = e3.CLI
    engines = {"release":current, "swift":D/"trial", "lazy":D/"trial", "scan":D/"trial"}
    if args.before:
        engines["before"] = args.before
    oracle = e4.responses("release")
    results = {}
    for name, exe in engines.items():
        if name != "release":
            e3.CLI = exe
            actual = e4.responses("release" if name=="before" else name)
            for k in oracle:
                if actual[k] != oracle[k]:
                    raise ValueError((name,k))
        results[name] = []
    expected = {k: (r["output"] if "output" in r else r["error"]["code"]) for k,r in oracle.items()}
    for n, reason in [("d0","missing"), ("d1",None), ("d80",None), ("d320",None),
                      ("invalid","unreadable"), ("late","conflict")]:
        fields = {f["field"]:f["value"] for f in expected[n]["fields"]}
        target = {"title":"春","revision":"3"}
        if reason is None:
            target["meetingDate"] = "2028-02-29"
        if fields != target or expected[n]["gaps"] != ([dict(field="meetingDate",reason=reason)] if reason else []):
            raise ValueError(n)

    def cli(cmd, data):
        return subprocess.run(cmd, input=data, check=True, timeout=60, stdout=subprocess.PIPE).stdout

    data = b"".join(e3.encode(dict(input=cases[k],output=expected[k],dates=values,
                                    accepted=sum(map(e3.valid_date,values)))) for k,values in dates.items())
    steps = ["pack_utf8", "calendar", "rust_prepared", "swift_evaluate", "empty_call"]
    phases = {k:dict(zip(steps,json.loads(line),strict=True)) for k,line in
              zip(dates,cli([D/"density"],data).splitlines(),strict=True)}
    payload = dict(requests={k:v.decode() for k,v in e4.RAW.items()}, expected=expected, timed=list(dates))
    partial = json.loads(cli(["node","--single-threaded",HERE/"pages.mjs"],e3.encode(payload)))
    for i in range(len(engines)):
        order = list(engines)
        for name in order[i:]+order[:i]:
            e3.CLI = engines[name]
            results[name].append(e4.run("release" if name=="before" else name,
                                        e4.TIMED[i:]+e4.TIMED[:i],oracle))
    e3.CLI = current
    summary = {k:e4.summarize(v) for k,v in results.items()}
    meta = subprocess.check_output(["xcrun","vtool","-show-build",current],text=True)
    minimum = re.search(r"\bminos\s+(\d+\.\d+)",meta)[1]
    platform = {"swift_minos":minimum}
    if args.blood_targets:
        pairs = re.findall(r"^requested (14\.[04])\n\s*(\d+) (\d+\.\d+)$",
                           args.blood_targets.read_text(),re.M)
        if len(pairs)!=2:
            raise ValueError("unrecognized target report")
        platform["external_results"] = pairs
        platform["targets_sha256"] = e4.digest(args.blood_targets)
        platform["blood_covers_swift"] = any(tuple(map(int,t.split(".")))<=tuple(map(int,minimum.split(".")))
                                                for _,_,t in pairs)
    paths = [*Path("Sources").glob("*/*.swift"), *Path("Tests").glob("*/*.swift"),
             *Path("contracts/v1").glob("*.json"), *[f for f in HERE.iterdir() if f.is_file() and f.suffix!=".md"],
             Path(e3.__file__),HERE.parent/"label-scan/kernel.rs"]
    files = [*set(engines.values()),D/"lab.wasm",D/"Evidence.mjs",D/"Page.mjs",D/"density"]
    proof = {k:(LOG/k).read_text() for k in ["rules.log","Page.log","Evidence.log"]}
    if "Rejected conflict" not in proof["rules.log"] or not all("ALL PROOFS CHECK" in proof[k] for k in ["Page.log","Evidence.log"]):
        raise ValueError("missing proof checks")
    report = dict(cases=len(cases),request_bytes=len(e4.RAW["d320"]),density=dates,proof=proof,
                  hashes={str(f.resolve().relative_to(Path.cwd())):e4.digest(f) for f in paths},
                  artifacts={p.name:e4.digest(p) for p in files},trials=results,summary=summary,
                  bridge=phases,partial=partial,platform=platform)
    dest=Path(os.environ["R"])
    dest.mkdir(parents=True,exist_ok=False)
    (dest/"apply.json").write_bytes(e3.encode(report))
    print(len(cases),"cases",e4.digest(dest/"apply.json"),platform)
    for k,v in summary.items():
        print(k,v["p50_p95_ns"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--before",type=Path,help="Optional pre-change release CLI")
    parser.add_argument("--blood-targets",type=Path,help="Optional prior minos report")
    run(parser.parse_args())
