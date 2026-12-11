"""The sword design sheets for Ray: every sword move (where the fighter stands, where the target stands, the hitbox's sweep,
the launch, the frame data) and the combo routes they should make. Design only: drawn from the plan in docs/sword-moveset.md,
not from the animation.
   godot --headless --path game --script res://tests/sword_shapes.gd -- <shapes.json>
   python3 game/tests/sword_sheet.py <shapes.json> <out dir>
Writes <out dir>/sword-moves-sheet.png and <out dir>/sword-combos-sheet.png."""
import json, math, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

shapes = json.load(open(sys.argv[1]))
out_dir = sys.argv[2]
FONT = "fonts/Gelasio.ttf"
FONT_I = "fonts/Gelasio-Italic.ttf"
SS = 2   # supersampling

PAPER = (243, 236, 221)
INK = (25, 22, 20)
WASH = (205, 196, 178)
TARGET = (190, 200, 205)
ROLE = {   # hitbox colours: light (yellow, like the game's light hitboxes), launcher / medium (orange), kill (red)
    "light": (222, 168, 38), "launch": (226, 112, 34), "kill": (196, 42, 30),
}
PHASE = {"startup": (150, 140, 124), "active": None, "recovery": (210, 203, 188)}


def font(size, italic=False):
    return ImageFont.truetype(FONT_I if italic else FONT, size * SS)


