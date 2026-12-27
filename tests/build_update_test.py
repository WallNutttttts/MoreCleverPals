"""Packaging tests. Run with python tests/build_update_test.py. All writes stay in temp."""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch


class LocalUpgrade(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory(prefix='mcp-build-')
        self.addCleanup(scratch.cleanup)
        base = Path(scratch.name)
        build = base/'project'/'tools'/'build.py'
        build.parent.mkdir(parents=True)
        shutil.copyfile(Path(__file__).resolve().parents[1]/'tools'/'build.py', build)
        spec = importlib.util.spec_from_file_location('temporary_build', build)
        self.b = b = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(b)
        self.root = base/'steamapps'/'workshop'/'content'/'1623730'
        self.root.mkdir(parents=True)
        self.dest = self.root/b.LOCAL_DIR
        self.settings = base/'steamapps'/'common'/'Palworld'/'Mods'/'PalModSettings.ini'
        self.settings.parent.mkdir(parents=True)
        self.active = b'ActiveModList=MoreCleverPals\n'
        self.settings.write_bytes(self.active)
        for folder, dep in (('3625223587','UE4SSExperimentalPW'),('3769456391','DarnMenu')):
            (self.root/folder).mkdir()
            (self.root/folder/'Info.json').write_text(json.dumps({'PackageName':dep,'Version':'4.0'}))

        def files(version):
            items = {key: (key+'-'+version).encode() for key in b.FILES}
            items['Info.json'] = json.dumps({'ModName':b.NAME,'PackageName':b.NAME,'Version':version}).encode()
            return items

        self.old, self.new = files('0.0.3'), files('0.0.4')
        self.old.pop('Scripts/SiteAccess.lua')
        self.old.pop('Scripts/Invite.lua')
        b.DIST.mkdir()
        self.archive = b.DIST/'MoreCleverPals-0.0.3.zip'
        oldsum = b.bundle(self.archive,self.old,b.LOCAL_DIR)
        self.previous_sha = oldsum[:64]
        (b.DIST/'SHA256SUMS.txt').write_text(oldsum+'\n', encoding='ascii')

    def install(self):
        self.b.write_tree(self.dest,self.old,stage=True)

    def test_private_profiles_never_join_source_snapshot(self):
        root = self.b.ROOT
        files = root/'tools/source-files.txt'
        (root/'host').mkdir()
        for name in ('settings.ini', 'mcp-room.json', 'host.dat'):
            (root/'host'/name).write_text('fixture')
            files.write_text('host/'+name+'\n')
            with self.assertRaises(SystemExit):
                self.b.project_files({})
        files.write_text('tools/build.py\n')
        self.assertEqual(set(self.b.project_files({})), {'tools/build.py'})
        for bad in ('../settings.ini', 'tools/../host/settings.ini'):
            files.write_text(bad+'\n')
            with self.assertRaises(SystemExit):
                self.b.project_files({})

        # Even a path on the game script allowlist cannot point to an unrelated local file.
        source = self.b.SOURCE
        self.b.write_tree(source, self.new, stage=True)
        script = source/'Scripts'/'Invite.lua'
        script.unlink()
        os.link(root/'host'/'settings.ini', script)
        with self.assertRaisesRegex(SystemExit, 'Unexpected file, directory or link'):
            self.b.read_source()

    def test_upgrade_from_initial_package(self):
        b = self.b
        self.old.pop('Scripts/HaulGate.lua')
        self.old.pop('Scripts/Coordinates.lua')
        self.old['Info.json'] = json.dumps({'ModName':b.NAME,'PackageName':b.NAME,'Version':'0.0.1'}).encode()
        first = b.DIST/'MoreCleverPals-0.0.1.zip'
        b.INITIAL_SHA = b.bundle(first,self.old,b.LOCAL_DIR)[:64]
        self.install()
        b.update_local(self.root,self.new)
        self.assertEqual(b.snapshot(self.dest),self.new)
        self.assertEqual(self.settings.read_bytes(),self.active)

    def test_active_upgrade_and_repeat(self):
        self.install()
        oldzip = self.archive.read_bytes()
        b = self.b
        release = b.bundle(b.DIST/'MoreCleverPals-0.0.4.zip',self.new,b.LOCAL_DIR)
        sources = b.bundle(b.DIST/'MoreCleverPals-0.0.4-source.zip',self.new)
        b.record_checksums(release,sources)
        self.assertIn(self.previous_sha, (b.DIST/'SHA256SUMS.txt').read_text())
        b.update_local(self.root,self.new)
        b.update_local(self.root,self.new)
        self.assertEqual(b.snapshot(self.dest),self.new)
        self.assertEqual(self.settings.read_bytes(),self.active)
        self.assertEqual([f.read_bytes() for f in (b.ROOT/'backups').glob('*.zip')],[oldzip])
        self.assertEqual(self.archive.read_bytes(),oldzip)
        self.assertEqual(len(list(self.root.iterdir())),3)

    def test_refuse_modified_or_duplicate_package(self):
        self.install()
        extra = self.dest/'Scripts'/'custom.lua'
        extra.touch()
        with self.assertRaises(SystemExit):
            self.b.update_local(self.root,self.new)
        extra.unlink()
        main = self.dest/'Scripts'/'main.lua'
        main.write_bytes(b'edited')
        with self.assertRaisesRegex(SystemExit,'modified'):
            self.b.update_local(self.root,self.new)
        self.assertEqual(main.read_bytes(),b'edited')
        main.write_bytes(self.old['Scripts/main.lua'])
        (self.root/'another').mkdir()
        (self.root/'another'/'Info.json').write_bytes(self.old['Info.json'])
        with self.assertRaisesRegex(SystemExit,'Duplicate'):
            self.b.update_local(self.root,self.new)
        self.assertEqual(self.b.snapshot(self.dest),self.old)
        self.assertFalse((self.b.ROOT/'backups').exists())

    def test_tampered_archive(self):
        self.install()
        self.archive.write_bytes(self.archive.read_bytes()+b'changed')
        with self.assertRaisesRegex(SystemExit,'checksum'):
            self.b.update_local(self.root,self.new)
        self.assertEqual(self.b.snapshot(self.dest),self.old)

    def test_refuse_link(self):
        self.install()
        linked = self.dest/'Scripts'/'main.lua'
        other = self.b.ROOT/'outside.lua'
        os.link(linked,other)
        with self.assertRaisesRegex(SystemExit,'link'):
            self.b.update_local(self.root,self.new)
        self.assertEqual(other.read_bytes(),self.old['Scripts/main.lua'])

    def test_rollback_on_last_write_failure(self):
        self.install()
        original = self.b.replace_file
        def fail_info(path,data,expected):
            if path.name=='Info.json':
                self.assertTrue((self.dest/'Scripts'/'SiteAccess.lua').is_file())
                raise PermissionError('locked')
            original(path,data,expected)
        with patch.object(self.b,'replace_file',fail_info), self.assertRaises(PermissionError):
            self.b.update_local(self.root,self.new)
        self.assertEqual(self.b.snapshot(self.dest),self.old)
        self.assertEqual(self.settings.read_bytes(),self.active)

    def test_only_stage_fresh_disabled_packages(self):
        with self.assertRaisesRegex(SystemExit,'enabled'):
            self.b.stage_new(self.root,self.new)
        with self.assertRaisesRegex(SystemExit,'existing local'):
            self.b.update_local(self.root,self.new)
        self.settings.write_bytes(b'')
        self.b.stage_new(self.root,self.new)
        with self.assertRaisesRegex(SystemExit,'present'):
            self.b.stage_new(self.root,self.new)
        self.assertEqual(self.settings.read_bytes(),b'')
        self.assertEqual(self.b.snapshot(self.dest),self.new)


if __name__=='__main__':
    unittest.main()
