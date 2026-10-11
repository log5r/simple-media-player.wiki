from pathlib import Path
import json, subprocess, sys
root = Path(sys.argv[1] if len(sys.argv)>1 else '/private/tmp/smp-issues-71')
checkout = Path(sys.argv[2] if len(sys.argv)>2 else '/private/tmp/smp-issues-74/after')
derived = Path(sys.argv[3] if len(sys.argv)>3 else '/private/tmp/smp-issues-74/dd-after')
packages = sys.argv[4] if len(sys.argv)>4 else '/Users/judau/dev/github/log5r/simple-media-player/.build/SourcePackages'
results = root/'results';results.mkdir(exist_ok=True)
original = root/'media/real-co64.m4v';target = root/'media/saved-real-co64.m4v'
if target.exists(): raise SystemExit('Refuse to overwrite/reuse previously saved fixture. Start in a fresh root.')
subprocess.run(['cp','-c',str(original),str(target)],check=True)
with (results/'layout-save-before.json').open('w') as out:
 subprocess.run([sys.executable,str(Path(__file__).parent/'inspect_mp4.py'),str(target)],stdout=out,check=True)
harness=(Path(__file__).parent/'Issue71Co64SaveTests.swift').read_text().replace('/private/tmp/smp-issues-71',str(root))
(checkout/'SimpleMediaPlayerTests/Issue71Co64SaveTests.swift').write_text(harness)
common=['-project','SimpleMediaPlayer.xcodeproj','-scheme','SimpleMediaPlayer','-destination','platform=macOS','-configuration','Release','-derivedDataPath',str(derived),'-clonedSourcePackagesDirPath',packages,'-skipPackagePluginValidation','CODE_SIGNING_ALLOWED=NO','ENABLE_TESTABILITY=YES']
commands=[['xcodebuild','build-for-testing']+common,['xcodebuild','test-without-building']+common+['-parallel-testing-enabled','NO','-collect-test-diagnostics','never','-only-testing:SimpleMediaPlayerTests/Issue71Co64SaveTests/saveRealCo64ThroughLibrary()']]
(results/'save-commands.json').write_text(json.dumps(commands,indent=2))
for command,name in zip(commands,['build-save.log','test-save.log']):
 with (results/name).open('w') as out:subprocess.run(command,cwd=checkout,stdout=out,stderr=subprocess.STDOUT,check=True)
assert 'Test run with 1 test in 1 suite passed' in (results/'test-save.log').read_text()
row=json.loads((results/'save-real-co64.json').read_text())
assert row['beforeInode']==row['afterInode'] and row['oldTitle']=='Original co64 fixture'
print(json.dumps(row,indent=2))
