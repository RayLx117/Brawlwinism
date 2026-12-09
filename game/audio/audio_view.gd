extends Node2D
## Sounds, played from sim events (never changes the sim). Real recorded sounds only (CREDITS.md), with a little pitch and
## volume variation so repeats don't sound canned. Placed where they happen, panned gently across the screen.
##   swing    a whoosh just before the strike: deeper and louder the heavier the move
##   hit      a punch for light and medium hits, a heavy punch for heavy ones; kill blows add a body thud under it
##   parried  a sharp metal cling
##   sword    a blade's hit cuts (a knife slice) over the punch
##   steps    a footstep on concrete each time a foot comes down in the walk or run (from the gait, not an event)
##   land     a soft thud and a step, louder the harder the landing; jumps, dashes and slides a cloth rustle (and a light
##            whoosh for the air dodge); a knock-out a deep heavy hit and a thud
## (Online, a rolled-back frame replays its events: play each event only once, keyed by frame, when rollback lands.)

const Moves = preload("res://weapons/fists/moves.gd")

const VOICES := 16
const SOUNDS := {
	"swing": ["swing_1", "swing_2", "swing_3", "swing_4", "swing_5", "swing_6"],
	"hit_light": ["hit_light_1", "hit_light_2", "hit_light_3", "hit_light_4", "hit_light_5"],
	"hit_heavy": ["hit_heavy_1", "hit_heavy_2", "hit_heavy_3", "hit_heavy_4", "hit_heavy_5"],
	"thud": ["thud_1", "thud_2", "thud_3"],
	"parry": ["parry_1", "parry_2", "parry_3"],
	"step": ["step_1", "step_2", "step_3", "step_4", "step_5"],
	"land": ["land_1", "land_2", "land_3", "land_4", "land_5"],
	"cloth": ["cloth_1", "cloth_2", "cloth_3", "cloth_4"],
	"slash": ["slash_1", "slash_2", "slash_3"],
}
# per weight (light, medium, heavy, kill): [volume dB, pitch]
const SWING := [[-11.0, 0.95], [-8.0, 0.85], [-5.0, 0.74], [-3.0, 0.68]]
const HIT := [["hit_light", -5.0, 1.12], ["hit_light", -2.0, 0.95], ["hit_heavy", -2.0, 1.0], ["hit_heavy", 0.0, 0.9]]

var _streams := {}
var _voices := []
var _next := 0
var _rng := RandomNumberGenerator.new()
var _last := {}   # sound group -> its last pick (never the same one twice running)
var _run := {}    # fighter id -> its gait phase last frame (a footstep as it crosses a foot-down point)


func _ready() -> void:
	_rng.seed = 11
	for group in SOUNDS:
		var list := []
		for name in SOUNDS[group]:
			var path := "res://audio/%s.ogg" % name
			if ResourceLoader.exists(path):
				list.append(load(path))
		_streams[group] = list
	for i in VOICES:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 6000.0
		p.attenuation = 0.0
		p.panning_strength = 0.35
		add_child(p)
		_voices.append(p)


static func _weight(mv: Dictionary) -> int:
	return 3 if mv.get("kill", false) else int(mv.get("weight", 0))


