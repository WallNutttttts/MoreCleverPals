"""Windows user-scoped secret storage and Steam library discovery."""
import base64
import configparser
import ctypes as ct
import io
from ctypes import wintypes as wt
import json
import os
from pathlib import Path
import re
import winreg

from share import CLI, atomic_write, encode, validate

SAVED = Path(os.environ["LOCALAPPDATA"]) / "MoreCleverPals" / "settings.ini"
LEGACY = SAVED.with_name("host.dat")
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


def settings():
    cfg = configparser.ConfigParser(interpolation=None)
    cfg.optionxform = str
    if SAVED.is_file():
        cfg.read_string(SAVED.read_text(encoding="utf-8-sig"))
    return cfg


def save(folder, room, token, password, *, first_setup=None):
    validate(room, token, password)
    SAVED.parent.mkdir(parents=True, exist_ok=True)
    cfg = settings()
    if first_setup is not None:
        cfg["FirstRun"] = {"InviteMinutes": str(first_setup)}
    cfg["Host"] = {
        "SharedFolder": str(folder),
        "Repository": room,
        "Authentication": "github-cli" if token == CLI else "fine-grained-token",
    }
    # Bind the encrypted secrets to the selected repository. A changed INI cannot
    # redirect an old password or a token to an unrelated destination.
    cfg["Windows"] = {"Protected": base64.b64encode(protect(encode([room, token, password]))).decode("ascii")}
    out = io.StringIO()
    out.write("; MoreCleverPals / private local settings / 本机设置，请勿分享\n")
    cfg.write(out)
    atomic_write(SAVED, out.getvalue().encode("utf-8"))


def load():
    if not SAVED.exists():
        folder, room, token, password = json.loads(protect(LEGACY.read_bytes(), True))
        validate(room, token, password)
        return folder, room, token, password
    cfg = settings()
    host = cfg["Host"]
    raw = base64.b64decode(cfg["Windows"]["Protected"], validate=True)
    room, token, password = json.loads(protect(raw, True))
    validate(room, token, password)
    auth = "github-cli" if token == CLI else "fine-grained-token"
    if host["Repository"] != room or host["Authentication"] != auth:
        raise ValueError("Settings do not match protected data")
    return host["SharedFolder"], room, token, password


def initialize_game(folder):
    """Apply an explicitly queued first-run setting only when the game understands it."""
    if not SAVED.is_file():
        return True
    cfg = settings()
    if "FirstRun" not in cfg:
        return True
    minutes = cfg.getint("FirstRun", "InviteMinutes")
    if not 1 <= minutes <= 60 or folder != Path(cfg["Host"]["SharedFolder"]):
        raise ValueError("Invalid first run")
    scripts = folder.parent / "MoreCleverPals" / "Scripts"
    if not all((scripts / n).is_file() for n in ("main.lua", "Invite.lua", "Config.lua")):
        return False
    if (b'attach("Invite")' not in (scripts / "main.lua").read_bytes() or
            b"InviteMinutes" not in (scripts / "Config.lua").read_bytes()):
        return False
    ini = folder / "MoreCleverPals.ini"
    data = ini.read_bytes()
    if not re.search(rb"(?m)^\[MoreCleverPals\]\s*$", data.removeprefix(b"\xef\xbb\xbf")):
        raise ValueError("Wrong config")
    # Never overwrite a preference the player has already set in the new menu.
    if not re.search(rb"(?m)^\s*Invite(?:Enabled|Minutes)\s*=", data):
        nl = b"\r\n" if b"\r\n" in data else b"\n"
        new = data + (b"" if data.endswith(b"\n") else nl)
        new += b"InviteEnabled=true" + nl + f"InviteMinutes={minutes}".encode("ascii") + nl
        if ini.read_bytes() != data:
            return False
        atomic_write(ini, new)
    cfg.remove_section("FirstRun")
    out = io.StringIO()
    cfg.write(out)
    atomic_write(SAVED, out.getvalue().encode("utf-8"))
    return True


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