# ---------------------------------------------------------------- the moves (docs/sword-moveset.md has the why)
# pose: the attacker's body (stand / crouch / air); target: where the dummy is ([dx, dy] from the attacker's feet, px) and its
# body; box: the hitbox, in the attacker's frame (x forward, y up): ["arc", pivot, r_in, r_out, from_deg, to_deg] swept from
# -> to (0 = forward, 90 = up), or ["line", p0, p1, r]; sword: the blade at contact [from_deg, ...] drawn from the pivot.
# kb / pop: the launch (px/s at 0%), drawn as an arrow from the target. Timing in frames (60 a second).
MOVES = [
    {"id": "n1", "name": "Draw Cut", "input": "Attack", "role": "light", "tag": "LIGHT  1st swing",
     "pose": "stand", "target": [110, 0, "stand"], "box": ["arc", "sh", 46, 146, 62, -22],
     "startup": 15, "active": 4, "recovery": 22, "dmg": 4, "kb": 110, "pop": 0, "gap": 110,
     "note": "One hand, a quick forward cut down from the shoulder. Holds them in front of you for the next swing."},
    {"id": "n2", "name": "Return Cut", "input": "Attack again", "role": "light", "tag": "LIGHT  2nd swing",
     "pose": "stand", "target": [112, 0, "stand"], "box": ["arc", "sh", 46, 146, -42, 48],
     "startup": 16, "active": 4, "recovery": 24, "dmg": 4.5, "kb": 140, "pop": 0, "gap": 112,
     "note": "The backhand coming back up the other way. Ends the auto string: now it's on you to pick the next move."},
    {"id": "side", "name": "Lunge Thrust", "input": "Side + Attack", "role": "kill", "tag": "KO  sideways",
     "pose": "stand", "target": [130, 0, "stand"], "box": ["line", [34, -58], [176, -60], 8],
     "lunge": 46, "startup": 26, "active": 4, "recovery": 38, "dmg": 7, "kb": 540, "pop": 200, "gap": 130,
     "note": "Drawn back to the hip, a long step, both hands drive the point straight through. Longest reach in the kit, thin."},
    {"id": "up", "name": "Rising Moon", "input": "Up + Attack", "role": "launch", "tag": "LAUNCHER  anti-air",
     "pose": "stand", "target": [86, -78, "air"], "box": ["arc", "sh", 44, 140, -32, 122],
     "startup": 18, "active": 6, "recovery": 26, "dmg": 5, "kb": 60, "pop": 760, "gap": 96,
     "note": "From low in front, up over the head to just behind. Pops them above you: jump after them (jc on hit)."},
    {"id": "down", "name": "Shin Cutter", "input": "Down + Attack (crouched)", "role": "launch", "tag": "LAUNCHER  low",
     "pose": "crouch", "target": [116, 0, "stand"], "box": ["line", [26, -14], [152, -12], 11], "sweep": True,
     "startup": 15, "active": 5, "recovery": 24, "dmg": 4.5, "kb": 130, "pop": 400, "gap": 116,
     "note": "Stays low: the blade skims along the floor into the shins. Trips them into a low hop for a jump follow-up."},
    {"id": "dash", "name": "Passing Slash", "input": "Attack in / out of a dash", "role": "light", "tag": "LIGHT  dash in",
     "pose": "stand", "target": [120, 0, "stand"], "box": ["arc", "sh", 48, 148, 34, -26],
     "lunge": 70, "startup": 11, "active": 5, "recovery": 26, "dmg": 4, "kb": 130, "pop": 0, "gap": 120,
     "note": "The dash's speed carries into a long flat cut. Counts as the 1st swing: Return Cut chains off it."},
    {"id": "slide", "name": "Slide Upcut", "input": "Attack while sliding", "role": "launch", "tag": "LAUNCHER  out of a slide",
     "pose": "crouch", "target": [104, 0, "stand"], "box": ["arc", "sh", 38, 140, -12, 72],
     "lunge": 40, "startup": 9, "active": 6, "recovery": 24, "dmg": 4.5, "kb": 160, "pop": 720, "gap": 104,
     "note": "Laid back on the slide, the blade flicks up off the floor and lifts them. The slide carries on under them."},
    {"id": "nair", "name": "Crescent", "input": "Attack in the air", "role": "light", "tag": "LIGHT  both sides",
     "pose": "air", "target": [96, -6, "air"], "behind": True, "box": ["arc", "chest", 36, 128, 205, -35],
     "startup": 11, "active": 8, "recovery": 18, "dmg": 4, "kb": 160, "pop": 320, "gap": 96, "two_sided": True,
     "note": "From behind you, over the head and down in front: hits behind, above and in front. The air starter."},
    {"id": "sair", "name": "Sky Draw", "input": "Side + Attack in the air", "role": "launch", "tag": "MEDIUM  carry",
     "pose": "air", "target": [118, -4, "air"], "box": ["arc", "sh", 48, 146, 38, -34],
     "lunge": 40, "startup": 13, "active": 5, "recovery": 20, "dmg": 5, "kb": 280, "pop": 260, "gap": 118,
     "note": "A long flat slash with a small drift forward. Not a KO (the fists' flying kick is): it carries them along."},
    {"id": "uair", "name": "Zenith", "input": "Up + Attack in the air", "role": "kill", "tag": "KO  upward",
     "pose": "air", "target": [14, -126, "air"], "box": ["line", [8, -92], [15, -208], 9],
     "startup": 16, "active": 5, "recovery": 24, "dmg": 6.5, "kb": 60, "pop": 820, "gap": 150,
     "note": "Both hands, the point driven straight up over the head. Narrow: you have to be right under them."},
    {"id": "dair", "name": "Falling Cleave", "input": "Down + Attack in the air", "role": "kill", "tag": "KO  down and away",
     "pose": "air", "target": [92, 70, "air"], "box": ["arc", "sh", 46, 130, 52, -74],
     "startup": 20, "active": 6, "recovery": 22, "dmg": 6, "kb": 420, "pop": -380, "gap": 92,
     "note": "A hang, then an overhead chop down in front as you drop. Sends them down and away: off the edge it kills; on the floor it floors them."},
]


