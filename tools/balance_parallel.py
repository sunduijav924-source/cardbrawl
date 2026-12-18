"""tests/balance_sim.gd-ийг олон процесс дээр зэрэг ажиллуулж үр дүнг нэгтгэнэ.

python3 tools/balance_parallel.py <процесс бүрийн тулаан> <процессын тоо> <seed> <зардлын үржвэр> [онцгой хөзрийн магадлал]
Жишээ: python3 tools/balance_parallel.py 100 12 1 1.0   (1200 тулаан)
"""
import subprocess, sys, re, collections, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
n, procs, base, scale = int(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
special = sys.argv[5] if len(sys.argv) > 5 else "0"
cmd = lambda s: ["godot","--headless","--fixed-fps","60","--path",ROOT,"-s","tests/balance_sim.gd","--",str(n),str(s),scale,special]
ps = [subprocess.Popen(cmd(base+i), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True) for i in range(procs)]
outs = [p.communicate()[0] for p in ps]
W=[0,0]; fh=[0,0]; lo=[0,0]; bal=[0,0]; sp=[0,0]; cards=collections.defaultdict(lambda:[0,0]); cost={}
dur=[]
for o in outs:
    m=re.search(r"P1 хожсон: (\d+).*P2 хожсон: (\d+)",o); W[0]+=int(m[1]); W[1]+=int(m[2])
    m=re.search(r"Эхний цохилт.*\((\d+)/(\d+)\)",o); fh[0]+=int(m[1]); fh[1]+=int(m[2])
    m=re.search(r"БАГА тал хожсон.*\((\d+)/(\d+)\)",o); lo[0]+=int(m[1]); lo[1]+=int(m[2])
    m=re.search(r"дундаж хугацаа: (\d+)",o); dur.append(int(m[1]))
    m=re.search(r"Тусгай нүүдлийн damage: [\d.]+% \((\d+) / (\d+)\)",o)
    if m: sp[0]+=int(m[1]); sp[1]+=int(m[2])
    m=re.search(r"Жинлүүр: (\d+) удаа.*хожсон: ([\d.]+)%",o)
    if m: bal[0]+=int(m[1]); bal[1]+=int(m[1])*float(m[2])/100
    for m in re.finditer(r"^  (\w+)\s+cost\s+(\d+)\s+(\d+)\s+([\d.]+)%",o,re.M):
        c=cards[m[1]]; g=int(m[3]); c[0]+=g; c[1]+=round(g*float(m[4])/100); cost[m[1]]=m[2]
tot=W[0]+W[1]
print(f"scale={scale} matches={tot}  P1 {100*W[0]/tot:.1f}%  avg dur {sum(dur)/len(dur):.0f}s")
deaths=collections.Counter()
for o in outs:
    m=re.search(r'чиглэл: \{ "доош": (\d+), "хажуу": (\d+), "дээш": (\d+)',o)
    if m: deaths.update({"доош":int(m[1]),"хажуу":int(m[2]),"дээш":int(m[3])})
med=[int(m[1]) for m in (re.search(r"медиан (\d+)",o) for o in outs) if m]
print(f"death median % per proc {med}   directions {dict(deaths)}")
print(f"special move share of damage {100*sp[0]/max(sp[1],1):.1f}%")
print(f"balance rewards {bal[0]}  winner of reward wins match {100*bal[1]/max(bal[0],1):.1f}%")
print(f"first hit wins {100*fh[0]/fh[1]:.1f}%   lower start dmg wins {100*lo[0]/lo[1]:.1f}%")
for k,v in sorted(cards.items(), key=lambda kv:-kv[1][1]/kv[1][0]):
    print(f"  {k:10s} cost {cost[k]:>2s}  {v[0]:5d}  {100*v[1]/v[0]:.1f}%")
