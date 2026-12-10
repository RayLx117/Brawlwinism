extends RefCounted
## The fighter skins: Ray's painted parts (one PNG per part, front and back limbs apart, one folder per colour), pinned to the
## rig's bones. View only: the sim keeps its own shapes for collisions and hurtboxes (rig.gd, shapes.gd).
## Each image is placed by two of its pixels: `a` lands on the rig point `A` and `b` on `B` (rig units, the part's own space:
## pivot at 0,0, hanging along +y), so a limb's two joints line up exactly. Images and outlines are the same for every colour.
## Rebuild the PNGs from Ray's files with tests/skins_import.py.

const Rig = preload("res://characters/rig.gd")

## [folder, name, goo / HUD tint]; the first four are the default colours of players 1-4
const COLOURS := [
	["slate_blue", "Slate Blue", Color8(92, 128, 166)],
	["terracotta_rose", "Terracotta Rose", Color8(170, 98, 82)],
	["moss_green", "Moss Green", Color8(112, 150, 96)],
	["ochre_gold", "Ochre Gold", Color8(178, 148, 70)],
	["dusty_violet", "Dusty Violet", Color8(132, 108, 160)],
	["seafoam_teal", "Seafoam Teal", Color8(92, 146, 146)],
	["crimson_rust", "Crimson Rust", Color8(150, 76, 82)],
	["warm_ash", "Warm Ash", Color8(128, 124, 118)],
]

## where each image sits on its bone: [a (px), A (rig), b (px), B (rig)]
const PIN := {
	"head": [Vector2(85, 272), Vector2(0, 0), Vector2(85, 0), Vector2(0, -38.5)],
	"chest": [Vector2(64, 96), Vector2(0, 0), Vector2(64, -4), Vector2(0, -18.5)],
	"abdomen": [Vector2(46, 25), Vector2(0, -1.5), Vector2(46, 95), Vector2(0, 8.5)],
	"hips": [Vector2(43, 30), Vector2(0, -1), Vector2(43, 100), Vector2(0, 9)],
	"front_upper_arm": [Vector2(41, 31), Vector2(0, 0), Vector2(41, 150), Vector2(0, Rig.LEN_UPPER_ARM)],
	"back_upper_arm": [Vector2(41, 31), Vector2(0, 0), Vector2(41, 150), Vector2(0, Rig.LEN_UPPER_ARM)],
	"front_forearm": [Vector2(33, 12), Vector2(0, 0), Vector2(33, 104), Vector2(0, Rig.LEN_FOREARM)],
	"back_forearm": [Vector2(33, 12), Vector2(0, 0), Vector2(33, 104), Vector2(0, Rig.LEN_FOREARM)],
	"front_hand": [Vector2(48, 44), Rig.HAND_C, Vector2(48, -26), Rig.HAND_C + Vector2(0, 10)],   # (knuckle spikes away from the wrist)
	"back_hand": [Vector2(48, 44), Rig.HAND_C, Vector2(48, -26), Rig.HAND_C + Vector2(0, 10)],
	"front_upper_leg": [Vector2(46, 19), Vector2(0, 0), Vector2(46, 108), Vector2(0, Rig.LEN_UPPER_LEG)],   # (ends overlap past the joints)
	"back_upper_leg": [Vector2(46, 19), Vector2(0, 0), Vector2(46, 108), Vector2(0, Rig.LEN_UPPER_LEG)],
	"front_lower_leg": [Vector2(36, 21), Vector2(0, 0), Vector2(36, 93), Vector2(0, Rig.LEN_LOWER_LEG)],
	"back_lower_leg": [Vector2(36, 21), Vector2(0, 0), Vector2(36, 93), Vector2(0, Rig.LEN_LOWER_LEG)],
	"front_foot": [Vector2(4, 50), Rig.SOLE[0], Vector2(108, 50), Rig.SOLE[1]],
	"back_foot": [Vector2(4, 50), Rig.SOLE[0], Vector2(108, 50), Rig.SOLE[1]],
}

static var _tex := {}       # "colour/part" -> texture
static var _white := {}     # part -> white silhouette (the hit flash and the parry wash)
static var _outline := {}   # part -> its outline in rig units (the goo border hugs it)


## the image for a bone: limbs of the back arm and leg (ba_, bl_) use the back paint, the rest the front
static func image(bone: String, part: String) -> String:
	if part in ["head", "chest", "abdomen", "hips"]:
		return part
	return ("back_" if bone.begins_with("b") else "front_") + part


## image pixels -> the part's rig space
static func local(img: String) -> Transform2D:
	var p: Array = PIN[img]
	var d: Vector2 = p[2] - p[0]
	var dd: Vector2 = p[3] - p[1]
	var s := dd.length() / d.length()
	var rot := dd.angle() - d.angle()
	var m := Transform2D(rot, Vector2(s, s), 0.0, Vector2.ZERO)
	m.origin = (p[1] as Vector2) - m * (p[0] as Vector2)
	return m


static func colour_index(name: String) -> int:
	for i in COLOURS.size():
		if COLOURS[i][0] == name:
			return i
	return 0


static func tex(colour: String, img: String) -> Texture2D:
	var key := colour + "/" + img
	if not _tex.has(key):
		var im: Image = (load("res://characters/skins/%s.png" % key) as Texture2D).get_image()
		if im.is_compressed():
			im.decompress()
		im.generate_mipmaps()   # drawn well below its painted size: mipmaps keep it smooth instead of grainy
		_tex[key] = ImageTexture.create_from_image(im)
	return _tex[key]


static func white(img: String) -> Texture2D:
	if not _white.has(img):
		var im: Image = tex(COLOURS[0][0], img).get_image()
		im.clear_mipmaps()
		for y in im.get_height():
			for x in im.get_width():
				im.set_pixel(x, y, Color(1, 1, 1, im.get_pixel(x, y).a))
		im.generate_mipmaps()
		_white[img] = ImageTexture.create_from_image(im)
	return _white[img]


static func outline(img: String) -> PackedVector2Array:
	if not _outline.has(img):
		var im: Image = tex(COLOURS[0][0], img).get_image()
		im.clear_mipmaps()
		var bm := BitMap.new()
		bm.create_from_image_alpha(im, 0.5)
		var best := PackedVector2Array()
		for poly in bm.opaque_to_polygons(Rect2i(Vector2i.ZERO, im.get_size()), 1.5):
			if poly.size() > best.size():
				best = poly
		_outline[img] = local(img) * best
	return _outline[img]
