"""Stage the independent iOS app without modifying VibeKits."""
import os
from pathlib import Path
o=Path(os.environ['O'])
exec((o/'mobile/stage.py').read_text().split('for a in [')[0])
edit('lib/account/installed_app_info.dart','com.newlinksz.vibekits.ios',bundle)
edit('lib/diagnostics/mobile_flight_recorder.dart','0.1.0+753','1.4.323+5')
edit('ios/Runner/Info.plist','vibekits(手机版)','Orca')
project=p/'ios/Runner.xcodeproj/project.pbxproj'
s=project.read_text()
assert s.count('com.newlinksz.vibekits.ios')==6
project.write_text(s.replace('com.newlinksz.vibekits.ios',bundle))
exec((o/'mobile/route.py').read_text())
