"""The sword moves sheet for Ray: every sword move (where the fighter stands, where the target stands, the hitbox, the launch,
the frame data). Design only: drawn from tests/sword_design.py (docs/sword-moveset.md), not from the animation.
   godot --headless --path game --script res://tests/sword_shapes.gd -- <shapes.json>
   python3 game/tests/sword_sheet.py <shapes.json> <out dir>        (run from game/)
Writes <out dir>/sword-moves-sheet.png. The combos sheet: tests/sword_combos.py."""
import math, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont
import sword_design as D

import os
_F = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "fonts")
FONT, FONT_I = _F + "/Gelasio.ttf", _F + "/Gelasio-Italic.ttf"
SS = 2   # supersampling
PAPER, INK, WASH, TARGET = (243, 236, 221), (25, 22, 20), (205, 196, 178), (190, 200, 205)
ROLE = {"light": (222, 168, 38), "launch": (226, 112, 34), "kill": (196, 42, 30)}
COUNTER = (70, 110, 170)   # the Riposte's catch window
PHASE = {"startup": (150, 140, 124), "active": None, "recovery": (210, 203, 188)}


def font(size, italic=False):
    return ImageFont.truetype(FONT_I if italic else FONT, int(size * SS))


class Tile:
    """a drawing in game space: scale px per game px, foot = where the attacker's feet are on the image"""
    def __init__(self, w, h, scale, foot):
        self.im = Image.new("RGBA", (int(w * SS), int(h * SS)), PAPER + (255,))
        self.d = ImageDraw.Draw(self.im)
        self.scale, self.foot = scale, foot

    def pt(self, x, y):
        return ((self.foot[0] + x * self.scale) * SS, (self.foot[1] + y * self.scale) * SS)

    def overlay(self, fn):
        lay = Image.new("RGBA", self.im.size, (0, 0, 0, 0))
        fn(ImageDraw.Draw(lay))
        self.im = Image.alpha_composite(self.im, lay)
        self.d = ImageDraw.Draw(self.im)


def ovals(body, ox, oy, mirror):
    out = []
    for e in body["ovals"]:
        mxx, mxy, myx, myy, px, py, cx, cy, rx, ry = e
        poly = []
        for i in range(28):
            t = 2 * math.pi * i / 28
            lx, ly = cx + rx * math.cos(t), cy + ry * math.sin(t)
            wx, wy = px + lx * mxx + ly * myx, py + lx * mxy + ly * myy
            poly.append((ox + (-wx if mirror else wx), oy + wy))
        out.append(poly)
    return out


