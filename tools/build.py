"""Build locally. Optional staging and upgrades affect only the local Workshop source package."""
import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import re
import stat
import struct
import sys
import tempfile
import zipfile

sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parents[1]
NAME = 'MoreCleverPals'
# Local-only folder ID, generated once like Mod Uploader's Shift+Create.
# This is NOT a Workshop PublishedFileID. Keep NAME as the package ID.
LOCAL_DIR = '2004404690'
SOURCE = ROOT / 'src'
DIST = ROOT / 'dist'
SCRIPTS = ('main', 'BaseFeeding', 'Config', 'Menu', 'FeedBag', 'Transport', 'HaulGate', 'Coordinates', 'SiteAccess', 'Invite')
FILES = ['Scripts/' + n + '.lua' for n in SCRIPTS] + ['thumbnail.png', 'Info.json']
# The original numeric-folder release predates the multi-version checksum manifest.
INITIAL_SHA = '471af3ab363a36847dcefdccc90f78dc1f422572fe60f8481fbf745c87f5dc8b'

def check(value, message):
    if not value:
        raise SystemExit(message)

def read_source():
    content = snapshot(SOURCE)
    check(set(content) == set(FILES), f'Unexpected source tree: {set(content) ^ set(FILES)}')
    info = json.loads(content['Info.json'])
    check(info['ModName'] == info['PackageName'] == NAME and NAME.isalnum(), 'Invalid name')
    check(info['Dependencies'] == ['UE4SSExperimentalPW', 'DarnMenu'], 'Check dependencies')
    check(info['InstallRule'] == [{'Type':'Lua','Targets':['./Scripts']}], 'Check installation rules')
    check(info['DebugMode'] is False, 'Do not ship a debug copy')
    ver = info['Version']
    check(re.fullmatch(r'\d+\.\d+\.\d+', ver), 'Check version')
    check(f'{NAME} {ver} | ' in content['Scripts/main.lua'].decode(), 'Inconsistent startup version')
    png = content[info['Thumbnail']]
    check(png[:8] == b'\x89PNG\r\n\x1a\n' and len(png) < 1024**2, 'Verify cover PNG')
    check(struct.unpack('>II',png[16:24]) == (512,512), 'Preview must be 512px')
    for lang in ['zh-CN','en']:
        copy = (ROOT / 'workshop' / (lang + '.txt')).read_text(encoding='utf-8')
        for token in ('3625223587', '3769456391', ver, 'design by ' + info['Author'], NAME):
            check(token in copy, f'Missing {token} in {lang}')
    license_text = (ROOT/'LICENSE').read_text(encoding='utf-8').strip()
    check('LicenseRef-MITNC-1.0' in license_text, 'Unexpected license')
    check(license_text in content['Scripts/main.lua'].decode().replace('\r\n','\n'), 'Missing game license')
    check(license_text == (ROOT/'web/LICENSE').read_text(encoding='utf-8').strip(), 'Page license mismatch')
    return content, ver

def project_files(content):
    """Only package explicitly reviewed paths. Exclude local profiles and room files."""
    manifest = ROOT/'tools/source-files.txt'
    sources = {'src/'+name: data for name,data in content.items()}
    for name in plain_path(manifest).read_text(encoding='utf-8').splitlines():
        rel = Path(name)
        check(name and not rel.drive and not rel.root and '..' not in rel.parts
              and rel.as_posix()==name and name not in sources, 'Invalid source entry')
        check(rel.name.lower() not in ('mcp-room.json', 'settings.ini', 'host.dat')
              and rel.suffix.lower() not in ('.ini','.invite','.request','.key','.dat','.log','.env'),
              'Private files must not be packaged')
        f = ROOT/rel
        check(f.resolve()==f and ROOT in f.resolve().parents, 'Unexpected source path')
        sources[name] = plain_path(f).read_bytes()
    return sources

def verify(folder, contents):
    paths = {p.relative_to(folder).as_posix() for p in folder.rglob('*') if p.is_file()}
    check(paths == set(contents), f'Unexpected files under {folder}: {paths ^ set(contents)}')
    for rel, data in contents.items():
        check((folder / rel).read_bytes() == data, f'Package mismatch: {rel}')

def write_tree(folder, contents, stage=False):
    if stage:
        check(not os.path.lexists(folder), 'Local folder already present. Use --update-local for a verified upgrade.')
    folder.mkdir(exist_ok=not stage)
    for rel, data in contents.items():
        path = folder / rel
        path.parent.mkdir(parents=True,exist_ok=True)
        check(not path.is_symlink() and folder.resolve() in path.resolve().parents, 'Unexpected package path')
        with path.open('xb' if stage else 'wb') as out:
            out.write(data)
    verify(folder, contents)