# ---------------------------------------------------------------- drawing helpers (tile space, y down)
class Tile:
    def __init__(self, w, h, scale, foot):
        self.im = Image.new("RGBA", (w * SS, h * SS), PAPER + (255,))
        self.d = ImageDraw.Draw(self.im)
        self.scale, self.foot = scale, foot

    def pt(self, x, y):   # attacker space (px, y down) -> image
        return ((self.foot[0] + x * self.scale) * SS, (self.foot[1] + y * self.scale) * SS)

    def overlay(self, fn):
        lay = Image.new("RGBA", self.im.size, (0, 0, 0, 0))
        fn(ImageDraw.Draw(lay))
        self.im = Image.alpha_composite(self.im, lay)
        self.d = ImageDraw.Draw(self.im)


def ovals(body, ox, oy, mirror):
    """each hurt oval as a polygon in attacker space"""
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


def draw_body(t, body, ox, oy, mirror, fill):
    """one silhouette: the ovals merged, an ink edge round the outside, the wash inside"""
    mask = Image.new("L", t.im.size, 0)
    md = ImageDraw.Draw(mask)
    for p in ovals(body, ox, oy, mirror):
        md.polygon([t.pt(*q) for q in p], fill=255)
    edge = mask.filter(ImageFilter.MaxFilter(2 * SS + 3))
    t.im.paste(Image.new("RGBA", t.im.size, INK + (255,)), (0, 0), edge)
    t.im.paste(Image.new("RGBA", t.im.size, fill + (255,)), (0, 0), mask)
    t.d = ImageDraw.Draw(t.im)


def pivot(body, which):
    sx, sy = body["shoulder"]
    if which == "chest":
        return sx - 2, sy + 10
    return sx, sy


def arrow(d, a, b, col, w):
    d.line([a, b], fill=col, width=w)
    ang = math.atan2(b[1] - a[1], b[0] - a[0])
    hl = w * 3.2
    for s in (2.6, -2.6):
        d.line([b, (b[0] + hl * math.cos(ang + s), b[1] + hl * math.sin(ang + s))], fill=col, width=w)


def draw_box(t, mv, body, oy):
    col = ROLE[mv["role"]]
    box = mv["box"]
    if box[0] == "arc":
        _, pv, r0, r1, a0, a1 = box
        cx, cy = pivot(body, pv)
        cy += oy
        n = 40
        angs = [math.radians(a0 + (a1 - a0) * i / n) for i in range(n + 1)]
        outer = [(cx + r1 * math.cos(a), cy - r1 * math.sin(a)) for a in angs]
        inner = [(cx + r0 * math.cos(a), cy - r0 * math.sin(a)) for a in reversed(angs)]
        poly = [t.pt(*q) for q in outer + inner]
        t.overlay(lambda d: d.polygon(poly, fill=col + (92,)))
        t.d.line(poly + [poly[0]], fill=col + (255,), width=int(2.2 * SS), joint="curve")
        # the swing's direction: an ink arc just outside, arrowhead at the end
        ra = r1 + 12
        path = [t.pt(cx + ra * math.cos(a), cy - ra * math.sin(a)) for a in angs]
        t.d.line(path, fill=INK, width=int(2 * SS), joint="curve")
        arrow(t.d, path[-3], path[-1], INK, int(2 * SS))
        # the blade at contact: halfway through the sweep, hand to tip
        am = math.radians(a0 + (a1 - a0) * 0.5)
        t.d.line([t.pt(cx + 40 * math.cos(am), cy - 40 * math.sin(am)), t.pt(cx + r1 * math.cos(am), cy - r1 * math.sin(am))],
                 fill=INK, width=int(4 * SS))
        t.d.line([t.pt(cx + 34 * math.cos(am), cy - 34 * math.sin(am)), t.pt(cx + 48 * math.cos(am), cy - 48 * math.sin(am))],
                 fill=INK, width=int(9 * SS))
    else:
        _, p0, p1, r = box
        a, b = (p0[0], p0[1] + oy), (p1[0], p1[1] + oy)
        ang = math.atan2(b[1] - a[1], b[0] - a[0])
        nx, ny = -math.sin(ang) * r, math.cos(ang) * r
        poly = [t.pt(a[0] + nx, a[1] + ny), t.pt(b[0] + nx, b[1] + ny), t.pt(b[0] - nx, b[1] - ny), t.pt(a[0] - nx, a[1] - ny)]
        t.overlay(lambda d: d.polygon(poly, fill=col + (92,)))
        t.d.line(poly + [poly[0]], fill=col + (255,), width=int(2.2 * SS))
        t.d.line([t.pt(*a), t.pt(*b)], fill=INK, width=int(4 * SS))
        oa = (a[0] - nx / r * (r + 12), a[1] - ny / r * (r + 12))
        ob = (b[0] - nx / r * (r + 12), b[1] - ny / r * (r + 12))
        arrow(t.d, t.pt(*oa), t.pt(*ob), INK, int(2 * SS))
        guard = (a[0] + (b[0] - a[0]) * 0.1, a[1] + (b[1] - a[1]) * 0.1)
        t.d.line([t.pt(*a), t.pt(*guard)], fill=INK, width=int(9 * SS))


