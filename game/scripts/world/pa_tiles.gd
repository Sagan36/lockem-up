extends RefCounted

# Procedural floor and wall tile textures baked once per session.

const P := preload("res://scripts/world/pa_primitives.gd")


static func build_floors() -> Dictionary:
	var floors := {}
	var concrete := {
		"cell": Color("66594a"),
		"gallery": Color("746556"),
		"corridor": Color("67594d"),
		"canteen": Color("7a6858"),
		"path": Color("5e5a50"),
		"security": Color("59605b"),
		"maintenance": Color("5e574c"),
		"storage": Color("6b5b4b"),
		"perimeter": Color("55544d"),
	}
	var seed_val := 11
	for material in concrete:
		var variations: Array[ImageTexture] = []
		for slab in 5:
			variations.append(_make_concrete(concrete[material], seed_val + slab * 13))
		floors[material] = variations[0]
		floors[material + "_slabs"] = variations
		seed_val += 71
	floors["wood"] = _make_wood_floor(Color("795943"), Color("624936"), Color("392b24"))
	floors["yard"] = _make_grass(Color("606048"), Color("494c37"), Color("737052"), Color("72614a"))
	floors["sand"] = _make_grass(Color("968068"), Color("75634e"), Color("a79173"), Color("685a48"))
	floors["dock"] = _make_dock_planks()
	return floors


static func build_walls() -> Dictionary:
	var walls := {}
	for part in ["cap", "face", "foot"]:
		var tiles: Array[ImageTexture] = []
		for variant in 4:
			tiles.append(_make_wall_tile(part, 211 + variant * 47))
		walls[part] = tiles
	return walls


static func _make_concrete(base: Color, seed_val: int) -> ImageTexture:
	var img := Image.create_empty(72, 72, false, Image.FORMAT_RGBA8)
	for y in 72:
		for x in 72:
			var clouds := P.smooth_noise(x, y, 0.075, seed_val)
			var grit := P.smooth_noise(x, y, 0.28, seed_val + 5)
			var speck := P.hash_2d(x, y, seed_val)
			var c := base.lightened(maxf(0.0, clouds - 0.38) * 0.12)
			c = c.darkened(maxf(0.0, 0.52 - clouds - grit * 0.26) * 0.48)
			c = c.darkened((grit - 0.4) * 0.10 + (speck - 0.54) * 0.20)
			if x == 0 or y == 0:
				c = c.darkened(0.28)
			elif x == 1 or y == 1:
				c = c.lightened(0.045)
			img.set_pixel(x, y, c)
	if seed_val % 3 == 0:
		var crack := PackedVector2Array(
			[Vector2(17, 0), Vector2(23, 12), Vector2(22, 18), Vector2(33, 25), Vector2(35, 38)]
		)
		for i in range(1, crack.size()):
			P.draw_seg(
				img, crack[i - 1] + Vector2(1, 0), crack[i] + Vector2(1, 0), 0.9, Color("a5906840")
			)
			P.draw_seg(img, crack[i - 1], crack[i], 1.1, Color("21181285"))
	return P.tex(img)


static func _make_wood_floor(a: Color, b: Color, seam: Color) -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		@warning_ignore("integer_division")
		var plank := y / 16
		var base := a if plank % 2 == 0 else b
		for x in 64:
			var grain := P.smooth_noise(float(x) * 0.25, float(y) * 1.4, 0.18, 91 + plank)
			var c := base.darkened((grain - 0.5) * 0.14)
			if y % 16 == 0:
				c = seam
			elif (x == 20 and plank % 2 == 0) or (x == 48 and plank % 2 == 1):
				c = seam
			img.set_pixel(x, y, c)
	return P.tex(img)


static func _make_grass(base: Color, dark: Color, light: Color, dirt: Color) -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var n1 := P.smooth_noise(float(x), float(y), 0.10, 101)
			var n2 := P.smooth_noise(float(x), float(y), 0.30, 109)
			var c := base.lerp(dark, clampf((n1 - 0.48) * 1.6, 0.0, 0.65))
			c = c.lerp(light, clampf((n2 - 0.58) * 1.4, 0.0, 0.45))
			if n1 > 0.72 and n2 > 0.62:
				c = c.lerp(dirt, 0.45)
			img.set_pixel(x, y, c)
	return P.tex(img)


static func _make_dock_planks() -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var n := P.smooth_noise(float(x) * 0.3, float(y) * 1.2, 0.2, 151)
			var c := Color("947250").darkened((n - 0.5) * 0.16)
			if y % 16 == 0 or y % 16 == 15:
				c = Color("36271c")
			elif (x == 6 or x == 58) and (y % 16 == 4 or y % 16 == 12):
				c = Color("2b241e")
			img.set_pixel(x, y, c)
	return P.tex(img)


static func _make_wall_tile(part: String, seed_val: int) -> ImageTexture:
	var img := Image.create_empty(72, 72, false, Image.FORMAT_RGBA8)
	var base := Color("867566") if part == "cap" else Color("52453a")
	if part == "foot":
		base = Color("37322d")
	for y in 72:
		for x in 72:
			var stain := P.smooth_noise(x, y, 0.10, seed_val)
			var chip := P.hash_2d(x, y, seed_val + 3)
			var c := base.darkened(stain * 0.20 + chip * 0.14 - 0.11)
			if part == "face" and y >= 42 and y <= 55:
				c = c.lerp(Color("966425"), 0.84 if chip > 0.14 else 0.12)
			if x < 2:
				c = c.darkened(0.30)
			if part == "cap" and (y == 0 or y == 70):
				c = c.lightened(0.13 if chip > 0.30 else 0.04)
			if y == 71:
				c = c.darkened(0.50)
			img.set_pixel(x, y, c)
	return P.tex(img)
