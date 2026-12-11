extends Node2D
## The tower's own details (cosmetic; the map's `tower`), drawn over the ground and behind the fighters: rows of windows down
## the front of each listed block (dark recesses, one or two lit warm) and the beacon, a lattice mast standing at the
## back of the roof with a red lamp that blinks (blink()). Its light is light_view.gd's.

const Ink = preload("res://art/ink.gd")
const Stage = preload("res://stages/stage.gd")
const Ground = preload("res://stages/ground_view.gd")

const WIN := Vector2(44.0, 74.0)   # a window
const GAP := Vector2(128.0, 150.0) # window to window
const INSET := 64.0                # from a block's ends (past any side face's lean)
const FIRST := 76.0                # the first row, under the front lip
const LIT := 2                     # how many windows are lit (in the top two rows, where they show)
const WARM := Color8(255, 196, 120)
const COOL := Color8(176, 206, 236)
const PERIOD := 1.6                # s between the beacon's blinks

var map_id := ""
var _t := 0.0
var _wins := []   # [rect, colour or null (dark)]


## the beacon's light now (0..1): a quick rise, a slower fade, dark the rest of the period
static func blink(t: float) -> float:
	var p := fmod(t, PERIOD)
	if p < 0.05:
		return p / 0.05
	return maxf(0.0, 1.0 - (p - 0.05) / 0.5)


## the lamp's world position
static func lamp(map: Dictionary) -> Vector2:
	var b: Array = map.tower.beacon
	return Vector2(b[0], map.blocks[0][1] - Ground.D * 0.6 - b[1])


func _ready() -> void:
	var map := Stage.get_map(map_id)
	var r := RandomNumberGenerator.new()
	r.seed = 404
	for i in map.tower.get("windows", []):
		var b: Array = map.blocks[i]
		var cols := int((b[2] - b[0] - 2.0 * INSET) / GAP.x) + 1
		var x0: float = (b[0] + b[2]) * 0.5 - (cols - 1) * GAP.x * 0.5 - WIN.x * 0.5
		var y: float = b[1] + Ground.D + FIRST
		while y < b[1] + 1400.0:
			for c in cols:
				_wins.append([Rect2(x0 + c * GAP.x, y, WIN.x, WIN.y), null])
			y += GAP.y
		for k in LIT:   # a lit window or two, apart from each other
			var row := k % 2
			var c := int(cols * (0.18 + 0.66 * k))   # out toward the sides (the HUD portraits sit low in the middle)
			_wins[row * cols + clampi(c, 0, cols - 1)][1] = WARM


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var map := Stage.get_map(map_id)
	for w in _wins:   # a recess: a dark pane, a lit sill below, ink round it; lit ones warm or cool with a mullion
		var rc: Rect2 = w[0]
		if w[1] == null:
			draw_rect(rc, Color8(14, 16, 22, 230))
			draw_line(rc.position + Vector2(4, rc.size.y * 0.25), rc.position + Vector2(rc.size.x - 6, rc.size.y * 0.1), Color(1, 1, 1, 0.06), 2.0, true)
		else:
			draw_rect(rc, Color(w[1], 0.85))
			draw_rect(Rect2(rc.position + Vector2(0, rc.size.y * 0.55), Vector2(rc.size.x, rc.size.y * 0.45)), Color(w[1].darkened(0.25), 0.6))
		draw_line(rc.position + Vector2(rc.size.x * 0.5, 0), rc.position + Vector2(rc.size.x * 0.5, rc.size.y), Color(Ink.INK, 0.6), 1.6, true)
		draw_rect(rc, Color(Ink.INK, 0.85), false, 2.2, true)
		draw_line(Vector2(rc.position.x - 3.0, rc.end.y + 2.0), Vector2(rc.end.x + 3.0, rc.end.y + 2.0), Color(1, 1, 1, 0.1), 2.0, true)
	if map.tower.has("beacon"):
		_mast(map)


## the beacon's lattice mast: two legs narrowing up, cross braces, a cap, and the lamp (bright red when it blinks)
func _mast(map: Dictionary) -> void:
	var L := lamp(map)
	var foot := L.y + float(map.tower.beacon[1])
	var col := Color(Ink.INK, 0.95)
	var lw := Vector2(9.0, 0.0)
	var tw := Vector2(2.5, 0.0)
	var bl := Vector2(L.x, foot) - lw
	var br := Vector2(L.x, foot) + lw
	var tl := L + Vector2(0, 8) - tw
	var tr := L + Vector2(0, 8) + tw
	draw_line(bl, tl, col, 2.4, true)
	draw_line(br, tr, col, 2.4, true)
	var n := 6
	for i in n:   # zig-zag braces
		var u0 := float(i) / n
		var u1 := float(i + 1) / n
		draw_line(bl.lerp(tl, u0), br.lerp(tr, u1), Color(col, 0.7), 1.2, true)
		draw_line(bl.lerp(tl, u1), bl.lerp(tl, u1).lerp(br.lerp(tr, u1), 1.0), Color(col, 0.7), 1.2, true)
	draw_rect(Rect2(bl - Vector2(3, 0), Vector2(24, 4)), col)   # its footing
	var k := blink(_t)
	draw_rect(Rect2(L + Vector2(-5, 3), Vector2(10, 5)), col)   # the lamp's base
	draw_circle(L, 4.5, Color8(80, 18, 16).lerp(Color8(255, 70, 50), k))
	draw_circle(L, 4.5, col, false, 1.6, true)
	if k > 0.5:
		draw_circle(L + Vector2(-1, -1), 1.6, Color(1.0, 0.85, 0.8, k))
