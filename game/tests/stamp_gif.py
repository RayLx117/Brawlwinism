"""Turn tests/stamp_gif.gd's frames into one slow-motion GIF per vanish style.
python3 tests/stamp_gif.py <frames prefix> <out dir>"""
import glob, sys
from PIL import Image

pre, out = sys.argv[1], sys.argv[2]
for mode in ["shrink", "hollow", "dry", "scatter"]:
    files = sorted(glob.glob(f"{pre}_{mode}_*.png"))
    frames = [Image.open(f).convert("RGB").resize((900, 360), Image.LANCZOS).quantize(64) for f in files]
    frames[0].save(f"{out}/stamp-{mode}.gif", save_all=True, append_images=frames[1:], duration=33, loop=0, disposal=1)
    print(mode, len(frames))