def frame_bar(d, x, y, w, mv):
    total = mv["startup"] + mv["active"] + mv["recovery"]
    px = w / 70.0   # 70 frames across, so every bar is on one scale
    cx = x
    for ph in ("startup", "active", "recovery"):
        n = mv[ph]
        col = PHASE[ph] or ROLE[mv["role"]]
        d.rectangle([cx * SS, y * SS, (cx + n * px) * SS, (y + 9) * SS], fill=col, outline=INK, width=SS)
        cx += n * px
    d.text(((cx + 6) * SS, (y - 3) * SS), "%d f" % total, fill=INK, font=font(12))


# ---------------------------------------------------------------- the moves sheet
TW, TH = 440, 500
SCALE = 1.25


def move_tile(mv):
    body = shapes[mv["pose"]]
    air = mv["pose"] == "air"
    foot_y = {"uair": 402, "dair": 270, "up": 340, "nair": 336}.get(mv["id"], 318)
    t = Tile(TW, TH, SCALE, (120 if not mv.get("two_sided") else 205, foot_y))
    d = t.d
    # floor (not for aerials, unless the dummy stands on it)
    oy = 0.0
    if air:
        oy = 0.0
    else:
        fy = t.pt(0, 0)[1]
        d.line([(10 * SS, fy), ((TW - 10) * SS, fy)], fill=INK, width=int(3 * SS))
        for i in range(14):   # a little hatching under the floor
            x = 18 + i * 30
            d.line([(x * SS, fy + 4 * SS), ((x - 10) * SS, fy + 14 * SS)], fill=INK, width=SS)
    # the target
    tx, ty, tpose = mv["target"]
    tb = shapes[tpose]
    draw_body(t, tb, tx, ty, True, TARGET)
    if mv.get("behind"):
        draw_body(t, tb, -tx + 6, ty, False, TARGET)
    # the attacker, then the hitbox over both
    if mv.get("lunge"):   # where the lunge / drift starts: a ghost line back along the floor
        a0, a1 = t.pt(-mv["lunge"], -100 if air else 6), t.pt(-6, -100 if air else 6)
        d.line([a0, a1], fill=INK, width=SS)
        arrow(d, a0, a1, INK, SS)
    draw_body(t, body, 0, 0, False, WASH)
    draw_box(t, mv, body, oy)
    d = t.d
    # the launch from the target's middle
    kb, pop = mv["kb"], mv["pop"]
    if kb or pop:
        mid = (tx, ty - 45)
        sp = math.hypot(kb, pop)
        L = 3.4 / math.sqrt(sp)
        ex, ey = mid[0] + kb * L, mid[1] - pop * L
        col = ROLE[mv["role"]]
        arrow(d, t.pt(*mid), t.pt(ex, ey), INK, int(4.5 * SS))
        arrow(d, t.pt(*mid), t.pt(ex, ey), col, int(2.4 * SS))
        if mv.get("two_sided"):
            m2 = (-tx + 6, ty - 45)
            arrow(d, t.pt(*m2), t.pt(m2[0] - kb * L, m2[1] - pop * L), INK, int(4.5 * SS))
            arrow(d, t.pt(*m2), t.pt(m2[0] - kb * L, m2[1] - pop * L), col, int(2.4 * SS))
    # gap ruler (centre to centre)
    if mv["id"] not in ("uair", "dair"):
        gy = t.pt(0, 0)[1] + 28 * SS if not air else t.pt(0, 0)[1] + 30 * SS
        g0, g1 = t.pt(0, 0)[0], t.pt(mv["gap"], 0)[0]
        d.line([(g0, gy), (g1, gy)], fill=INK, width=SS)
        for gx in (g0, g1):
            d.line([(gx, gy - 5 * SS), (gx, gy + 5 * SS)], fill=INK, width=SS)
        d.text(((g0 + g1) / 2, gy + 3 * SS), "%d px" % mv["gap"], fill=INK, font=font(12, True), anchor="ma")
    # the header
    col = ROLE[mv["role"]]
    d.rectangle([0, 0, TW * SS, 62 * SS], fill=PAPER)
    d.text((16 * SS, 10 * SS), mv["name"], fill=INK, font=font(24))
    d.text(((TW - 16) * SS, 14 * SS), mv["tag"], fill=col, font=font(14), anchor="ra")
    d.text((16 * SS, 40 * SS), mv["input"], fill=INK, font=font(14, True))
    # the footer: frames, numbers, note
    fy = TH - 104
    d.rectangle([0, fy * SS, TW * SS, TH * SS], fill=PAPER)
    d.line([(16 * SS, fy * SS), ((TW - 16) * SS, fy * SS)], fill=WASH, width=SS)
    frame_bar(d, 16, fy + 12, 330, mv)
    d.text((16 * SS, (fy + 28) * SS), "startup %d  ·  active %d  ·  recovery %d      dmg %s%%   kb %d / pop %d" %
           (mv["startup"], mv["active"], mv["recovery"], ("%g" % mv["dmg"]), mv["kb"], mv["pop"]), fill=INK, font=font(12))
    wrap(d, mv["note"], 16, fy + 50, TW - 32, font(12, True))
    d.rectangle([0, 0, TW * SS - 1, TH * SS - 1], outline=INK, width=int(2 * SS))
    return t.im


