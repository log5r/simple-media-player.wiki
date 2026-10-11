from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess,sys
root=Path(sys.argv[1] if len(sys.argv)>1 else '/private/tmp/smp-issues-74')
(root/'songs').mkdir(parents=True,exist_ok=True)
def generate(index):
 existing=list((root/'songs').glob(f'song{index:03d}.*'))
 if existing:return
 subprocess.run(['zsh',str(Path(__file__).with_name('gen-one.sh')),str(index),str(root/'songs')],check=True)
with ThreadPoolExecutor(max_workers=4) as pool:
 list(pool.map(generate,range(500)))
print('Generated 500 files')
