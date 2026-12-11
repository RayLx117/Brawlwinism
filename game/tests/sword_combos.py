"""The sword combos sheet for Ray: each route played out frame by frame with the game's movement and knockback numbers
(core/tuning.gd, hitboxes/combat.gd) and the design hitboxes (tests/sword_design.py) against the real hurt shapes, at 0%.
For every hit it shows where it leaves the target, the path to the next hit, and whether that hit is a true combo (they're
still in hitstun) or leaves a gap. A theory check before the moves exist: the real moves still go through the review loop.
   python3 game/tests/sword_combos.py <shapes.json> <out dir>       -> <out dir>/sword-combos-sheet.png"""
import copy, math, sys
from PIL import Image, ImageDraw
import sword_design as D
import sword_sheet as V

DT = 1.0 / 60.0
GRAVITY, MAX_FALL = 2600.0, 1080.0
JUMP_V, SHORT_V, DJ_V = 990.0, 571.0, 900.0
AIR_SPEED, AIR_ACCEL = 330.0, 2900.0
KNOCK_FRICTION, KNOCK_AIR_DRAG = 1300.0, 0.4
LOCK_GRAV, LOCK_FALL = 0.15, 90.0
STUN_DECAY, STUN_FLOOR = 0.1, 0.45
HIT_FLOAT_VY, HIT_FLOAT = -90.0, 13
AIR_GRAV = 0.6   # aerials: gravity during startup and the hit frames
LAND_LAG = 6
FOLLOW = {"n1": "n2", "dash": "n2"}   # what a plain second press brings out


