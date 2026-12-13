"""One-time macOS provisioning. Never write private material to disk or argv."""
import base64
import hashlib
import json
import os
from pathlib import Path
import subprocess
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import padding, rsa

REPO = "aranaformae/pasfoto-werkplek-manager"
SECRET = "PWM_RELEASE_PRIVATE_KEY"
PUBLIC = Path(__file__).resolve().parents[1] / "release-public-key.xml"


def field(name, value, width):
    data = base64.b64encode(value.to_bytes(width, "big"))
    return b"<%b>%b</%b>" % (name, data, name)


def gh(*args, data=None):
    env = dict(os.environ, GH_HOST="github.com", GH_PROMPT_DISABLED="1")
    env.pop("GH_DEBUG", None)
    result = subprocess.run(["gh", *args], input=data, capture_output=True, env=env)
    if result.returncode:
        raise SystemExit("GitHub-opdracht mislukt. Controleer secret en publieke sleutel voor een nieuwe poging.")
    return result.stdout.strip()


def check():
    if PUBLIC.exists() or gh("api", "user", "--jq", ".login") != b"aranaformae":
        raise SystemExit("Sleutel bestaat of verkeerd account.")
    files = json.loads(gh("api", f"repos/{REPO}/contents?ref=main"))
    secrets = gh("secret", "list", "--repo", REPO, "--json", "name")
    if any(f["name"] == PUBLIC.name for f in files) or any(
        s["name"].upper() == SECRET for s in json.loads(secrets)
    ):
        raise SystemExit("Bestaande sleutel gevonden. Geen wijzigingen.")


def main():
    check()
    if input("Eenmalig RSA-3072 maken zonder lokale back-up? Typ JA: ") != "JA":
        return
    check()
    key = rsa.generate_private_key(public_exponent=65537, key_size=3072)
    k = key.private_numbers()
    p = k.public_numbers
    prefix = b"<RSAKeyValue>" + field(b"Modulus", p.n, 384) + field(b"Exponent", p.e, 3)
    end = b"</RSAKeyValue>"
    public = prefix + end
    private = prefix + b"".join(field(n, v, 192) for n, v in [
        (b"P", k.p), (b"Q", k.q), (b"DP", k.dmp1), (b"DQ", k.dmq1),
        (b"InverseQ", k.iqmp)]) + field(b"D", k.d, 384) + end
    sig = key.sign(public, padding.PKCS1v15(), hashes.SHA256())
    p.public_key().verify(sig, public, padding.PKCS1v15(), hashes.SHA256())
    check()
    with PUBLIC.open("xb") as out:
        out.write(public)
        out.flush()
        os.fsync(out.fileno())
    gh("secret", "set", SECRET, "--repo", REPO, data=private)
    print("Publieke XML SHA256", hashlib.sha256(public).hexdigest())


if __name__ == "__main__":
    main()
