"""Bounded JSON Lines for local checks of a replaceable executable."""
from contextlib import contextmanager
import json
import os
import select
import subprocess
import time

MAX_BYTES = 1 << 20


def unique(pairs):
    record = dict(pairs)
    if len(record) != len(pairs):
        raise ValueError("duplicate response key")
    return record


def invalid_number(_):
    raise ValueError("expected an integer")


def decode(line):
    return json.loads(line.decode('utf-8'), object_pairs_hook=unique,
                      parse_float=invalid_number, parse_constant=invalid_number)


@contextmanager
def session(executable):
    with subprocess.Popen([executable], stdin=subprocess.PIPE, stdout=subprocess.PIPE, bufsize=0) as child:
        try:
            os.set_blocking(child.stdin.fileno(), False)
            os.set_blocking(child.stdout.fileno(), False)
            yield child
            child.stdin.close()
            if child.wait(timeout=5) or child.stdout.read(1) != b'':
                raise ValueError("unexpected CLI exit or trailing data")
        finally:
            if child.poll() is None:
                child.kill()
                child.wait()


def exchange(child, payload, count=1, timeout=5, *, finish_input=False):
    """One deadline for the entire batch, including writes and the final LF."""
    deadline = time.monotonic() + timeout
    pending = memoryview(payload)
    lines, partial = [], bytearray()
    while pending or len(lines) < count:
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError("CLI response deadline")
        read, write, _ = select.select([child.stdout], [child.stdin] if pending else [], [], remaining)
        if write:
            sent = os.write(child.stdin.fileno(), pending[:65536])
            pending = pending[sent:]
            if finish_input and not pending:
                child.stdin.close()
        if read:
            block = os.read(child.stdout.fileno(), min(65536, MAX_BYTES + 1 - len(partial)))
            if not block:
                raise ValueError("EOF before complete CLI response")
            pieces = block.split(b'\n')
            for body in pieces[:-1]:
                if len(lines) >= count or len(partial) + len(body) > MAX_BYTES:
                    raise ValueError("unexpected or oversized CLI response")
                lines.append(bytes(partial) + body)
                partial.clear()
            partial.extend(pieces[-1])
            if len(partial) > MAX_BYTES:
                raise ValueError("oversized CLI response")
    if partial:
        raise ValueError("trailing CLI data")
    return lines
