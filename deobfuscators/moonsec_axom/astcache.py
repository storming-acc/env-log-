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
    repo_root = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    if repo_root not in sys.path:
        sys.path.append(repo_root)
    from deobfuscators import resolve_luau_ast_binary
    resolved = resolve_luau_ast_binary()
    if resolved:
        return resolved
    raise RuntimeError(
        "luau-ast not found for this platform/architecture: "
        "run 'python3 build_luau.py' or set LUAU_AST_EXECUTABLE"
    )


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
