"""Exercise the actual verification and timing paths with short-lived local emitters."""
from contextlib import contextmanager
import json
import os
import subprocess
import sys
import unittest
from unittest.mock import patch

import bench
import cli_io
import verify


@contextmanager
def emitter(body):
    children = []
    launch = subprocess.Popen

    def spawn(_, **opts):
        child = launch([sys.executable, '-I', '-S', '-c',
                        'import sys,time,os\nsys.stdin.buffer.readline()\n'+body], **opts)
        children.append(child)
        return child

    try:
        with patch.object(cli_io.subprocess, 'Popen', spawn):
            yield
    finally:
        for child in children:
            if child.returncode is None:
                raise AssertionError('child not reaped')
            try:
                os.waitpid(child.pid, os.WNOHANG)
            except ChildProcessError:
                continue
            raise AssertionError('child still waitable')


class ProtocolTests(unittest.TestCase):
    def test_partial_or_trickling_output_has_one_deadline(self):
        for tail in ['time.sleep(2)', 'for _ in range(50): time.sleep(.05); os.write(1,b" ")']:
            for module, command in ((verify, verify.verify), (bench, bench.bench)):
                with self.subTest(tool=module.__name__, tail=tail), emitter(
                    'os.write(1,b"{")\n'+tail
                ), patch.object(module, 'exchange', side_effect=lambda p,b: cli_io.exchange(p,b,timeout=.4)):
                    with self.assertRaises(TimeoutError):
                        command('fixture')

    def test_earlier_duplicate_is_not_discarded(self):
        sample = json.loads((verify.base/'cases.json').read_text())[0]
        valid = verify.encode(dict(schema='agents/extract_meeting/v1', requestId=sample['name'],
                                   scopeRef='scope', workId='work', expectedRevision='v1',
                                   output=sample['output']))
        for raw in (b'{"requestId":"other",'+valid[1:],
                    valid.replace(b'"status":', b'"sta\\u0074us":"abstain","status":')):
            self.assertEqual(json.loads(raw), json.loads(valid))
            for command in (verify.verify, bench.bench):
                with self.subTest(tool=command.__name__), emitter(f'os.write(1,{raw!r}+b"\\n")'):
                    with self.assertRaisesRegex(ValueError, 'duplicate response key'):
                        command('fixture')

    def test_limit_per_line_and_incomplete_eof(self):
        limit = cli_io.MAX_BYTES
        with emitter(f'sys.stdout.buffer.write((b"x"*{limit}+b"\\n")*2)'):
            with cli_io.session('fixture') as child:
                self.assertEqual([len(s) for s in cli_io.exchange(child,b'?\n',2)], [limit,limit])
        for body in [f'sys.stdout.buffer.write(b"x"*{limit+1}+b"\\n")', 'os.write(1,b"{}")',
                     'os.write(1,b"{}\\n{}\\n")']:
            with self.subTest(body=body), emitter(body):
                with self.assertRaises(ValueError), cli_io.session('fixture') as child:
                    cli_io.exchange(child,b'?\n')
