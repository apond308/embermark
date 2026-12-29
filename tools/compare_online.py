#!/usr/bin/env python3
"""Compares what the host and a guest saw in tools/test_online.sh. Usage: compare_online.py host.log guest.log [behind seconds]"""
import json, sys, math
def read(p):
    out = []
    for l in open(p, errors="replace"):
        if l.startswith("S ["):
            try: s = json.loads(l[2:])
            except ValueError: continue      # a warning printed in the middle of the line
            if not out or s[0] < out[-1][-1][0] - 3: out.append([])      # the clock starts again with every battle
            out[-1].append(s)
    return out
hs, gs = read(sys.argv[1]), read(sys.argv[2]); behind = float(sys.argv[3]) if len(sys.argv) > 3 else 0.11
ok = True
def check(name, good, text):
    global ok; ok = ok and good; print(("ok    " if good else "WRONG ") + name + ": " + text)
for k in range(max(len(hs), len(gs), 1)):
    h = hs[k] if k < len(hs) else []; g = gs[k] if k < len(gs) else []
    if k: print("battle %d" % (k + 1))
    if not h or not g: print("WRONG nothing to compare: host %d, guest %d samples" % (len(h), len(g))); sys.exit(1)
    times = [s[0] for s in h]
    def near(t):
        i = min(range(len(times)), key=lambda k: abs(times[k] - t)); return h[i] if abs(times[i] - t) < 0.06 else None
    err, own, cars, hp, miss, extra, total, tick, posts, dep = [], [], [], [], 0, 0, 0, 0, 0, 0; n = 0
    for s in g[2:]:
        a = near(s[0] - behind); now = near(s[0])
        if not a or not now: continue
        n += 1; ha = {u[0]: u for u in a[2]}; hn = {u[0]: u for u in now[2]}
        for u in s[2]:
            total += 1
            if u[0] not in ha and u[0] not in hn: extra += 1; continue
            w = ha.get(u[0]) or hn[u[0]]; d = math.dist(u[1:4], w[1:4])
            if u[7] > 1:      # shown on the host a moment late, so look for the nearest point on their way there
                own.append(min([math.dist(u[1:4], k[1:4]) for x in h if -0.1 < x[0] - s[0] < 0.4 for k in x[2] if k[0] == u[0]] or [d]))
            elif not u[6]: err.append(d)
            if u[0] in hn: hp.append(abs(u[4] - hn[u[0]][4]))
        got = {u[0] for u in s[2]}; miss += sum(1 for k in ha if k in hn and k not in got)
        hc = {v[0]: v for v in a[3]}
        for v in s[3]:
            if v[0] in hc: cars.append(math.dist(v[1:4], hc[v[0]][1:4]))
        tick += max(abs(s[1][i] - now[1][i]) for i in (0, 1)) > 2; posts += s[4] != now[4]; dep += abs(len(s[5]) - len(now[5])) > 1
    def q(l, p): l = sorted(l); return l[min(len(l) - 1, int(len(l) * p))] if l else 0
    check("samples", n >= 5, "%d moments compared, %d soldiers" % (n, total))
    check("bots in place", q(err, .95) < 0.6, "half within %.2f m, 95%% within %.2f m, worst %.1f m" % (q(err, .5), q(err, .95), max(err or [0])))
    check("own soldier", q(own, .95) < 1.0, "host sees them pass within %.2f m (half), %.2f m (95%%)" % (q(own, .5), q(own, .95)))
    check("vehicles", q(cars, .95) < 3.0, "half within %.2f m, 95%% within %.2f m of %d" % (q(cars, .5), q(cars, .95), len(cars)))
    check("missing soldiers", miss <= total * 0.02, "%d" % miss); check("ghost soldiers", extra <= total * 0.02, "%d" % extra)
    check("health", q(hp, .9) < 12, "90%% within %d" % q(hp, .9))
    check("reinforcements", tick <= n * 0.05, "%d of %d moments off by more than 2" % (tick, n)); check("posts", posts <= n * 0.1 + 1, "%d moments differ" % posts); check("placed things", dep <= n * 0.1 + 1, "%d moments differ" % dep)
print("SAME" if ok else "DIFFERENT"); sys.exit(0 if ok else 1)
