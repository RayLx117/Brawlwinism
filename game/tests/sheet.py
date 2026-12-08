"""Tile frames from tests/frames.gd into a contact sheet, cropped around the player and upscaled.
   python3 game/tests/sheet.py /tmp/jab_ out.png [cols=7] [scale=3] [box=x0,y0,x1,y1] [label=jab]
Each tile is numbered with its frame of the move (t = 1 is the first frame after the press)."""
import glob, sys
from PIL import Image, ImageDraw

prefix, out = sys.argv[1], sys.argv[2]
opt = dict(a.split("=", 1) for a in sys.argv[3:])
cols, sc = int(opt.get("cols", 7)), int(opt.get("scale", 3))
x0, y0, x1, y1 = map(int, opt.get("box", "250,380,470,560").split(","))
first = int(opt.get("first", 1))
files = sorted(glob.glob(prefix + "*.png"))
tw, th = (x1 - x0) * sc, (y1 - y0) * sc
rows = (len(files) + cols - 1) // cols
sheet = Image.new("RGB", (cols * tw, rows * th + 40), (243, 236, 221))
d = ImageDraw.Draw(sheet)
d.text((10, 12), opt.get("label", ""), fill=(20, 20, 20))
for i, f in enumerate(files):
    im = Image.open(f).convert("RGB").crop((x0, y0, x1, y1)).resize((tw, th), Image.LANCZOS)
    x, y = (i % cols) * tw, (i // cols) * th + 40
    sheet.paste(im, (x, y))
    d.rectangle((x, y, x + tw - 1, y + th - 1), outline=(150, 140, 120))
    d.text((x + 6, y + 4), "t=%d" % (i + first), fill=(30, 30, 30))
sheet.save(out)
print(out, sheet.size)
