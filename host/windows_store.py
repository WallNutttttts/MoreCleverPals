"""Windows user-scoped secret storage and Steam library discovery."""
import ctypes as ct
from ctypes import wintypes as wt
import json
import os
from pathlib import Path
import re
import winreg

from share import atomic_write, encode, validate

SAVED = Path(os.environ["LOCALAPPDATA"]) / "MoreCleverPals" / "host.dat"
SUFFIX = Path("steamapps/common/Palworld/Mods/NativeMods/UE4SS/Mods/shared")


class Blob(ct.Structure):
    _fields_ = [("size", wt.DWORD), ("data", ct.c_void_p)]


def protect(data, decrypt=False):
    crypt = ct.WinDLL("crypt32", use_last_error=True)
    kernel = ct.WinDLL("kernel32", use_last_error=True)
    fn = crypt.CryptUnprotectData if decrypt else crypt.CryptProtectData
    fn.argtypes = [ct.POINTER(Blob)] + [ct.c_void_p] * 4 + [wt.DWORD, ct.POINTER(Blob)]
    fn.restype = wt.BOOL
    kernel.LocalFree.argtypes = [ct.c_void_p]
    kernel.LocalFree.restype = ct.c_void_p
    buf = ct.create_string_buffer(data)
    src, dest = Blob(len(data), ct.addressof(buf)), Blob()
    # CRYPTPROTECT_UI_FORBIDDEN, CurrentUser scope.
    if not fn(ct.byref(src), None, None, None, None, 1, ct.byref(dest)):
        raise ct.WinError(ct.get_last_error())
    try:
        return ct.string_at(dest.data, dest.size)
    finally:
        ct.memset(dest.data, 0, dest.size)
        kernel.LocalFree(dest.data)


def save(folder, room, token, password):
    validate(room, token, password)
    SAVED.parent.mkdir(parents=True, exist_ok=True)
    atomic_write(SAVED, protect(encode([str(folder), room, token, password])))


def load():
    folder, room, token, password = json.loads(protect(SAVED.read_bytes(), True))
    validate(room, token, password)
    return folder, room, token, password


def locate():
    roots = []
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Software\Valve\Steam") as key:
            roots.append(Path(winreg.QueryValueEx(key, "SteamPath")[0]))
    except OSError:
        pass
    roots.append(Path(os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)")) / "Steam")
    for root in list(roots):
        try:
            vdf = (root / "steamapps/libraryfolders.vdf").read_text(encoding="utf-8-sig")
            roots.extend(Path(p.replace("\\\\", "\\")) for p in re.findall(r'"path"\s+"([^"]+)"', vdf))
        except OSError:
            continue
    return next((str(root / SUFFIX) for root in roots if (root / SUFFIX).is_dir()), "")
