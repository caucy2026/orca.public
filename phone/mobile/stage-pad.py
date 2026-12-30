from pathlib import Path
import os,sys,hashlib,json,shutil
w=Path(os.environ['W']);o=Path(os.environ['O'])
p=w/'source'
sys.path.insert(0,str(p/'tool'))
from mobile_native_component_inputs import stage_native_components,verify_native_cluster
m=Path(os.environ['VK_PAD_NATIVE_MANIFEST'])
report=stage_native_components(p,m)
verify_native_cluster(p/'android/app/src/main/jniLibs/arm64-v8a/librustdesk.so',Path(os.environ['VK_CLUSTER_DEFINES']))
(w/'native.json').write_text(json.dumps(report))
from stage import edit, bundle, p
edit('android/app/build.gradle.kts','applicationId = "com.newlinksz.vibekits.android"','applicationId = "com.newlinksz.orca"')
edit('android/app/src/main/AndroidManifest.xml','android:label="vibekits(手机版)"','android:label="Orca"')
edit('lib/account/installed_app_info.dart','com.newlinksz.vibekits.android','com.newlinksz.orca')
exec((o/'mobile/route.py').read_text())
