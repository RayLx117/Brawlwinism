extends RefCounted
## Input packets. The game never reads the keyboard or a pad: each fixed step, every fighter is handed one packet of what its
## player is doing that frame. Four small ints, exact over a network:
##   [held buttons (bits), newly pressed buttons (bits), stick x, stick y]   (stick in hundredths, -100..100; 0,0 = not pushed)
## Yours comes from the devices (view/controls.gd), the bot's from its brain, and online the other player's from their machine.

const LEFT := 1
const RIGHT := 2
const UP := 4
const DOWN := 8
const JUMP := 16
const ATTACK := 32
const SHIFT := 64      # dash with a direction, parry without
const ABILITY := 128
const SNIPE := 256
const NAMES := { LEFT: "left", RIGHT: "right", UP: "up", DOWN: "down", JUMP: "jump", ATTACK: "attack", SHIFT: "shift", ABILITY: "ability", SNIPE: "snipe" }


static func empty() -> PackedInt32Array:
	return PackedInt32Array([0, 0, 0, 0])


static func make(held: int, pressed: int, sx: int = 0, sy: int = 0) -> PackedInt32Array:
	return PackedInt32Array([held, pressed, sx, sy])   # (a tap shorter than a frame: pressed set, held not)


static func held(p: PackedInt32Array, b: int) -> bool:
	return (p[0] & b) != 0


static func pressed(p: PackedInt32Array, b: int) -> bool:
	return (p[1] & b) != 0


## -1, 0 or 1 from left/right held
static func dir_x(p: PackedInt32Array) -> int:
	return (1 if p[0] & RIGHT else 0) - (1 if p[0] & LEFT else 0)


## the aim for an 8-way air dash: the analogue stick when it's pushed, otherwise the held directions
static func aim(p: PackedInt32Array) -> Vector2:
	var st := Vector2(p[2], p[3]) / 100.0
	if st.length() > 0.35:
		return st
	return Vector2(dir_x(p), (1 if p[0] & DOWN else 0) - (1 if p[0] & UP else 0))
