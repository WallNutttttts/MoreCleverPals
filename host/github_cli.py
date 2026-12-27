"""Optional local GitHub CLI transport. Credentials stay in gh."""
from pathlib import Path
import json
import os
import re
import subprocess

from share import GitHub, Problem, encode, FILE

GH = Path(os.environ.get("ProgramW6432", r"C:\Program Files")) / "GitHub CLI" / "gh.exe"


def call(endpoint, payload=None, *, missing=False):
    env = {key: val for key, val in os.environ.items()
           if not key.upper().startswith(("GH_", "GITHUB_"))}
    env.update(GH_PROMPT_DISABLED="1", GH_NO_UPDATE_NOTIFIER="1", NO_COLOR="1")
    args = [str(GH), "api", "--hostname", "github.com", "--include", "--method",
            "GET" if payload is None else "PUT", endpoint, "-H", "Cache-Control: no-cache"]
    if payload is not None:
        args.extend(["--input", "-"])
    try:
        result = subprocess.run(args, input=encode(payload) if payload is not None else b"",
                                capture_output=True, timeout=18, env=env,
                                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    except FileNotFoundError:
        raise Problem("cli") from None
    except (OSError, subprocess.TimeoutExpired):
        raise Problem("network") from None
    header, _, content = result.stdout.replace(b"\r\n", b"\n").partition(b"\n\n")
    status = re.match(rb"HTTP/[\d.]+ (\d{3})\b", header)
    if not status:
        if b"auth login" in result.stderr:
            raise Problem("cli")
        raise Problem("network")
    code = int(status[1])
    if code == 404 and missing:
        return None
    if code in (401, 403, 404, 409, 422, 429):
        raise Problem(str(code))
    if result.returncode or code not in (200, 201) or len(content) > 131072:
        raise Problem("network")
    try:
        return json.loads(content)
    except ValueError:
        raise Problem("network") from None


class CliGitHub(GitHub):
    """Use the logged-in user's own pal-room only. No URLs or shell commands from the UI."""
    def __init__(self, room):
        super().__init__(room, None)
        if self.room.split("/")[1] != "pal-room":
            raise Problem("room")
        self.endpoint = "repos/" + room

    def api(self, path, payload=None, *, missing=False):
        if path not in ("", "/contents/" + FILE) or (payload is not None and path != self.path):
            raise Problem("room")
        # The CLI's active account can change while the window is open.
        if not path or payload is not None:
            account = call("user")
            if not isinstance(account, dict) or str(account.get("login", "")).lower() != self.room.split("/")[0].lower():
                raise Problem("cli")
        data = call(self.endpoint + path, payload, missing=missing)
        if not path and isinstance(data, dict):
            permissions = data.get("permissions")
            if not isinstance(permissions, dict) or permissions.get("push") is not True:
                raise Problem("403")
        return data
