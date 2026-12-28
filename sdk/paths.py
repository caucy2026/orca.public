"""Resolve local paths only in the build output. Never edit the locked SDK."""
import json, os, sys
from pathlib import Path
x=Path(os.environ['X']).resolve()
w=Path(os.environ['W']).resolve()
if w.parent != Path(os.environ['B']).resolve() or w==x or x in w.parents:
    raise SystemExit('Invalid output directory')
if sys.argv[1]=='pad':
    def resolve(v):
        if isinstance(v,dict):return {k:resolve(z) for k,z in v.items()}
        if isinstance(v,list):return [resolve(z) for z in v]
        if isinstance(v,str) and v.startswith('android/files/'):
            p=(x/v).resolve()
            if p.parent!=x/'android/files' or not p.is_file():raise ValueError(v)
            return str(p)
        return v
    with (w/'native-component-input.json').open('x') as f:
        json.dump(resolve(json.loads((x/'android/native-component-input.json').read_text())),f)
elif sys.argv[1]=='ohos':
    lines=['dependency_overrides:']
    for name in ('webview_flutter','webview_flutter_ohos','webview_flutter_platform_interface','webview_flutter_android','webview_flutter_wkwebview'):
        folder=x/'webview/packages/webview_flutter'/name
        if f'name: {name}\n' not in (folder/'pubspec.yaml').read_text():raise ValueError(name)
        lines.append(f'  {name}:\n    path: {json.dumps(str(folder))}')
    with (w/'source/pubspec_overrides.yaml').open('x') as f:f.write('\n'.join(lines)+'\n')
else:raise SystemExit('Expected pad or ohos')
