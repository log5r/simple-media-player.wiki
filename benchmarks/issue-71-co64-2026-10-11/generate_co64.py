from pathlib import Path
import json, math, shutil, subprocess, sys
root = Path(sys.argv[1] if len(sys.argv) > 1 else '/private/tmp/smp-issues-71')
(root / 'media').mkdir(parents=True, exist_ok=True)
(root / 'results').mkdir(exist_ok=True)
ffmpeg = sys.argv[2] if len(sys.argv) > 2 else '/opt/homebrew/bin/ffmpeg'
seed = root / 'media' / 'encoded-seed.m4v'
output = root / 'media' / 'real-co64.m4v'
limit = 6 * 1024**3
target = int(4.5 * 1024**3)
if shutil.disk_usage(root).free < 3 * limit:
    raise SystemExit('need at least 18 GiB free space')
if seed.exists() or output.exists():
    raise SystemExit('refusing to overwrite existing fixture')
commands = []
def run(arguments, log):
    commands.append(arguments)
    (root / 'results' / 'generation-commands.json').write_text(json.dumps(commands, indent=2) + '\n')
    with (root / 'results' / log).open('w') as stream:
        subprocess.run(arguments, stdout=stream, stderr=subprocess.STDOUT, check=True)
run([ffmpeg, '-nostdin', '-v', 'warning', '-f', 'lavfi', '-i',
     'testsrc2=size=1280x720:rate=24:duration=12', '-f', 'lavfi', '-i',
     'sine=frequency=880:sample_rate=48000:duration=12', '-vf', 'noise=alls=100:allf=t+u',
     '-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '6', '-pix_fmt', 'yuv420p',
     '-profile:v', 'main', '-level:v', '5.1', '-c:a', 'aac', '-b:a', '192k', '-ac', '2',
     '-shortest', '-metadata', 'title=Original co64 fixture', '-metadata', 'artist=Unchanged artist',
     '-metadata', 'album=Unchanged album', '-metadata', 'comment=Unchanged comment', str(seed)], 'encode-seed.log')
size = seed.stat().st_size
if size > limit // 2:
    raise SystemExit('seed unexpectedly large')
repetitions = math.ceil(target / size)
concat = root / 'media' / 'concat.txt'
quoted = str(seed).replace("'", "'\\''")
concat.write_text(''.join("file '" + quoted + "'\n" for _ in range(repetitions)))
run([ffmpeg, '-nostdin', '-v', 'warning', '-f', 'concat', '-safe', '0', '-i', str(concat),
     '-f', 'lavfi', '-i', f'sine=frequency=880:sample_rate=48000:duration={12 * repetitions}',
     '-map', '0:v:0', '-map', '1:a:0', '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k', '-ac', '2',
     '-t', str(12 * repetitions), '-metadata', 'title=Original co64 fixture',
     '-metadata', 'artist=Unchanged artist', '-metadata', 'album=Unchanged album',
     '-metadata', 'comment=Unchanged comment', str(output)], 'mux-co64.log')
stat = output.stat()
if not 4 * 1024**3 < stat.st_size <= limit:
    raise SystemExit(f'fixture size outside bounds: {stat.st_size}')
if stat.st_blocks * 512 < stat.st_size * .95:
    raise SystemExit('fixture has unexpectedly small physical allocation')
result = {'seedSize': size, 'repetitions': repetitions, 'size': stat.st_size,
          'allocatedBytes': stat.st_blocks * 512, 'sizeLimit': limit}
(root / 'results' / 'generation.json').write_text(json.dumps(result, indent=2) + '\n')
print(json.dumps(result, indent=2))
