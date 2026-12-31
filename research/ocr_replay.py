"""E9: recognize only the five public HS2 meeting-date strips, entirely offline."""
import hashlib
import json
from pathlib import Path
import resource
import subprocess
import sys
import time

from .reliability import request, wire

PDFS = [
    '837a80782537812145d042916d8097864f2c91bdcf7131a2713d0123eb03ad4e',
    'a40a25cbe561eb704af0aa3bb9cf7ab35d19bb9cc80dcd43db00c4c4501e9fdd',
    'c8ad8670f915a9c5c19f04c31c318c9f8460091bc4d52302731934501a8be8dc',
    '31e557875d7dd7609cf11208335fb2c0127035fbf16ce1d90c23f8900f57fd45',
    '1d0520e34fcd4dc05df0dd195ebc30a8eb0598ed8b232c29e114feb4c2d59332',
]


def check(root, probe):
    from tesserocr import PyTessBaseAPI, tesseract_version
    fixtures = json.loads(Path(__file__).with_name('public-meetings.json').read_text())['rows']
    gold = [row for row in fixtures if row[0].startswith('hs')]
    files = [root / row[0] for row in gold]
    assert [hashlib.sha256(p.read_bytes()).hexdigest() for p in files] == PDFS
    report = dict(version=tesseract_version().splitlines()[0], fileHashes=PDFS, samples=[])
    for scale in (1, 2):
        render = time.monotonic_ns()
        raw = subprocess.run([root/'ocr-native', str(scale), 'pixels', *files],
                             capture_output=True, timeout=30, check=True).stdout
        render = time.monotonic_ns() - render
        pixels = []
        for _ in files:
            header, raw = raw.split(b'\n', 1)
            w, h, stride = map(int, header.split())
            pixels.append((raw[:stride*h], w, h, 4, stride))
            raw = raw[stride*h:]
        assert not raw
        for psm in (6, 7):
            init = time.monotonic_ns()
            with PyTessBaseAPI(path=str(root), lang='eng', psm=psm) as api:
                init = time.monotonic_ns() - init
                lines, ns = [], []
                for args in pixels:
                    start = time.monotonic_ns()
                    api.SetImageBytes(*args)
                    lines.append(api.GetUTF8Text().strip())
                    ns.append(time.monotonic_ns()-start)
            payload = ''.join(wire(request(f'ocr{i}', [line]))+'\n' for i,line in enumerate(lines))
            run = subprocess.run([probe, '1'], input=payload.encode(), capture_output=True, timeout=20, check=True)
            results = json.loads(run.stdout.split(b' ', 1)[1])
            exact, recovered, wrong = [], [], []
            for row, text, output in zip(gold, lines, results, strict=True):
                if text == row[3] + row[4]:
                    exact.append(row[0])
                if output[0] == 'candidate':
                    assert text[int(output[4]):int(output[5])] == output[2]
                    (recovered if output[1] == row[5] else wrong).append(row[0])
            report['samples'].append(dict(scale=scale, psm=psm, renderNS=render, initNS=init,
                recognitionNS=ns, exact=exact, recovered=recovered, wrong=wrong,
                pixelsBytes=sum(len(x[0]) for x in pixels)))
    report['pythonPeakRSS'] = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    return report


if __name__ == '__main__':
    if not __debug__:
        raise SystemExit('enable assertions')
    print(json.dumps(check(Path(sys.argv[1]), sys.argv[2]), indent=2))