def bundle(path, files, directory=NAME):
    temp = path.with_suffix('.part')
    with zipfile.ZipFile(temp, 'w', compression=zipfile.ZIP_DEFLATED) as archive:
        for rel, data in sorted(files.items()):
            entry = zipfile.ZipInfo(f'{directory}/{rel}', date_time=(2026,12,26,0,0,0))
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
    with zipfile.ZipFile(temp, 'r') as archive:
        check(archive.testzip() is None and len(archive.namelist())==len(files), 'ZIP check failed')
        for rel, data in files.items():
            check(archive.read(directory+'/'+rel)==data, 'ZIP member mismatch '+rel)
    temp.replace(path)
    return hashlib.sha256(path.read_bytes()).hexdigest() + '  ' + path.name

def workshop_root(root):
    root = root.resolve(strict=True)
    check(len(root.parents)>=3 and [p.name.lower() for p in (root, root.parent, root.parents[1])] ==
        ['1623730','content','workshop'], 'Supply the Palworld Steam Workshop content directory (1623730)')
    for item in root.glob('*/Info.json'):
        if item.parent.name != LOCAL_DIR:
            meta = json.loads(item.read_text(encoding='utf-8-sig'))
            check(meta.get('PackageName','').lower()!=NAME.lower(), 'Duplicate mod package')
    return root

def stage_new(root, files):
    root = workshop_root(root)
    settings = root.parents[2] / 'common' / 'Palworld' / 'Mods' / 'PalModSettings.ini'
    before = settings.read_bytes()
    check(not re.search(r'(?im)^\s*ActiveModList\s*=\s*MoreCleverPals\s*$',
        before.decode('utf-8-sig')), 'Existing enabled entry. Refusing staging.')
    for dep, expected in (('3625223587','UE4SSExperimentalPW'),('3769456391','DarnMenu')):
        metadata = json.loads((root/dep/'Info.json').read_text(encoding='utf-8-sig'))
        check(metadata['PackageName']==expected, f'Missing dependency {expected}')
        if dep=='3625223587':
            check(metadata['Version'].startswith('4.0'), 'UE4SS 4.0 is required')
    dest = root/LOCAL_DIR
    check(dest.resolve()==dest, 'Unexpected existing local path')
    write_tree(dest, files, stage=True)
    check(before==settings.read_bytes(), 'The game changed its settings during staging. Verify the active list.')
    print(f'Staged and verified (disabled, settings unchanged): {dest}')

