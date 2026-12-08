extends RefCounted
## The practice bot "presses buttons": every frame it makes an input packet from what it sees, the way a player would.
##   dummy  stands still, turning to face you with a one-frame tap
##   parry  as dummy, and reacts (4 frames, 0.06 s) to an attack coming at it by pressing Shift with no direction
## Its memory (the reaction timer) isn't game state, the same as a human player's thoughts aren't: keep one Bot per bot.

const In = preload("res://netcode/input.gd")
const Moves = preload("res://weapons/fists/moves.gd")

const REACT := 4

var mode := "dummy"
var react := -1


func think(sim: Dictionary, id: int) -> PackedInt32Array:
	var b: Dictionary = sim.fighters[id]
	var e: Dictionary = sim.fighters[1 - id] if sim.fighters.size() > 1 else b
	var held := 0
	var pressed := 0
	if mode == "parry":
		var threat := false
		if e.st == "attack" and e.move != "":
			var mv: Dictionary = Moves.MOVES[e.move]
			threat = e.mhit.is_empty() and e.mt < mv.startup + mv.active and absf(e.x - b.x) < 200.0 and signf(b.x - e.x) == e.facing
		var ok: bool = b.st == "free" and b.ground and b.parry_cd <= 0
		if not threat or not ok:
			react = -1
		elif react < 0:
			react = REACT
		else:
			react -= 1
			if react <= 0:
				react = -1
				return In.make(In.SHIFT, In.SHIFT)
	else:
		react = -1
	if b.st == "free" and b.ground and b.hurt <= 0:
		var want := -1 if e.x < b.x else 1
		if want != b.facing:
			var k := In.RIGHT if want > 0 else In.LEFT
			held |= k
			pressed |= k
	return In.make(held, pressed)
