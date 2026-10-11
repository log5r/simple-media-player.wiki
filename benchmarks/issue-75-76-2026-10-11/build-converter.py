from pathlib import Path
import shlex
import subprocess
import os

root = Path(os.environ['SMP_REPO']).resolve()
out = Path(os.environ['SMP_WORK']).resolve()
out.mkdir(parents=True, exist_ok=True)
dd = Path(os.environ.get('SMP_DERIVED_DATA', str(root / '.build/Issue75DerivedData')))
sdk = subprocess.check_output(['xcrun', '--show-sdk-path'], text=True).strip()
original = root / '.build/SourcePackages/checkouts/SFBAudioEngine/Sources/CSFBAudioEngine/Encoders/SFBMonkeysAudioEncoder.mm'
patched = out / 'SFBMonkeysAudioEncoder.mm'
text = original.read_text()
assert text.count('*pBytesWritten = static_cast<unsigned int>(bytesWritten);') == 1
patched.write_text(text.replace('*pBytesWritten = static_cast<unsigned int>(bytesWritten);',
                               'if (pBytesWritten) *pBytesWritten = static_cast<unsigned int>(bytesWritten);'))
objdir = dd / 'Build/Intermediates.noindex/SFBAudioEngine.build/Release/CSFBAudioEngine-t.build/Objects-normal/arm64'
response = next(objdir.glob('*-common-args.resp'))
subprocess.run(['xcrun', 'clang++', '-isysroot', sdk, '-target', 'arm64-apple-macos12.0',
                '@' + str(response), '-c', str(patched), '-o', str(out/'SFBMonkeysAudioEncoder.o')], check=True)
inputs = (objdir / 'CSFBAudioEngine.LinkFileList').read_text().splitlines()
inputs = [str(out/'SFBMonkeysAudioEncoder.o') if p.endswith('/SFBMonkeysAudioEncoder.o') else p for p in inputs]
subprocess.run(['xcrun', 'ld', '-r', '-arch', 'arm64', '-o', str(out/'CSFBAudioEngine.o'), *inputs], check=True)
includes = root / '.build/SourcePackages/checkouts/SFBAudioEngine/Sources/CSFBAudioEngine/include'
subprocess.run(['xcrun', 'clang', '-fobjc-arc', '-isysroot', sdk, '-I'+str(includes),
                '-c', str(out/'Convert.m'), '-o', str(out/'Convert.o')], check=True)
linklog = Path(os.environ.get('SMP_BUILD_LOG', str(out/'release-build.log'))).read_text().splitlines()
link = next(line.strip() for line in linklog if '/clang ' in line and '-o ' in line and '/SimpleMediaPlayer.app/Contents/MacOS/SimpleMediaPlayer' in line)
command = shlex.split(link)
filelist_index = command.index('-filelist')+1
original_files = Path(command[filelist_index]).read_text().splitlines()
packages = [p for p in original_files if '/Build/Products/Release/' in p]
packages = [str(out/'CSFBAudioEngine.o') if p.endswith('/CSFBAudioEngine.o') else p for p in packages]
(out/'Converter.LinkFileList').write_text('\n'.join([str(out/'Convert.o'), *packages])+'\n')
command[filelist_index] = str(out/'Converter.LinkFileList')
for flag in ['-object_path_lto', '-dependency_info', '-add_ast_path']:
    if flag in command:
        index = command.index(flag)
        del command[index-1:index+3]
command[command.index('-o')+1] = str(out/'converter')
command += ['-Xlinker', '-rpath', '-Xlinker', str(dd/'Build/Products/Release')]
(out/'converter-link-command.txt').write_text(shlex.join(command)+'\n')
subprocess.run(command, check=True)
print('Isolated converter built with NULL-check patch; shared dependency sources unchanged')
