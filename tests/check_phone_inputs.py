"""Non-build regression check for the Orca mobile overlay, Python 3.12+.

Uses a private temporary copy of six inputs from the SDK submodule. No package
installation, application launch, signing or production connection.
"""
import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
SDK = ROOT / 'sdk/vibekits'
PHONE = ROOT / 'phone'
CACHE = Path(os.environ['B']).resolve(strict=True)
if CACHE.name != "kemi-build-cache":
    raise SystemExit("Set B to your existing kemi-build-cache folder")


def git(*args):
    return subprocess.check_output(["git", "-C", SDK, *args])


def check():
    subprocess.run([sys.executable, "-B", ROOT / "sdk/check.py"], check=True)
    pin = subprocess.check_output([sys.executable, "-B", ROOT / "sdk/check.py", "--print-ref"], text=True).strip()
    if git("rev-parse", "HEAD:apps/mobile-companion") != git("rev-parse", pin+":apps/mobile-companion"):
        raise SystemExit("Mobile overlay still targets an older SDK")
    prefix = pin + ":apps/mobile-companion/"
    with TemporaryDirectory(dir=CACHE, prefix="orca-phone-inputs-") as tmp:
        root = Path(tmp)
        env = dict(os.environ, W=tmp, B=str(CACHE), X=str(SDK / "apps/orca-sdk"))
        for relative in (
            'pubspec.yaml', 'lib/diagnostics/mobile_flight_recorder.dart',
            'lib/main.dart', 'lib/personal_account/mobile_app_session.dart',
            'lib/personal_account/personal_companion_session.dart',
            'lib/peer/generated/original_mobile_peer_client.dart',
        ):
            target = root / 'source' / relative
            target.parent.mkdir(exist_ok=True, parents=True)
            target.write_bytes(git("show", prefix + relative))
        for platform in ('ohos', 'pad'):
            subprocess.run([sys.executable, "-B", ROOT / 'sdk/paths.py', platform], env=env, check=True)
        manifest=json.loads((root / 'native-component-input.json').read_text())
        path=Path(manifest['canonicalComponent'])
        if not path.is_file() or not path.is_relative_to(env['X']):
            raise SystemExit("PAD path is not local to this SDK")
        subprocess.run([sys.executable, "-B", PHONE / 'mobile/route.py'], env=env, check=True)
        print("Mobile input preparation OK", pin)


if __name__ == "__main__":
    check()
