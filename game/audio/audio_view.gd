extends Node2D
## Sounds, played from sim events (never changes the sim). Real recorded sounds only (CREDITS.md), with a little pitch and
## volume variation so repeats don't sound canned. Placed where they happen, panned gently across the screen.
##   swing    a whoosh just before the strike: deeper and louder the heavier the move
##   hit      a punch for light and medium hits, a heavy punch for heavy ones; kill blows add a body thud under it
##   parried  a sharp metal cling
## (Online, a rolled-back frame replays its events: play each event only once, keyed by frame, when rollback lands.)

const Moves = preload("res://weapons/fists/moves.gd")

const VOICES := 16
const SOUNDS := {
	"swing": ["swing_1", "swing_2", "swing_3", "swing_4", "swing_5", "swing_6"],
	"hit_light": ["hit_light_1", "hit_light_2", "hit_light_3", "hit_light_4", "hit_light_5"],
	"hit_heavy": ["hit_heavy_1", "hit_heavy_2", "hit_heavy_3", "hit_heavy_4", "hit_heavy_5"],
	"thud": ["thud_1", "thud_2", "thud_3"],
	"parry": ["parry_1", "parry_2", "parry_3"],
}
# per weight (light, medium, heavy, kill): [volume dB, pitch]
const SWING := [[-11.0, 0.95], [-8.0, 0.85], [-5.0, 0.74], [-3.0, 0.68]]
const HIT := [["hit_light", -5.0, 1.12], ["hit_light", -2.0, 0.95], ["hit_heavy", -2.0, 1.0], ["hit_heavy", 0.0, 0.9]]

var _streams := {}
var _voices := []
var _next := 0
var _rng := RandomNumberGenerator.new()
var _last := {}   # sound group -> its last pick (never the same one twice running)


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
			"parried":
				play("parry", Vector2(e.x, e.y), -4.0, 1.25)
			"planted":   # the sword driven into the floor
				play("thud", e.at, -2.0, 1.15)
				play("parry", e.at, -12.0, 0.7)
			"unplanted":
				play("swing", e.at, -12.0, 1.1)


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
