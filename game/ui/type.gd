extends RefCounted
## The game's lettering: Gelasio (a variable font, weights 400 to 700), roman and italic, at any weight. Cached.

static var _cache := {}


## italic Gelasio at weight w (400 regular, 500 medium, 600 semibold, 700 bold)
static func italic(w := 400) -> Font:
	return _font("res://fonts/Gelasio-Italic.ttf", w)


## upright Gelasio at weight w
static func roman(w := 400) -> Font:
	return _font("res://fonts/Gelasio.ttf", w)


static func _font(path: String, w: int) -> Font:
	var key := "%s@%d" % [path, w]
	if not _cache.has(key):
		var f := FontVariation.new()
		f.base_font = load(path)
		f.variation_opentype = { TextServerManager.get_primary_interface().name_to_tag("wght"): w }
		_cache[key] = f
	return _cache[key]
