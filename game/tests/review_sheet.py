"""The critic's packet from a tests/review.gd capture: a frame sheet, a spacing trace and a clip.
   python3 game/tests/review_sheet.py <out prefix> [title=jab] [from=0] [to=-1] [every=1] [cols=8] [scale=2] [gif=1] [tag=_x]
Writes <prefix>_sheet.png (each tile: the frame, the attacker's move frame and phase; HIT on a hit frame),
<prefix>_trace.png (the gap between the fighters, the target's height, phases, hitstun and hits on a time line) and
<prefix>.gif (real speed) + <prefix>_slow.gif (quarter speed) for Ray."""
import glob, json, subprocess, sys
from PIL import Image, ImageDraw

prefix = sys.argv[1]
opt = dict(a.split("=", 1) for a in sys.argv[2:])
log = json.load(open(prefix + ".json"))["frames"]
first, last = int(opt.get("from", 0)), int(opt.get("to", -1))
if last < 0:
    last = len(log) - 1
every, cols, sc = int(opt.get("every", 1)), int(opt.get("cols", 8)), int(opt.get("scale", 2))
title = opt.get("title", prefix.split("/")[-1])
out = prefix + opt.get("tag", "")   # several sheets from one capture: tag=_jab, tag=_fin ...

PAPER = (243, 236, 221)
INK = (25, 22, 20)
PHASE = {"startup": (214, 160, 40), "active": (200, 40, 30), "recovery": (120, 120, 130), "": (190, 184, 170)}

# crop: both fighters over the whole range, with room above for raised limbs and launches
span = log[first:last + 1]
xs = [f[k]["sx"] for f in span for k in ("a", "b")]
ys = [f[k]["sy"] for f in span for k in ("a", "b")]
x0, x1 = int(min(xs)) - 90, int(max(xs)) + 90
y0, y1 = int(min(ys)) - 150, int(max(ys)) + 30
x0, y0 = max(0, x0), max(0, y0)
x1, y1 = min(1280, x1), min(720, y1)
tw, th = (x1 - x0) * sc, (y1 - y0) * sc


def label(f):
    a = f["a"]
    s = "f%d" % f["i"]
    if a["st"] == "attack":
        s += "  %s t=%d %s" % (a["move"], a["mt"], a["phase"])
    else:
        s += "  " + a["st"]
    return s


