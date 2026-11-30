#!/usr/bin/env python3
import csv,math,sys,json
from pathlib import Path
label=sys.argv[1] if len(sys.argv)>1 else 'lv'
rows=[]
for gpu in (0,1):
 ref_path=Path(f'diffeqgpu/reference/final-states-gpu{gpu}.csv')
 ref=list(csv.DictReader(ref_path.open()))
 assert len(ref)==4096
 for mode in ('adaptive','fixed'):
  path=Path(f'diffeqgpu/results/{label}-gpu{gpu}-{mode}.csv');actual=list(csv.DictReader(path.open()))
  assert len(actual)==len(ref),(path,len(actual))
  errors=[];relative=[];failures=0;exact=True
  for a,b in zip(actual,ref):
   assert a.keys()==b.keys()
   for key in ('trajectory','alpha','beta','gamma','delta'):assert a[key]==b[key],(path,key,a[key],b[key])
   for key in ('prey','predator'):
    x,y=float(a[key]),float(b[key]);assert math.isfinite(x) and math.isfinite(y)
    error=abs(x-y);errors.append(error);relative.append(error/max(abs(y),1e-30))
    if error>3e-4+3e-4*abs(y):failures+=1
    exact=exact and a[key]==b[key]
  rows.append({'gpu':gpu,'mode':mode,'trajectories':len(actual),'atol':3e-4,'rtol':3e-4,'max_abs_error':max(errors),'max_relative_error':max(relative),'failed_components':failures,'exact_endpoint_text':exact,'reference':str(ref_path),'actual':str(path)})
  if mode == 'adaptive':
   assert path.read_bytes() == ref_path.read_bytes(), (path, 'adaptive CSV must be byte-identical')
  else:
   assert max(errors) <= 3e-4, (path, 'fixed absolute error exceeds 3e-4', max(errors))
with Path(f'diffeqgpu/{label}-comparison.csv').open('w') as f:
 w=csv.DictWriter(f,fieldnames=rows[0].keys(),lineterminator="\n");w.writeheader();w.writerows(rows)
print(json.dumps(rows,indent=2))
assert all(r['failed_components']==0 for r in rows)
