"""Recheck the extraction model and its integer encoding with Lean 4, without Lake."""
from pathlib import Path
import os
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
THEOREMS = {
    "Conflict": ["persistent", "twoValues", "bounds"],
    "Packed": ["refineStep", "refineRun", "packedConflict"],
    "Repeat": ["repeatValid"],
}
ALLOWED = {"propext", "Classical.choice", "Quot.sound"}


def verify(out):
    cmd = ["lean", "-j1", "-DwarningAsError=true"]
    env = dict(os.environ, LEAN_PATH=out)
    for name, required in THEOREMS.items():
        file = HERE / (name + ".lean")
        text = file.read_text()
        if re.search(r"\b(?:axiom|sorry|admit|native_decide|unsafe)\b", text):
            raise ValueError(f"unexpected proof escape in {file.name}")
        result = subprocess.run([*cmd, "-o", Path(out)/(name+".olean"), file.name],
                                cwd=HERE, env=env, stdout=subprocess.PIPE, text=True, timeout=60)
        print(result.stdout, end="")
        result.check_returncode()
        reports = re.findall(r"^'Evidence\.(\w+)' (?:does not depend on any axioms|"
                             r"depends on axioms: \[([^\]]*)\])$", result.stdout, re.M)
        if [t for t, _ in reports] != required:
            raise ValueError(f"missing or changed #print axioms in {file.name}")
        for theorem, deps in reports:
            if deps and (theorem == "persistent" or set(deps.split(", ")) - ALLOWED):
                raise ValueError(f"unexpected dependencies in {theorem}: {deps}")

    # Reintroduce the historical failure. A syntax or tool error is not a successful negative test.
    rule = "| .conflict, _ => .conflict"
    source = (HERE / "Conflict.lean").read_text()
    if source.count(rule) != 1:
        raise ValueError("review the conflict mutation for the new rule")
    broken = source.replace(rule, "| .conflict, .unreadable => .openField none true\n  " + rule)
    result = subprocess.run([*cmd, "--stdin"], input=broken, cwd=HERE, env=env,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=60)
    if result.returncode != 1 or not all(t in result.stdout for t in
            ("Type mismatch", "run State.conflict", "seen a (step State.conflict")):
        raise ValueError(result.stdout)
    print("Rejected conflict -> unreadable mutation (persistent, retain)")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: verify_rules.py EMPTY_OUTPUT_DIR")
    out = Path(sys.argv[1]).resolve()
    if any(out.iterdir()):
        raise ValueError("proof output directory is not empty")
    verify(str(out))
