extends RefCounted
## The fighter skins: Ray's painted parts (one PNG per part, front and back limbs apart, one folder per colour), pinned to the
## rig's bones. View only: the sim keeps its own shapes for collisions and hurtboxes (rig.gd, shapes.gd).
## Every image is drawn at one shared size (PX) and placed by a pixel that sits on a rig point plus the direction it hangs in
## (rig units, the part's own space: pivot at 0,0, hanging along +y). Images and outlines are the same for every colour.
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

## Every part is drawn at one shared size, as Ray painted them relative to each other (never stretched to fit a bone): this
## many image pixels per rig unit. Bigger = a smaller fighter.
const PX := 6.3

## where each image sits on its bone: [a (px), A (rig), b (px)]: pixel a sits on rig point A, and the image turns so the
## direction a -> b runs down the bone (+y; the foot: forward, +x). Overlap at the joints comes from the paint reaching past them.
const PIN := {
	"head": [Vector2(85, 272), Vector2(0, 0), Vector2(85, 372)],
	"chest": [Vector2(64, 96), Vector2(0, 0), Vector2(64, 196)],
	"abdomen": [Vector2(46, 25), Vector2(0, -1.5), Vector2(46, 95)],
	"hips": [Vector2(43, 30), Vector2(0, -1), Vector2(43, 100)],
	"front_upper_arm": [Vector2(41, 34), Vector2(0, 0), Vector2(41, 150)],
	"back_upper_arm": [Vector2(41, 34), Vector2(0, 0), Vector2(41, 150)],
	"front_forearm": [Vector2(33, 12), Vector2(0, 0), Vector2(33, 104)],
	"back_forearm": [Vector2(33, 12), Vector2(0, 0), Vector2(33, 104)],
	"front_hand": [Vector2(14, 60), Vector2(0, -2.0), Vector2(48, 44)],   # the wrist on the arched line (over the forearm's end), knuckles away
	"back_hand": [Vector2(12, 60), Vector2(0, -2.0), Vector2(50, 42)],
	"front_upper_leg": [Vector2(46, 12), Vector2(0, 0), Vector2(46, 120)],
	"back_upper_leg": [Vector2(46, 14), Vector2(0, 0), Vector2(46, 124)],
	"front_lower_leg": [Vector2(36, 24), Vector2(0, 0), Vector2(36, 100)],
	"back_lower_leg": [Vector2(36, 24), Vector2(0, 0), Vector2(36, 100)],
	"front_foot": [Vector2(4, 50), Rig.SOLE[0], Vector2(108, 50)],
	"back_foot": [Vector2(4, 50), Rig.SOLE[0], Vector2(108, 50)],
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
	var along := Vector2.RIGHT if img.ends_with("foot") else Vector2.DOWN
	var rot := along.angle() - d.angle()
	var m := Transform2D(rot, Vector2(1.0 / PX, 1.0 / PX), 0.0, Vector2.ZERO)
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
