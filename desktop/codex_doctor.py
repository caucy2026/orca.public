"""Check the Windows Orca System Default account via Codex's local app-server.

Does not enumerate threads, print account details or move credentials.
Explicit --login-system invokes the normal interactive CLI in the default home.
"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import shutil
import threading


def rpc(child, request_id, method, params):
    packet = dict(jsonrpc="2.0", method=method, params=params)
    if request_id is not None:
        packet["id"] = request_id
    child.stdin.write(json.dumps(packet).encode() + b"\n")
    child.stdin.flush()
    if request_id is None:
        return
    for raw in child.stdout:
        reply = json.loads(raw)
        if reply.get("id") == request_id and "method" not in reply:
            return reply["result"]
    raise EOFError


def status(cli, home):
    if not home.is_dir():
        return "missing"
    try:
        with subprocess.Popen(
            [str(cli), "app-server"], cwd=home,
            env=dict(os.environ, CODEX_HOME=str(home)),
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        ) as child:
            timer = threading.Timer(12, child.kill)
            timer.start()
            try:
                rpc(child, 1, "initialize", {"clientInfo": {"name": "OrcaDoctor", "version": "1"}})
                rpc(child, None, "initialized", {})
                result = rpc(child, 2, "account/read", {"refreshToken": False})
                account = result["account"]
                if account is None:
                    return "signed-out"
                return "present" if isinstance(account, dict) and account.get("type") else "unknown"
            finally:
                timer.cancel()
                child.stdin.close()
                try:
                    child.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    child.kill()
    except (EOFError, OSError, ValueError, KeyError, TypeError, AttributeError):
        return "unknown"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", type=Path, required=True, help="Absolute path to the installed official codex.exe")
    parser.add_argument("--login-system", action="store_true", help="Start official login only if System Default is signed out")
    args = parser.parse_args()
    cli = args.cli
    if sys.platform != "win32" or not cli.is_absolute() or cli.name.lower() != "codex.exe" or not cli.is_file():
        parser.error("On Windows, supply the installed codex.exe as an absolute path.")
    # No PATH search or execution of a workspace wrapper.
    check = subprocess.run(
        [os.path.join(os.environ["SystemRoot"], "System32", "WindowsPowerShell", "v1.0", "powershell.exe"),
         "-NoProfile", "-NonInteractive", "-Command",
         "$s=Get-AuthenticodeSignature -LiteralPath $env:ORCA_CHECK_CLI;"
         "if($s.Status -ne 'Valid' -or $s.SignerCertificate.GetNameInfo('SimpleName',$false) -ne 'OpenAI OpCo, LLC'){exit 1}"],
        env=dict(os.environ, ORCA_CHECK_CLI=str(cli)), capture_output=True, timeout=20,
    )
    if check.returncode:
        parser.error("OpenAI Authenticode signature could not be verified.")
    found=shutil.which("codex.exe")
    print("cli-on-current-path:", "yes" if found and Path(found).resolve() == cli.resolve() else "no")
    system = Path.home() / ".codex"
    active = Path(os.environ.get("CODEX_HOME") or system)
    if not active.is_absolute():
        parser.error("Ambiguous relative CODEX_HOME.")
    default = status(cli, system)
    print("system-default:", default, flush=True)
    if active.resolve() != system.resolve():
        print("custom-home:", status(cli, active))
        print("orca-mirror:", status(cli, Path(os.environ["APPDATA"]) / "Orca/codex-runtime-home/home"))
    if args.login_system:
        if default not in ("missing", "signed-out"):
            parser.error("Existing or unknown account state. No login started.")
        result = subprocess.run([str(cli), "login"], cwd=Path.home(), env=dict(os.environ, CODEX_HOME=str(system)))
        if result.returncode:
            return result.returncode
        default = status(cli, system)
        print("system-default after login:", default)
    return 0 if default == "present" else 2


if __name__ == "__main__":
    sys.exit(main())
