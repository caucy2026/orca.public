"""Read-only integrity check. Does not launch compilers or network clients."""
import argparse, hashlib, json, subprocess
from pathlib import Path

BASE = Path(__file__).resolve().parent
PIN = 'cf95f3c7c41b3c7de977afca5b12646de63aff27'
MOBILE = PIN
TREE = '5d5f8b3f6c28393dd374408b35c009bda52bef2b'
UPSTREAM = '37adfc3635876102bd3a5daba5c2838649613cb1'

def git(root, *args):
    p = subprocess.run(['git', '-C', str(root), *args], capture_output=True)
    if p.returncode:
        raise SystemExit(f'Git object unavailable: {args[-1]}. See BUILD.md for SDK checkout.')
    return p.stdout.decode().strip()

def check(repo):
    if not (repo / '.git').exists():
        raise SystemExit('SDK missing. Run git submodule update --init --filter=blob:none -- sdk/vibekits')
    if git(repo,'rev-parse','HEAD') != PIN or git(repo,'rev-parse','HEAD:apps/orca-sdk') != TREE:
        raise SystemExit('Wrong SDK revision. Restore the pinned submodule without discarding local changes.')
    if git(repo,'rev-parse',MOBILE+':apps/mobile-companion') != '75446ff246884ef46914ea93b15c4dc447453d6c':
        raise SystemExit('Mobile base mismatch')
    git(repo,'cat-file','-e','origin/main:tool/source_prepare_budget.py')
    if git(BASE.parent,'rev-parse','HEAD:upstream') != UPSTREAM:
        raise SystemExit('Orca upstream tree mismatch')
    rows = git(repo,'ls-tree','-r',PIN,'--','apps/orca-sdk').splitlines()
    if len(rows)!=2219:
        raise SystemExit('Incomplete SDK inventory')
    errors=[];total=0; manifest={}
    for row in rows:
        info,name=row.split('\t',1)
        p=repo/name
        if p.is_symlink() or not p.is_file() or p.resolve()!=p:
            errors.append(name);continue
        data=p.read_bytes()
        total+=len(data)
        manifest[name.split('/',2)[2]]=hashlib.sha256(data).hexdigest()
        if hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()!=info.split()[2]:
            errors.append(name)
    if errors:
        raise SystemExit('Missing or changed SDK files: '+', '.join(errors[:12]))
    digest=hashlib.sha256((json.dumps(manifest,sort_keys=True,indent=1)+'\n').encode()).hexdigest()
    if digest!= 'dc1e028b908fad82fdb1b470599f6f26ab076c7eaa1948cdf266c49e4f1682c8':
        raise SystemExit('SDK SHA-256 inventory mismatch')
    docs=git(repo,'ls-tree','-r','--name-only',PIN,'--','apps/orca-server-docs').splitlines()
    if len(docs)!=10 or any(not (repo/doc).is_file() for doc in docs):
        raise SystemExit('Missing hbbv reference documents')
    for path in ('tool/check_build_executor_qualification.py','apps/mobile-companion/tool/prepare_monorepo_app_source.py','apps/mobile-companion/tool/stage_original_frontend.py'):
        if not (repo/path).is_file(): raise SystemExit('Missing '+path)
    for name in ('orca_windows_listener.dart','orca_mobile_channel.dart'):
        path=Path('lib/features/dev_tools/domain')/name
        if (repo/path).read_bytes()!=(BASE.parent/'desktop'/path).read_bytes():
            raise SystemExit('Desktop gateway mismatch: '+name)
    print(f'OK SDK {PIN} | {len(rows)} files | {total} bytes | {digest}')

if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('--repo',type=Path,default=BASE/'vibekits')
    ap.add_argument('--print-ref',action='store_true', help='Output only the locked mobile revision')
    args=ap.parse_args()
    if args.print_ref: print(MOBILE)
    else: check(args.repo.resolve())
