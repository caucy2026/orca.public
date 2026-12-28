import os,subprocess as sp,secrets
w=os.environ['W']
os.environ['TEST_NONCE']=secrets.token_hex(24)
p=sp.Popen([os.environ['B']+'/shared/flutter-sdk/bin/cache/dart-sdk/bin/dart',w+'/loop/test.dart'],stdin=sp.PIPE,stdout=sp.PIPE,text=True)
try:
 os.environ['TEST_PORT']=str(int(p.stdout.readline()))
 sp.run(['node','mobile/probe.cjs'],check=True,timeout=24)
finally:p.terminate();p.wait(timeout=5)
