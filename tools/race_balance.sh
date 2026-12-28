#!/bin/bash
# tools/race_balance.sh [steps] : every race against the races 1, 5 (or the given steps) places on, from both sides, full headless matches.
# JOBS=5 at a time. Prints the share of matches each race won.
cd "$(dirname "$0")/.."
D="$PWD/.godot/races"; mkdir -p "$D"; rm -f "$D"/*.log; export D
R=(concord syndicate choir tidebound mycel kiln aumer tarrow nhar curate thulen vask)
M=(sunken_orchard slag_terraces choral_canyon mirror_flats fungal_reach tidal_foundry kiteharbour windmill_steppe lantern_deep archive_ring frostworks emberfall)
one() { tools/run.sh 170 --headless --fixed-fps 60 res://main.tscn -- "--auto=$1" "--f=$2,$3" --bots=12 --tickets=80 --spectate --stats --speed=8 --quit=900 > "$D/$1.$2.$3.log" 2>&1; }
export -f one
for s in ${*:-1 5}; do for i in {0..11}; do a=${R[$i]}; b=${R[$(((i + s) % 12))]}; m=${M[$(((i * 5 + s) % 12))]}; echo "$m $a $b"; echo "$m $b $a"; done; done | xargs -P "${JOBS:-5}" -n 3 bash -c 'one "$@"' _
python3 - "$D" <<'PY'
import sys,re,glob,os,collections
w=collections.Counter();n=collections.Counter();m=collections.defaultdict(list);out=0;late=[]
for p in glob.glob(sys.argv[1]+'/*.log'):
    _,a,b,_=os.path.basename(p).split('.'); t=open(p,errors='ignore').read(); s=re.findall(r'tickets=(\d+)/(\d+)',t); out+=t.count('LEFT MAP')
    if 'SUMMARY' not in t or not s: late.append(os.path.basename(p)); continue
    x,y=map(int,s[-1]); n[a]+=1; n[b]+=1; w[a if x>y else b]+=1; m[a].append(x-y); m[b].append(y-x)
for k in sorted(n,key=lambda k:-w[k]/n[k]): print('%-10s %2d of %2d  %3d%%  mean margin %+.0f'%(k,w[k],n[k],100*w[k]/n[k],sum(m[k])/len(m[k])))
print('matches',sum(n.values())//2,' left the map',out,' unfinished',late)
PY