class World:
    def __init__(self, shapes, a=(0, 0), b=(120, 0), bv=(0, 0), a_air=False, b_air=False, edge=1e9):
        self.S = shapes
        self.edge = edge   # the floor ends here (x): past it, nobody lands
        self.hurt = {k: D.hurt(v) for k, v in shapes.items()}
        self.pts = {}
        self.f = 0
        self.A = {"x": a[0], "y": a[1], "vx": 0.0, "vy": 0.0, "ground": not a_air, "move": None, "mt": 0, "lunge": 0.0,
                  "landed": [], "goal": None, "float": 0, "slide": 0.0, "lag": 0, "dj": True}
        self.B = {"x": b[0], "y": b[1], "vx": bv[0], "vy": bv[1], "ground": not b_air, "stun": 0, "launched": b_air,
                  "lock": False, "combo": 0, "impaled": 0, "ko": None}
        self.log = []
        self.events = []

    def box_pts(self, mid, i):
        k = (mid, i)
        if k not in self.pts:
            mv = D.MOVES[mid]
            self.pts[k] = D.box_points(D.hits(mv)[i]["box"], self.S[mv["pose"]])
        return self.pts[k]

    def b_pose(self):
        return "stand" if self.B["ground"] and not self.B["launched"] else "air"

    def a_pose(self):
        A = self.A
        if A["move"]:
            return D.MOVES[A["move"]]["pose"]
        return "stand" if A["ground"] else "air"

    def start(self, mid):
        A, B = self.A, self.B
        mv = D.MOVES[mid]
        A["move"], A["mt"], A["landed"] = mid, 0, []
        gap = mv.get("gap", 0)
        A["lunge"] = max(0.0, min(mv.get("lunge", 0), (B["x"] - A["x"]) - gap)) / max(1, mv["startup"]) if A["ground"] else 0.0
        if mid == "slide":
            A["slide"] = 620.0
        if not A["ground"]:   # an aerial lines itself up: drift toward where its hitbox meets them
            cx, cy = D.box_centre(D.hits(mv)[0]["box"], self.S[mv["pose"]])
            A["goal"] = cx

    def jump(self, kind):
        A = self.A
        if kind == "ff":   # fast fall
            A["vy"] = max(A["vy"], 900.0)
            A["ff"] = True
            return
        A["vy"] = -{"full": JUMP_V, "short": SHORT_V, "dj": DJ_V}[kind]
        A["ground"] = False
        if kind == "dj":
            A["dj"] = False
        cx = 60.0
        A["goal"] = cx

    def hit(self, mid, i):
        A, B = self.A, self.B
        mv = D.MOVES[mid]
        h = D.hits(mv)[i]
        B["combo"] += 1
        had = B["stun"]
        stun = int(round(h["stun"] * max(STUN_FLOOR, 1.0 - STUN_DECAY * (B["combo"] - 1))))
        ev = {"f": self.f, "move": mid, "hit": i, "had": had, "free_for": self.free_for,
              "first": B["combo"] == 1 and not getattr(self, "caught", False),
              "kill": bool(mv.get("kill")), "stun": stun, "a": (A["x"], A["y"]), "b": (B["x"], B["y"]),
              "a_pose": self.a_pose(), "b_pose": self.b_pose()}
        self.events.append(ev)
        if mv.get("kill"):
            if mv.get("impale"):
                B["impaled"] = mv["impale"]
                B["ko"] = (h["kb"], -h["pop"])
            else:
                B["ko"] = (h["kb"], -h["pop"])
            B["stun"] = 999
            return
        B["stun"] = stun
        if h.get("lock", mv.get("lock")):
            B["lock"] = True
            B["vx"] = math.sqrt(2 * KNOCK_FRICTION * h.get("push", mv.get("push", 0)))
            if not B["ground"]:
                B["vy"] = min(B["vy"], 0.0)
        else:
            B["lock"] = False
            B["vx"] = h["kb"]
        if h["pop"]:
            B["vy"] = -h["pop"]
            B["ground"] = False
            B["launched"] = True
        if not A["ground"]:
            A["vy"] = min(A["vy"], HIT_FLOAT_VY)
            A["float"] = HIT_FLOAT

    def step(self):
        A, B = self.A, self.B
        self.f += 1
        # ---- the attacker
        mv = D.MOVES[A["move"]] if A["move"] else None
        if mv:
            t = A["mt"]
            if A["ground"]:
                if t < mv["startup"]:
                    A["x"] += A["lunge"]
                if A["slide"] > 0:
                    A["x"] += A["slide"] * DT
                    A["slide"] = max(0.0, A["slide"] - 1100.0 * DT)
            for i, h in enumerate(D.hits(mv)):
                if h["at"] <= t < h["at"] + h["frames"] and i not in A["landed"] and not B["ko"]:
                    hs, mir = self.hurt[self.b_pose()], B["x"] > A["x"]
                    for px, py in self.box_pts(A["move"], i):
                        if D.hurt_hit(hs, A["x"] + px - B["x"], A["y"] + py - B["y"], mir):
                            A["landed"].append(i)
                            self.hit(A["move"], i)
                            break
            A["mt"] += 1
            if A["mt"] >= mv["startup"] + mv["active"] + mv["recovery"]:
                A["move"] = None
        if not A["ground"]:
            g = GRAVITY
            if mv and A["mt"] < mv["startup"] + mv["active"]:
                g *= AIR_GRAV
            if A["float"] > 0:
                g *= 1.0 - A["float"] / HIT_FLOAT
                A["float"] -= 1
            A["vy"] = min(MAX_FALL + (210.0 if A.get("ff") else 0.0), A["vy"] + g * DT)
            if A["goal"] is not None and not B["impaled"]:
                want = max(-AIR_SPEED, min(AIR_SPEED, (B["x"] - A["goal"] - A["x"]) * 9.0))
                dv = want - A["vx"]
                A["vx"] += max(-AIR_ACCEL * DT, min(AIR_ACCEL * DT, dv))
            A["x"] += A["vx"] * DT
            A["y"] += A["vy"] * DT
            if A["y"] >= 0 and A["x"] < self.edge:
                A["y"], A["vy"], A["vx"], A["ground"], A["dj"], A["ff"] = 0.0, 0.0, 0.0, True, True, False
                if A["move"] and D.MOVES[A["move"]]["pose"] == "air":   # landing cuts an aerial short
                    A["move"] = None
                    A["lag"] = LAND_LAG
        # ---- the target
        if B["stun"] > 0 and not B["ko"]:
            B["stun"] -= 1
            if B["stun"] == 0:
                B["lock"] = False
                self.free_at = self.f
        if B["impaled"]:   # on the point: carried with the blade, then flung
            B["x"], B["y"] = A["x"] + 14, A["y"] - 150
            B["impaled"] -= 1
            if B["impaled"] == 0:
                B["vx"], B["vy"] = B["ko"]
                self.events.append({"f": self.f, "move": "fling", "kill": True, "b": (B["x"], B["y"])})
        elif B["ko"] and not self.events[-1]["move"] == "fling" and B["vx"] == 0 and B["vy"] == 0 and False:
            pass
        else:
            if B["ko"] and B["stun"] == 999 and not getattr(self, "ko_set", False):
                B["vx"], B["vy"] = B["ko"]
                self.ko_set = True
            if B["ground"]:
                B["vx"] = max(0.0, abs(B["vx"]) - KNOCK_FRICTION * DT) * (1 if B["vx"] >= 0 else -1)
            elif B["lock"]:
                B["vy"] = min(LOCK_FALL, B["vy"] + GRAVITY * LOCK_GRAV * DT)
                B["vx"] = max(0.0, abs(B["vx"]) - KNOCK_FRICTION * DT) * (1 if B["vx"] >= 0 else -1)
            else:
                B["vy"] = min(MAX_FALL, B["vy"] + GRAVITY * DT)
                B["vx"] *= KNOCK_AIR_DRAG ** DT
            B["x"] += B["vx"] * DT
            B["y"] += B["vy"] * DT
            if B["y"] >= 0 and not B["ko"] and B["x"] < self.edge:
                if not B["ground"] and B["stun"] > 0:
                    B["stun"] = max(B["stun"], 7)
                B["y"], B["vy"], B["ground"], B["launched"] = 0.0, 0.0, True, False
        self.log.append({"f": self.f, "a": (A["x"], A["y"]), "b": (B["x"], B["y"]), "move": A["move"], "mt": A["mt"],
                         "a_pose": self.a_pose(), "b_pose": self.b_pose(), "stun": B["stun"] if not B["ko"] else 0,
                         "ko": bool(B["ko"]), "ground": A["ground"]})

    def catch(self):
        """the Riposte catches their hit: it's stopped, they're held, and the cut starts"""
        A, B = self.A, self.B
        cut = D.MOVES["riposte_cut"]
        self.caught = True
        B["stun"] = cut["stagger"]
        self.events.append({"f": self.f, "move": "riposte", "hit": None, "catch": True, "had": 0, "free_for": 0,
                            "first": True, "kill": False, "stun": cut["stagger"], "a": (A["x"], A["y"]),
                            "b": (B["x"], B["y"]), "a_pose": "stand", "b_pose": self.b_pose()})
        self.start("riposte_cut")

    @property
    def free_for(self):
        return 0 if self.B["stun"] > 0 else self.f - getattr(self, "free_at", self.f)


