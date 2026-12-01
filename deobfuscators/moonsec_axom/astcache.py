import hashlib
import os
import pickle
import shutil
import sys
import tempfile

from luaparser import ast as L

try:
    from importlib.metadata import version as _ver
    _LPVER = _ver("luaparser")
except Exception:
    _LPVER = "unknown"

CACHE_DIR = os.environ.get("MOONSEC_AST_CACHE_DIR") or os.path.join(tempfile.gettempdir(), "moonsec-ast")


def find_luau_ast() -> str:
    for env_key in ("LUAU_AST_EXECUTABLE", "LUAU_AST_BIN"):
        v = os.environ.get(env_key)
        if v and os.path.isfile(v):
            return v
    luau_env = os.environ.get("LUAU_EXECUTABLE") or os.environ.get("LUAU_BIN")
    if luau_env:
        sib = os.path.join(os.path.dirname(luau_env), "luau-ast")
        if os.path.isfile(sib):
            return sib
    found = shutil.which("luau-ast")
    if found:
        return found
    for cand in (
        os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools", "luau-ast")),
        "/tmp/build/luau-0.748/luau-ast",
    ):
        if os.path.isfile(cand):
            return cand
    raise RuntimeError("luau-ast not found: set LUAU_AST_EXECUTABLE or build luau-ast")


def parse(src):
    sys.setrecursionlimit(max(sys.getrecursionlimit(), 100000))
    key = hashlib.sha256((_LPVER + "\0" + src).encode("utf-8", "surrogatepass")).hexdigest()
    path = os.path.join(CACHE_DIR, key + ".pkl")
    if os.path.exists(path):
        try:
            with open(path, "rb") as f:
                return pickle.load(f)
        except Exception:
            pass
    tree = L.parse(src)
    try:
        os.makedirs(CACHE_DIR, exist_ok=True)
        tmp = path + ".tmp%d" % os.getpid()
        with open(tmp, "wb") as f:
            pickle.dump(tree, f, protocol=pickle.HIGHEST_PROTOCOL)
        os.replace(tmp, path)
    except Exception:
        pass
    return tree
