extends RefCounted
## Test helpers: run the sim with scripted inputs, quickly and without drawing.

const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")


## a random but repeatable stream of input packets for player i (a busy, button-mashing player)
static func mash(frames: int, seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var out := []
	var held := 0
	for i in frames:
		var pressed := 0
		if rng.randf() < 0.08:   # change what's held now and then
			held = 0
			for b in [In.LEFT, In.RIGHT, In.UP, In.DOWN, In.JUMP]:
				if rng.randf() < 0.3:
					held |= b
		for b in [In.JUMP, In.ATTACK, In.SHIFT, In.DOWN]:
			if rng.randf() < (0.06 if b != In.SHIFT else 0.02):
				pressed |= b
		out.append(In.make(held | (pressed & ~In.SHIFT & ~In.ATTACK), pressed))
	return out


static func run(s: Dictionary, a: Array, b: Array, from := 0, to := -1) -> void:
	if to < 0:
		to = a.size()
	for i in range(from, to):
		Sim.step(s, [a[i], b[i] if i < b.size() else In.empty()])


static func idle(frames: int) -> Array:
	var out := []
	for i in frames:
		out.append(In.empty())
	return out


## hold these buttons for n frames (pressed on the first)
static func hold(buttons: int, n: int) -> Array:
	var out := []
	for i in n:
		out.append(In.make(buttons, buttons if i == 0 else 0))
	return out


static func tap(buttons: int, held := 0) -> Array:
	return [In.make(held | buttons, buttons)]
