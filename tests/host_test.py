"""Offline host tests. Run python -B tests/host_test.py with cryptography installed."""
import base64
import ctypes as ct
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch
import urllib.error

from cryptography.hazmat.primitives.ciphers.aead import AESGCM


HOST = Path(__file__).resolve().parents[1] / "host"
ROOM = "Example-Owner/offline_fixture"
TOKEN = "github_pat_" + "offline_fixture_" * 2
PASSWORD = "offline test fixture 示例"
EPOCH = 1_700_000_000
INFO = {"private": False, "full_name": ROOM.upper()}
API = "https://api.github.com/repos/" + ROOM


def module(name):
    spec = importlib.util.spec_from_file_location(name, HOST / (name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    with patch.object(sys, "dont_write_bytecode", True):
        spec.loader.exec_module(mod)
    return mod


share = module("share")


def existing(entry, **overrides):
    return {"type": "file", "name": share.FILE, "sha": "a" * 40,
            "encoding": "base64", "content": base64.encodebytes(share.encode(entry)).decode(), **overrides}


def opened(entry):
    """Check the wire format using only the known test password and test message."""
    salt, iv, data = [base64.b64decode(entry[k], validate=True) for k in ("salt", "iv", "ciphertext")]
    key = hashlib.pbkdf2_hmac("sha256", PASSWORD.encode(), salt, 600_000, 32)
    return json.loads(AESGCM(key).decrypt(iv, data, None))


class Clock:
    """Clock and stop event driven entirely by the worker's wait calls."""
    elapsed = 0
    end = 30

    def time(self):
        return EPOCH + self.elapsed

    def monotonic(self):
        return self.elapsed

    def strftime(self, fmt):
        return "12:34:56"

    def is_set(self):
        return self.elapsed >= self.end

    def wait(self, delay):
        if delay != 3:
            raise AssertionError("unexpected polling interval")
        self.elapsed += delay
        return self.is_set()


class OfflineCase(unittest.TestCase):
    def setUp(self):
        self.folder = Path(self.enterContext(tempfile.TemporaryDirectory(prefix="mcp-test-")))
        self.clock = Clock()
        self.enterContext(patch.object(share, "time", self.clock))
        self.enterContext(patch("socket.create_connection", side_effect=AssertionError("network disabled")))
        self.replies, self.requests, self.reports = [], [], []
        self.opener = self.enterContext(patch.object(share.urllib.request, "build_opener", return_value=self))

    def open(self, req, timeout):
        self.assertEqual(timeout, 10)
        self.requests.append((self.clock.elapsed, req))
        self.assertTrue(self.replies, "unexpected HTTP request")
        response = self.replies.pop(0)
        if isinstance(response, int):
            raise urllib.error.HTTPError(req.full_url, response, "test", {}, io.BytesIO(b"ignored"))
        if isinstance(response, Exception):
            raise response
        return io.BytesIO(response if isinstance(response, bytes) else share.encode(response))

    def worker(self):
        share.run(self.folder, ROOM, TOKEN, PASSWORD, self.clock, lambda *event: self.reports.append(event))
        self.assertFalse((self.folder / share.REQUEST).exists())
        self.assertFalse(self.replies)


class GitHubTests(OfflineCase):
    def test_validate(self):
        share.validate(ROOM, TOKEN, PASSWORD)
        for room in (share.REPO.swapcase(), "example/..", "example/.", "a/b/c", "a/b?query",
                     "https://example.invalid/repo", "-bad/name", "bad /name", "a/%2e", "a--b/repo", "a/..."):
            with self.subTest(room=room), self.assertRaisesRegex(share.Problem, "^room$"):
                share.GitHub(room, TOKEN)
        self.opener.assert_not_called()
        for token in ("", "short", TOKEN + "\n"):
            with self.assertRaisesRegex(share.Problem, "^token$"):
                share.validate(ROOM, token, PASSWORD)
        for pin in ("000000", "012345", "111111", "123456", "999999"):
            share.validate(ROOM, TOKEN, pin)
            share.validate("example/pal-room", share.CLI, pin)
        with patch.object(share.secrets, "randbelow", side_effect=[0, 123, 999999]):
            self.assertEqual([share.new_pin() for _ in range(3)], ["000000", "000123", "999999"])
        for value in (None, "", "12345", "1234567", "12 345", "abc123", "123456\n"):
            with self.assertRaisesRegex(share.Problem, "^password$"):
                share.validate(ROOM, TOKEN, value)

    def test_fixed_endpoint_create_update_and_redirect(self):
        client = share.GitHub(ROOM, TOKEN)
        handler, = self.opener.call_args.args
        self.assertIsInstance(handler, share.NoRedirect)
        self.replies = [INFO, 404, {"content": {"sha": "b"*40}}, {"content": {"sha": "c"*40}}]
        signal = share.Signal("TEST-ROOM", 3)
        entry = share.seal(PASSWORD, signal, EPOCH)
        self.assertEqual(set(entry), {"v", "salt", "iv", "ciphertext"})
        self.assertEqual(entry["v"], 1)
        self.assertEqual(len(base64.b64decode(entry["salt"])), 16)
        self.assertEqual(len(base64.b64decode(entry["iv"])), 12)
        self.assertEqual(opened(entry), {"code": signal.code, "updated": EPOCH, "expires": EPOCH+450})
        client.put(entry)
        client.put(share.OFFLINE)
        self.assertFalse(self.replies)
        self.assertEqual(client.sha, "c"*40)
        reqs = [req for _, req in self.requests]
        endpoint = API + "/contents/mcp-room.json"
        self.assertEqual([r.full_url for r in reqs], [API, endpoint, endpoint, endpoint])
        self.assertEqual([r.get_method() for r in reqs], ["GET", "GET", "PUT", "PUT"])
        for req in reqs:
            self.assertEqual(req.get_header("Authorization"), "Bearer " + TOKEN)
            self.assertEqual(req.get_header("Accept"), "application/vnd.github+json")
            for secret in (TOKEN, PASSWORD, signal.code):
                self.assertNotIn(secret.encode(), req.full_url.encode() + (req.data or b""))
        first, second = [json.loads(r.data) for r in reqs[2:]]
        self.assertEqual(set(first), {"message", "content", "author", "committer"})
        self.assertEqual(first["author"], {"name": "MoreCleverPals", "email": "noreply@github.com"})
        self.assertEqual(first["committer"], first["author"])
        self.assertEqual(json.loads(base64.b64decode(first["content"])), entry)
        self.assertEqual(second["sha"], "b"*40)
        self.assertEqual(json.loads(base64.b64decode(second["content"])), {"v": 1, "offline": True})
        with self.assertRaisesRegex(share.Problem, "^redirect$"):
            handler.http_error_302(reqs[0], io.BytesIO(), 302, "test", {"location": "https://example.invalid/"})
        self.assertEqual(len(self.requests), 4)

    def test_existing_file_conflict_and_refetch(self):
        client = share.GitHub(ROOM, TOKEN)
        entry = share.seal(PASSWORD, share.Signal("TEST-ROOM", 1), EPOCH)
        self.replies = [INFO, existing(entry), 409, INFO, existing(share.OFFLINE, sha="b"*40),
                        {"content": {"sha": "c"*40}}]
        with self.assertRaisesRegex(share.Problem, "^409$"):
            client.put(share.OFFLINE)
        self.assertFalse(client.ready)
        client.put(share.OFFLINE)
        puts = [json.loads(r.data) for _, r in self.requests if r.data]
        self.assertEqual([put["sha"] for put in puts], ["a"*40, "b"*40])
        self.assertTrue(client.ready)
        self.assertFalse(self.replies)

    def test_stale_writer_cannot_close_another_room(self):
        other = share.seal(PASSWORD, share.Signal("TEST-OTHER", 3), EPOCH)
        self.replies = [INFO, 404, {"content": {"sha": "a"*40}}, 409, INFO, existing(other)]
        publisher = share.Publisher(share.GitHub(ROOM, TOKEN), PASSWORD)
        signal = share.Signal("TEST-FIRST", 1)
        publisher.step(signal, EPOCH)
        with self.assertRaisesRegex(share.Problem, "^409$"):
            publisher.step(signal, EPOCH+60)
        for _ in range(2):
            with self.assertRaisesRegex(share.Problem, "^changed$"):
                publisher.close()
        self.assertEqual(sum(r.get_method()=="PUT" for _,r in self.requests), 2)
        self.assertFalse(self.replies)

    def test_failed_initial_update_preserves_prior_state(self):
        other = share.seal(PASSWORD, share.Signal("TEST-OTHER", 3), EPOCH)
        self.replies = [INFO, existing(other), 403, INFO, existing(other)]
        publisher = share.Publisher(share.GitHub(ROOM, TOKEN), PASSWORD)
        with self.assertRaisesRegex(share.Problem, "^403$"):
            publisher.step(share.Signal("TEST-NEXT", 1), EPOCH)
        publisher.close()
        self.assertFalse(self.replies)
        self.assertEqual(sum(r.get_method()=="PUT" for _,r in self.requests), 1)

    def test_lost_response_can_retract_own_packet(self):
        signal = share.Signal("TEST-SELF", 3)
        entry = share.seal(PASSWORD, signal, EPOCH)
        self.replies = [INFO, 404, 500, INFO, existing(entry), {"content":{"sha":"c"*40}}]
        publisher = share.Publisher(share.GitHub(ROOM, TOKEN), PASSWORD)
        with patch.object(share, "seal", return_value=entry), self.assertRaisesRegex(share.Problem, "^network$"):
            publisher.step(signal, EPOCH)
        publisher.close()
        self.assertFalse(self.replies)
        self.assertEqual(json.loads(base64.b64decode(json.loads(self.requests[-1][1].data)["content"])),share.OFFLINE)

    def test_reject_wrong_repo_or_unrelated_file(self):
        for info in (dict(INFO, private=True), dict(INFO, full_name="Other/owner"), {}, []):
            self.replies = [info]
            with self.assertRaisesRegex(share.Problem, "^public$"):
                share.GitHub(ROOM, TOKEN).put(share.OFFLINE)
        for invalid in (existing({"v": 3}), existing({"v": 1, "unrelated": True}),
                        existing(share.OFFLINE, name="other"), existing(share.OFFLINE, type="dir"),
                        existing(share.OFFLINE, sha=""), existing(share.OFFLINE, sha="z"*40),
                        existing(share.OFFLINE, sha="a"*39), existing(share.OFFLINE, encoding="utf-8"),
                        existing(share.OFFLINE, content="!!"), {}):
            self.replies = [INFO, invalid]
            with self.assertRaisesRegex(share.Problem, "^file$"):
                share.GitHub(ROOM, TOKEN).put(share.OFFLINE)
        self.assertTrue(all(req.get_method()=="GET" for _,req in self.requests))

    def test_reject_invalid_outgoing_fields_before_network(self):
        client = share.GitHub(ROOM,TOKEN)
        valid = share.seal(PASSWORD,share.Signal("DEMO",3),EPOCH)
        for bad in (None, {}, {"v":True,"offline":True}, {"v":1,"offline":1},
                    {"v":1,"code":"DEMO"}, dict(valid, code="DEMO"), dict(valid, salt=""),
                    dict(valid, iv=share.b64(b"X"*11)), dict(valid, ciphertext=None),
                    dict(valid, ciphertext="??"), dict(valid, ciphertext=share.b64(b"X"*16)),
                    dict(valid, ciphertext=share.b64(b"X"*6145))):
            with self.assertRaisesRegex(share.Problem,"^file$"):
                client.put(bad)
        self.assertFalse(self.requests)


class PublishingTests(OfflineCase):
    def test_signal_freshness_and_format(self):
        path = self.folder / share.SIGNAL
        def read():
            return share.read_signal(self.folder, EPOCH, EPOCH+20)
        self.assertIsNone(read())
        for stamp, minutes in ((EPOCH+5, 1), (EPOCH+22, 60)):
            path.write_bytes(f"MCP1 {stamp} {minutes} TEST-ROOM\r\n".encode())
            self.assertEqual(read(), share.Signal("TEST-ROOM", minutes))
        for text in ("MCP1 1700000004 3 TEST", "MCP1 1700000023 3 TEST",
                     "MCP1 1700000020 0 TEST", "MCP1 1700000020 61 TEST",
                     "MCP1 1700000020 3 TEST/ROOM", "MCP1 1700000020 3 TEST\nmore", "bad"):
            path.write_bytes((text+"\n").encode())
            self.assertIsNone(read())
        path.write_bytes(b"MCP1 1700000000 3 TEST\n")
        self.assertIsNone(share.read_signal(self.folder, EPOCH+1, EPOCH+2))

    def test_first_refresh_change_and_lost_signal(self):
        sink = Mock()
        pub = share.Publisher(sink, PASSWORD)
        first, second = share.Signal("DEMO-ONE", 3), share.Signal("DEMO-TWO", 1)
        with patch.object(share, "seal", side_effect=lambda _,s,t:(s,t)):
            self.assertTrue(pub.step(first, EPOCH))
            self.assertFalse(pub.step(first, EPOCH+179))
            self.assertTrue(pub.step(first, EPOCH+180))
            self.assertTrue(pub.step(second, EPOCH+181))
            self.assertFalse(pub.step(None, EPOCH+184))
            self.assertFalse(pub.step(second, EPOCH+187))
            self.assertFalse(pub.step(second, EPOCH+240))
            self.assertTrue(pub.step(second, EPOCH+241))
            for wait in (244, 247, 250):
                self.assertFalse(pub.step(None, EPOCH+wait))
            self.assertTrue(pub.step(second, EPOCH+253))
            pub.close()
            pub.close()
        self.assertEqual([c.args[0] for c in sink.put.call_args_list], [
            (first,EPOCH), (first,EPOCH+180), (second,EPOCH+181), (second,EPOCH+241),
            share.OFFLINE, (second,EPOCH+253), share.OFFLINE])

    def test_uncertain_write_is_retracted(self):
        sink = Mock()
        sink.put.side_effect = [share.Problem("network"), None]
        pub = share.Publisher(sink, PASSWORD)
        with self.assertRaises(share.Problem):
            pub.step(share.Signal("DEMO-ONE", 3), EPOCH)
        pub.step(None, EPOCH+3)
        pub.step(None, EPOCH+6)
        pub.close()
        self.assertEqual(sink.put.call_count, 2)
        sink.put.assert_called_with(share.OFFLINE)

    def test_worker_expiry_and_shutdown(self):
        self.clock.end = 33
        self.replies = [INFO,404] + [{"content":{"sha":str(n)*40}} for n in range(1,6)]
        signal = self.folder / share.SIGNAL
        signal.write_bytes(b"MCP1 1700000000 3 STALE\n")
        def wait(delay):
            self.assertEqual((self.folder/share.REQUEST).read_bytes(), f"{self.clock.time()}\n".encode())
            ended = Clock.wait(self.clock,delay)
            code = {3:"DEMO-ONE",6:"DEMO-TWO",30:"DEMO-THREE"}.get(self.clock.elapsed)
            if code:
                signal.write_bytes(f"MCP1 {self.clock.time()} 3 {code}\n".encode())
            return ended
        self.clock.wait = wait
        self.worker()
        puts = [(when,json.loads(base64.b64decode(json.loads(r.data)["content"])))
                for when,r in self.requests if r.data]
        self.assertEqual([t for t,_ in puts], [3,6,27,30,33])
        self.assertEqual([opened(obj)["code"] if obj!=share.OFFLINE else None for _,obj in puts],
                         ["DEMO-ONE","DEMO-TWO",None,"DEMO-THREE",None])
        self.assertEqual(self.reports.count(("published","12:34:56",3)), 3)
        self.assertTrue(all("DEMO-" not in str(event) for event in self.reports))

    def test_retry_limits_and_permanent_failure(self):
        self.clock.end = 447
        self.replies = [429, OSError("synthetic"), 409, 500, b"not JSON", 409, INFO, 404]
        self.worker()
        self.assertEqual([t for t,_ in self.requests],[0,60,81,123,204,324,444,444])
        self.assertEqual(self.reports,[("retry",)]*6+[("waiting",)])
        self.replies = [403]
        self.clock.elapsed = 0
        with self.assertRaisesRegex(share.Problem, "^403$"):
            self.worker()
        self.assertFalse((self.folder/share.REQUEST).exists())

    def test_slow_connect_rechecks_signal_before_publishing(self):
        self.clock.end = 23
        (self.folder/share.SIGNAL).write_bytes(b"MCP1 1700000001 3 STALE\n")
        self.replies = [INFO,404]
        ordinary_open = self.open
        def slow_open(req,timeout):
            self.clock.elapsed += 10
            return ordinary_open(req,timeout)
        with patch.object(self,"open",side_effect=slow_open):
            self.worker()
        self.assertEqual(self.reports,[("waiting",)])
        self.assertEqual([req.get_method() for _,req in self.requests],["GET","GET"])

    def test_failed_close_reports_expiry(self):
        self.clock.end = 3
        self.replies = [INFO,404,{"content":{"sha":"c"*40}},500]
        with patch.object(share,"read_signal",return_value=share.Signal("TEST-ROOM",3)):
            self.worker()
        self.assertEqual(self.reports[-1],("expires",))


class LocalStorageTests(OfflineCase):
    def setUp(self):
        super().setUp()
        self.enterContext(patch.dict(os.environ, {"LOCALAPPDATA":str(self.folder),
                                                  "ProgramFiles(x86)":str(self.folder)}))
        with patch.dict(sys.modules, {"winreg":Mock(),"share":share}):
            self.store = module("windows_store")
        self.assertEqual(self.store.SAVED, self.folder/"MoreCleverPals"/"settings.ini")

    def test_failed_write_removes_unfinished_file(self):
        path = self.folder/"test.dat"
        path.write_bytes(b"old")
        original = tempfile.NamedTemporaryFile
        def incomplete(*args, **kwargs):
            handle = original(*args,**kwargs)
            handle.write = Mock(side_effect=OSError("synthetic write failure"))
            return handle
        with patch.object(tempfile,"NamedTemporaryFile",incomplete):
            with self.assertRaisesRegex(OSError,"synthetic write failure"):
                share.atomic_write(path,b"new")
        self.assertEqual(path.read_bytes(),b"old")
        self.assertEqual(list(self.folder.iterdir()),[path])

    def test_mock_dpapi_memory_and_atomic_replacement(self):
        # Keep encrypted handles and buffers entirely inside this test.
        store, vault, buffers = self.store, {}, {}
        def convert(decrypt, source, description, entropy, reserved, prompt, flags, output):
            self.assertEqual((description,entropy,reserved,prompt,flags),(None,None,None,None,1))
            src = ct.cast(source,ct.POINTER(store.Blob)).contents
            raw = ct.string_at(src.data,src.size)
            if decrypt:
                result = vault[raw]
            else:
                result = f"opaque-{len(vault)}".encode()
                vault[result] = raw
            buf = ct.create_string_buffer(result)
            dest = ct.cast(output,ct.POINTER(store.Blob)).contents
            dest.size, dest.data = len(result), ct.addressof(buf)
            buffers[dest.data] = buf
            return 1
        def free(ptr):
            buf = buffers.pop(ptr)
            self.assertEqual(buf.raw,b"\0"*len(buf))
        crypt, kernel = Mock(), Mock()
        crypt.CryptProtectData.side_effect = lambda *args: convert(False,*args)
        crypt.CryptUnprotectData.side_effect = lambda *args: convert(True,*args)
        kernel.LocalFree.side_effect = free
        def library(name, use_last_error):
            self.assertTrue(use_last_error)
            return {"crypt32":crypt,"kernel32":kernel}[name]
        with patch.object(ct,"WinDLL",library,create=True):
            store.save(self.folder, ROOM, TOKEN, PASSWORD)
            saved = store.SAVED.read_bytes()
            self.assertIn(ROOM.encode(), saved)
            self.assertNotIn(TOKEN.encode(), saved)
            self.assertNotIn(PASSWORD.encode(), saved)
            self.assertEqual(store.load(),(str(self.folder), ROOM, TOKEN, PASSWORD))
            with patch.object(os,"replace",side_effect=PermissionError("locked")), self.assertRaises(PermissionError):
                store.save(self.folder,ROOM,TOKEN,PASSWORD+"-new")
            self.assertEqual(store.SAVED.read_bytes(), saved)
            self.assertEqual(list(store.SAVED.parent.iterdir()),[store.SAVED])
            store.save(self.folder,ROOM,TOKEN,PASSWORD+"-new")
            self.assertEqual(store.load()[-1],PASSWORD+"-new")
            with self.assertRaisesRegex(share.Problem,"^token$"):
                store.save(self.folder,ROOM,"invalid",PASSWORD)
            vault[b"opaque-2"] = share.encode([ROOM,"invalid",PASSWORD])
            with self.assertRaisesRegex(share.Problem,"^token$"):
                store.load()
        self.assertFalse(buffers)
        self.assertEqual(kernel.LocalFree.call_count,6)

    def test_steam_discovery_only_uses_fixture(self):
        steam = self.folder/"fake-steam"
        self.store.winreg.OpenKey.return_value = io.BytesIO()
        self.store.winreg.QueryValueEx.return_value = (str(steam),0)
        vdf = steam/"steamapps"/"libraryfolders.vdf"
        vdf.parent.mkdir(parents=True)
        shared = self.folder/"fake-library"/self.store.SUFFIX
        shared.mkdir(parents=True)
        vdf.write_text('"path" '+json.dumps(str(self.folder/"fake-library"),ensure_ascii=False),encoding="utf-8-sig")
        self.assertEqual(self.store.locate(),str(shared))
        self.store.winreg.OpenKey.side_effect = OSError()
        self.assertEqual(self.store.locate(),"")


if __name__ == "__main__":
    unittest.main()