def run_until(w, frames):
    for _ in range(frames):
        w.step()


def hits_of(w, mid):
    return [e for e in w.events if e["move"] == mid]


def play(shapes, setup, route):
    """plays a route; each aerial's timing (and the jump before it) is searched: the earliest true combo, else the earliest hit"""
    w = World(shapes, **{k: v for k, v in setup.items() if k != "jab_at"})
    plan = []   # [(frame, what)]
    prev = None
    for k, step in enumerate(route):
        mid = step
        mv = D.MOVES[mid]
        if prev is None and mid == "riposte":   # their jab lands in the catch window
            w.start("riposte")
            plan.append((w.f, "riposte"))
            run_until(w, setup.get("jab_at", 9))
            w.catch()
            plan.append((w.f, "riposte_cut"))
            prev, prev_at = "riposte_cut", w.f
            continue
        if prev is None:
            if mid == "dash":
                plan.append((w.f, "dash"))
            w.start(mid)
            plan.append((w.f, mid))
            prev, prev_at = mid, w.f
            continue
        pmv = D.MOVES[prev]
        if mv["pose"] != "air":   # a ground follow-up chains at the link
            run_until(w, pmv.get("link", pmv["startup"] + pmv["active"] + pmv["recovery"]) - (w.f - prev_at))
            w.start(mid)
            plan.append((w.f, mid))
            prev, prev_at = mid, w.f
            continue
        # an aerial: search the jump (from the ground: jc at the end of the hit frames) and the press
        options = []
        if pmv["pose"] != "air":   # from the ground: jump-cancel at the end of the hit frames
            jc_at = pmv["startup"] + pmv["active"]
            for kind in ("full", "short"):
                options.append((jc_at, kind))
        else:   # after an aerial: once it ends (a fresh jump if you've landed), or out of Crosscut with the double jump
            end = pmv["startup"] + pmv["active"] + pmv["recovery"]
            for kind in (None, "dj", "ff", "full", "short"):
                options.append((end, kind))
            if pmv.get("hits"):
                options.append((D.hits(pmv)[-1]["at"] + D.hits(pmv)[-1]["frames"], "dj"))
        best = None
        for at, kind in options:
            for d in range(0, 30, 1 if kind else 1):
                tw = copy.deepcopy(w)
                run_until(tw, max(0, at - (tw.f - prev_at)))
                if kind in ("full", "short") and not tw.A["ground"] or kind in ("dj", "ff") and tw.A["ground"] \
                        or kind == "dj" and not tw.A["dj"]:
                    break
                if kind:
                    tw.jump(kind)
                run_until(tw, d)
                if tw.A["ground"] and kind is None and d > 0:
                    break
                n0 = len(tw.events)
                tw.start(mid)
                f0 = tw.f
                run_until(tw, mv["startup"] + mv["active"])
                new = [e for e in tw.events[n0:] if e["move"] == mid]
                if new:
                    e = new[0]
                    score = (-len(new), 0 if e["had"] > 0 or e["first"] else 1, e["f"])
                    if best is None or score < best[0]:
                        best = (score, at, kind, d)
                    break
        if best is None:
            run_until(w, pmv["startup"] + pmv["active"] + pmv["recovery"] + 16 - (w.f - prev_at))
            return w, plan, "miss: %s can't reach them" % mv["name"]
        _, at, kind, d = best
        run_until(w, max(0, at - (w.f - prev_at)))
        if kind:
            w.jump(kind)
            plan.append((w.f, {"full": "jump", "short": "short hop", "dj": "double jump", "ff": "fast fall"}[kind]))
        run_until(w, d)
        w.start(mid)
        plan.append((w.f, mid))
        prev, prev_at = mid, w.f
    pmv = D.MOVES[prev]
    run_until(w, pmv["startup"] + pmv["active"] + pmv["recovery"] + 16)
    return w, plan, None


