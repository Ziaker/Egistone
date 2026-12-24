"""One agent game at a time on the whole computer (docs/GDD.md, "One game at a time").

    with turn("name", need_mb):
        subprocess.run([godot, ...])

A named Windows mutex, so it also holds between copies of the project, and the system frees it when the program that had it dies.
The games opened under a turn die with the program that opened them: a command stopped halfway leaves no game behind.
"""
import ctypes
import os
import threading
import time
from contextlib import contextmanager

NAME = "Local\\EgistoneGodotTurn"
LOCK = "/tmp/egistone_godot_turn.lock"
_here = threading.Lock()      # the games of this same program wait here, so that only one of them asks the system
before_open = []              # what must happen, with the turn already taken, before a game opens

if os.name == "nt":
    _k = ctypes.WinDLL("kernel32", use_last_error=True)
    _k.CreateMutexW.restype = ctypes.c_void_p
    _k.CreateMutexW.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_wchar_p]
    _k.WaitForSingleObject.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
    _k.ReleaseMutex.argtypes = [ctypes.c_void_p]
    _k.CloseHandle.argtypes = [ctypes.c_void_p]

    class _Basic(ctypes.Structure):
        _fields_ = [("t1", ctypes.c_int64), ("t2", ctypes.c_int64), ("flags", ctypes.c_uint32), ("min", ctypes.c_size_t), ("max", ctypes.c_size_t),
                    ("active", ctypes.c_uint32), ("affinity", ctypes.c_size_t), ("priority", ctypes.c_uint32), ("sched", ctypes.c_uint32)]

    class _Limits(ctypes.Structure):
        _fields_ = [("basic", _Basic), ("io", ctypes.c_uint64 * 6), ("m1", ctypes.c_size_t), ("m2", ctypes.c_size_t), ("m3", ctypes.c_size_t), ("m4", ctypes.c_size_t)]

    _job = None

    def _tie():
        """Puts this program in a job that closes everything in it when the program ends, however it ends."""
        global _job
        if _job:
            return
        _k.CreateJobObjectW.restype = ctypes.c_void_p
        _k.GetCurrentProcess.restype = ctypes.c_void_p
        _k.SetInformationJobObject.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p, ctypes.c_uint32]
        _k.AssignProcessToJobObject.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
        _job = _k.CreateJobObjectW(None, None)
        lim = _Limits()
        lim.basic.flags = 0x2000      # JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        if not (_k.SetInformationJobObject(_job, 9, ctypes.byref(lim), ctypes.sizeof(lim)) and _k.AssignProcessToJobObject(_job, _k.GetCurrentProcess())):
            print("(aviso: se este comando for morto, o jogo dele pode ficar aberto)", flush=True)
else:
    import fcntl

    def _tie():
        """The game dies with this program by the preexec_fn that engine.py gives every game on Linux."""
        return None


@contextmanager
def turn(name="", need=400, stays=False):
    """stays: the game outlives this program (dbg start)."""
    from suite import room
    if not stays:
        _tie()
    with _here:
        if os.name == "nt":
            h = _k.CreateMutexW(None, 0, NAME)
            if not h:
                raise ctypes.WinError(ctypes.get_last_error())
            t = time.time()
            got = _k.WaitForSingleObject(h, 0)
            if got not in (0, 0x80):
                print(f"(na fila: outro agente está com o Godot aberto) {name}", flush=True)
                while got not in (0, 0x80):          # 0x80: whoever had it died without giving it back
                    got = _k.WaitForSingleObject(h, 1000)
                    if got == 0xFFFFFFFF:
                        raise ctypes.WinError(ctypes.get_last_error())
                print(f"(a vez chegou depois de {time.time() - t:.0f} s) {name}", flush=True)
        else:
            lock = open(LOCK, "a+")
            t = time.time()
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                print(f"(na fila: outro agente está com o Godot aberto) {name}", flush=True)
                while True:
                    time.sleep(1)
                    try:
                        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                        break
                    except BlockingIOError:
                        pass
                print(f"(a vez chegou depois de {time.time() - t:.0f} s) {name}", flush=True)
        try:
            for hook in before_open:
                hook()
            room(need)
            yield
        finally:
            if os.name == "nt":
                _k.ReleaseMutex(h)
                _k.CloseHandle(h)
            else:
                try:
                    fcntl.flock(lock, fcntl.LOCK_UN)
                finally:
                    lock.close()
