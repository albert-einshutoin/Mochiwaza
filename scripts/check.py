"""Local documentation and unsigned CLI distribution checks. Run at the package root."""
import hashlib
import json
from pathlib import Path
import platform
import re
import subprocess
import sys
import tarfile
import tempfile


def docs():
    root = Path.cwd()
    total = 0
    for file in [Path('AGENTS.md'), Path('README.md'), *Path('docs').glob('*.md'),
                 Path('research/extraction-reliability.md'), Path('research/standalone.md')]:
        content = file.read_text()
        if content.count('```') % 2:
            raise ValueError(f'unclosed code fence in {file}')
        for href in re.findall(r'\]\(([^)]+)\)', content):
            if href.startswith(('https://', 'http://')):
                continue
            name, _, anchor = href.partition('#')
            target = (file.parent / name if name else file).resolve()
            if not target.is_relative_to(root) or not target.is_file():
                raise ValueError((file, href))
            if anchor:
                text = target.read_text()
                ids = set(re.findall(r'<a id="([^"]+)"', text))
                ids.update(re.sub(r'[^\w\- ]', '', h.lower()).replace(' ', '-')
                           for h in re.findall(r'^#+ (.+)', text, re.M))
                lines = re.fullmatch(r'L(\d+)(?:-L(\d+))?', anchor)
                if lines:
                    if not 1 <= int(lines[1]) <= int(lines[2] or lines[1]) <= len(text.splitlines()):
                        raise ValueError((file, href))
                elif anchor not in ids:
                    raise ValueError((file, href))
            total += 1
    print(f'{total} local links checked')


def package(cli, destination):
    version = subprocess.check_output([cli, '--version'], text=True, timeout=10).strip()
    if not re.fullmatch(r'\d+\.\d+\.\d+(?:-dev\.\d+)?', version):
        raise ValueError('unexpected version')
    archive = destination / f'mochiwaza-{version}-macos-{platform.machine()}.tar.gz'
    entries = {'mochiwaza': cli, **{p: Path(p) for p in [
        'LICENSE', 'docs/distribution.md', 'contracts/v1/schema.json', 'contracts/v1/cases.json',
        'examples/request.jsonl']}}
    with tarfile.open(archive, 'x:gz') as out:
        for name, path in entries.items():
            if path.is_symlink() or not path.is_file():
                raise ValueError(path)
            info = out.gettarinfo(str(path), arcname=name)
            info.uid = info.gid = 0
            info.uname = info.gname = ''
            info.mode = 0o755 if name == 'mochiwaza' else 0o644
            with path.open('rb') as src:
                out.addfile(info, src)
    with tarfile.open(archive) as data:
        if data.getnames() != list(entries):
            raise ValueError('unexpected distribution contents')
        for item in data:
            if not item.isfile() or data.extractfile(item).read() != entries[item.name].read_bytes():
                raise ValueError(item.name)
        if not data.getmember('mochiwaza').mode & 0o111:
            raise ValueError('CLI not executable')
        with tempfile.TemporaryDirectory(dir=destination) as tmp:
            exe = Path(tmp)/'mochiwaza'
            exe.write_bytes(data.extractfile('mochiwaza').read())
            exe.chmod(0o700)
            sample = data.extractfile('examples/request.jsonl').read()
            from cli_io import session, exchange, decode
            with session(exe) as child:
                reply = decode(exchange(child, sample)[0])
            expected = json.loads(data.extractfile('contracts/v1/cases.json').read())[0]
            if reply['output'] != expected['output'] or reply['requestId'] != expected['name']:
                raise ValueError('unexpected packaged CLI reply')
    checksum = hashlib.sha256(archive.read_bytes()).hexdigest()
    manifest = archive.with_name(archive.name+'.sha256')
    with manifest.open('x') as dest:
        print(f'{checksum}  {archive.name}', file=dest)
    subprocess.run(['shasum', '-a', '256', '-c', manifest.name], cwd=destination, check=True, timeout=10)
    print(f'CLI {version} archive verified, SHA-256 {checksum}')


if __name__ == '__main__':
    if len(sys.argv) == 1:
        docs()
    else:
        cli, work, mode = sys.argv[1:]
        if mode == 'dist':
            output = Path(tempfile.mkdtemp(prefix='dist-', dir=work))
            package(Path(cli), output)
            print(output)
        else:
            with tempfile.TemporaryDirectory(dir=work) as tmp:
                package(Path(cli), Path(tmp))