ROUTES = [
    ("Bread and butter", "the KO you'll land most", dict(b=(150, 0)), ["n1", "n2", "side"]),
    ("Up and out", "vertical KO", dict(b=(150, 0)), ["n1", "n2", "up", "uair"]),
    ("Riposte", "they swing at you", dict(b=(104, 0)), ["riposte", "n2", "side"]),
    ("Riposte up", "they swing at you", dict(b=(104, 0)), ["riposte", "up", "uair"]),
    ("Dash in", "from range", dict(b=(220, 0)), ["dash", "n2", "side"]),
    ("Slide under", "from a slide", dict(b=(190, 0)), ["slide", "nair", "uair"]),
    ("Anti-air", "they jump at you", dict(b=(80, -260), bv=(-60, 200), b_air=True), ["up", "uair"]),
    ("Air string", "both in the air", dict(a=(0, -200), b=(96, -200), a_air=True, b_air=True), ["nair", "sair"]),
    ("Edgeguard", "a read: they recover from below", dict(a=(120, -150), b=(230, 90), bv=(0, -700), a_air=True, b_air=True,
                                                          edge=150), ["dair"]),
]


# ---------------------------------------------------------------- drawing
SS = V.SS
PW, PH = 214, 230   # a panel
PSCALE = 0.66
LINKC = {"true": (60, 120, 60), "gap": (196, 42, 30), "ko": (196, 42, 30), "start": (120, 110, 100)}


def leave_panel(shapes, w, f, nxt, prev_f):
    """where a hit leaves them: frame f, the moment the next move starts; its hitbox ghosted in where you are now"""
    l = next(l for l in w.log if l["f"] == f)
    ev = {"a": l["a"], "b": l["b"], "a_pose": "air" if not l["ground"] else D.MOVES[nxt]["pose"],
          "b_pose": l["b_pose"], "f": f, "move": None}
    return panel(shapes, w, ev, prev_f, ghost=nxt)


