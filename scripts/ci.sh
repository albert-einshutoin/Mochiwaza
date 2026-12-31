#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PYTHONDONTWRITEBYTECODE=1
unset PYTHONOPTIMIZE
mode=${1:-ci}
if [[ "$mode" == ci-pr || "$mode" == ci-plan ]]; then
    target=$(python3 -B scripts/plan.py) || target=ci
    case "$target" in ci|ci-docs) ;; *) target=ci ;; esac
    echo "Plan: bash scripts/ci.sh $target"
    if [[ "$mode" == ci-plan ]]; then exit 0; fi
    mode=$target
fi

work=${VERIFY_TMP:+"$VERIFY_TMP/tmp"}
work=${work:-"$PWD/.build/ci"}
case "$mode" in
    ci-docs) exec python3 -B scripts/check.py ;;
    ci-proof)
        mkdir -p "$work"
        exec python3 -B research/proof/verify_rules.py "$(mktemp -d "$work/lean.XXXXXXXX")" ;;
    ci|ci-security|dist) ;;
    *) echo "usage: bash scripts/ci.sh {ci|ci-pr|ci-plan|ci-docs|ci-proof|ci-security|dist}" >&2; exit 2 ;;
esac

python3 -B script/products/contracts.py
mkdir -p "$work"
args=(-c release --jobs 1 --disable-automatic-resolution --build-system native
      --scratch-path "$work/build" --cache-path "$work/cache")
bin="$work/build/release"
if [[ "$mode" != ci-security ]]; then
    python3 -B -m scripts.check
    python3 -B scripts/test_plan.py
    actionlint .github/workflows/ci.yml
fi
python3 -B -m unittest discover -s scripts -p test_cli.py
swift test "${args[@]}"
swift build "${args[@]}" --product mochiwaza
python3 -B verify.py "$bin/mochiwaza"
swiftc -j 1 -whole-module-optimization -swift-version 6 -parse-as-library \
    -module-cache-path "$bin/ModuleCache" Sources/Mochiwaza/*.swift research/ExchangeProbe.swift -o "$work/exchange"
python3 -B -m research.reliability "$bin/mochiwaza" "$work/exchange"
if [[ "$mode" != ci-security ]]; then
    python3 -B -m scripts.check "$bin/mochiwaza" "$work" "$mode"
fi
