"""Load only the pinned public wheel for the offline E7 and E8 comparisons."""
from hashlib import sha256
from io import StringIO
from pathlib import Path
import sys

WHEEL = '0039e9a831691d1606270eca25648b9f7f803e65f4efdd7b08e7c5632a940481'


def load_template(path, rules):
    wheel = Path(path).resolve()
    if sha256(wheel.read_bytes()).hexdigest() != WHEEL:
        raise ValueError('expected the published TextFSM 2.1.2 wheel')
    sys.path.insert(0, str(wheel))
    import textfsm
    if not textfsm.__file__.startswith(str(wheel) + '/'):
        raise ValueError('unexpected TextFSM module')
    return textfsm.TextFSM(StringIO(rules))
