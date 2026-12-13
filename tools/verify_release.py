"""Verify downloaded release assets and append the independently pinned public XML."""
from base64 import b64decode
from hashlib import sha256
from pathlib import Path
import json
import shutil
import sys
import xml.etree.ElementTree as ET
from zipfile import ZipFile
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import padding, rsa

ROOT = Path(__file__).resolve().parents[1]
PIN = "dff5b64676381c574550a8044a82c1826aaacd435db7b8c145a5d4bbc1600b5a"
KEY = "UpdatePublicKey.xml"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def verify(folder):
    public = (ROOT / "release-public-key.xml").read_bytes()
    require(sha256(public).hexdigest() == PIN and (folder / KEY).read_bytes() == public,
            "Public key mismatch")
    xml = ET.fromstring(public)

    def number(tag):
        return int.from_bytes(b64decode(xml.findtext(tag), validate=True), "big")

    key = rsa.RSAPublicNumbers(number("Exponent"), number("Modulus")).public_key()
    require(key.key_size == 3072, "RSA size")
    manifest = (folder / "manifest.json").read_bytes()
    key.verify((folder / "manifest.sig").read_bytes(), manifest, padding.PKCS1v15(), hashes.SHA256())
    version = json.loads((ROOT / "src/version.json").read_bytes())["version"]
    archive = folder / f"PasfotoWerkplek-{version}.zip"
    digest = sha256(archive.read_bytes()).hexdigest()
    require(json.loads(manifest) == dict(schema=1, repository="aranaformae/pasfoto-werkplek-manager",
            version=version, file=archive.name, bytes=archive.stat().st_size, sha256=digest),
            "Manifest or ZIP mismatch")
    names = (ROOT / "tools/package-files.txt").read_text().splitlines()
    with ZipFile(archive) as z:
        require(sorted(z.namelist()) == sorted(names) and not z.testzip(), "ZIP contents")
        for name in names:
            # Checkout can convert text line endings on Windows.
            source = (ROOT / "src" / name).read_bytes()
            require(z.read(name).replace(b"\r\n", b"\n") == source.replace(b"\r\n", b"\n"), name)
    print("RSA-3072 OK, release SHA256", digest)
    target = folder / f"{archive.stem}-installatie.zip"
    with target.open("xb") as out, archive.open("rb") as src:
        shutil.copyfileobj(src, out)
    with ZipFile(target, "a") as z:
        z.writestr(KEY, public)
    with ZipFile(archive) as old, ZipFile(target) as new:
        require(new.namelist() == old.namelist() + [KEY] and new.read(KEY) == public
                and all(new.read(n) == old.read(n) for n in names), "Installer mismatch")
    checksum = sha256(target.read_bytes()).hexdigest()
    with target.with_suffix(".zip.sha256").open("x") as out:
        out.write(f"{checksum}  {target.name}\n")
    print(target.resolve(), checksum)


if __name__ == "__main__":
    verify(Path(sys.argv[1]))
