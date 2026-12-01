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
    exe = "luau-ast.exe" if os.name == "nt" else "luau-ast"
    for env_key in ("LUAU_AST_EXECUTABLE", "LUAU_AST_BIN"):
        v = os.environ.get(env_key)
        if v and os.path.isfile(v):
            return v
    luau_env = os.environ.get("LUAU_EXECUTABLE") or os.environ.get("LUAU_BIN")
    if luau_env:
        sib = os.path.join(os.path.dirname(luau_env), exe)
        if os.path.isfile(sib):
            return sib
    repo_bin = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "bin", exe))
    if os.path.isfile(repo_bin):
        if os.name != "nt" and not os.access(repo_bin, os.X_OK):
            try:
                os.chmod(repo_bin, 0o755)
            except OSError:
                pass
        return repo_bin
    found = shutil.which(exe) or shutil.which("luau-ast")
    if found:
        return found
    raise RuntimeError("luau-ast not found: check bin/luau-ast* or set LUAU_AST_EXECUTABLE")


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
