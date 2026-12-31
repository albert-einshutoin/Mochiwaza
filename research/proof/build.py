"""Compile an isolated CLI with the original ProductWire, CLI and one selectable evaluator."""
from pathlib import Path
from subprocess import run
import os

here = Path(__file__).resolve().parent
d = Path(os.environ["D"])
root = Path("Sources/Mochiwaza")
rs = (here.parent / "label-scan/kernel.rs").read_text()
lines = "let lines: Vec<_> = t.split(|&c| newline(c)).collect();"
assert rs.count(lines) == 1
rs = rs[rs.index("type Pages"):rs.index("fn timed(")].replace(
    lines, "let lines = t.split(|&c| newline(c));")
rs = rs[:rs.index("fn decode(")] + rs[rs.index("fn newline("):]
rs = rs[:rs.index("    fn report(")] + "}\n" + rs[rs.index("fn trim("):]
run(["rustc", "--edition=2024", "--crate-type=staticlib", "-C", "opt-level=3",
     "-C", "codegen-units=1", "-C", "panic=abort", "-o", d/"librows.a", "-"],
    input=rs + (here / "Bridge.rs").read_text(), text=True, check=True)

source = "\n".join((root/f).read_text() for f in [
    "ProductWire.swift", "MeetingExtractionContract.swift", "MeetingExtraction.swift", "Product.swift"])
cli = Path("Sources/MochiwazaCLI/main.swift").read_text()
assert source.count("ProductWire.respond(MeetingExtraction.self") == 1
source = source.replace("ProductWire.respond(MeetingExtraction.self", "ProductWire.respond(Alternate.self")
source += "\n" + (here / "Bridge.swift").read_text() + "\n" + cli.replace("import Mochiwaza\n", "")
run(["swiftc", "-swift-version", "6", "-j", "1", "-O", "-whole-module-optimization", "-module-cache-path", d/"clang",
     "-import-objc-header", here/"Bridge.h", "-", d/"librows.a", "-o", d/"trial"],
    input=source, text=True, check=True)
