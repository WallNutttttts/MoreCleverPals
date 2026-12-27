"""Host bridge. Only the fixed GitHub Contents endpoint receives sealed room data."""
import base64
import hashlib
import json
import os
import re
import secrets
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import NamedTuple
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

PAGES = "https://wallnutttttts.github.io/MoreCleverPals/"
REPO = "WallNutttttts/MoreCleverPals"
FILE = "mcp-room.json"
OFFLINE = {"v": 1, "offline": True}
AGENT = {"name": "MoreCleverPals", "email": "noreply@github.com"}
CLI = "GitHub CLI"
REQUEST = "MoreCleverPals.request"
SIGNAL = "MoreCleverPals.invite"


class Problem(Exception):
    """Only fixed identifiers are displayed to the user."""


def check_room(room):
    if not re.fullmatch(r"[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,37}[a-zA-Z0-9])?/[a-zA-Z0-9._-]{1,100}", room):
        raise Problem("room")
    owner, name = room.split("/")
    if "--" in owner or not name.strip(".") or room.lower() == REPO.lower():
        raise Problem("room")
    return room


def new_pin():
    """Keep leading zeroes all the way from the UI to Web Crypto."""
    return f"{secrets.randbelow(1_000_000):06d}"


def validate(room, token, password):
    check_room(room)
    if token == CLI:
        if not room.endswith("/pal-room"):
            raise Problem("cli_room")
    elif not re.fullmatch(r"github_pat_[a-zA-Z0-9_]{20,250}", token):
        raise Problem("token")
    # All one million PINs are valid. Continue accepting existing passphrases
    # so a helper update does not invalidate another host's shared link.
    if not isinstance(password, str) or not (re.fullmatch(r"[0-9]{6}", password) or len(password) >= 16):
        raise Problem("password")


def encode(obj):
    return json.dumps(obj, ensure_ascii=False, separators=(",", ":")).encode("utf-8")


def b64(data):
    return base64.b64encode(data).decode("ascii")


class Signal(NamedTuple):
    code: str
    minutes: int


def seal(password, signal, now):
    # Authenticate the expiry along with the code. Never put a secret in metadata.
    salt, iv = secrets.token_bytes(16), secrets.token_bytes(12)
    key = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, 600000, dklen=32)
    data = encode({"code": signal.code, "updated": now, "expires": now + 120 * signal.minutes + 90})
    return {"v": 1, "salt": b64(salt), "iv": b64(iv),
            "ciphertext": b64(AESGCM(key).encrypt(iv, data, None))}


def atomic_write(path, data):
    handle = tempfile.NamedTemporaryFile(dir=path.parent, delete=False)
    tmp = Path(handle.name)
    try:
        with handle:
            handle.write(data)
        # The game can have its request open briefly without FILE_SHARE_DELETE.
        for attempt in range(4):
            try:
                os.replace(tmp, path)
                break
            except PermissionError:
                if path.name != REQUEST or attempt == 3:
                    raise
                time.sleep(.025)
    finally:
        tmp.unlink(missing_ok=True)


def valid_packet(data):
    if not isinstance(data, dict) or type(data.get("v")) is not int or data["v"] != 1:
        return False
    if set(data) == {"v", "offline"}:
        return data["offline"] is True
    if set(data) != {"v", "salt", "iv", "ciphertext"}:
        return False
    try:
        salt, iv, body = (base64.b64decode(data[k], validate=True) for k in ("salt", "iv", "ciphertext"))
        return len(salt) == 16 and len(iv) == 12 and 16 < len(body) <= 6144
    except (ValueError, TypeError):
        return False


def read_signal(folder, start, now):
    try:
        with (folder / SIGNAL).open("rb") as f:
            raw = f.read(96)
    except FileNotFoundError:
        return None
    match = re.fullmatch(rb"MCP1 (\d{10}) ([1-9]|[1-5]\d|60) ([A-Za-z0-9-]{4,32})\r?\n", raw)
    if not match or not max(now - 15, start) <= int(match[1]) <= now + 2:
        return None
    return Signal(match[3].decode("ascii"), int(match[2]))


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        raise Problem("redirect")


