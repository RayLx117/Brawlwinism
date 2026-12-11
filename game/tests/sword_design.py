"""The sword's design data (docs/sword-moveset.md) for the design sheets: each move's frames, launch and hitbox, the hitbox as
a polygon in the attacker's space, and the hurt shapes (from tests/sword_shapes.gd) for hit tests. Design only: the game's move
table is built from this once Ray okays it. Space: px, x forward (the way the attacker faces), y down, 0 at the feet."""
import json, math

# hitboxes: ["arc", pivot, r_in, r_out, from_deg, to_deg] swept from -> to round the pivot (0 = forward, 90 = up);
# ["line", p0, p1, r] a capsule; ["oval", centre, rx, ry, tilt_deg] (tilt: + turns the long axis up at the front)
# hits: the hit windows ([at, frames, box, launch...]); a move with one hit gives its box and launch at its top level.
MOVES = {
    "n1": {"name": "Draw Cut", "input": "Attack", "role": "light", "tag": "LIGHT  1st swing", "pose": "stand",
           "box": ["arc", "sh", 46, 146, 56, -24], "startup": 15, "active": 4, "recovery": 22, "link": 21,
           "dmg": 4, "stun": 50, "kb": 110, "pop": 0, "lock": True, "push": 14, "gap": 108, "lunge": 30,
           "note": "One hand, a quick cut down from the shoulder: a wide cone in front, so it's the easy one to land. Holds them in front of you."},
    "n2": {"name": "Sting", "input": "Attack again", "role": "light", "tag": "LIGHT  2nd swing", "pose": "stand",
           "box": ["oval", [86, -58], 90, 13.5, 0], "startup": 16, "active": 4, "recovery": 24, "link": 22,
           "dmg": 4.5, "stun": 50, "kb": 140, "pop": 0, "lock": True, "push": 16, "gap": 132, "lunge": 30,
           "note": "The blade snaps back in line and pokes straight out at chest height: a narrow line out to the thrust's length."},
    "side": {"name": "Lunge Thrust", "input": "Side + Attack", "role": "kill", "tag": "KO  sideways", "pose": "stand",
             "box": ["line", [34, -58], [176, -60], 8], "startup": 26, "active": 4, "recovery": 38,
             "dmg": 7, "stun": 30, "kb": 540, "pop": 200, "kill": True, "gap": 130, "lunge": 46,
             "note": "Drawn back to the hip, a long step, both hands drive the point straight through. Unchanged (Ray liked it)."},
    "up": {"name": "Rising Moon", "input": "Up + Attack", "role": "launch", "tag": "LAUNCHER  anti-air", "pose": "stand",
           "box": ["arc", "sh", 44, 140, -4, 92], "startup": 18, "active": 6, "recovery": 26,
           "dmg": 5, "stun": 46, "kb": 30, "pop": 780, "jc": True, "gap": 84, "lunge": 44,
           "note": "From in front of your chest up over your head (a quarter turn, not the half circle). Pops them straight up: jump after them."},
    "riposte": {"name": "Riposte", "input": "Down + Attack", "role": "light", "tag": "COUNTER  then a light cut",
                "pose": "stand", "catch": [3, 20], "catch_box": ["oval", [20, -56], 32, 52, 0],
                "startup": 3, "active": 17, "recovery": 22, "hits": [], "gap": 100,
                "note": "Blade across in front. A hit from in front during the window is stopped dead and they're held; you cut back. Nothing comes: you're open."},
    "riposte_cut": {"name": "Riposte Cut", "input": "(after a catch)", "role": "light", "tag": "LIGHT  counts as the 1st swing",
                    "pose": "stand", "box": ["arc", "sh", 46, 146, 38, -12], "startup": 6, "active": 4, "recovery": 18,
                    "link": 14, "dmg": 4, "stun": 54, "kb": 110, "pop": 0, "lock": True, "push": 14, "gap": 110, "lunge": 50,
                    "stagger": 24},
    "dash": {"name": "Passing Slash", "input": "Attack in / out of a dash", "role": "light", "tag": "LIGHT  dash in",
             "pose": "stand", "box": ["arc", "sh", 48, 148, 22, -18], "startup": 11, "active": 5, "recovery": 26, "link": 21,
             "dmg": 4, "stun": 52, "kb": 130, "pop": 0, "lock": True, "push": 12, "gap": 112, "lunge": 90,
             "note": "The dash's speed carries into a short, flat cut. Counts as the 1st swing: Sting chains off it."},
    "slide": {"name": "Quickdraw", "input": "Attack while sliding", "role": "launch", "tag": "LAUNCHER  out of a slide",
              "pose": "crouch", "box": ["arc", "sh", 40, 144, -18, 72], "startup": 7, "active": 6, "recovery": 22,
              "dmg": 4.5, "stun": 46, "kb": 60, "pop": 760, "jc": True, "gap": 100, "lunge": 70,
              "held": [[16, -34], [-74, -16]],
              "note": "Sliding, the sword rides low at your hip, point back, like it's sheathed. Attack draws it straight up: a quickdraw upswipe from the floor in front up over your head that knocks them upward. The slide carries on."},
    "nair": {"name": "Crosscut", "input": "Attack in the air", "role": "light", "tag": "LIGHT  two hits", "pose": "air",
             "startup": 10, "active": 12, "recovery": 10, "two_hits": True,
             "hits": [
                 {"at": 10, "frames": 4, "box": ["oval", [66, -54], 84, 12, -38], "dmg": 2, "stun": 30, "kb": 30, "pop": 0, "lock": True, "push": 6},
                 {"at": 18, "frames": 4, "box": ["oval", [66, -54], 84, 12, 38], "dmg": 3, "stun": 46, "kb": 150, "pop": 480},
             ],
             "gap": 92, "drift": True,
             "note": "Two quick diagonal cuts making an X in front of you: down-forward, then back up. The first holds them where they are (they hang), the second lifts them a little."},
    "sair": {"name": "Sky Draw", "input": "Side + Attack in the air", "role": "launch", "tag": "MEDIUM  carry", "pose": "air",
             "box": ["arc", "sh", 48, 146, 24, -22], "startup": 13, "active": 5, "recovery": 16,
             "dmg": 5, "stun": 54, "kb": 220, "pop": 280, "gap": 118, "drift": True,
             "note": "A flat draw, a narrow band in front, with a little drift forward. Not a KO: it carries them along."},
    "uair": {"name": "Zenith", "input": "Up + Attack in the air", "role": "kill", "tag": "KO  upward", "pose": "air",
             "box": ["line", [8, -92], [15, -208], 9], "startup": 16, "active": 5, "recovery": 24,
             "dmg": 6.5, "stun": 30, "kb": 40, "pop": 860, "kill": True, "impale": 12, "gap": 0,
             "note": "Both hands drive the point straight up. It impales them: they hang on the blade a beat, then a flick of the wrists flings them off, up and away."},
    "dair": {"name": "Falling Cleave", "input": "Down + Attack in the air", "role": "kill", "tag": "KO  down and away", "pose": "air",
             "box": ["arc", "sh", 46, 130, 4, -98], "startup": 18, "active": 6, "recovery": 22,
             "dmg": 6, "stun": 30, "kb": 420, "pop": -380, "kill": True, "gap": 92,
             "note": "A hang, then a chop down in front as you drop. An edgeguard: catches them recovering below the edge (a read, not a combo ender)."},
}
ORDER = ["n1", "n2", "side", "up", "riposte", "dash", "slide", "nair", "sair", "uair", "dair"]