func on_frame(sim: Dictionary) -> void:
	for e in sim.events:
		match e.type:
			"swing":
				var f: Dictionary = sim.fighters[e.f]
				var s: Array = SWING[_weight(Moves.MOVES[e.move])]
				play("swing", Vector2(f.x, f.y - 50.0), s[0], s[1])
			"hit":
				var h: Array = HIT[_weight(Moves.MOVES[e.move])]
				var p := Vector2(e.x, e.y)
				play(h[0], p, h[1], h[2])
				if e.kill:
					play("thud", p, -3.0, 0.8)
				if Moves.MOVES[e.move].get("grip", false) or String(e.move).begins_with("sword"):
					play("slash", p, -4.0 if not e.kill else -1.0, 1.0)
			"parried":
				play("parry", Vector2(e.x, e.y), -4.0, 1.25)
			"planted":   # the sword driven into the floor
				play("thud", e.at, -2.0, 1.15)
				play("parry", e.at, -12.0, 0.7)
			"unplanted":
				play("swing", e.at, -12.0, 1.1)
			"land":
				var k := clampf(float(e.get("v", 300.0)) / 1100.0, 0.0, 1.0)
				var at := Vector2(e.x, e.y)
				play("land", at, lerpf(-16.0, -6.0, k), lerpf(1.15, 0.9, k))
				play("step", at, lerpf(-14.0, -8.0, k), 0.9)
			"jump", "walljump":
				play("cloth", Vector2(e.x, e.y), -14.0, 1.2)
				play("step", Vector2(e.x, e.y), -15.0, 1.05)
			"djump":
				play("cloth", Vector2(e.x, e.y), -12.0, 1.0)
			"dash", "slide":
				play("cloth", Vector2(e.x, e.y), -12.0, 1.1)
				play("step", Vector2(e.x, e.y), -13.0, 1.1)
			"airdash":
				play("cloth", Vector2(e.x, e.y), -11.0, 0.95)
				play("swing", Vector2(e.x, e.y), -17.0, 1.3)
			"dg_attack":   # the Divine General (companions/general/): a heavy cloth swirl as he winds up
				play("cloth", Vector2(e.x, e.y - 200.0), -6.0, 0.7)
			"dg_step":
				play("step", Vector2(e.x, e.y), -6.0, 0.6)
				play("land", Vector2(e.x, e.y), -16.0, 0.6)
			"dg_slam", "dg_entrance":
				play("thud", Vector2(e.x, e.y), 0.0 if e.type == "dg_entrance" else -2.0, 0.55)
				play("land", Vector2(e.x, e.y), -4.0, 0.6)
			"dg_hit":
				play("hit_heavy", Vector2(e.x, e.y), -1.0, 0.75)
				play("slash", Vector2(e.x, e.y), -4.0, 0.8)
			"dg_lock":
				play("parry", Vector2(e.x, e.y), -14.0, 1.6)
			"dg_boom", "dg_throw":
				play("swing", Vector2(e.x, e.y), -3.0, 0.65)
			"dg_catch":
				play("parry", Vector2(e.x, e.y), -10.0, 0.8)
			"dg_crown", "dg_bounce":
				play("thud", Vector2(e.x, e.y), -3.0, 0.7)
			"dg_crack":
				play("parry", Vector2(e.x, e.y), -2.0, 0.7)
			"dg_break":
				play("parry", Vector2(e.x, e.y), 0.0, 0.55)
				play("hit_heavy", Vector2(e.x, e.y), -2.0, 0.6)
			"dg_roar", "dg_ascend":
				play("thud", Vector2(e.x, e.y), 0.0, 0.45)
				play("cloth", Vector2(e.x, e.y), -4.0, 0.55)
			"dg_regen":
				play("cloth", Vector2(e.x, e.y), -14.0, 1.4)
			"dg_falls":
				play("hit_heavy", Vector2(e.x, e.y), 0.0, 0.55)
				play("thud", Vector2(e.x, e.y), -2.0, 0.5)
			"ko":
				var at: Vector2 = e.get("at", Vector2(e.x, e.y))
				play("hit_heavy", at, 0.0, 0.7)
				play("thud", at, -2.0, 0.65)
	_steps(sim)


## a footstep each time a foot comes down in the walk or run: the gait phase crossing 0 or half a turn, on the floor, moving
func _steps(sim: Dictionary) -> void:
	for f in sim.fighters:
		var r: float = f.get("run", 0.0)
		var was: float = _run.get(f.id, r)
		_run[f.id] = r
		if not f.ground or f.st != "free" or absf(f.vx) < 40.0:
			continue
		var d := wrapf(r - was, -PI, PI)
		if absf(d) < 0.0001 or absf(d) > 1.5:
			continue
		if floori(was / PI) != floori((was + d) / PI):   # a foot came down
			var sp := clampf(absf(f.vx) / 500.0, 0.0, 1.0)
			play("step", Vector2(f.x, f.y), lerpf(-20.0, -12.0, sp), lerpf(1.1, 0.95, sp))


func play(group: String, at: Vector2, db: float, pitch: float) -> void:
	var list: Array = _streams.get(group, [])
	if list.is_empty():
		return
	var i := _rng.randi_range(0, list.size() - 1)
	if list.size() > 1 and i == _last.get(group, -1):
		i = (i + 1) % list.size()
	_last[group] = i
	var p: AudioStreamPlayer2D = _voices[_next]
	_next = (_next + 1) % VOICES
	p.stream = list[i]
	p.position = at
	p.volume_db = db + _rng.randf_range(-1.5, 1.0)
	p.pitch_scale = pitch * _rng.randf_range(0.93, 1.07)
	p.play()