def wrap(d, text, x, y, w, f):
    line = ""
    for word in text.split():
        trial = (line + " " + word).strip()
        if d.textlength(trial, font=f) > w * SS and line:
            d.text((x * SS, y * SS), line, fill=INK, font=f)
            y += 17
            line = word
        else:
            line = trial
    d.text((x * SS, y * SS), line, fill=INK, font=f)


def legend_tile():
    im = Image.new("RGBA", (TW * SS, TH * SS), PAPER + (255,))
    d = ImageDraw.Draw(im)
    y = 20
    d.text((20 * SS, y * SS), "How to read it", fill=INK, font=font(24))
    y += 46
    rows = [
        (WASH, "you (the real hurt shapes, sword in hand)"),
        (TARGET, "the target, where the hit lands"),
        (ROLE["light"], "light hitbox: a string swing, combos"),
        (ROLE["launch"], "launcher / medium: sets up a follow-up"),
        (ROLE["kill"], "KO: a kill blow, telegraphed, parryable"),
    ]
    for col, txt in rows:
        d.rectangle([20 * SS, y * SS, 44 * SS, (y + 16) * SS], fill=col, outline=INK, width=SS)
        d.text((56 * SS, (y - 1) * SS), txt, fill=INK, font=font(14))
        y += 28
    y += 6
    for txt in ["Ink arc: the swing's direction.  Thick line: the blade at contact.",
                "Arrow from the target: its launch at 0% (KOs grow with damage).",
                "Thin arrow under you: the lunge or drift into the hit.",
                "px: the spacing the hit lands at, centre to centre (fist jab: 82).",
                "Frame bar: startup · active · recovery, all on one scale."]:
        wrap(d, txt, 20, y, TW - 40, font(13, True))
        y += 36
    d.text((20 * SS, y * SS), "Sword: the all-rounder", fill=INK, font=font(18))
    y += 28
    wrap(d, "Medium speed, medium damage, medium reach: about 1 frame slower and 35% longer than the fists. "
            "3 KOs (side, up air, down air) where the fists have 5; it makes up for it with reach and 3 launchers.",
         20, y, TW - 40, font(13))
    d.rectangle([0, 0, TW * SS - 1, TH * SS - 1], outline=INK, width=int(2 * SS))
    return im