def hits(mv):
    """the hit windows: [{at, frames, box, dmg, stun, kb, pop}] (the Riposte has none: its cut is riposte_cut)"""
    if "hits" in mv:
        return mv["hits"]
    return [{"at": mv["startup"], "frames": mv["active"], "box": mv["box"], "dmg": mv["dmg"], "stun": mv["stun"],
             "kb": mv["kb"], "pop": mv["pop"]}]


def load_shapes(path):
    return json.load(open(path))


def pivot(body, which):
    sx, sy = body["shoulder"]
    return (sx - 2, sy + 10) if which == "chest" else (sx, sy)


def box_poly(box, body, n=36):
    """the hitbox as a polygon, attacker space"""
    if box[0] == "arc":
        _, pv, r0, r1, a0, a1 = box
        cx, cy = pivot(body, pv)
        angs = [math.radians(a0 + (a1 - a0) * i / n) for i in range(n + 1)]
        return [(cx + r1 * math.cos(a), cy - r1 * math.sin(a)) for a in angs] + \
               [(cx + r0 * math.cos(a), cy - r0 * math.sin(a)) for a in reversed(angs)]
    if box[0] == "line":
        _, p0, p1, r = box
        ang = math.atan2(p1[1] - p0[1], p1[0] - p0[0])
        pts = []
        for i in range(n // 2 + 1):   # round caps
            a = ang - math.pi / 2 + math.pi * i / (n // 2)
            pts.append((p1[0] + r * math.cos(a), p1[1] + r * math.sin(a)))
        for i in range(n // 2 + 1):
            a = ang + math.pi / 2 + math.pi * i / (n // 2)
            pts.append((p0[0] + r * math.cos(a), p0[1] + r * math.sin(a)))
        return pts
    _, c, rx, ry, tilt = box
    t = math.radians(-tilt)
    return [(c[0] + rx * math.cos(u) * math.cos(t) - ry * math.sin(u) * math.sin(t),
             c[1] + rx * math.cos(u) * math.sin(t) + ry * math.sin(u) * math.cos(t))
            for u in [2 * math.pi * i / n for i in range(n)]]


def box_centre(box, body):
    p = box_poly(box, body)
    return sum(q[0] for q in p) / len(p), sum(q[1] for q in p) / len(p)


def inside(poly, x, y):
    c = False
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, yi = poly[i]
        xj, yj = poly[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi + 1e-9) + xi:
            c = not c
        j = i
    return c


def box_points(box, body, step=3.0):
    """points filling the hitbox (attacker space), for hit tests"""
    poly = box_poly(box, body)
    xs, ys = [p[0] for p in poly], [p[1] for p in poly]
    out = []
    y = min(ys)
    while y <= max(ys):
        x = min(xs)
        while x <= max(xs):
            if inside(poly, x, y):
                out.append((x, y))
            x += step
        y += step
    return out + poly


def hurt(body):
    """the hurt ovals as [(inverse 2x2, origin, cx, cy, rx, ry)] for point tests (facing +1, feet at 0)"""
    out = []
    for e in body["ovals"]:
        mxx, mxy, myx, myy, px, py, cx, cy, rx, ry = e
        det = mxx * myy - myx * mxy
        inv = (myy / det, -myx / det, -mxy / det, mxx / det)
        out.append((inv, px, py, cx, cy, rx, ry))
    return out


def hurt_hit(hs, x, y, mirror):
    """is point (x, y) (relative to the body's feet) inside the body? mirror: the body faces -1"""
    if mirror:
        x = -x
    for inv, px, py, cx, cy, rx, ry in hs:
        dx, dy = x - px, y - py
        lx, ly = inv[0] * dx + inv[1] * dy, inv[2] * dx + inv[3] * dy
        if ((lx - cx) / rx) ** 2 + ((ly - cy) / ry) ** 2 <= 1.0:
            return True
    return False
