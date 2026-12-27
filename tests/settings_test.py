"""Local Windows settings round trips. Never touch a real profile or game."""
import sys
from pathlib import Path
import tempfile
from unittest.mock import patch
import secrets
import tkinter as tk
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "host"))
import MoreCleverPalsHost as app
import windows_store as store
import share


class Settings(unittest.TestCase):
    def setUp(self):
        base = Path(self.enterContext(tempfile.TemporaryDirectory(prefix="mcp-fixture-")))
        self.folder = base / "Mods" / "shared"
        self.folder.mkdir(parents=True)
        self.ini = self.folder / "MoreCleverPals.ini"
        self.data = b"; fixture\r\n[MoreCleverPals]\r\nEnabled=true\r\nLoggingMin=70"
        self.ini.write_bytes(self.data)
        self.path = base / "local" / "settings.ini"
        self.enterContext(patch.object(store, "locate", return_value=""))
        self.enterContext(patch.object(store, "SAVED", self.path))
        self.enterContext(patch.object(store, "LEGACY", base / "local" / "host.dat"))
        self.password = secrets.token_urlsafe(18)
        self.args = (str(self.folder), "example/pal-room", share.CLI, self.password)

    def test_cli_reload(self):
        store.save(*self.args, first_setup=3)
        self.assertTrue(store.load() == self.args)
        self.assertFalse(self.password in self.path.read_text(encoding="utf-8"))
        self.assertEqual(store.settings()["Host"]["Authentication"], "github-cli")
        self.path.write_bytes(self.path.read_bytes().replace(b"example/", b"other/"))
        with self.assertRaises(ValueError):
            store.load()

    def test_version_gate(self):
        store.save(*self.args, first_setup=3)
        store.save(*self.args)
        self.assertFalse(store.initialize_game(self.folder))
        self.assertEqual(self.ini.read_bytes(), self.data)
        scripts = self.folder.parent / "MoreCleverPals/Scripts"
        scripts.mkdir(parents=True)
        for f in ("main.lua", "Config.lua", "Invite.lua"):
            (scripts / f).write_bytes((ROOT / "src/Scripts" / f).read_bytes())
        self.assertTrue(store.initialize_game(self.folder))
        self.assertEqual(self.ini.read_bytes(), self.data + b"\r\nInviteEnabled=true\r\nInviteMinutes=3\r\n")
        self.assertNotIn("FirstRun", store.settings())
        self.assertTrue(store.load() == self.args)
        self.ini.write_bytes(self.data + b"\r\nInviteEnabled=false\r\nInviteMinutes=12\r\n")
        self.assertTrue(store.initialize_game(self.folder))
        self.assertIn(b"InviteEnabled=false", self.ini.read_bytes())

    def test_saved_window_restart(self):
        store.save(*self.args)
        root = tk.Tk()
        root.withdraw()
        try:
            window = app.Window(root)
            self.assertTrue([v.get() for v in window.values] == list(self.args))
            self.assertEqual(str(window.entries[2].cget("state")), "readonly")
            self.assertTrue(window.entries[3].cget("show"))
            self.assertTrue(window.remember.get())
            self.assertEqual(window.link.get(), share.PAGES + "#example/pal-room")
            self.assertIsNone(window.stop)
            self.assertFalse((self.folder / share.REQUEST).exists())
            changed = secrets.token_urlsafe(18)
            window.values[3].set(changed)
            with patch.object(app.threading, "Thread") as thread:
                window.toggle()
                thread.return_value.start.assert_called_once()
            self.assertTrue(store.load()[-1] == changed)
            self.assertNotIn(changed, self.path.read_text(encoding="utf8"))
        finally:
            root.destroy()

    def test_six_digit_pin_survives_save_and_window_restart(self):
        for pin in ("000000", "012345", "123456"):
            with self.subTest(pin=pin):
                args = (*self.args[:3], pin)
                store.save(*args)
                self.assertEqual(store.load(), args)
                self.assertNotIn(pin, self.path.read_text(encoding="utf-8"))
                root = tk.Tk()
                root.withdraw()
                try:
                    with patch.object(app.Window, "poll"):
                        window = app.Window(root)
                    self.assertEqual(window.values[3].get(), pin)
                    self.assertTrue(window.entries[3].cget("show"))
                    self.assertEqual(window.link.get(), share.PAGES + "#example/pal-room")
                    self.assertIsNone(window.stop)
                    window.save_only()
                    self.assertEqual(store.load(), args)
                finally:
                    root.destroy()
        self.assertEqual(self.ini.read_bytes(), self.data)
        self.assertFalse((self.folder / share.REQUEST).exists())

    def test_first_pin_and_regenerate(self):
        for _ in range(10):
            self.assertRegex(share.new_pin(), r"\A[0-9]{6}\Z")
        root = tk.Tk()
        root.withdraw()
        try:
            with patch.object(app.Window, "poll"), \
                 patch.object(share, "new_pin", side_effect=["000000", "012345", "123456"]) as generate, \
                 patch.object(app.messagebox, "askyesno", side_effect=[False, True, True]):
                window = app.Window(root)
                self.assertEqual(window.values[3].get(), "000000")
                window.generate()
                self.assertEqual(window.values[3].get(), "000000")
                generate.assert_called_once_with()
                for expected in ("012345", "123456"):
                    window.generate()
                    self.assertEqual(window.values[3].get(), expected)
                self.assertEqual(generate.call_count, 3)
                self.assertFalse(self.path.exists())
        finally:
            root.destroy()

    def test_legacy_long_passphrase_survives_resave(self):
        store.LEGACY.parent.mkdir(parents=True, exist_ok=True)
        store.LEGACY.write_bytes(store.protect(share.encode(self.args)))
        self.assertEqual(store.load(), self.args)
        store.save(*store.load())
        self.assertEqual(store.load(), self.args)
        self.assertNotIn(self.password, self.path.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
