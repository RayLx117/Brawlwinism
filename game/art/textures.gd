extends RefCounted
## Textures made once at start-up (cosmetic): the fighters' watercolour stain fill and the dry-brush bristle shading.

const N := 256


## Flat layered washes with crisp darker tide lines and paper gaps (the coffee-stain look), tileable. plain = a calmer wash
## (the blank head, so no blotch reads as a face)
static func stain(rgb: Color, seed: int, plain := false) -> ImageTexture:
	var paper := Color8(246, 241, 230)
	var layers := []
	if plain:
		layers = [[0.95, paper.lerp(rgb, 0.5), 0.9], [0.55, paper.lerp(rgb, 0.7), 0.7]]
	else:
		layers = [[0.93, paper.lerp(rgb, 0.45), 0.9], [0.52, paper.lerp(rgb, 0.75), 0.8], [0.3, rgb * 0.86, 0.75]]
	var edge := rgb * 0.55
	edge.a = 1.0
	var fields := []
	for i in layers.size():
		fields.append(_field(seed + 10 * i, layers[i][0]))
	var data := PackedByteArray()
	data.resize(N * N * 3)
	for y in N:
		for x in N:
			var c := paper
			var idx := y * N + x
			for i in layers.size():
				var v: float = fields[i][0][idx]
				var t: float = fields[i][1]
				if v > t:
					c = c.lerp(layers[i][1], layers[i][2])
					if v - t < fields[i][2]:
						c = c.lerp(edge, 0.6)   # a tide line where the wash dried
			if x % 3 == 0:
				c = c * 0.975   # faint laid-paper lines
			data[idx * 3] = int(clampf(c.r, 0.0, 1.0) * 255.0)
			data[idx * 3 + 1] = int(clampf(c.g, 0.0, 1.0) * 255.0)
			data[idx * 3 + 2] = int(clampf(c.b, 0.0, 1.0) * 255.0)
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RGB8, data)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## a tileable noise field, plus the threshold that leaves `cover` of it above, and how thick its tide line is
static func _field(seed: int, cover: float) -> Array:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	n.seed = seed
	n.frequency = 3.0 / N
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 3
	n.fractal_lacunarity = 2.4
	n.fractal_gain = 0.45
	var img := n.get_seamless_image(N, N, false, false, 0.1, true)
	img.convert(Image.FORMAT_L8)
	var raw := img.get_data()
	var vals := PackedFloat32Array()
	vals.resize(N * N)
	var hist := PackedInt32Array()
	hist.resize(256)
	for i in N * N:
		vals[i] = raw[i] / 255.0
		hist[raw[i]] += 1
	# the threshold that leaves `cover` of the field above it, and a tide line ~1.5% of the field thick
	var need := int((1.0 - cover) * N * N)
	var acc := 0
	var t := 0.0
	for b in 256:
		acc += hist[b]
		if acc >= need:
			t = b / 255.0
			break
	return [vals, t, 0.008]


## Dry-brush bristle streaks (tileable, white on clear: tinted when drawn): bands of parallel hairlines with broken gaps,
## like a half-loaded brush
static func dry_brush(seed: int) -> ImageTexture:
	var M := 128
	var img := Image.create_empty(M, M, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var y := 0.0
	while y < M:
		var th := 1 if rng.randf() < 0.55 else 2
		var starve := rng.randf() < 0.22
		var x := rng.randf() * M
		var run := 0.0
		while run < M:
			var length := 3.0 + rng.randf() * 14.0 if starve else 14.0 + rng.randf() * 70.0
			var gap := 6.0 + rng.randf() * 20.0 if starve else (1.0 + rng.randf() * 3.0 if rng.randf() < 0.8 else 6.0 + rng.randf() * 14.0)
			var x0 := int(x) % M
			var l := int(length)
			for k in l:   # wrap round the tile
				for j in th:
					img.set_pixel((x0 + k) % M, (int(y) + j) % M, Color(1, 1, 1, 1))
			x += length + gap
			run += length + gap
		y += 2.6 + rng.randf() * 1.4
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
