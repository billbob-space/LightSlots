#!/usr/bin/env python3
"""Checks that a stopped preview still sends its closing frame. Loopback only."""
import os, pty, select, signal, sys, tempfile, time

probe = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".build", "debug", "tc421")
folder = tempfile.mkdtemp()
programs = os.path.join(folder, "programs.json")
os.spawnv(os.P_WAIT, probe, [probe, "sample", "--file", programs])


def drain(terminal, seconds):
    """A real terminal reads what the probe prints; otherwise the probe blocks."""
    deadline = time.time() + seconds
    while time.time() < deadline:
        if not select.select([terminal], [], [], 0.05)[0]:
            continue
        try:
            os.read(terminal, 65536)
        except OSError:
            return


def closing_frames(name, stop):
    log = os.path.join(folder, name + ".log")
    pid, terminal = pty.fork()
    if pid == 0:
        os.execv(probe, [probe, "preview", "--mac", "AABBCCDDEEFF", "--host", "127.0.0.1",
                         "--from-port", "0", "--file", programs, "--log", log])
    drain(terminal, 1.5)
    is_open = stop(pid, terminal)
    deadline = time.time() + 8
    while time.time() < deadline and os.waitpid(pid, os.WNOHANG) == (0, 0):
        drain(terminal, 0.1) if is_open else time.sleep(0.1)
    with open(log) as lines:
        return sum("55 AA 03 08" in line for line in lines)


def hang_up_twice(pid, terminal):
    os.close(terminal)
    time.sleep(0.2)
    os.kill(pid, signal.SIGHUP)
    return False


failed = False
for name, stop in [
    ("ctrl-c", lambda pid, _: os.kill(pid, signal.SIGINT) is None),
    ("terminate", lambda pid, _: os.kill(pid, signal.SIGTERM) is None),
    ("terminal closed", hang_up_twice),
]:
    ok = closing_frames(name, stop) == 3
    failed |= not ok
    print("ok  " if ok else "FAIL", name)
sys.exit(failed)
