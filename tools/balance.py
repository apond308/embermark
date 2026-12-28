#!/usr/bin/env python3
"""Reads the output of tools/balance.sh and prints win rates by faction, side and map, and kills per death by class."""
import json, sys
from collections import defaultdict
rows = [json.loads(l) for f in sys.argv[1:] for l in open(f)]
W = defaultdict(lambda: [0, 0]); S = [0, 0]; M = defaultdict(lambda: [0, 0, 0, 0, 0, 0, 0]); K = defaultdict(lambda: [0, 0]); G = defaultdict(int)
early = [0, 0]; half = [0, 0]; margin = defaultdict(list); fk = defaultdict(lambda: [0, 0]); P = defaultdict(lambda: [0, 0])
for r in rows:
    w = r["winner"]; m = M[r["map"]]
    m[2] += r["caps"][0]; m[3] += r["caps"][1]; m[4] += r["leads"]; m[5] += len(r["stuck"]); m[6] += r["out"]
    for c, (k, d) in r["classes"].items(): K[c][0] += k; K[c][1] += d
    for g, n in r["weapons"].items(): G[g or "left map"] += n
    for t in 0, 1: fk[r["f"][t]][0] += r["kills"][t]; fk[r["f"][t]][1] += r["kills"][1 - t]
    if w < 0: print("unfinished:", r["map"], r["f"], r["tickets"]); continue
    m[w] += 1; S[w] += 1; W[r["f"][w]][0] += 1; W[r["f"][1 - w]][1] += 1
    P[r["f"][w] + ">" + r["f"][1 - w]][0] += 1
    for t in 0, 1: margin[r["f"][t]].append(r["tickets"][t] - r["tickets"][1 - t])
    if r["early"] in (0, 1): early[r["early"] != w] += 1
    if r.get("half") in (0, 1): half[r["half"] != w] += 1
print(f"{len(rows)} matches; side A won {S[0]}, side B won {S[1]}; early leader won {early[0]}, lost {early[1]}; mean time {sum(r['time'] for r in rows)/max(1,len(rows)):.0f} s; mean lead changes {sum(r['leads'] for r in rows)/max(1,len(rows)):.2f}\nleader at half tickets won {half[0]}, lost {half[1]}; captures after 45 s per match {sum(r.get('late',0) for r in rows)/max(1,len(rows)):.1f}, neutralised {sum(r.get('neutral',0) for r in rows)/max(1,len(rows)):.1f}")
do = defaultdict(int)
for r in rows:
    for k, n in r.get('doing', {}).items(): do[k] += n
if do: print('  time spent: ' + '  '.join(f'{k} {100*n/sum(do.values()):.0f}%' for k, n in sorted(do.items(), key=lambda x: -x[1])[:22]))
sg = [sum(r.get('siege',[0]*4)[i] for r in rows) for i in range(4)]
if sg[0]: print(f"owned posts: enemy in the ring {100*sg[1]/sg[0]:.0f}% of the time, contested {100*sg[2]/sg[0]:.0f}%, being pushed {100*sg[3]/sg[0]:.0f}%")
for f, (a, b) in sorted(W.items()): print(f"  {f:10} {a:3}-{b:<3} mean margin {sum(margin[f])/len(margin[f]):+6.1f}  kills/deaths {fk[f][0]/max(1,fk[f][1]):.2f}")
print("  pairs  " + "  ".join(f"{k}:{v[0]}" for k, v in sorted(P.items())))
print("  map              winA winB capsA capsB leads stuck out")
for k, v in M.items(): print("  %-16s %4d %4d %5d %5d %5d %5d %3d" % (k, *v))
print("  class k/d: " + "  ".join(f"{c}={k/max(1,d):.2f}({d})" for c, (k, d) in sorted(K.items())))
print("  weapons: " + "  ".join(f"{g}:{n}" for g, n in sorted(G.items(), key=lambda x: -x[1])))
for r in rows:
    if r["stuck"]: print("  stuck", r["map"], r["stuck"][:4])