def moves_sheet():
    tiles = [legend_tile()] + [move_tile(m) for m in MOVES]
    cols = 4
    rows = (len(tiles) + cols - 1) // cols
    head = 92
    W, H = cols * TW + (cols + 1) * 14, head + rows * (TH + 14)
    im = Image.new("RGBA", (W * SS, H * SS), PAPER + (255,))
    d = ImageDraw.Draw(im)
    d.text((14 * SS, 14 * SS), "Sword moves", fill=INK, font=font(40))
    d.text((14 * SS, 64 * SS), "Design sheet (not animated yet). Ground: two light swings on Attack, then the direction picks the next move.",
           fill=INK, font=font(15, True))
    for i, tile in enumerate(tiles):
        x = 14 + (i % cols) * (TW + 14)
        y = head + (i // cols) * (TH + 14)
        im.paste(tile, (x * SS, y * SS))
    im = im.convert("RGB").resize((W, H), Image.LANCZOS)
    im.save(out_dir + "/sword-moves-sheet.png")


# ---------------------------------------------------------------- the combos sheet
BY_ID = {m["id"]: m for m in MOVES}
COMBOS = [
    ("Bread and butter", "the KO you'll land most", ["n1", "n2", "side"], ["true", "rhythm"],
     "Two swings lock them in front of you; the thrust's reach covers the shove. The thrust is a kill blow: in rhythm it lands, late it's parryable."),
    ("Up and out", "vertical KO", ["n1", "n2", "up", "*jump", "uair"], ["true", "true", "jc", "read"],
     "Rising Moon pops them straight above you; jump-cancel and get under them. Zenith is narrow, so they can drift: a read at high %, true at low."),
    ("Trip and chase", "edge KO", ["n1", "n2", "down", "*jump", "sair", "dair"], ["true", "true", "jc", "true", "near edge"],
     "Shin Cutter hops them; Sky Draw carries them toward the edge; Falling Cleave sends them down and away. Mid-stage it floors them instead."),
    ("Dash in", "from range", ["dash", "n2", "side"], ["true", "rhythm"],
     "Passing Slash counts as the first swing, so Return Cut chains off it. Any ender works after it."),
    ("Slide under", "from a slide", ["slide", "*jump", "nair", "uair"], ["jc", "true", "read"],
     "The upcut lifts them over you; Crescent catches them on either side, then Zenith above."),
    ("Anti-air", "they jump at you", ["up", "*jump", "uair"], ["jc", "read"],
     "Rising Moon reaches above and a little behind you, so it beats people coming down on you; then chase with Zenith."),
    ("Air string", "in the air", ["nair", "sair", "dair"], ["true", "near edge"],
     "Crescent's little pop lines them up for Sky Draw; Sky Draw's carry sets up the Cleave off the edge."),
    ("Low poke", "from a crouch", ["down", "*jump", "nair", "sair"], ["jc", "true", "true"],
     "Shin Cutter raw from a crouch, then the air string. Ends on Sky Draw mid-stage, or swap in the Cleave at the edge."),
]
LINK = {"true": ("true combo", (60, 110, 60)), "rhythm": ("in rhythm", (196, 42, 30)), "jc": ("jump-cancel", (60, 90, 150)),
        "read": ("read", (150, 120, 40)), "near edge": ("at the edge", (150, 120, 40))}


def chip(d, x, y, mv_id):
    if mv_id.startswith("*"):
        txt, col, inp = "jump", WASH, ""
        w = 70
    else:
        m = BY_ID[mv_id]
        txt, col, inp = m["name"], ROLE[m["role"]], m["input"]
        w = max(d.textlength(txt, font=font(16)), d.textlength(inp, font=font(11, True))) / SS + 26
    h = 50
    d.rounded_rectangle([x * SS, y * SS, (x + w) * SS, (y + h) * SS], radius=8 * SS, fill=PAPER, outline=INK, width=int(2 * SS))
    d.rectangle([x * SS + 2 * SS, y * SS + 2 * SS, (x + 7) * SS, (y + h - 2) * SS], fill=col)
    d.text(((x + 15) * SS, (y + 8 if inp else y + 15) * SS), txt, fill=INK, font=font(16))
    if inp:
        d.text(((x + 15) * SS, (y + 31) * SS), inp, fill=INK, font=font(11, True))
    return w


def combos_sheet():
    W = 1300
    rowh = 118
    head = 104
    H = head + len(COMBOS) * rowh + 70
    im = Image.new("RGBA", (W * SS, H * SS), PAPER + (255,))
    d = ImageDraw.Draw(im)
    d.text((24 * SS, 14 * SS), "Sword combos", fill=INK, font=font(40))
    d.text((24 * SS, 66 * SS), "In theory, once they're built: each route gets checked frame by frame (the review trace) before it's called a combo.",
           fill=INK, font=font(15, True))
    y = head
    for name, sub, seq, links, why in COMBOS:
        d.line([(24 * SS, (y - 8) * SS), ((W - 24) * SS, (y - 8) * SS)], fill=WASH, width=SS)
        d.text((24 * SS, y * SS), name, fill=INK, font=font(20))
        d.text((24 * SS, (y + 28) * SS), sub, fill=INK, font=font(13, True))
        x = 230
        for i, mid in enumerate(seq):
            w = chip(d, x, y, mid)
            x += w
            if i < len(seq) - 1:
                lab, col = LINK[links[i]]
                lw = d.textlength(lab, font=font(11, True)) / SS
                gap = max(56, lw + 14)
                arrow(d, ((x + 6) * SS, (y + 25) * SS), ((x + gap - 6) * SS, (y + 25) * SS), INK, int(2 * SS))
                d.text(((x + gap / 2) * SS, (y + 4) * SS), lab, fill=col, font=font(11, True), anchor="ma")
                x += gap
        wrap(d, why, 230, y + 60, W - 260, font(13, True))
        y += rowh
    y += 4
    d.text((24 * SS, y * SS), "Links:", fill=INK, font=font(14))
    x = 90
    for k in ("true", "rhythm", "jc", "read", "near edge"):
        lab, col = LINK[k]
        expl = {"true": "they can't act in between", "rhythm": "a kill blow: lands if pressed on time, else parryable",
                "jc": "jump out of the hit, then chase", "read": "they can drift or dodge: guess where",
                "near edge": "only kills off the edge"}[k]
        d.text((x * SS, y * SS), lab, fill=col, font=font(13, True))
        x += d.textlength(lab, font=font(13, True)) / SS + 6
        d.text((x * SS, y * SS), "= " + expl, fill=INK, font=font(12))
        x += d.textlength("= " + expl, font=font(12)) / SS + 22
        if x > W - 260:
            x, y = 90, y + 22
    im = im.convert("RGB").resize((W, H), Image.LANCZOS)
    im.save(out_dir + "/sword-combos-sheet.png")


moves_sheet()
combos_sheet()