def panel(shapes, w, ev, prev_f, ghost=None):
    """the hit at ev: both bodies, the hitbox, and the paths since the last hit (one dot a frame, numbered every 5);
    ghost: no hit, the next move's hitbox drawn faint where you stand"""
    ax, ay = ev["a"]
    bx, by = ev["b"]
    cx, cy = (ax + bx) / 2, min(ay, by) / 2 - 50
    t = V.Tile(PW, PH, PSCALE, (PW / 2 - cx * PSCALE, PH / 2 + 20 - cy * PSCALE))
    gy = t.pt(0, 0)[1]
    if gy < PH * SS:
        ex = min(PW * SS, max(0, t.pt(w.edge, 0)[0]))
        t.d.line([(0, gy), (ex, gy)], fill=V.INK, width=int(2.5 * SS))
        if ex < PW * SS:   # the stage's edge: a cliff face down
            t.d.line([(ex, gy), (ex, PH * SS)], fill=V.INK, width=int(2.5 * SS))
    path = [l for l in w.log if prev_f <= l["f"] <= ev["f"]]
    for l in path:   # the target's path
        x, y = l["b"]
        x0, y0 = t.pt(x, y - 50)
        r = 2.2 * SS
        col = (120, 70, 150) if l["stun"] > 0 else (150, 150, 150)
        t.d.ellipse([x0 - r, y0 - r, x0 + r, y0 + r], fill=col)
    for l in path:   # the attacker's
        x, y = l["a"]
        x0, y0 = t.pt(x, y - 50)
        r = 1.6 * SS
        t.d.ellipse([x0 - r, y0 - r, x0 + r, y0 + r], fill=(150, 140, 120))
    V.draw_body(t, shapes[ev["b_pose"]], bx, by, bx > ax, V.TARGET)
    V.draw_body(t, shapes[ev["a_pose"]], ax, ay, False, V.WASH)
    if ghost:
        gm = D.MOVES[ghost]
        for h in D.hits(gm):
            V.draw_box(t, h["box"], shapes[gm["pose"]], ax, ay, V.ROLE[gm["role"]], blade=False, alpha=34)
        t.d.rectangle([0, 0, PW * SS - 1, PH * SS - 1], outline=V.INK, width=int(1.5 * SS))
        return t.im
    mv = D.MOVES[ev["move"]]
    if ev.get("catch"):
        cz = [t.pt(ax + x, ay + y) for x, y in D.box_poly(mv["catch_box"], shapes["stand"])]
        t.overlay(lambda dd: dd.polygon(cz, fill=V.COUNTER + (80,)))
        t.d.line(cz + [cz[0]], fill=V.COUNTER + (255,), width=int(2 * SS))
        jab = [t.pt(x, y) for x, y in D.box_poly(["line", [bx - 34, ay - 62], [ax + 40, ay - 62], 6], shapes["stand"])]
        t.overlay(lambda dd: dd.polygon(jab, fill=(150, 150, 150, 120)))
        xc = t.pt(ax + 40, ay - 62)
        for s2 in (1, -1):
            t.d.line([(xc[0] - 7 * SS, xc[1] - 7 * SS * s2), (xc[0] + 7 * SS, xc[1] + 7 * SS * s2)], fill=V.COUNTER,
                     width=int(3 * SS))
        t.d.rectangle([0, 0, PW * SS - 1, PH * SS - 1], outline=V.INK, width=int(1.5 * SS))
        return t.im
    h = D.hits(mv)[ev["hit"]]
    V.draw_box(t, h["box"], shapes[mv["pose"]], ax, ay, V.ROLE[mv["role"]], blade=False)
    if ev["kill"]:
        V.launch_arrow(t, (bx, by - 45), h["kb"], h["pop"], V.ROLE["kill"])
    for l in path:   # frame numbers on the target's path, every 5
        if l["f"] % 5 == 0 and l["f"] != ev["f"]:
            x, y = l["b"]
            x0, y0 = t.pt(x, y - 50)
            t.d.text((x0 + 4 * SS, y0 - 13 * SS), str(l["f"]), fill=(90, 60, 110), font=V.font(9))
    t.d.rectangle([0, 0, PW * SS - 1, PH * SS - 1], outline=V.INK, width=int(1.5 * SS))
    return t.im


