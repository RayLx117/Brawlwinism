extends Node2D
## Practice aids drawn over the fight, in the world (cosmetic; never touches the sim), from the prototype:
##   - over whoever got hit: "3 hit combo" in bold italic with a brush underline once a string truly combos, "not a true combo"
##     when a string kept landing but they got out of stun in between, "parried" over a parried attacker, and the name of the
##     move that just landed, small, above it;
##   - damage numbers (a pause-menu switch): each hit's % pops out of the contact point in italic ink with a paper halo,
##     drifts up and out the way the hit knocked them, then shrinks back into the page; older numbers step up out of the way
##     so a string reads as a little stack. Kill blows come out bigger and red, underlined.

const Ink = preload("res://art/ink.gd")
const Type = preload("res://ui/type.gd")
const MI = preload("res://ui/menu_ink.gd")

const LABEL_LIFE := 1.4      # s a label stays
const FADE := 0.3            # s it fades out over
const NUM_LIFE := 0.9        # s a damage number lasts
const STRING_GAP := 45       # sim frames: a hit this soon after the same attacker's last one on them is part of a string

var sim: Dictionary
var show_dmg := false
var _labels := {}            # fighter id -> { text, t, move, mt }
var _nums := []              # { p, v, kill, dir, t }
var _last := {}              # "attacker>target" -> sim time of the last hit


## once per sim frame, after the step
func on_frame(events: Array) -> void:
	for e in events:
		match e.type:
			"hit":
				var key := "%d>%d" % [e.by, e.f]
				var lab := _label(e.f)
				if int(e.combo) >= 2:
					_say(lab, "%d hit combo" % int(e.combo))
				elif int(sim.frame) - int(_last.get(key, -999)) <= STRING_GAP:
					_say(lab, "not a true combo")
				_last[key] = sim.frame
				lab.move = String(e.move).replace("_", " ")
				lab.mt = LABEL_LIFE
				if show_dmg:
					var dmg: float = e.dmg
					var kill: bool = e.kill
					var step := (34.0 if kill else 24.0 + minf(12.0, dmg) * 1.2) * 1.15 + 6.0   # about the new number's height
					for n in _nums:
						n.p.y -= step
					_nums.append({ "p": Vector2(e.x + e.dir * 34.0, e.y + 6.0), "v": dmg, "kill": kill, "dir": float(e.dir), "t": 0.0 })
			"parried":
				_say(_label(e.by), "riposted" if e.get("riposte", false) else "parried")
			"wdmg":   # damage from a weapon modifier (echo, splash, a crest, a ghost swing, mirror)
				if show_dmg:
					for n in _nums:
						n.p.y -= 26.0
					_nums.append({ "p": Vector2(e.x + 30.0, e.y + 6.0), "v": float(e.dmg), "kill": false, "dir": 1.0, "t": 0.0 })


## a short word over fighter id (the pause menu's bot switch says "bot parries")
func say(id: int, text: String) -> void:
	_say(_label(id), text)


func clear() -> void:
	_labels.clear()
	_nums.clear()
	_last.clear()


func _label(id: int) -> Dictionary:
	if not _labels.has(id):
		_labels[id] = { "text": "", "t": 0.0, "move": "", "mt": 0.0 }
	return _labels[id]


func _say(lab: Dictionary, text: String) -> void:
	lab.text = text
	lab.t = LABEL_LIFE


func _process(delta: float) -> void:
	for id in _labels:
		var lab: Dictionary = _labels[id]
		lab.t = maxf(0.0, lab.t - delta)
		lab.mt = maxf(0.0, lab.mt - delta)
	for n in _nums:
		n.t += delta
	_nums = _nums.filter(func(n): return n.t < NUM_LIFE)
	queue_redraw()


func _draw() -> void:
	for f in sim.fighters:
		if not _labels.has(f.id) or f.st == "dead" or f.R.is_empty():
			continue
		var lab: Dictionary = _labels[f.id]
		var box: Rect2 = f.box
		var hx := box.get_center().x
		var hy := box.position.y - 14.0   # above the body, wherever it's tumbling
		if lab.mt > 0.0 and lab.move != "":   # which move just landed
			MI.text(self, Type.italic(600), lab.move, Vector2(hx, hy + (-50.0 if lab.t > 0.0 else -20.0)), 14,
				Color(Ink.INK, 0.7 * minf(1.0, lab.mt / FADE)), 0, 4)
		if lab.t > 0.0:
			var a := minf(1.0, lab.t / FADE)
			var big: bool = String(lab.text).ends_with("combo") and not String(lab.text).begins_with("not")
			var w := MI.text(self, Type.italic(700 if big else 600), lab.text, Vector2(hx, hy - 20.0), 26 if big else 17, Color(Ink.INK, a), 0, 5)
			Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(hx - w * 0.5, hy - 13), Vector2(hx, hy - 12), Vector2(hx + w * 0.5, hy - 14)]),
				3.2 if big else 2.0, 0.05, 0.5, 0.3, 77), Color(Ink.INK, a))
	for n in _nums:
		var e: float = n.t / NUM_LIFE
		var rise := 1.0 - pow(1.0 - minf(1.0, n.t / 0.35), 3.0)
		var popk: float = 1.45 - 0.45 * (n.t / 0.08) if n.t < 0.08 else 1.0
		var out: float = (1.0 - e) / 0.25 if e > 0.75 else 1.0
		var v: float = n.v
		var size := (34.0 if n.kill else 24.0 + v * 1.2) * popk * (0.6 + 0.4 * out)
		var at := Vector2(n.p.x + n.dir * 22.0 * rise, n.p.y - 14.0 * rise)
		var txt := ("%.1f" % v if fmod(v, 1.0) > 0.001 else str(int(v))) + "%"
		var a := minf(1.0, out * 1.5)
		var w := MI.text(self, Type.italic(700), txt, at, int(round(size)), Color(Ink.RED if n.kill else Ink.INK, a), 0, 6, Color(Ink.PAPER, a))
		if n.kill:
			Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(at.x - w * 0.5, at.y + 7), Vector2(at.x, at.y + 8), Vector2(at.x + w * 0.5 + 3, at.y + 6)]),
				3, 0.05, 0.55, 0.3, 91), Color(Ink.INK, a))
