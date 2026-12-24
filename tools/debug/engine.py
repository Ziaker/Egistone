"""Where Godot is: one place for Windows and Linux."""
import ctypes
import os
import shutil
import signal
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]


def exe():
    want = os.environ.get("GODOT")
    if want:
        p = Path(want).expanduser()
        if p.exists():
            return str(p)
        found = shutil.which(want)
        if found:
            return found
    if os.name == "nt":
        p = REPO / "Godot_v4.7.2-stable_win64.exe"
    else:
        p = Path.home() / "godot" / "Godot_v4.7.2-stable_linux.x86_64"
    if p.exists():
        return str(p)
    found = shutil.which("godot")
    if found:
        return found
    sys.exit("Godot não encontrado: rode tools/cloud/setup.sh ou defina GODOT com o caminho do executável.")


def windowed(cmd):
    """On Linux without a screen, a windowed run opens a virtual one and uses the dummy audio driver."""
    if os.name == "nt" or os.environ.get("DISPLAY"):
        return cmd
    i = cmd.index("-s") if "-s" in cmd else len(cmd)
    return ["xvfb-run", "-a", "-s", "-screen 0 1600x2400x24", *cmd[:i], "--audio-driver", "Dummy", *cmd[i:]]


def user_env(folder):
    """The environment of one run, with its own user folder: APPDATA on Windows, the XDG folders on Linux."""
    folder = Path(folder)
    if os.name == "nt":
        return {**os.environ, "APPDATA": str(folder)}
    env = {**os.environ, "XDG_DATA_HOME": str(folder / "data"), "XDG_CONFIG_HOME": str(folder / "config"), "XDG_CACHE_HOME": str(folder / "cache")}
    for key in ("XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
        Path(env[key]).mkdir(parents=True, exist_ok=True)
    return env


_libc = ctypes.CDLL(None) if os.name != "nt" else None


def die_with_parent():
    """preexec_fn for the games: on Linux they die with this program, even if it is killed; None on Windows."""
    if os.name == "nt":
        return None

    def _prctl():
        try:
            _libc.prctl(1, signal.SIGKILL)      # PR_SET_PDEATHSIG
        except Exception:
            pass
    return _prctl


def kill_group(p):
    """Kills a game and whatever it started (xvfb-run in front makes it a grandchild)."""
    if os.name == "nt":
        p.kill()
        return
    try:
        os.killpg(os.getpgid(p.pid), signal.SIGKILL)
    except (ProcessLookupError, PermissionError):
        try:
            p.kill()
        except OSError:
            pass


def run(cmd, timeout=None, **kw):
    """subprocess.run for a game: tied to this program on Linux, and on timeout the whole group goes down."""
    if os.name == "nt":
        kw.setdefault("preexec_fn", None)
    else:
        kw.setdefault("preexec_fn", die_with_parent())
        kw.setdefault("start_new_session", True)
    p = subprocess.Popen(cmd, **kw)
    try:
        out, err = p.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        kill_group(p)
        try:
            out, err = p.communicate(timeout=5)
        except subprocess.TimeoutExpired:
            out = err = None
        raise subprocess.TimeoutExpired(cmd, timeout or 0, output=out, stderr=err)
    return subprocess.CompletedProcess(cmd, p.returncode, out, err)
