#!/usr/bin/env python3
import os,subprocess,time,json,sys
from pathlib import Path
binary=Path(sys.argv[1]).resolve();label=sys.argv[2] if len(sys.argv)>2 else 'lv'
Path('diffeqgpu/results').mkdir(exist_ok=True)
Path('diffeqgpu/logs').mkdir(exist_ok=True)
results=[]
for gpu in (0,1):
 for mode in ('adaptive','fixed'):
  csv=Path(f'diffeqgpu/results/{label}-gpu{gpu}-{mode}.csv').resolve()
  log=Path(f'diffeqgpu/logs/{label}-gpu{gpu}-{mode}.log')
  env=os.environ.copy();env['CUDA_VISIBLE_DEVICES']=str(gpu)
  start=time.monotonic()
  with log.open('w') as f:
   f.write(f'CUDA_VISIBLE_DEVICES={gpu}\nmode={mode}\n');f.flush()
   r=subprocess.run(['timeout','600',str(binary),'0',str(csv),mode],env=env,stdout=f,stderr=subprocess.STDOUT)
   elapsed=time.monotonic()-start
   f.write(f'exit_status={r.returncode}\nelapsed_seconds={elapsed:.6f}\n')
  row={'gpu':gpu,'mode':mode,'exit_status':r.returncode,'elapsed_seconds':elapsed,'csv':str(csv.relative_to(Path.cwd())),'log':str(log)}
  results.append(row);print(json.dumps(row),flush=True)
Path(f'diffeqgpu/logs/{label}-gpu-results.json').write_text(json.dumps(results,indent=2)+'\n')
assert all(r['exit_status']==0 for r in results)
