"""Жинхэнэ ENet сүлжээгээр (localhost) 2 Godot процесс тоглуулж, хоёр талын checksum-ыг харьцуулна.

python3 tools/net_two_process.py [seed] [frames]
"""
import os
import re
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
seed = sys.argv[1] if len(sys.argv) > 1 else "99"
frames = sys.argv[2] if len(sys.argv) > 2 else "900"
port = "17777"
cmd = lambda role: ["godot", "--headless", "--path", ROOT, "-s", "tests/net_process.gd", "--", role, seed, frames, port]
host = subprocess.Popen(cmd("host"), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
time.sleep(1.0)
join = subprocess.Popen(cmd("join"), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
outs = [host.communicate(timeout=600)[0], join.communicate(timeout=600)[0]]
checks = []
for o in outs:
    r = re.search(r"^RESULT .*$", o, re.M)
    print(r[0] if r else "NO RESULT:\n" + o[-1500:])
    checks.append(dict((int(a), int(b)) for a, b in re.findall(r"^CHECK (\d+) (-?\d+)$", o, re.M)))
common = sorted(set(checks[0]) & set(checks[1]))
bad = [n for n in common if checks[0][n] != checks[1][n]]
print(f"compared {len(common)} checksums, mismatches: {bad[:10]}")
sys.exit(1 if bad or len(common) < 5 else 0)
