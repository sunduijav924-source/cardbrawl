"""tests/run_sim.gd-ийг олон процесс дээр зэрэг ажиллуулж Roguelike-ийн шат бүрийн ялах хувийг нэгтгэнэ.

python3 tools/run_parallel.py <процесс бүрийн run> <процессын тоо> <seed> <тоглогч AI-ын чадвар>
Жишээ: python3 tools/run_parallel.py 5 12 1 1.0
"""
import ast
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
n, procs, base, skill = int(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
cmd = lambda s: ["godot", "--headless", "--fixed-fps", "60", "--path", ROOT, "-s", "tests/run_sim.gd", "--", str(n), str(s), skill]
ps = [subprocess.Popen(cmd(base + i), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True) for i in range(procs)]
outs = [p.communicate(timeout=3000)[0] for p in ps]
att = [0] * 6
win = [0] * 6
cleared = total = 0
names = []
for o in outs:
    m = re.search(r"^RAW (\[.*?\]) (\[.*?\]) (\d+) (\d+)", o, re.M)
    if not m:
        print("failed:", o[-300:])
        continue
    a, w = ast.literal_eval(m[1]), ast.literal_eval(m[2])
    att = [x + y for x, y in zip(att, a)]
    win = [x + y for x, y in zip(win, w)]
    cleared += int(m[3])
    total += int(m[4])
    if not names:
        names = re.findall(r"^Шат \d+ (.+?)\s+AI", o, re.M)
print(f"skill={skill} runs={total}")
for i in range(6):
    print(f"  шат {i + 1} {names[i] if i < len(names) else '':20s} оролдлого {att[i]:4d}  ялсан {100 * win[i] / max(att[i], 1):5.1f}%")
print(f"  run бүхэлд нь дуусгасан: {cleared}/{total} ({100 * cleared / max(total, 1):.1f}%)")