def verdict(ev):
    if ev.get("catch"):
        return "start", "caught: their hit stopped, held %d f" % ev["stun"]
    if ev["first"]:
        return "start", "opener"
    if ev["had"] > 0:
        return "true", "true: %d f of stun left" % ev["had"]
    return "gap", "gap: free for %d f" % ev["free_for"]


def timeline(d, x, y, w, sim, plan, end):
    px = w / end
    d.text((x * SS, (y - 2) * SS), "you", fill=V.INK, font=V.font(11, True))
    d.text((x * SS, (y + 20) * SS), "them", fill=V.INK, font=V.font(11, True))
    x0 = x + 40
    px = (w - 40) / end
    starts = [f for f, what in plan if what in D.MOVES]
    for f, what in plan:
        if what in D.MOVES:
            mv = D.MOVES[what]
            cx = x0 + f * px
            stop = min([g for g in starts if g > f] or [10 ** 6])
            left = stop - f
            for ph in ("startup", "active", "recovery"):
                n = min(mv[ph], max(0, left))
                left -= n
                col = V.PHASE[ph] or (V.COUNTER if "catch" in mv else V.ROLE[mv["role"]])
                d.rectangle([cx * SS, y * SS, (cx + n * px) * SS, (y + 11) * SS], fill=col, outline=V.INK, width=SS)
                cx += n * px
        else:
            cx = x0 + f * px
            d.line([(cx * SS, (y - 4) * SS), (cx * SS, (y + 15) * SS)], fill=(60, 90, 150), width=int(2 * SS))
            d.text(((cx + 2) * SS, (y - 14) * SS), what, fill=(60, 90, 150), font=V.font(9, True))
    # the target: hitstun (purple), knocked out (red), free (grey)
    for l in sim.log:
        if l["f"] > end:
            break
        cx = x0 + l["f"] * px
        col = (196, 42, 30) if l["ko"] else ((120, 70, 150) if l["stun"] > 0 else (205, 200, 190))
        d.rectangle([cx * SS, (y + 22) * SS, (cx + px + 0.4) * SS, (y + 33) * SS], fill=col)
    for e in sim.events:
        cx = x0 + e["f"] * px
        d.line([(cx * SS, (y - 2) * SS), (cx * SS, (y + 36) * SS)], fill=V.INK, width=int(1.5 * SS))
    for f in range(0, end + 1, 10):   # the frame ruler
        cx = x0 + f * px
        d.line([(cx * SS, (y + 36) * SS), (cx * SS, (y + 40) * SS)], fill=V.INK, width=SS)
        d.text((cx * SS, (y + 41) * SS), str(f), fill=V.INK, font=V.font(9), anchor="ma")


