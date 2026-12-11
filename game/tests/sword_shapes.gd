extends SceneTree
## Dumps a sword holder's hurt ovals, blade and joints (standing, crouched, in the air) for the sword design sheet.
##   godot --headless --path game --script res://tests/sword_shapes.gd -- <out.json>
const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")
const Rig = preload("res://characters/rig.gd")
const Sword = preload("res://weapons/sword/sword.gd")

func _dump(f: Dictionary) -> Dictionary:
	var R: Dictionary = f.R
	var ov := []
	for bone in Rig.BONE_PARTS:
		var m: Transform2D = R[bone]
		for e in Rig.HURT[Rig.BONE_PARTS[bone]]:
			ov.append([m.x.x, m.x.y, m.y.x, m.y.y, m.origin.x, m.origin.y, e[0], e[1], e[2], e[3]])
	var bl := []
	if f.wpn == "sword":
		for p in Sword.blade_pts(R, f.sw, f.tw, 6):
			bl.append([p.x - f.x, p.y - f.y])
	var o := []
	for e in ov:
		e[4] -= f.x
		e[5] -= f.y
		o.append(e)
	var sh: Vector2 = (R.fa_up as Transform2D).origin
	return { "ovals": o, "blade": bl, "shoulder": [sh.x - f.x, sh.y - f.y], "facing": f.facing }

func _init() -> void:
	var out := {}
	var s := Sim.create()
	var a: Dictionary = s.fighters[0]
	a.wpn = "sword"
	a.facing = 1
	for i in 60:
		Sim.step(s, [In.empty(), In.empty()])
	out["stand"] = _dump(a)
	for i in 30:
		Sim.step(s, [In.make(In.DOWN, 0), In.empty()])
	out["crouch"] = _dump(a)
	for i in 20:
		Sim.step(s, [In.empty(), In.empty()])
	Sim.step(s, [In.make(In.JUMP, In.JUMP), In.empty()])
	for i in 14:
		Sim.step(s, [In.make(In.JUMP, 0), In.empty()])
	out["air"] = _dump(a)
	out["air"]["dy"] = a.y
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	quit()
