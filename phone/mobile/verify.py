from pathlib import Path
import zipfile, json, hashlib, os,shutil
W=Path(os.environ['W']);O=Path(os.environ['O'])
hap=W/'source/build/ohos/hap/entry-default-unsigned.hap'
def sha(data):return hashlib.sha256(data).hexdigest()
prefix='resources/rawfile/flutter_assets/orca/'
with zipfile.ZipFile(hap) as z:
 assert z.testzip() is None and len(z.namelist())==len(set(z.namelist()))
 info=json.loads(z.read('module.json'))
 app=info['app']
 assert app['bundleName']==json.load(open(O/'AppScope/app.json5'))['app']['bundleName'] and app['versionCode']==5
 assert sorted(x['name'] for x in info['module']['requestPermissions'])==['ohos.permission.INTERNET']
 manifest=json.loads(z.read(prefix+'manifest.json'))
 for a in manifest['assets']:
  data=z.read(prefix+a['path'])
  if a['path']=='index.html':
   assert data.count(b'<script src="/bridge.js"></script>')==1
   data=data.replace(b'<script src="/bridge.js"></script>',b'')
  assert sha(data)==a['sha256']
 assert z.read(prefix+'bridge.js')==(W/'bridge.js').read_bytes()
 for name,digest in json.load(open(Path(os.environ['X'])/'orca749-x5/build/frozen-inputs.json'))['nativeLibrarySha256'].items():
  if name=='liblibrustdesk.so':digest=(O/'mobile/native.sha256').read_text().strip()
  assert sha(z.read('libs/arm64-v8a/'+name))==digest
 print(app['bundleName'],app['versionCode'],len(manifest['routes']),len(manifest['assets']),sha(hap.read_bytes()))
dest=O/'artifacts'/(app['bundleName']+'-1.4.323-5-unsigned.hap')
if not dest.exists():shutil.copyfile(hap,dest)
assert sha(dest.read_bytes())==sha(hap.read_bytes())