def draw_body(t, body, ox, oy, mirror, fill, alpha=255):
    """one silhouette: the hurt ovals merged, an ink edge round the outside, the wash inside"""
    mask = Image.new("L", t.im.size, 0)
    md = ImageDraw.Draw(mask)
    for p in ovals(body, ox, oy, mirror):
        md.polygon([t.pt(*q) for q in p], fill=255)
    edge = mask.filter(ImageFilter.MaxFilter(2 * SS + 3))
    if alpha < 255:
        edge = edge.point(lambda v: v * alpha // 255)
        mask = mask.point(lambda v: v * alpha // 255)
    t.im.paste(Image.new("RGBA", t.im.size, INK + (255,)), (0, 0), edge)
    t.im.paste(Image.new("RGBA", t.im.size, fill + (255,)), (0, 0), mask)
    t.d = ImageDraw.Draw(t.im)


def arrow(d, a, b, col, w):
    d.line([a, b], fill=col, width=w)
    ang = math.atan2(b[1] - a[1], b[0] - a[0])
    hl = w * 3.2
    for s in (2.6, -2.6):
        d.line([b, (b[0] + hl * math.cos(ang + s), b[1] + hl * math.sin(ang + s))], fill=col, width=w)


def draw_box(t, box, body, ox, oy, col, label=None, blade=True, alpha=92, flip=False):
    """a hitbox at (ox, oy): the filled shape, its edge, which way the blade goes, and the blade at contact"""
    poly = [t.pt(ox + x, oy + y) for x, y in D.box_poly(box, body)]
    t.overlay(lambda d: d.polygon(poly, fill=col + (alpha,)))
    t.d.line(poly + [poly[0]], fill=col + (255,), width=int(2.2 * SS), joint="curve")
    if box[0] == "arc":
        _, pv, r0, r1, a0, a1 = box
        cx, cy = D.pivot(body, pv)
        angs = [math.radians(a0 + (a1 - a0) * i / 30) for i in range(31)]
        ra = r1 + 10
        path = [t.pt(ox + cx + ra * math.cos(a), oy + cy - ra * math.sin(a)) for a in angs]
        t.d.line(path, fill=INK, width=int(2 * SS), joint="curve")
        arrow(t.d, path[-3], path[-1], INK, int(2 * SS))
        if blade:
            am = math.radians(a0 + (a1 - a0) * 0.5)
            hand = (cx + 40 * math.cos(am), cy - 40 * math.sin(am))
            t.d.line([t.pt(ox + hand[0], oy + hand[1]), t.pt(ox + cx + r1 * math.cos(am), oy + cy - r1 * math.sin(am))],
                     fill=INK, width=int(4 * SS))
    else:
        if box[0] == "line":
            a, b = box[1], box[2]
        else:
            _, c, rx, ry, tilt = box
            tr = math.radians(-tilt)
            a = (c[0] - rx * math.cos(tr), c[1] - rx * math.sin(tr))
            b = (c[0] + rx * math.cos(tr), c[1] + rx * math.sin(tr))
            if flip:   # the cut runs back the other way along the oval
                a, b = b, a
        if blade:
            t.d.line([t.pt(ox + a[0], oy + a[1]), t.pt(ox + b[0], oy + b[1])], fill=INK, width=int(4 * SS))
        ang = math.atan2(b[1] - a[1], b[0] - a[0])
        if label:   # several cuts: each arrow along its own oval, numbered at its end
            arrow(t.d, t.pt(ox + a[0], oy + a[1]), t.pt(ox + b[0], oy + b[1]), INK, int(2 * SS))
            t.d.text(t.pt(ox + b[0] + 13 * math.cos(ang), oy + b[1] + 13 * math.sin(ang)), label, fill=INK, font=font(16),
                     anchor="mm")
        else:
            off = box[3] + 11
            nx, ny = math.sin(ang) * off, -math.cos(ang) * off
            arrow(t.d, t.pt(ox + a[0] + nx, oy + a[1] + ny), t.pt(ox + b[0] + nx, oy + b[1] + ny), INK, int(2 * SS))


def launch_arrow(t, at, kb, pop, col):
    sp = math.hypot(kb, pop)
    if sp <= 0:
        return
    L = 3.4 / math.sqrt(sp)
    e = (at[0] + kb * L, at[1] - pop * L)
    arrow(t.d, t.pt(*at), t.pt(*e), INK, int(4.5 * SS))
    arrow(t.d, t.pt(*at), t.pt(*e), col, int(2.4 * SS))


def wrap(d, text, x, y, w, f, col=INK, lh=17):
    line = ""
    for word in text.split():
        trial = (line + " " + word).strip()
        if d.textlength(trial, font=f) > w * SS and line:
            d.text((x * SS, y * SS), line, fill=col, font=f)
            y += lh
            line = word
        else:
            line = trial
    d.text((x * SS, y * SS), line, fill=col, font=f)
    return y + lh


def frame_bar(d, x, y, w, mv, scale=70.0):
    px = w / scale
    cx = x
    for ph in ("startup", "active", "recovery"):
        n = mv[ph]
        col = PHASE[ph] or (COUNTER if "catch" in mv else ROLE[mv["role"]])
        d.rectangle([cx * SS, y * SS, (cx + n * px) * SS, (y + 9) * SS], fill=col, outline=INK, width=SS)
        cx += n * px
    d.text(((cx + 6) * SS, (y - 3) * SS), "%d f" % (mv["startup"] + mv["active"] + mv["recovery"]), fill=INK, font=font(12))


# ---------------------------------------------------------------- the moves sheet
TW, TH = 440, 500
SCALE = 1.25
# where each tile puts the attacker's feet, and the target ([dx, dy] from the attacker's feet, its pose)
LAYOUT = {
    "n1": (120, 318, [108, 0, "stand"]), "n2": (100, 318, [140, 0, "stand"]), "side": (100, 318, [140, 0, "stand"]),
    "up": (150, 362, [76, -92, "air"]), "riposte": (130, 318, [104, 0, "stand"]), "dash": (120, 318, [112, 0, "stand"]),
    "slide": (150, 318, [100, 0, "stand"]), "nair": (120, 318, [94, 0, "air"]), "sair": (110, 318, [120, -4, "air"]),
    "uair": (205, 402, [14, -126, "air"]), "dair": (150, 270, [88, 66, "air"]),
}


def move_tile(shapes, mid):
    mv = D.MOVES[mid]
    body = shapes[mv["pose"]]
    air = mv["pose"] == "air"
    fx, fy, (tx, ty, tpose) = LAYOUT[mid]
    t = Tile(TW, TH, SCALE, (fx, fy))
    d = t.d
    if not air:
        gy = t.pt(0, 0)[1]
        d.line([(10 * SS, gy), ((TW - 10) * SS, gy)], fill=INK, width=int(3 * SS))
        for i in range(14):
            x = 18 + i * 30
            d.line([(x * SS, gy + 4 * SS), ((x - 10) * SS, gy + 14 * SS)], fill=INK, width=SS)
    draw_body(t, shapes[tpose], tx, ty, True, TARGET)
    if mv.get("lunge") or mv.get("drift"):
        L = mv.get("lunge", 40)
        a0, a1 = t.pt(-L, -100 if air else 6), t.pt(-6, -100 if air else 6)
        t.d.line([a0, a1], fill=INK, width=SS)
        arrow(t.d, a0, a1, INK, SS)
    draw_body(t, body, 0, 0, False, WASH)
    if mv.get("held"):   # where the sword rides before the move (the slide: at the hip, as if sheathed)
        (h0, h1) = mv["held"]
        p0, p1 = t.pt(*h0), t.pt(*h1)
        for k in range(10):
            if k % 2 == 0:
                a = (p0[0] + (p1[0] - p0[0]) * k / 10, p0[1] + (p1[1] - p0[1]) * k / 10)
                b = (p0[0] + (p1[0] - p0[0]) * (k + 1) / 10, p0[1] + (p1[1] - p0[1]) * (k + 1) / 10)
                t.d.line([a, b], fill=INK, width=int(3 * SS))
        t.d.text(t.pt(h1[0] - 6, h1[1] - 34), "at the hip while sliding", fill=INK, font=font(11, True))
    col = ROLE[mv["role"]]
    hs = D.hits(mv)
    cut = None
    if "catch" in mv:   # the Riposte: their jab stopped in the catch window, then the cut back
        cut = D.MOVES["riposte_cut"]
        cz = [t.pt(x, y) for x, y in D.box_poly(mv["catch_box"], body)]
        t.overlay(lambda dd: dd.polygon(cz, fill=COUNTER + (70,)))
        t.d.line(cz + [cz[0]], fill=COUNTER + (255,), width=int(2.2 * SS))
        jab = [t.pt(x, y) for x, y in D.box_poly(["line", [tx - 34, -62], [40, -62], 7], body)]
        t.overlay(lambda dd: dd.polygon(jab, fill=(150, 150, 150, 110)))
        t.d.line(jab + [jab[0]], fill=(110, 110, 110, 255), width=int(1.5 * SS))
        xc = t.pt(40, -62)
        for s1, s2 in ((1, 1), (1, -1)):
            t.d.line([(xc[0] - 8 * SS * s1, xc[1] - 8 * SS * s2), (xc[0] + 8 * SS * s1, xc[1] + 8 * SS * s2)], fill=COUNTER,
                     width=int(3 * SS))
        t.d.text(t.pt(44, -112), "their jab: stopped", fill=(90, 90, 90), font=font(11, True), anchor="mm")
        hs = D.hits(cut)
    for i, h in enumerate(hs):
        draw_box(t, h["box"], body, 0, 0, col, label=str(i + 1) if len(hs) > 1 else None,
                 blade=len(hs) == 1)
    last = hs[-1]
    launch_arrow(t, (tx, ty - 45), last["kb"], last["pop"], col)
    d = t.d
    if mid not in ("uair", "dair", "up"):
        gy = t.pt(0, 0)[1] + 28 * SS if not air else t.pt(0, 0)[1] + 30 * SS
        g0, g1 = t.pt(0, 0)[0], t.pt(tx, 0)[0]
        d.line([(g0, gy), (g1, gy)], fill=INK, width=SS)
        for gx in (g0, g1):
            d.line([(gx, gy - 5 * SS), (gx, gy + 5 * SS)], fill=INK, width=SS)
        d.text(((g0 + g1) / 2, gy + 3 * SS), "%d px" % tx, fill=INK, font=font(12, True), anchor="ma")
    d.rectangle([0, 0, TW * SS, 62 * SS], fill=PAPER)
    d.text((16 * SS, 10 * SS), mv["name"], fill=INK, font=font(24))
    d.text(((TW - 16) * SS, 14 * SS), mv["tag"], fill=col, font=font(14), anchor="ra")
    d.text((16 * SS, 40 * SS), mv["input"], fill=INK, font=font(14, True))
    fy0 = TH - 104
    d.rectangle([0, fy0 * SS, TW * SS, TH * SS], fill=PAPER)
    d.line([(16 * SS, fy0 * SS), ((TW - 16) * SS, fy0 * SS)], fill=WASH, width=SS)
    frame_bar(d, 16, fy0 + 12, 330, mv)
    dmg = "+".join("%g" % h["dmg"] for h in hs)
    if cut:
        d.text((16 * SS, (fy0 + 28) * SS), "stance %d  ·  catch window %d  ·  whiff recovery %d" %
               (mv["startup"], mv["active"], mv["recovery"]), fill=INK, font=font(12))
        d.text((16 * SS, (fy0 + 44) * SS), "cut: startup %d · active %d · recovery %d   dmg %s%%   they're held %d f" %
               (cut["startup"], cut["active"], cut["recovery"], dmg, cut["stagger"]), fill=INK, font=font(12))
        wrap(d, mv["note"], 16, fy0 + 62, TW - 32, font(11, True), lh=15)
    else:
        d.text((16 * SS, (fy0 + 28) * SS), "startup %d  ·  active %d  ·  recovery %d      dmg %s%%   kb %d / pop %d" %
               (mv["startup"], mv["active"], mv["recovery"], dmg, last["kb"], last["pop"]), fill=INK, font=font(12))
        wrap(d, mv["note"], 16, fy0 + 50, TW - 32, font(12, True))
    d.rectangle([0, 0, TW * SS - 1, TH * SS - 1], outline=INK, width=int(2 * SS))
    return t.im


def legend_tile():
    im = Image.new("RGBA", (TW * SS, TH * SS), PAPER + (255,))
    d = ImageDraw.Draw(im)
    y = 20
    d.text((20 * SS, y * SS), "How to read it", fill=INK, font=font(24))
    y += 46
    for col, txt in [(WASH, "you (the real hurt shapes)"), (TARGET, "the target, where the hit lands"),
                     (ROLE["light"], "light hitbox: a string swing, combos"),
                     (ROLE["launch"], "launcher / medium: sets up a follow-up"),
                     (ROLE["kill"], "KO: a kill blow, telegraphed, parryable"),
                     (COUNTER, "Riposte's catch window: a hit here is stopped")]:
        d.rectangle([20 * SS, y * SS, 44 * SS, (y + 16) * SS], fill=col, outline=INK, width=SS)
        d.text((56 * SS, (y - 1) * SS), txt, fill=INK, font=font(14))
        y += 28
    y += 6
    for txt in ["Ink arrow beside a hitbox: which way the blade travels. Thick line: the blade at contact.",
                "Full reach, hand to tip; each swing covers a narrower angle than v1.",
                "Arrow from the target: its launch at 0% (KOs grow with damage).",
                "Thin arrow under you: the lunge or drift into the hit.",
                "px: the spacing it lands at, centre to centre (fist jab: 82)."]:
        y = wrap(d, txt, 20, y, TW - 40, font(13, True)) + 8
    d.text((20 * SS, y * SS), "Sword: the all-rounder", fill=INK, font=font(18))
    y += 28
    wrap(d, "Medium speed, damage and reach. 3 KOs (side, up air, down air), on different inputs than the fists' KOs, and a counter (down). "
            "Two swings on Attack (a wide cone, then a long thin stab), then you pick the next move with a direction.",
         20, y, TW - 40, font(13))
    d.rectangle([0, 0, TW * SS - 1, TH * SS - 1], outline=INK, width=int(2 * SS))
    return im


def moves_sheet(shapes, out_dir):
    tiles = [legend_tile()] + [move_tile(shapes, m) for m in D.ORDER]
    cols = 4
    rows = (len(tiles) + cols - 1) // cols
    head = 92
    W, H = cols * TW + (cols + 1) * 14, head + rows * (TH + 14)
    im = Image.new("RGBA", (W * SS, H * SS), PAPER + (255,))
    d = ImageDraw.Draw(im)
    d.text((14 * SS, 14 * SS), "Sword moves  v2", fill=INK, font=font(40))
    d.text((14 * SS, 64 * SS), "Design sheet (not animated yet). Same reach as v1, narrower swings: each covers less angle.",
           fill=INK, font=font(15, True))
    for i, tile in enumerate(tiles):
        im.paste(tile, ((14 + (i % cols) * (TW + 14)) * SS, (head + (i // cols) * (TH + 14)) * SS))
    im.convert("RGB").resize((W, H), Image.LANCZOS).save(out_dir + "/sword-moves-sheet.png")


if __name__ == "__main__":
    moves_sheet(D.load_shapes(sys.argv[1]), sys.argv[2])