# ---- the sheet
idx = list(range(first, last + 1, every))
rows = (len(idx) + cols - 1) // cols
sheet = Image.new("RGB", (cols * tw, rows * (th + 22) + 36), PAPER)
d = ImageDraw.Draw(sheet)
d.text((10, 10), "%s   (frames %d-%d, every %d; amber startup, red active, grey recovery)" % (title, first, last, every), fill=INK)
for n, i in enumerate(idx):
    f = log[i]
    im = Image.open("%s_%03d.png" % (prefix, f["i"])).convert("RGB").crop((x0, y0, x1, y1)).resize((tw, th), Image.LANCZOS)
    x, y = (n % cols) * tw, (n // cols) * (th + 22) + 36
    sheet.paste(im, (x, y + 22))
    col = PHASE[f["a"]["phase"]] if f["a"]["st"] == "attack" else PHASE[""]
    d.rectangle((x, y, x + tw - 1, y + 21), fill=col)
    d.text((x + 5, y + 5), label(f), fill=(255, 255, 255) if f["a"]["phase"] in ("active", "recovery") else INK)
    if f["events"]:
        d.text((x + tw - 34, y + 26), "HIT", fill=(200, 30, 20))
        d.rectangle((x + 1, y + 22, x + tw - 2, y + 22 + th - 2), outline=(200, 30, 20), width=3)
    d.rectangle((x, y, x + tw - 1, y + 22 + th - 1), outline=(150, 140, 120))
sheet.save(out + "_sheet.png")

# ---- the trace: one column per frame
W, PX = 1200, 0
n = last - first + 1
cw = max(4, min(14, W // n))
W = cw * n + 120
H = 380
tr = Image.new("RGB", (W, H), PAPER)
d = ImageDraw.Draw(tr)
L = 100
d.text((10, 8), title + ": spacing and timing per frame", fill=INK)
gaps = [abs(f["b"]["x"] - f["a"]["x"]) for f in span]
hts = [f["a"]["y"] - f["b"]["y"] for f in span]   # target's height off the attacker's floor (screen y down)
gmax = max(160.0, max(gaps) + 10)
top, bot = 40, 220


def gy(v):
    return bot - (v / gmax) * (bot - top)


for g in range(0, int(gmax) + 1, 20):
    d.line((L, gy(g), L + cw * n, gy(g)), fill=(222, 214, 196))
    d.text((L - 40, gy(g) - 6), "%dpx" % g, fill=(110, 100, 90))
d.text((10, top), "gap", fill=(30, 60, 160))
d.text((10, top + 14), "height", fill=(30, 130, 60))
pts = [(L + cw * k + cw / 2, gy(v)) for k, v in enumerate(gaps)]
d.line(pts, fill=(30, 60, 160), width=2)
pts = [(L + cw * k + cw / 2, gy(max(0.0, v))) for k, v in enumerate(hts)]
d.line(pts, fill=(30, 130, 60), width=1)
# rows: attacker phase, target state, hits, inputs
rows_y = {"attacker": 236, "target": 262, "hits": 288, "input": 314}
for name, yy in rows_y.items():
    d.text((10, yy + 2), name, fill=INK)
for k, f in enumerate(span):
    x = L + cw * k
    a, b = f["a"], f["b"]
    d.rectangle((x, rows_y["attacker"], x + cw - 1, rows_y["attacker"] + 18), fill=PHASE[a["phase"]] if a["st"] == "attack" else PHASE[""])
    tcol = {"hitstun": (180, 70, 160), "ragdoll": (60, 20, 60), "free": (190, 184, 170)}.get(b["st"], (150, 150, 110))
    d.rectangle((x, rows_y["target"], x + cw - 1, rows_y["target"] + 18), fill=tcol)
    if f["events"]:
        d.rectangle((x, rows_y["hits"], x + cw - 1, rows_y["hits"] + 18), fill=(200, 30, 20))
        d.line((x + cw / 2, top, x + cw / 2, bot), fill=(200, 30, 20))
    if f["input"]:
        d.rectangle((x, rows_y["input"], x + cw - 1, rows_y["input"] + 18), fill=INK)
    if f["i"] % 10 == 0:
        d.text((x, rows_y["input"] + 24), str(f["i"]), fill=(110, 100, 90))
moves = []
for k, f in enumerate(span):
    if f["a"]["st"] == "attack" and f["a"]["mt"] == 0 or (k == 0 and f["a"]["st"] == "attack"):
        moves.append((k, f["a"]["move"]))
for k, m in moves:
    d.text((L + cw * k + 2, rows_y["attacker"] - 13), m, fill=INK)
d.text((10, H - 20), "target row: purple hitstun, dark ragdoll, grey free.  frame numbers under the input row.", fill=(110, 100, 90))
tr.save(out + "_trace.png")

# ---- the clips (whole frames cropped the same way), real speed and quarter speed
if opt.get("gif", "1") != "0":
    crop = "crop=%d:%d:%d:%d" % (x1 - x0, y1 - y0, x0, y0)
    for name, rate, fps in (("", 60, 30), ("_slow", 15, 15)):
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(rate), "-start_number", str(first),
            "-i", prefix + "_%03d.png", "-frames:v", str(n), "-vf",
            crop + ",fps=%d,scale=iw*1.5:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=96[p];[b][p]paletteuse" % fps,
            out + name + ".gif"], check=True)
print(out + "_sheet.png", sheet.size, out + "_trace.png", (W, H))