def plain_path(path, directory=False):
    st = path.lstat()
    check(not (getattr(st, 'st_file_attributes', 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT)
          and (stat.S_ISDIR(st.st_mode) if directory else stat.S_ISREG(st.st_mode) and st.st_nlink==1),
          f'Unexpected file, directory or link: {path}')
    return path

def snapshot(folder):
    """Reject extra entries, linked paths and nested folders before updating anything."""
    plain_path(folder, directory=True)
    check({p.name for p in folder.iterdir()} == {'Info.json','thumbnail.png','Scripts'},
          f'Unexpected package layout: {folder}')
    scripts = plain_path(folder/'Scripts', directory=True)
    paths = [folder/'Info.json', folder/'thumbnail.png', *scripts.iterdir()]
    check(all(p.relative_to(folder).as_posix() in FILES for p in paths), 'Unmanaged file in Scripts')
    return {p.relative_to(folder).as_posix():plain_path(p).read_bytes() for p in paths}

def version_of(files):
    info = json.loads(files['Info.json'].decode('utf-8-sig'))
    check(info.get('ModName')==info.get('PackageName')==NAME, 'Unexpected local mod identity')
    number = info.get('Version', '')
    check(isinstance(number,str) and re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+',number), 'Invalid package version')
    return number

def sha(data):
    return hashlib.sha256(data).hexdigest()

def old_release(version, installed):
    name = f'{NAME}-{version}.zip'
    raw = plain_path(DIST/name).read_bytes()
    digest = sha(raw)
    if version=='0.0.1':
        check(digest==INITIAL_SHA, 'Original 0.0.1 archive checksum mismatch')
    else:
        checksums = (DIST/'SHA256SUMS.txt').read_text(encoding='ascii').splitlines()
        check(digest+'  '+name in checksums, f'No trusted checksum for {name}')
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        expected = {LOCAL_DIR+'/'+rel for rel in installed}
        check(len(z.namelist())==len(expected) and set(z.namelist())==expected,
              'Installed package file list differs from the previous release')
        for rel,data in installed.items():
            check(sha(data)==sha(z.read(LOCAL_DIR+'/'+rel)), f'Locally modified file: {rel}')
    return raw

def replace_file(path, data, expected):
    """Prepare a complete file in the same directory, then publish it in one operation."""
    plain_path(path.parent, directory=True)
    fd,name = tempfile.mkstemp(dir=path.parent, prefix='.mcp-', suffix='.tmp')
    tmp = Path(name)
    try:
        with os.fdopen(fd,'wb') as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        check(tmp.read_bytes()==data, f'Write verification failed: {path}')
        if expected is None:
            # Never overwrite a newly appearing file. Windows rename fails if the name exists.
            if os.name=='nt':
                tmp.rename(path)
            else:
                os.link(tmp,path)
        else:
            check(plain_path(path).read_bytes()==expected, f'Concurrent edit: {path}')
            tmp.replace(path)
    finally:
        tmp.unlink(missing_ok=True)

def update_local(root, files):
    """Only change the numeric package. Never write to the active UE4SS installation."""
    check(set(files)==set(FILES), 'Unexpected new package layout')
    dest = workshop_root(root)/LOCAL_DIR
    check(dest.resolve()==dest and dest.is_dir(), 'Expected an existing local numeric package')
    old = snapshot(dest)
    previous, current = version_of(old), version_of(files)
    if old==files:
        print(f'Already current, no files changed: {dest}')
        return
    check(tuple(map(int,previous.split('.')))<tuple(map(int,current.split('.'))),
          'Only a version increase is allowed')
    check(set(old)<=set(files), 'Automatic removal of old files is unsupported')
    archive = old_release(previous,old)
    backup_dir = ROOT/'backups'
    backup_dir.mkdir(exist_ok=True)
    plain_path(backup_dir,directory=True)
    backup = backup_dir/f'{NAME}-{previous}-{sha(archive)[:12]}.zip'
    if not os.path.lexists(backup):
        replace_file(backup,archive,None)
    check(plain_path(backup).read_bytes()==archive, 'Backup checksum mismatch')
    print(f'Verified backup: {backup}')
    check(snapshot(dest)==old, 'Package changed while creating the backup')
    changed = []
    try:
        # New modules first, entry point and version metadata last.
        for rel in sorted(files,key=lambda p:(p=='Info.json',p=='Scripts/main.lua',p in old,p)):
            if old.get(rel)!=files[rel]:
                replace_file(dest/rel,files[rel],old.get(rel))
                changed.append(rel)
        check(snapshot(dest)==files, 'Updated package did not verify')
    except BaseException:
        for rel in reversed(changed):
            path = dest/rel
            try:
                if rel in old:
                    replace_file(path,old[rel],files[rel])
                else:
                    check(plain_path(path).read_bytes()==files[rel], f'Concurrent edit: {path}')
                    path.unlink()
            except (OSError,SystemExit) as err:
                print(f'Rollback failed for {rel}: {err}. Backup: {backup}',file=sys.stderr)
        raise
    print(f'Updated local source {previous} -> {current}: {dest}. Restart the game to load it.')

def record_checksums(release,project):
    manifest = DIST/'SHA256SUMS.txt'
    lines = [release,project]
    seen = {v.split('  ',1)[1] for v in lines}
    if manifest.exists():
        for line in manifest.read_text(encoding='ascii').splitlines():
            digest, _, name = line.partition('  ')
            if (name not in seen and re.fullmatch(r'[a-f0-9]{64}',digest)
                    and re.fullmatch(NAME+r'-[0-9]+\.[0-9]+\.[0-9]+(?:-source)?\.zip',name)
                    and (DIST/name).is_file()):
                seen.add(name)
                lines.append(line)
    manifest.write_text('\n'.join(lines)+'\n',encoding='ascii',newline='\n')

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    mode=parser.add_mutually_exclusive_group()
    mode.add_argument('--stage', type=Path, help='Stage a fresh, disabled package in workshop/content/1623730')
    mode.add_argument('--update-local', type=Path, help='Back up and upgrade a verified local package in workshop/content/1623730')
    args=parser.parse_args()
    from test import LuaRuntime, run
    run([])
    if os.environ.get('MORECLEVERPALS_DARN_SCRIPTS'):
        run(['tests/menu_darnmenu.lua'])
    content, version = read_source()
    DIST.mkdir(exist_ok=True)
    write_tree(DIST / NAME, content)
    cfg = LuaRuntime().execute('local c=dofile("src/Scripts/Config.lua"); return c.encode(c.merge())')
    (DIST / (NAME+'.example.ini')).write_text(cfg,encoding='utf-8',newline='\n')
    prefix = NAME+'-'+version
    check(re.fullmatch(r'[1-9]\d{9}', LOCAL_DIR), 'Local package needs a 10-digit folder ID')
    release=bundle(DIST / (prefix+'.zip'),content,LOCAL_DIR)
    sources=project_files(content)
    project=bundle(DIST / (prefix+'-source.zip'),sources)
    sums = release+'\n'+project+'\n'
    record_checksums(release, project)
    print(sums, end='')
    if args.stage:
        stage_new(args.stage,content)
    elif args.update_local:
        update_local(args.update_local,content)