class GitHub:
    def __init__(self, room, token):
        self.room = check_room(room)
        self.token = token
        self.client = urllib.request.build_opener(NoRedirect())
        self.path = "/contents/" + FILE
        self.sha = None
        self.ready = False
        self.observed = None
        self.pending = None
        self.connected_once = False
        self.superseded = False

    def api(self, path, payload=None, *, missing=False):
        url = "https://api.github.com/repos/" + self.room + path
        headers = {"Accept": "application/vnd.github+json", "Authorization": "Bearer " + self.token,
                   "Cache-Control": "no-cache", "User-Agent": "MoreCleverPals/0.0.6"}
        if payload is not None:
            headers["Content-Type"] = "application/json"
        req = urllib.request.Request(url, data=None if payload is None else encode(payload),
                                     headers=headers, method="GET" if payload is None else "PUT")
        try:
            with self.client.open(req, timeout=10) as response:
                return json.loads(response.read(131072))
        except urllib.error.HTTPError as err:
            err.close()
            if missing and err.code == 404:
                return None
            if err.code in (401, 403, 404, 409, 422, 429):
                raise Problem(str(err.code)) from None
            raise Problem("network") from None
        except (OSError, ValueError):
            raise Problem("network") from None

    def connect(self):
        self.ready = False
        if self.superseded:
            raise Problem("changed")
        info = self.api("")
        if (not isinstance(info, dict) or info.get("private") is not False or
                str(info.get("full_name", "")).lower() != self.room.lower()):
            raise Problem("public")
        current = self.api(self.path, missing=True)
        self.sha = None
        data = None
        if current is not None:
            try:
                data = json.loads(base64.b64decode("".join(current["content"].splitlines()), validate=True))
                if (current["type"] != "file" or current["name"] != FILE or current["encoding"] != "base64" or
                        not re.fullmatch("[0-9a-f]{40}", current["sha"]) or not valid_packet(data)):
                    raise ValueError()
                self.sha = current["sha"]
            except (ValueError, TypeError, KeyError, AttributeError):
                raise Problem("file") from None
        # A timed-out request can have committed successfully. Only resume from
        # our prior state or our exact pending update. Never replace a third one.
        if (self.connected_once and data != self.observed and
                (self.pending is None or data != self.pending)):
            self.superseded = True
            raise Problem("changed")
        self.observed = data
        self.connected_once = self.ready = True

    def put(self, entry):
        if not valid_packet(entry):
            raise Problem("file")
        if not self.ready:
            self.connect()
        payload = {"message": "Update co-op status [skip ci]", "content": b64(encode(entry)),
                   "author": AGENT, "committer": AGENT}
        if self.sha:
            payload["sha"] = self.sha
        self.pending = entry
        try:
            response = self.api(self.path, payload)
            result = response.get("content") if isinstance(response, dict) else None
            sha = result.get("sha") if isinstance(result, dict) else None
            if not isinstance(sha, str) or not re.fullmatch("[0-9a-f]{40}", sha):
                raise Problem("network")
            self.sha = sha
            self.observed, self.pending = entry, None
        except Exception:
            self.ready = False
            raise


class Publisher:
    """One writer. Missing samples never extend a lease, even while retrying."""
    def __init__(self, sink, password):
        self.sink = sink
        self.password = password
        self.last = None
        self.due = 0
        self.uncertain = False
        self.missing = 0
        self.pending = None
        self.confirmed = None

    def step(self, signal, now):
        if signal is None:
            self.missing += 1
            if self.missing >= 2:
                self.close()
            return False
        self.missing = 0
        if self.uncertain or self.last != signal or now >= self.due:
            self.uncertain = True
            self.pending = seal(self.password, signal, now)
            self.sink.put(self.pending)
            self.confirmed, self.pending = self.pending, None
            self.last, self.due = signal, now + signal.minutes * 60
            self.uncertain = False
            return True
        return False

    def close(self):
        if self.last or self.uncertain:
            if isinstance(self.sink, GitHub):
                if self.sink.superseded:
                    raise Problem("changed")
                if not self.sink.ready:
                    self.sink.connect()
                if self.sink.observed not in (self.pending, self.confirmed) or self.sink.observed is None:
                    # A failed first write may have left a previous session untouched.
                    self.last, self.uncertain = None, False
                    self.pending = self.confirmed = None
                    return
            self.sink.put(OFFLINE)
            self.last, self.uncertain = None, False
            self.pending = self.confirmed = None


def run(folder, room, token, password, stop, report):
    """Worker thread. No network operations run on the game or UI thread."""
    validate(room, token, password)
    request = folder / REQUEST
    if token == CLI:
        from github_cli import CliGitHub
        sink = CliGitHub(room)
    else:
        sink = GitHub(room, token)
    publisher = Publisher(sink, password)
    start = int(time.time()) + 1
    retry = 0
    failures = 0
    try:
        while not stop.is_set():
            now = int(time.time())
            atomic_write(request, f"{now}\n".encode("ascii"))
            signal = read_signal(folder, start, now)
            if time.monotonic() >= retry:
                try:
                    if not sink.ready:
                        sink.connect()
                        now = int(time.time())
                        signal = read_signal(folder, start, now)
                    if stop.is_set():
                        break
                    if publisher.step(signal, now):
                        report("published", time.strftime("%H:%M:%S"), signal.minutes)
                    elif not signal and not publisher.last:
                        report("waiting")
                    failures = 0
                except Problem as exc:
                    if str(exc) not in ("network", "429", "409"):
                        raise
                    failures += 1
                    retry = time.monotonic() + max(60 if str(exc) == "429" else 0, min(120, 5 * (2 ** min(5, failures))))
                    report("retry")
            stop.wait(3)
    finally:
        try:
            request.unlink(missing_ok=True)
        finally:
            try:
                publisher.close()
            except Problem as exc:
                report("changed" if str(exc) == "changed" else "expires")
            except Exception:
                report("expires")
