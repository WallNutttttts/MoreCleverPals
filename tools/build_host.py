"""Build the optional Windows x64 host helper without embedding any machine settings."""
from importlib import metadata
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"
VERSION = json.loads((ROOT / "src/Info.json").read_bytes())["Version"]
NAME = "MoreCleverPalsHost"


def build():
    if sys.platform != "win32":
        raise SystemExit("Build the host helper on Windows.")
    DIST.mkdir(exist_ok=True)
    subprocess.run([sys.executable, "-B", "tests/host_test.py"], cwd=ROOT, check=True)
    with tempfile.TemporaryDirectory(prefix="mcp-package-") as scratch:
        subprocess.run([sys.executable, "-m", "PyInstaller", "--noconfirm", "--onefile",
                        "--windowed", "--noupx", "--log-level", "WARN", "--name", NAME,
                        "--distpath", str(DIST), "--workpath", scratch, "--specpath", scratch,
                        "--icon", str(ROOT/"src/thumbnail.png"),
                        "--add-data", str(ROOT/"src/thumbnail.png") + ";.",
                        str(ROOT / "host" / (NAME + ".py"))], cwd=ROOT, check=True)
    binary = DIST / (NAME + ".exe")
    subprocess.run([binary, "--self-test"], check=True, timeout=45)
    target = DIST / f"{NAME}-{VERSION}-win-x64.zip"
    python = Path(sys.base_prefix)
    with zipfile.ZipFile(target, "w", compression=zipfile.ZIP_DEFLATED) as out:
        out.write(binary, binary.name)
        out.write(ROOT/"LICENSE", "LICENSE.txt")
        out.write(ROOT/"docs/invite.md", "README.md")
        out.write(python/"LICENSE.txt", "licenses/python.txt")
        for name in ("cryptography", "cffi", "pyinstaller"):
            for item in metadata.files(name):
                if ".dist-info/licenses/" in item.as_posix():
                    out.write(item.locate(), "licenses/" + name + "-" + item.name)
        for item in (python/"tcl").glob("*/license.terms"):
            out.write(item, "licenses/" + item.parent.name + ".txt")
    with zipfile.ZipFile(target) as check:
        if check.testzip():
            raise SystemExit("Helper archive check failed.")
    print("Host self-test passed.", target)


if __name__ == "__main__":
    build()