def combos_sheet(shapes, out_dir):
    W = 1790
    blocks = []
    for name, sub, setup, route in ROUTES:
        sim, plan, err = play(shapes, setup, route)
        blocks.append((name, sub, route, sim, plan, err))
    BH = 440
    head = 150
    H = head + BH * len(blocks) + 20
    im = Image.new("RGBA", (W * SS, H * SS), V.PAPER + (255,))
    d = ImageDraw.Draw(im)
    d.text((24 * SS, 14 * SS), "Sword combos  v2, frame by frame", fill=V.INK, font=V.font(40))
    V.wrap(d, "Each route played out at 60 frames a second with the game's own movement and knockback numbers (at 0%), the "
              "design hitboxes and the real hurt shapes. Panels alternate: a hit at the frame it lands, then where it leaves them at the frame your next move starts (that move's hitbox ghosted in). The dots are the paths "
              "since the last hit, one a frame (purple: they're in hitstun, grey: they're free), numbered every 5 frames. "
              "Aerials are timed for the earliest true combo. Theory: the built moves go through the review loop.",
           24, 66, W - 48, V.font(14, True), lh=20)
    y = head
    for name, sub, route, sim, plan, err in blocks:
        d.line([(24 * SS, (y - 10) * SS), ((W - 24) * SS, (y - 10) * SS)], fill=V.WASH, width=int(2 * SS))
        d.text((24 * SS, y * SS), name, fill=V.INK, font=V.font(22))
        d.text((24 * SS, (y + 30) * SS), sub, fill=V.INK, font=V.font(13, True))
        names = " > ".join(D.MOVES[m]["name"] for m in route)
        d.text((260 * SS, (y + 4) * SS), names, fill=V.INK, font=V.font(17))
        evs = [e for e in sim.events if e["move"] != "fling"]
        overall = "read" if name == "Edgeguard" else "works" if not err and all(e["first"] or e["had"] > 0 for e in evs) and len(evs) >= len(route) else \
            ("leaves a gap" if not err else err)
        okc = LINKC["true"] if overall == "works" else (150, 120, 40) if overall == "read" else LINKC["gap"]
        d.text(((W - 24) * SS, (y + 4) * SS), overall, fill=okc, font=V.font(17), anchor="ra")
        x = 24
        py = y + 56
        prev_f = 0
        for e in evs:
            p = panel(shapes, sim, e, prev_f)
            im.paste(p, (x * SS, py * SS))
            d = ImageDraw.Draw(im)
            kind, txt = verdict(e)
            mv = D.MOVES[e["move"]]
            lab = "f %d  %s%s" % (e["f"], mv["name"], " (%d)" % (e["hit"] + 1) if len(D.hits(mv)) > 1 else "")
            d.text(((x + 6) * SS, (py + 6) * SS), lab, fill=V.INK, font=V.font(12))
            if e["kill"]:
                txt2 = ("KO: impaled, flung at f %d" % (e["f"] + mv["impale"])) if mv.get("impale") else "KO"
                d.text(((x + 6) * SS, (py + PH + 4) * SS), (txt + ", " if kind != "start" else "") + txt2,
                       fill=LINKC["ko"] if kind != "gap" else LINKC["gap"], font=V.font(12, True))
            else:
                d.text(((x + 6) * SS, (py + PH + 4) * SS), txt + ("" if e.get("catch") else "  ·  stuns %d f" % e["stun"]),
                       fill=V.COUNTER if e.get("catch") else LINKC[kind], font=V.font(12, True))
            x += PW + 8
            prev_f = e["f"]
            # where it leaves them: the frame the next move starts (not between the hits of one move)
            later = [(f, m) for f, m in plan if f >= e["f"] and m in D.MOVES and m != e["move"]]
            if later and not e["kill"] and not e.get("catch"):
                f, m = later[0]
                pre = [what for pf, what in plan if e["f"] <= pf <= f and what not in D.MOVES]
                im.paste(leave_panel(shapes, sim, f, m, prev_f), (x * SS, py * SS))
                d = ImageDraw.Draw(im)
                stun = next(l for l in sim.log if l["f"] == f)["stun"]
                d.text(((x + 6) * SS, (py + 6) * SS), "f %d  %s starts" % (f, D.MOVES[m]["name"]), fill=V.INK,
                       font=V.font(12))
                if pre:
                    d.text(((x + 6) * SS, (py + 22) * SS), "after a " + pre[0], fill=(60, 90, 150), font=V.font(11, True))
                d.text(((x + 6) * SS, (py + PH + 4) * SS), "they have %d f of stun left" % stun if stun else "they're free",
                       fill=(120, 70, 150) if stun else LINKC["gap"], font=V.font(12, True))
                x += PW + 8
                prev_f = f
        if err:
            d.text(((x + 10) * SS, (py + 100) * SS), err, fill=LINKC["gap"], font=V.font(14, True))
        end = max(f for f, _ in plan) + 50
        timeline(d, 24, py + PH + 40, W - 48, sim, plan, end)
        y += BH
    im.convert("RGB").resize((W, H), Image.LANCZOS).save(out_dir + "/sword-combos-sheet.png")
    return blocks


if __name__ == "__main__":
    for name, sub, route, sim, plan, err in combos_sheet(D.load_shapes(sys.argv[1]), sys.argv[2]):
        print(name, err or "", plan)
        for e in sim.events:
            print("   f%3d %-6s hit%s had %s free %s stun %s A(%.0f,%.0f) B(%.0f,%.0f)" % (
                e["f"], e["move"], e.get("hit"), e.get("had"), e.get("free_for"), e.get("stun"), *e.get("a", (0, 0)), *e["b"]))
