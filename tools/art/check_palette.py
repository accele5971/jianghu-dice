#!/usr/bin/env python3
"""檢查 PNG 只用主調色盤（assets/palette/main48.json）的顏色；完全透明像素不計。
用法：python3 tools/art/check_palette.py [檔案或資料夾 ...]（預設 assets/）"""
import json, sys, os, warnings
warnings.filterwarnings("ignore", category=DeprecationWarning)
from PIL import Image
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
pal = json.load(open(os.path.join(ROOT, "assets/palette/main48.json")))
ALLOWED = {tuple(int(c[i:i+2], 16) for i in (1, 3, 5)) for r in pal["ramps"].values() for c in r}
def files(args):
    for a in args or [os.path.join(ROOT, "assets")]:
        if os.path.isdir(a):
            for d, _, fs in os.walk(a):
                for f in fs:
                    if f.endswith(".png") and "palette" not in d: yield os.path.join(d, f)
        else: yield a
bad = 0
for f in files(sys.argv[1:]):
    im = Image.open(f).convert("RGBA")
    extra = {}; semi = 0
    for (r, g, b, a) in im.getdata():
        if a == 0: continue
        if a != 255: semi += 1
        if (r, g, b) not in ALLOWED: extra[(r, g, b)] = extra.get((r, g, b), 0) + 1
    if extra or semi:
        bad += 1
        print(f"FAIL {os.path.relpath(f, ROOT)}: {len(extra)} 個色盤外顏色, {semi} 個半透明像素",
              ["#%02x%02x%02x" % c for c in list(extra)[:5]])
print("palette check:", "OK" if not bad else f"{bad} files failed")
sys.exit(1 if bad else 0)
