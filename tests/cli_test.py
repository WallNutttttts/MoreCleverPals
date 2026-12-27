"""Offline GitHub CLI transport tests. Run python -B tests/cli_test.py."""
import base64
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import Mock, patch


HOST = Path(__file__).resolve().parents[1] / "host"
ROOM = "Example-Owner/pal-room"
REPO = "repos/" + ROOM
TARGET = REPO + "/contents/mcp-room.json"
USER = {"login": "example-owner"}
INFO = {"private": False, "full_name": ROOM.upper(), "permissions": {"push": True}}
BASE_ENV = {"ProgramW6432": "Z:/Fixture Programs", "PATH": "Z:/Test Commands", "LANG": "en"}
GH_EXE = str(Path(BASE_ENV["ProgramW6432"]) / "GitHub CLI" / "gh.exe")


def module(name):
    spec = importlib.util.spec_from_file_location(name, HOST / (name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    with patch.object(sys, "dont_write_bytecode", True):
        spec.loader.exec_module(mod)
    return mod


def reply(status, body, *, newline=b"\r\n", returncode=None):
    content = body if isinstance(body, bytes) else json.dumps(body).encode()
    output = newline.join([f"HTTP/2.0 {status} fixture".encode(), b"x-test: local", b"", content])
    rc = int(status >= 400) if returncode is None else returncode
    return subprocess.CompletedProcess([], rc, stdout=output, stderr=b"ignored fixture details")


class CliTests(unittest.TestCase):
    def setUp(self):
        # Replace the mapping itself. Never enumerate the process's real credentials.
        env = dict(BASE_ENV, GH_TOKEN="fixture", Github_Token="fixture", GH_HOST="example.invalid",
                   GH_CONFIG_DIR="unused", gh_debug="fixture", GITHUB_API_URL="example.invalid",
                   Gh_Enterprise_Token="fixture", GH_PROMPT_DISABLED="0", NO_COLOR="0")
        self.enterContext(patch.object(os, "environ", env))
        self.run_gh = self.enterContext(patch.object(subprocess, "run"))
        self.enterContext(patch.object(subprocess, "Popen", side_effect=AssertionError("no processes")))
        self.enterContext(patch("socket.create_connection", side_effect=AssertionError("no network")))
        self.share = module("share")
        self.web = Mock()
        self.web.open.side_effect = AssertionError("no direct HTTP")
        self.enterContext(patch.object(self.share.urllib.request, "build_opener", return_value=self.web))
        with patch.dict(sys.modules, {"share": self.share}):
            self.cli = module("github_cli")
        self.client = self.cli.CliGitHub(ROOM)

    def tearDown(self):
        # Every call, including retries and errors, must be an API call. No gh auth,
        # shell, alternate host, arbitrary path, token flag or request body in argv.
        self.web.open.assert_not_called()
        for invocation in self.run_gh.call_args_list:
            args, = invocation.args
            kwargs = invocation.kwargs
            method, path = args[6:8]
            self.assertIn((method, path), (("GET", "user"), ("GET", REPO), ("GET", TARGET), ("PUT", TARGET)))
            expected = [GH_EXE, "api", "--hostname", "github.com", "--include", "--method",
                        method, path, "-H", "Cache-Control: no-cache"]
            if method == "PUT":
                expected += ["--input", "-"]
                self.assertIsInstance(json.loads(kwargs["input"]), dict)
            else:
                self.assertEqual(kwargs["input"], b"")
            self.assertEqual(args, expected)
            self.assertFalse(kwargs.get("shell", False))
            self.assertTrue(kwargs["capture_output"])
            self.assertEqual(kwargs["timeout"], 18)
            self.assertEqual(kwargs["creationflags"], getattr(subprocess, "CREATE_NO_WINDOW", 0))
            self.assertEqual(kwargs["env"], dict(BASE_ENV, GH_PROMPT_DISABLED="1",
                                                 GH_NO_UPDATE_NOTIFIER="1", NO_COLOR="1"))

    def test_only_fixed_room_and_paths(self):
        for room in ("other", "owner/other", "owner/PAL-ROOM", "owner/pal-room/other",
                     "https://example.invalid/pal-room", "owner/pal-room?x", "--flag/pal-room"):
            with self.subTest(room=room), self.assertRaisesRegex(self.share.Problem, "^room$"):
                self.cli.CliGitHub(room)
        for path, payload in (("/contents/other", None), ("", {}), ("/contents/mcp-room.json?ref=x", {}),
                              ("/contents/../file", {}), ("https://example.invalid/", None)):
            with self.subTest(path=path), self.assertRaisesRegex(self.share.Problem, "^room$"):
                self.client.api(path, payload)
        self.run_gh.assert_not_called()

    def test_owner_checked_before_reading_the_repo(self):
        for account in ({"login": "someone-else"}, {}, [], None):
            self.run_gh.reset_mock()
            self.run_gh.return_value = reply(200, account)
            with self.assertRaisesRegex(self.share.Problem, "^cli$"):
                self.client.put(self.share.OFFLINE)
            self.run_gh.assert_called_once()
            self.assertEqual(self.run_gh.call_args.args[0][7], "user")

    def test_requires_push_permission_and_matching_public_repo(self):
        denied = [dict(INFO, permissions=p)
                  for p in (None, [], "push", {}, {"push": False}, {"push": 1}, {"push": "true"})]
        denied.append({"private":False, "full_name":ROOM})
        cases = [(repo, "403") for repo in denied]
        cases += [(dict(INFO, private=True), "public"), (dict(INFO, full_name="other/pal-room"), "public")]
        for repo, error in cases:
            self.run_gh.reset_mock()
            self.run_gh.side_effect = [reply(200, USER), reply(200, repo)]
            with self.subTest(repo=repo), self.assertRaisesRegex(self.share.Problem, f"^{error}$"):
                self.client.put(self.share.OFFLINE)
            self.assertEqual([c.args[0][7] for c in self.run_gh.call_args_list], ["user", REPO])
            self.assertFalse(self.client.ready)

    def test_creation_and_update_use_stdin_only(self):
        self.run_gh.side_effect = [
            reply(200, USER, newline=b"\n"), reply(200, INFO), reply(404, {}),
            reply(200, USER), reply(201, {"content":{"sha":"a"*40}}),
            reply(200, USER), reply(200, {"content":{"sha":"b"*40}}),
        ]
        packet = {"v":1, "salt":self.share.b64(b"s"*16), "iv":self.share.b64(b"i"*12),
                  "ciphertext":self.share.b64(b"x"*40)}
        self.client.put(packet)
        self.client.put(self.share.OFFLINE)
        self.assertEqual(self.client.sha, "b"*40)
        calls = self.run_gh.call_args_list
        self.assertEqual([c.args[0][7] for c in calls], ["user", REPO, TARGET, "user", TARGET, "user", TARGET])
        first, second = [json.loads(c.kwargs["input"]) for c in calls[4::2]]
        self.assertEqual(set(first), {"author", "committer", "content", "message"})
        self.assertEqual(second["sha"], "a"*40)
        self.assertEqual(json.loads(base64.b64decode(first["content"])), packet)
        self.assertEqual(json.loads(base64.b64decode(second["content"])), self.share.OFFLINE)

    def test_plaintext_or_unrelated_file_never_written(self):
        with self.assertRaisesRegex(self.share.Problem, "^file$"):
            self.client.put({"code": "TEST-ONLY"})
        self.run_gh.assert_not_called()
        unrelated = {"type": "file", "name": "mcp-room.json", "encoding": "base64", "sha": "d"*40,
                     "content": self.share.b64(b'{"other":true}')}
        self.run_gh.side_effect = [reply(200, USER), reply(200, INFO), reply(200, unrelated)]
        with self.assertRaisesRegex(self.share.Problem, "^file$"):
            self.client.put(self.share.OFFLINE)
        self.assertEqual([c.args[0][6] for c in self.run_gh.call_args_list], ["GET"]*3)

    def test_conflict_requires_fresh_account_and_file_checks(self):
        existing = {"type":"file", "name":"mcp-room.json", "encoding":"base64", "sha":"c"*40,
                    "content":self.share.b64(self.share.encode(self.share.OFFLINE))}
        self.run_gh.side_effect = [reply(200, USER), reply(200, INFO), reply(200, existing),
                                   reply(200, USER), reply(409, {}), reply(200, {"login":"switched"})]
        with self.assertRaisesRegex(self.share.Problem, "^409$"):
            self.client.put(self.share.OFFLINE)
        self.assertEqual(json.loads(self.run_gh.call_args.kwargs["input"])["sha"], existing["sha"])
        self.assertFalse(self.client.ready)
        with self.assertRaisesRegex(self.share.Problem, "^cli$"):
            self.client.put(self.share.OFFLINE)
        self.assertEqual(self.run_gh.call_args.args[0][7], "user")

    def test_account_change_during_open_session(self):
        self.run_gh.side_effect = [
            reply(200, USER), reply(200, INFO), reply(404, {}),
            reply(200, {"login":"switched"})]
        self.client.connect()
        with self.assertRaisesRegex(self.share.Problem, "^cli$"):
            self.client.put(self.share.OFFLINE)
        self.assertTrue(all(c.args[0][6] == "GET" for c in self.run_gh.call_args_list))

    def test_http_errors_and_missing_file(self):
        for status in (401, 403, 404, 409, 422, 429):
            self.run_gh.return_value = reply(status, {"message":"untrusted response"})
            with self.subTest(status=status), self.assertRaisesRegex(self.share.Problem, f"^{status}$"):
                self.client.api(self.client.path, missing=status!=404)
        self.run_gh.return_value = reply(404, {})
        self.assertIsNone(self.client.api(self.client.path, missing=True))
        for bad in (reply(302, {}), reply(500, {}), reply(200, {}, returncode=1),
                    reply(200, b"invalid"), reply(200, b" "*131072+b"{}"),
                    subprocess.CompletedProcess([], 1, b"", b"ignored fixture error")):
            self.run_gh.return_value = bad
            with self.assertRaisesRegex(self.share.Problem, "^network$"):
                self.client.api(self.client.path)

    def test_cli_failure_messages_are_fixed(self):
        self.run_gh.return_value = subprocess.CompletedProcess([], 1, b"", b"run gh auth login to continue")
        with self.assertRaisesRegex(self.share.Problem, "^cli$"):
            self.client.connect()
        for exc, category in ((FileNotFoundError("fixture"),"cli"), (OSError("fixture"),"network"),
                              (subprocess.TimeoutExpired("fixture",18),"network")):
            self.run_gh.side_effect = exc
            with self.assertRaisesRegex(self.share.Problem, f"^{category}$"):
                self.client.connect()


if __name__ == "__main__":
    unittest.main()
