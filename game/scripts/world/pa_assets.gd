extends RefCounted

# Weathered prison materials and illustrated props, baked once when the level loads.

const INK := Color("211914")
const InmateArt := preload("res://scripts/world/inmate_art.gd")

var floors := {}
var walls := {}
var props := {}
var characters := {}
var items := {}
var light_glow: ImageTexture
var char_shadow: ImageTexture
var guard_torch: ImageTexture


func build_all() -> void:
	_build_floors()
	_build_walls()
	_build_props()
	_build_characters()
	_build_items()
	light_glow = _make_light_glow(128)


# --- Anti-aliased 2D Drawing Primitives ---

static func _blend_px(img: Image, x: int, y: int, col: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height() or col.a <= 0.0:
		return
	if col.a >= 0.999:
		img.set_pixel(x, y, col)
		return
	var dst := img.get_pixel(x, y)
	var out_a := col.a + dst.a * (1.0 - col.a)
	if out_a <= 0.0001:
		return
	var r := (col.r * col.a + dst.r * dst.a * (1.0 - col.a)) / out_a
	var g := (col.g * col.a + dst.g * dst.a * (1.0 - col.a)) / out_a
	var b := (col.b * col.a + dst.b * dst.a * (1.0 - col.a)) / out_a
	img.set_pixel(x, y, Color(r, g, b, out_a))


static func _fill_rect(img: Image, rx: float, ry: float, rw: float, rh: float, col: Color) -> void:
	var x0 := maxi(0, int(floor(rx)))
	var y0 := maxi(0, int(floor(ry)))
	var x1 := mini(img.get_width() - 1, int(ceil(rx + rw)))
	var y1 := mini(img.get_height() - 1, int(ceil(ry + rh)))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if float(x) + 0.5 >= rx and float(x) + 0.5 <= rx + rw and float(y) + 0.5 >= ry and float(y) + 0.5 <= ry + rh:
				_blend_px(img, x, y, col)


static func _fill_rrect(img: Image, rx: float, ry: float, rw: float, rh: float, rad: float, fill: Color, stroke := Color.TRANSPARENT, stroke_w := 0.0) -> void:
	var cx := rx + rw * 0.5
	var cy := ry + rh * 0.5
	var hx := maxf(0.0, rw * 0.5 - rad)
	var hy := maxf(0.0, rh * 0.5 - rad)
	var pad := int(ceil(stroke_w + 2.0))
	var x0 := maxi(0, int(floor(rx)) - pad)
	var y0 := maxi(0, int(floor(ry)) - pad)
	var x1 := mini(img.get_width() - 1, int(ceil(rx + rw)) + pad)
	var y1 := mini(img.get_height() - 1, int(ceil(ry + rh)) + pad)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var px := absf((float(x) + 0.5) - cx) - hx
			var py := absf((float(y) + 0.5) - cy) - hy
			var dist := Vector2(maxf(px, 0.0), maxf(py, 0.0)).length() + minf(maxf(px, py), 0.0) - rad
			if stroke_w > 0.0 and stroke.a > 0.0:
				var outer_a := clampf(0.5 - (dist - stroke_w * 0.5), 0.0, 1.0)
				if outer_a <= 0.0:
					continue
				var inner_a := clampf(0.5 - (dist + stroke_w * 0.5), 0.0, 1.0)
				if inner_a > 0.0 and fill.a > 0.0:
					_blend_px(img, x, y, Color(fill.r, fill.g, fill.b, fill.a * inner_a))
				var ring_a := clampf(outer_a - inner_a, 0.0, 1.0)
				if ring_a > 0.0:
					_blend_px(img, x, y, Color(stroke.r, stroke.g, stroke.b, stroke.a * ring_a))
			else:
				var a := clampf(0.5 - dist, 0.0, 1.0)
				if a > 0.0 and fill.a > 0.0:
					_blend_px(img, x, y, Color(fill.r, fill.g, fill.b, fill.a * a))


static func _fill_circle(img: Image, cx: float, cy: float, r: float, fill: Color, stroke := Color.TRANSPARENT, stroke_w := 0.0) -> void:
	_fill_rrect(img, cx - r, cy - r, r * 2.0, r * 2.0, r, fill, stroke, stroke_w)


static func _fill_ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, fill: Color, stroke := Color.TRANSPARENT, stroke_w := 0.0) -> void:
	var pad := int(ceil(stroke_w + 2.0))
	var x0 := maxi(0, int(floor(cx - rx)) - pad)
	var y0 := maxi(0, int(floor(cy - ry)) - pad)
	var x1 := mini(img.get_width() - 1, int(ceil(cx + rx)) + pad)
	var y1 := mini(img.get_height() - 1, int(ceil(cy + ry)) + pad)
	var scale := minf(rx, ry)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var nx := ((float(x) + 0.5) - cx) / maxf(rx, 0.001)
			var ny := ((float(y) + 0.5) - cy) / maxf(ry, 0.001)
			var dist := (sqrt(nx * nx + ny * ny) - 1.0) * scale
			if stroke_w > 0.0 and stroke.a > 0.0:
				var outer_a := clampf(0.5 - (dist - stroke_w * 0.5), 0.0, 1.0)
				if outer_a <= 0.0:
					continue
				var inner_a := clampf(0.5 - (dist + stroke_w * 0.5), 0.0, 1.0)
				if inner_a > 0.0 and fill.a > 0.0:
					_blend_px(img, x, y, Color(fill.r, fill.g, fill.b, fill.a * inner_a))
				var ring_a := clampf(outer_a - inner_a, 0.0, 1.0)
				if ring_a > 0.0:
					_blend_px(img, x, y, Color(stroke.r, stroke.g, stroke.b, stroke.a * ring_a))
			else:
				var a := clampf(0.5 - dist, 0.0, 1.0)
				if a > 0.0 and fill.a > 0.0:
					_blend_px(img, x, y, Color(fill.r, fill.g, fill.b, fill.a * a))


static func _draw_seg(img: Image, a: Vector2, b: Vector2, width: float, col: Color) -> void:
	var ab := b - a
	var len_sq := maxf(ab.length_squared(), 0.0001)
	var r := width * 0.5
	var pad := int(ceil(r + 2.0))
	var x0 := maxi(0, int(floor(minf(a.x, b.x))) - pad)
	var y0 := maxi(0, int(floor(minf(a.y, b.y))) - pad)
	var x1 := mini(img.get_width() - 1, int(ceil(maxf(a.x, b.x))) + pad)
	var y1 := mini(img.get_height() - 1, int(ceil(maxf(a.y, b.y))) + pad)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
			var dist := p.distance_to(a + ab * t) - r
			var alpha := clampf(0.5 - dist, 0.0, 1.0)
			if alpha > 0.0:
				_blend_px(img, x, y, Color(col.r, col.g, col.b, col.a * alpha))


static func _hash(x: int, y: int, seed_val: int) -> float:
	var n := (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7fffffff
	n = ((n >> 13) ^ n) * 1274126177
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


static func _smooth_noise(x: float, y: float, freq: float, seed_val: int) -> float:
	var fx := x * freq
	var fy := y * freq
	var ix := int(floor(fx))
	var iy := int(floor(fy))
	var tx := fx - float(ix)
	var ty := fy - float(iy)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var a := _hash(ix, iy, seed_val)
	var b := _hash(ix + 1, iy, seed_val)
	var c := _hash(ix, iy + 1, seed_val)
	var d := _hash(ix + 1, iy + 1, seed_val)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)


static func _tex(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)


# --- Floors (64x64 PA-style weathered textures) ---

func _build_floors() -> void:
	var concrete := {
		"cell": Color("66594a"), "gallery": Color("746556"),
		"corridor": Color("67594d"), "canteen": Color("7a6858"),
		"path": Color("5e5a50"), "security": Color("59605b"),
		"maintenance": Color("5e574c"), "storage": Color("6b5b4b"),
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


func _make_concrete(base: Color, seed_val: int) -> ImageTexture:
	var img := Image.create_empty(72, 72, false, Image.FORMAT_RGBA8)
	for y in 72:
		for x in 72:
			var clouds := _smooth_noise(x, y, 0.075, seed_val)
			var grit := _smooth_noise(x, y, 0.28, seed_val + 5)
			var speck := _hash(x, y, seed_val)
			var c := base.lightened(maxf(0.0, clouds - 0.38) * 0.12)
			c = c.darkened(maxf(0.0, 0.52 - clouds - grit * 0.26) * 0.48)
			c = c.darkened((grit - 0.4) * 0.10 + (speck - 0.54) * 0.20)
			if x == 0 or y == 0:
				c = c.darkened(0.28)
			elif x == 1 or y == 1:
				c = c.lightened(0.045)
			img.set_pixel(x, y, c)
	if seed_val % 3 == 0:
		var crack := PackedVector2Array([Vector2(17, 0), Vector2(23, 12), Vector2(22, 18), Vector2(33, 25), Vector2(35, 38)])
		for i in range(1, crack.size()):
			_draw_seg(img, crack[i - 1] + Vector2(1, 0), crack[i] + Vector2(1, 0), 0.9, Color("a5906840"))
			_draw_seg(img, crack[i - 1], crack[i], 1.1, Color("21181285"))
	return _tex(img)


func _make_wood_floor(a: Color, b: Color, seam: Color) -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		@warning_ignore("integer_division")
		var plank := y / 16
		var base := a if plank % 2 == 0 else b
		for x in 64:
			var grain := _smooth_noise(float(x) * 0.25, float(y) * 1.4, 0.18, 91 + plank)
			var c := base.darkened((grain - 0.5) * 0.14)
			if y % 16 == 0:
				c = seam
			elif (x == 20 and plank % 2 == 0) or (x == 48 and plank % 2 == 1):
				c = seam
			img.set_pixel(x, y, c)
	return _tex(img)


func _make_grass(base: Color, dark: Color, light: Color, dirt: Color) -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var n1 := _smooth_noise(float(x), float(y), 0.10, 101)
			var n2 := _smooth_noise(float(x), float(y), 0.30, 109)
			var c := base.lerp(dark, clampf((n1 - 0.48) * 1.6, 0.0, 0.65))
			c = c.lerp(light, clampf((n2 - 0.58) * 1.4, 0.0, 0.45))
			if n1 > 0.72 and n2 > 0.62:
				c = c.lerp(dirt, 0.45)
			img.set_pixel(x, y, c)
	return _tex(img)


func _make_dock_planks() -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var n := _smooth_noise(float(x) * 0.3, float(y) * 1.2, 0.2, 151)
			var c := Color("947250").darkened((n - 0.5) * 0.16)
			if y % 16 == 0 or y % 16 == 15:
				c = Color("36271c")
			elif (x == 6 or x == 58) and (y % 16 == 4 or y % 16 == 12):
				c = Color("2b241e")
			img.set_pixel(x, y, c)
	return _tex(img)


func _build_walls() -> void:
	for part in ["cap", "face", "foot"]:
		var tiles: Array[ImageTexture] = []
		for variant in 4:
			tiles.append(_make_wall_tile(part, 211 + variant * 47))
		walls[part] = tiles


func _make_wall_tile(part: String, seed_val: int) -> ImageTexture:
	var img := Image.create_empty(72, 72, false, Image.FORMAT_RGBA8)
	var base := Color("867566") if part == "cap" else Color("52453a")
	if part == "foot":
		base = Color("37322d")
	for y in 72:
		for x in 72:
			var stain := _smooth_noise(x, y, 0.10, seed_val)
			var chip := _hash(x, y, seed_val + 3)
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
	return _tex(img)


func _build_props() -> void:
	props["bed"] = _make_bed()
	props["cage_lamp"] = _make_cage_lamp()
	props["toilet_sink"] = _make_toilet_sink()
	props["rug_red"] = _make_rug_red()
	props["desk_chair"] = _make_desk_chair()
	props["drain_grate"] = _make_drain_grate()
	props["pool_table"] = _make_pool_table()
	props["ping_pong"] = _make_ping_pong()
	props["foosball"] = _make_foosball()
	props["canteen_counter"] = _make_canteen_counter()
	props["canteen_table"] = _make_canteen_table()
	props["bookshelf"] = _make_bookshelf()
	props["locker"] = _make_locker()
	props["crate"] = _make_crate()
	props["water_cooler"] = _make_water_cooler()
	props["vending"] = _make_vending()
	props["plant"] = _make_plant()
	props["power_gen"] = _make_power_gen()
	props["laundry_cart"] = _make_laundry_cart()
	props["tray_rack"] = _make_tray_rack()
	props["air_compressor"] = _make_air_compressor()
	props["office_desk"] = _make_office_desk()
	props["watchtower"] = _make_watchtower()
	props["pine_tree"] = _make_pine_tree()
	props["boat"] = _make_boat()
	props["boat_repaired"] = _make_boat_repaired()
	props["dock_lever"] = _make_dock_lever()
	props["gym_bench"] = _make_gym_bench()
	props["gym_rack"] = _make_gym_rack()
	props["cctv_cam"] = _make_cctv_cam()
	props["panel_idle"] = _make_panel(Color("6e755c"))
	props["panel_active"] = _make_panel(Color("e6ac58"))
	props["panel_error"] = _make_panel(Color("e8564a"))
	props["panel_accepted"] = _make_panel(Color("4fd992"))
	props["tunnel_mark"] = _make_tunnel_sprite(0)
	props["tunnel_stage1"] = _make_tunnel_sprite(1)
	props["tunnel_stage2"] = _make_tunnel_sprite(2)
	props["tunnel_open"] = _make_tunnel_sprite(3)
	props["tunnel_exit_closed"] = _make_tunnel_exit_closed()


func _make_bed() -> ImageTexture:
	var img := Image.create_empty(144, 88, false, Image.FORMAT_RGBA8)
	_fill_rrect(img, 9, 41, 126, 43, 6, Color("17120fc0"))
	_fill_rrect(img, 16, 44, 112, 33, 4, Color("54483b"), INK, 3.0)
	_fill_rrect(img, 20, 45, 104, 22, 3, Color("88785f"), INK, 2.0)
	_fill_rect(img, 50, 46, 73, 16, Color("615845"))
	for post in [10.0, 128.0]:
		_fill_rrect(img, post, 8, 8, 74, 3, Color("6e6556"), INK, 3.0)
	_fill_rrect(img, 9, 11, 126, 36, 4, Color("695b4a"), INK, 3.0)
	_fill_rrect(img, 15, 13, 114, 28, 4, Color("b0a18a"), INK, 2.0)
	_fill_rrect(img, 49, 14, 79, 24, 2, Color("84745a"), Color("5d5140"), 1.8)
	_fill_rrect(img, 19, 17, 25, 16, 4, Color("cec0a3"), Color("786a56"), 1.2)
	_draw_seg(img, Vector2(53, 17), Vector2(53, 36), 2.0, Color("b2a183"))
	_draw_seg(img, Vector2(68, 34), Vector2(111, 32), 1.8, Color("655842"))
	for y in [12.0, 74.0]:
		_fill_circle(img, 14, y, 1.6, Color("bca381"))
		_fill_circle(img, 132, y, 1.6, Color("bca381"))
	return _tex(img)


func _make_cage_lamp() -> ImageTexture:
	var img := Image.create_empty(68, 56, false, Image.FORMAT_RGBA8)
	_fill_rrect(img, 27, 0, 14, 21, 2, Color("6b4732"), INK, 3.0)
	_fill_ellipse(img, 34, 37, 28, 15, Color("29170ee0"))
	_fill_rrect(img, 8, 15, 52, 33, 12, Color("a75923"), INK, 3.0)
	_fill_rrect(img, 11, 21, 46, 23, 9, Color("e49d48"), Color("523019"), 2.0)
	_fill_ellipse(img, 34, 32, 13, 10, Color("ffda81"))
	_draw_seg(img, Vector2(11, 30), Vector2(57, 30), 3.0, Color("4a2d1f"))
	for x in [20.0, 34.0, 48.0]:
		_draw_seg(img, Vector2(x, 21), Vector2(x, 43), 2.3, Color("493022"))
	_fill_rrect(img, 13, 13, 42, 9, 3, Color("76533a"), INK, 2.0)
	return _tex(img)


func _make_toilet_sink() -> ImageTexture:
	var img := Image.create_empty(62, 70, false, Image.FORMAT_RGBA8)
	_fill_rrect(img, 10, 12, 46, 55, 9, Color("1c1613a0"))
	_fill_rrect(img, 9, 5, 42, 25, 4, Color("867f70"), INK, 2.5)
	_fill_rrect(img, 12, 7, 36, 14, 3, Color("b4a994"), Color("645d52"), 1.8)
	_fill_ellipse(img, 30, 14, 11, 3, Color("777468"))
	_draw_seg(img, Vector2(29, 6), Vector2(29, 13), 3.0, Color("d0c3ac"))
	_fill_rrect(img, 20, 30, 22, 33, 6, Color("776e60"), INK, 2.0)
	_fill_ellipse(img, 31, 41, 16, 15, Color("b1a895"), INK, 2.5)
	_fill_ellipse(img, 31, 41, 10, 9, Color("555b56"), Color("756d5e"), 1.6)
	_fill_ellipse(img, 31, 44, 5, 3, Color("707970"))
	return _tex(img)


func _make_rug_red() -> ImageTexture:
	var img := Image.create_empty(96, 68, false, Image.FORMAT_RGBA8)
	_fill_rrect(img, 5, 4, 86, 60, 2, Color("483631"), INK, 2.0)
	_fill_rrect(img, 9, 8, 78, 52, 1, Color("604338"), Color("8c6b4c"), 2.0)
	for y in range(12, 58, 4):
		_fill_rect(img, 12, y, 72, 1, Color("af80532e"))
	return _tex(img)


func _make_desk_chair() -> ImageTexture:
	var img := Image.create_empty(68, 56, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	# Wooden desk
	_fill_rrect(img, 4, 4, 60, 26, 3, Color("a67c52"), INK, 2.4)
	# Paper & pen on desk
	_fill_rrect(img, 12, 9, 16, 14, 1, Color("f5f0e1"), INK, 1.4)
	_fill_rrect(img, 36, 9, 18, 12, 2, Color("626353"), INK, 1.5)
	# Tucked-in blue prison chair
	_fill_rrect(img, 20, 32, 26, 19, 5, Color("5f5e54"), INK, 2.4)
	_fill_rrect(img, 22, 44, 22, 7, 3, Color("3b3e39"), INK, 1.8)
	return _tex(img)


func _make_drain_grate() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 4, 4, 40, 40, 3, Color("665c4d"), INK, 2.2)
	for x in range(10, 40, 6):
		_fill_rect(img, float(x), 9, 3, 30, Color("262d32"))
	_fill_rect(img, 8, 22, 32, 4, Color("8a7961"))
	return _tex(img)


func _make_pool_table() -> ImageTexture:
	var img := Image.create_empty(84, 132, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 6, 8, 76, 122, 6, Color(0, 0, 0, 0.24))
	_fill_rrect(img, 4, 4, 76, 122, 6, Color("6e492c"), INK, 3.0)
	_fill_rrect(img, 13, 13, 58, 104, 3, Color("1d6651"), INK, 2.0)
	_fill_rrect(img, 17, 17, 50, 96, 3, Color("23765f"), Color("104838"), 2.0)
	_draw_seg(img, Vector2(18, 90), Vector2(66, 90), 0.9, Color("c4d5b68f"))
	for x in [8, 76]:
		for y in range(25, 115, 13):
			_fill_circle(img, x, y, 1.4, Color("d5bd85"))
	# 6 corner & side pockets
	for p in [Vector2(15, 15), Vector2(69, 15), Vector2(14, 65), Vector2(70, 65), Vector2(15, 115), Vector2(69, 115)]:
		_fill_circle(img, p.x, p.y, 4.5, INK)
	# Billiard balls & cue stick
	_fill_circle(img, 42, 92, 3.8, Color("f5f4f0"), INK, 1.2)
	_fill_circle(img, 42, 44, 3.6, Color("e6c843"), INK, 1.2)
	_fill_circle(img, 36, 38, 3.6, Color("d94538"), INK, 1.2)
	_fill_circle(img, 48, 38, 3.6, Color("3c7bd9"), INK, 1.2)
	_draw_seg(img, Vector2(20, 108), Vector2(64, 52), 3.0, Color("d9b37c"))
	return _tex(img)


func _make_ping_pong() -> ImageTexture:
	var img := Image.create_empty(84, 132, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 6, 8, 76, 122, 4, Color(0, 0, 0, 0.22))
	_fill_rrect(img, 4, 4, 76, 122, 4, Color("1f7d94"), INK, 3.0)
	# White court lines
	_fill_rrect(img, 9, 9, 66, 112, 1, Color.TRANSPARENT, Color("eef4f5"), 2.0)
	_fill_rect(img, 41, 9, 2, 112, Color("eef4f5"))
	# Center mesh net
	_fill_rect(img, 2, 62, 80, 6, Color("c2ac88"))
	_fill_rrect(img, 2, 62, 80, 6, 1, Color.TRANSPARENT, INK, 1.8)
	return _tex(img)


func _make_foosball() -> ImageTexture:
	var img := Image.create_empty(76, 116, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 8, 4, 60, 108, 4, Color("8a613c"), INK, 2.8)
	_fill_rrect(img, 14, 10, 48, 96, 2, Color("328c4e"), INK, 1.8)
	_fill_circle(img, 38, 58, 9, Color.TRANSPARENT, Color("eef2eb"), 1.6)
	for i in 6:
		var ry := 22.0 + float(i) * 14.5
		_draw_seg(img, Vector2(2, ry), Vector2(74, ry), 2.4, Color("b8c4c9"))
		var team := Color("d94538") if i % 2 == 0 else Color("3b78cf")
		for px in [24.0, 38.0, 52.0]:
			_fill_circle(img, px, ry, 3.6, team, INK, 1.2)
	return _tex(img)


func _make_canteen_counter() -> ImageTexture:
	var img := Image.create_empty(256, 80, false, Image.FORMAT_RGBA8)
	_fill_rrect(img, 9, 24, 245, 55, 6, Color("14100db5"))
	_fill_rrect(img, 5, 37, 245, 36, 3, Color("595749"), INK, 3.0)
	for x in [9.0, 70.0, 131.0, 192.0]:
		_fill_rrect(img, x, 47, 54, 22, 1, Color("67614e"), Color("30261c"), 1.4)
		_fill_circle(img, x + 47, 54, 1.8, Color("b18a5e"))
	_fill_rrect(img, 3, 5, 250, 45, 4, Color("8f8776"), INK, 3.0)
	_fill_rect(img, 8, 41, 240, 4, Color("b3a087"))
	var foods := [Color("c49b58"), Color("9b6039"), Color("af8747"), Color("746f4c"), Color("905535")]
	for i in 5:
		var x := 13.0 + i * 47.0
		_fill_rrect(img, x, 11, 42, 27, 3, Color("6f6759"), INK, 2.0)
		_fill_rrect(img, x + 4, 15, 34, 18, 2, foods[i], Color("493926"), 1.4)
		for j in 17:
			var morsel := Vector2(x + 7 + _hash(i, j, 23) * 28, 17 + _hash(j, i, 19) * 13)
			var food: Color = foods[i]
			_fill_circle(img, morsel.x, morsel.y, 1.0 + _hash(j, i, 42), food.lightened(0.17))
	return _tex(img)


func _make_canteen_table() -> ImageTexture:
	var img := Image.create_empty(192, 88, false, Image.FORMAT_RGBA8)
	_fill_rrect(img, 14, 14, 175, 72, 4, Color("13100cab"))
	for leg in [24.0, 155.0]:
		_fill_rrect(img, leg, 32, 12, 52, 2, Color("524237"), INK, 2.0)
	for y in [6.0, 68.0]:
		_fill_rrect(img, 10, y, 172, 12, 2, Color("83634b"), INK, 2.0)
		_draw_seg(img, Vector2(17, y + 3), Vector2(175, y + 3), 1.0, Color("ab8762"))
		for screw in [17.0, 175.0]:
			_fill_circle(img, screw, y + 6, 1.6, Color("c6ae8d"), INK, 0.9)
	_fill_rrect(img, 4, 23, 184, 39, 3, Color("443b31"), INK, 2.8)
	_fill_rrect(img, 4, 21, 184, 33, 3, Color("71695a"), INK, 2.2)
	_draw_seg(img, Vector2(8, 23), Vector2(184, 23), 1.3, Color("ab9479"))
	for i in 80:
		var x := 9 + _hash(i, 2, 31) * 171
		var y := 25 + _hash(i, 5, 32) * 24
		_fill_rect(img, x, y, 1 + _hash(i, 7, 33) * 4, 1, Color("ad805560"))
	for tx in [22.0, 74.0, 128.0]:
		_fill_rrect(img, tx, 28, 24, 15, 2, Color("b7ae9a"), INK, 1.2)
		_fill_rect(img, tx + 3, 30, 7, 10, Color("b5934e"))
		_fill_rect(img, tx + 12, 30, 8, 10, Color("778253"))
		_fill_ellipse(img, tx + 31, 35, 3.4, 4.3, Color("a89a81"), INK, 1.2)
		_fill_ellipse(img, tx + 31, 33.2, 2.1, 1.3, Color("504435"))
	return _tex(img)


func _make_bookshelf() -> ImageTexture:
	var img := Image.create_empty(112, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 4, 4, 104, 40, 3, Color("7a5436"), INK, 2.8)
	var cols := [Color("c4473b"), Color("387d6b"), Color("deb047"), Color("3e6494"), Color("995c7e"), Color("d47c42")]
	for i in 11:
		var bx := 10.0 + float(i) * 8.5
		_fill_rrect(img, bx, 10, 7.2, 28, 1, cols[i % cols.size()], INK, 1.2)
	return _tex(img)


func _make_locker() -> ImageTexture:
	var img := Image.create_empty(112, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 4, 4, 104, 40, 3, Color("555950"), INK, 2.8)
	for i in 3:
		var lx := 8.0 + float(i) * 33.0
		_fill_rrect(img, lx, 8, 30, 32, 2, Color("696d60"), INK, 1.8)
		_fill_rect(img, lx + 6, 13, 18, 3, Color("3c494f"))
		_fill_rect(img, lx + 6, 19, 18, 3, Color("3c494f"))
		_fill_rect(img, lx + 22, 33, 4, 5, Color("c2ac88"))
	return _tex(img)


func _make_crate() -> ImageTexture:
	var img := Image.create_empty(56, 56, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 5, 7, 48, 46, 3, Color(0, 0, 0, 0.24))
	_fill_rrect(img, 4, 4, 48, 48, 3, Color("b58350"), INK, 2.6)
	_fill_rrect(img, 10, 10, 36, 36, 2, Color("9c6c3e"), INK, 1.8)
	_draw_seg(img, Vector2(12, 12), Vector2(44, 44), 4.5, Color("c4925e"))
	_draw_seg(img, Vector2(44, 12), Vector2(12, 44), 4.5, Color("c4925e"))
	_draw_seg(img, Vector2(12, 12), Vector2(44, 44), 1.5, INK)
	_draw_seg(img, Vector2(44, 12), Vector2(12, 44), 1.5, INK)
	return _tex(img)


func _make_water_cooler() -> ImageTexture:
	var img := Image.create_empty(44, 44, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 6, 6, 32, 32, 4, Color("c1bba8"), INK, 2.4)
	_fill_circle(img, 22, 22, 11, Color("788f91"), INK, 2.0)
	_fill_circle(img, 19, 19, 4, Color("bbcbc7"))
	return _tex(img)


func _make_vending() -> ImageTexture:
	var img := Image.create_empty(48, 60, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 4, 4, 40, 52, 4, Color("3c5947"), INK, 2.6)
	_fill_rrect(img, 9, 9, 24, 34, 2, Color("9ce8cf"), INK, 1.8)
	for y in [15, 23, 31]:
		_fill_rect(img, 12, float(y), 18, 4, Color("d9594c") if y == 15 else (Color("e3b949") if y == 23 else Color("3c82c4")))
	_fill_rect(img, 36, 14, 5, 18, Color("222b2e"))
	return _tex(img)


func _make_plant() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_circle(img, 25, 26, 17, Color(0, 0, 0, 0.20))
	_fill_circle(img, 24, 24, 15, Color("8f5336"), INK, 2.2)
	for a in 6:
		var ang := float(a) * TAU / 6.0
		_fill_circle(img, 24.0 + cos(ang) * 9.0, 24.0 + sin(ang) * 9.0, 8.5, Color("3f824a"), INK, 1.8)
	_fill_circle(img, 24, 24, 7.5, Color("56a35e"), INK, 1.5)
	return _tex(img)


func _make_power_gen() -> ImageTexture:
	var img := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	# Steel base plate (straight out of Screenshot 2!)
	_fill_rrect(img, 6, 6, 116, 116, 6, Color("b8c0c4"), INK, 3.0)
	_fill_rrect(img, 22, 22, 84, 84, 12, Color("7d8a91"), INK, 2.8)
	_fill_circle(img, 64, 64, 34, Color("d69d3a"), INK, 2.6)
	_fill_circle(img, 64, 64, 24, Color("5a666e"), INK, 2.0)
	# Bright yellow lightning bolt icon
	_draw_seg(img, Vector2(68, 44), Vector2(56, 64), 7.0, Color("ffe042"))
	_draw_seg(img, Vector2(56, 64), Vector2(70, 64), 6.0, Color("ffe042"))
	_draw_seg(img, Vector2(70, 64), Vector2(58, 84), 7.0, Color("ffe042"))
	# Corner yellow capacitor lamps
	for p in [Vector2(16, 16), Vector2(112, 16), Vector2(16, 112), Vector2(112, 112)]:
		_fill_circle(img, p.x, p.y, 7.0, Color("f2d049"), INK, 2.0)
	return _tex(img)


func _make_laundry_cart() -> ImageTexture:
	var img := Image.create_empty(64, 60, false, Image.FORMAT_RGBA8)
	for x in [14.0, 49.0]:
		_fill_circle(img, x, 49, 5, Color("4a4239"), INK, 2.0)
	_fill_rrect(img, 7, 9, 50, 37, 4, Color("535649"), INK, 3.0)
	_fill_rrect(img, 10, 11, 44, 27, 4, Color("7a735f"), INK, 2.0)
	_fill_rrect(img, 15, 14, 33, 20, 3, Color("bbab8d"), Color("776754"), 1.8)
	for y in [20, 26]:
		_draw_seg(img, Vector2(18, y), Vector2(45, y), 1.4, Color("887b64"))
	_fill_rect(img, 11, 38, 42, 3, Color("8c7c63"))
	return _tex(img)


func _make_tray_rack() -> ImageTexture:
	var img := Image.create_empty(64, 60, false, Image.FORMAT_RGBA8)
	_fill_rrect(img, 6, 8, 52, 48, 3, Color("524b41"), INK, 3.0)
	for y in [13.0, 25.0, 37.0]:
		_fill_rrect(img, 13, y, 37, 8, 2, Color("b0a18a"), INK, 1.6)
		_fill_rect(img, 16, y + 2, 31, 2, Color("dbcaac"))
	_fill_rect(img, 8, 12, 4, 38, Color("81745f"))
	_fill_rect(img, 53, 12, 3, 38, Color("81745f"))
	return _tex(img)


func _make_air_compressor() -> ImageTexture:
	var img := Image.create_empty(64, 60, false, Image.FORMAT_RGBA8)
	_fill_rrect(img, 9, 40, 46, 13, 3, Color("3c352e"), INK, 2.0)
	_fill_rrect(img, 5, 23, 54, 25, 11, Color("926342"), INK, 3.0)
	_draw_seg(img, Vector2(15, 28), Vector2(50, 28), 2.6, Color("bc906a"))
	_fill_rrect(img, 12, 10, 27, 18, 3, Color("615950"), INK, 2.0)
	for i in [17.0, 23.0, 29.0]:
		_fill_rect(img, i, 13, 3, 9, Color("302922"))
	_fill_circle(img, 47, 21, 7, Color("c0ae8a"), INK, 2.0)
	_draw_seg(img, Vector2(46, 22), Vector2(49, 18), 1.5, Color("945041"))
	return _tex(img)


func _make_office_desk() -> ImageTexture:
	var img := Image.create_empty(144, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 6, 8, 134, 46, 4, Color(0, 0, 0, 0.22))
	_fill_rrect(img, 4, 6, 136, 44, 4, Color("996e47"), INK, 2.8)
	# Blotter pad, documents, monitor
	_fill_rrect(img, 42, 14, 52, 28, 2, Color("2c453a"), INK, 1.8)
	_fill_rrect(img, 14, 14, 20, 24, 1, Color("f5efd8"), INK, 1.4)
	_fill_rrect(img, 104, 14, 26, 20, 3, Color("3c4952"), INK, 1.8)
	_fill_rrect(img, 108, 18, 18, 12, 1, Color("6de0bf"))
	return _tex(img)


func _make_watchtower() -> ImageTexture:
	var img := Image.create_empty(112, 112, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 10, 12, 96, 96, 6, Color(0, 0, 0, 0.28))
	_fill_rrect(img, 8, 8, 96, 96, 6, Color("5e696e"), INK, 3.2)
	_fill_rrect(img, 18, 18, 76, 76, 4, Color("3b444a"), INK, 2.4)
	_fill_circle(img, 56, 56, 18, Color("ffe294"), INK, 2.4)
	return _tex(img)


func _make_pine_tree() -> ImageTexture:
	var img := Image.create_empty(96, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_circle(img, 51, 52, 36, Color(0, 0, 0, 0.22))
	for i in 7:
		var a := float(i) * TAU / 7.0
		_fill_circle(img, 48.0 + cos(a) * 18.0, 48.0 + sin(a) * 18.0, 20.0, Color("3a5e3c"), INK, 2.4)
	_fill_circle(img, 48, 48, 23, Color("4c784b"), INK, 2.0)
	_fill_circle(img, 45, 44, 13, Color("61915c"))
	return _tex(img)


func _make_boat() -> ImageTexture:
	var img := Image.create_empty(192, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_ellipse(img, 98, 52, 86, 38, Color(0, 0, 0, 0.25))
	_fill_ellipse(img, 96, 48, 86, 38, Color("6b4a32"), INK, 3.5)
	_fill_ellipse(img, 96, 48, 74, 28, Color("99704d"), INK, 2.2)
	# Dark hull breach showing damage before timber repair
	_fill_ellipse(img, 96, 48, 16, 11, Color("261d17"), INK, 2.0)
	for bx in [62.0, 126.0]:
		_fill_rrect(img, bx - 9, 20, 18, 56, 2, Color("b88d63"), INK, 2.0)
	_draw_seg(img, Vector2(46, 30), Vector2(142, 66), 5.0, Color("d4b587"))
	return _tex(img)


func _make_boat_repaired() -> ImageTexture:
	var img := Image.create_empty(192, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_ellipse(img, 98, 52, 86, 38, Color(0, 0, 0, 0.28))
	_fill_ellipse(img, 96, 48, 86, 38, Color("7d5536"), INK, 3.5)
	_fill_ellipse(img, 96, 48, 74, 28, Color("b5875c"), INK, 2.2)
	# Fresh golden repaired timber patch in center hull
	_fill_rrect(img, 74, 34, 44, 28, 3, Color("e3b464"), INK, 2.2)
	for bx in [62.0, 126.0]:
		_fill_rrect(img, bx - 9, 20, 18, 56, 2, Color("d1a574"), INK, 2.0)
	_draw_seg(img, Vector2(44, 28), Vector2(144, 68), 5.0, Color("f0d29c"))
	return _tex(img)


func _make_dock_lever() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 8, 10, 32, 28, 4, Color("485963"), INK, 2.6)
	_fill_rect(img, 20, 14, 8, 20, Color("20282e"))
	_fill_circle(img, 24, 18, 6.5, Color("f2c44e"), INK, 2.2)
	return _tex(img)


func _make_gym_bench() -> ImageTexture:
	var img := Image.create_empty(96, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 4, 4, 88, 56, 5, Color("2c343b"), INK, 2.4)
	# Red padded bench cushion
	_fill_rrect(img, 18, 20, 60, 24, 4, Color("a83228"), INK, 2.4)
	# Chrome barbell & cast iron plates lying across the rack end
	_draw_seg(img, Vector2(28, 8), Vector2(28, 56), 4.0, Color("d4e0e6"))
	_fill_rrect(img, 21, 7, 14, 8, 2, Color("181d22"), INK, 1.8)
	_fill_rrect(img, 21, 49, 14, 8, 2, Color("181d22"), INK, 1.8)
	return _tex(img)


func _make_gym_rack() -> ImageTexture:
	var img := Image.create_empty(84, 40, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 4, 6, 76, 28, 4, Color("46545e"), INK, 2.4)
	for dx in [16.0, 34.0, 52.0, 68.0]:
		_fill_circle(img, dx, 14.0, 5.5, Color("1d2329"), INK, 1.6)
		_fill_circle(img, dx, 26.0, 5.5, Color("1d2329"), INK, 1.6)
		_draw_seg(img, Vector2(dx, 14.0), Vector2(dx, 26.0), 3.0, Color("ccd8de"))
	return _tex(img)


func _make_cctv_cam() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_circle(img, 14, 24, 7.5, Color("3c4952"), INK, 2.2)
	_fill_rrect(img, 14, 15, 24, 18, 4, Color("c1bba8"), INK, 2.4)
	_fill_rrect(img, 36, 17, 7, 14, 2, Color("20282e"), INK, 2.0)
	_fill_circle(img, 24, 24, 3.2, Color("ff4742"))
	return _tex(img)


func _make_panel(screen: Color) -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 6, 6, 36, 36, 4, Color("3d4952"), INK, 2.6)
	_fill_rrect(img, 11, 10, 26, 16, 2, screen, INK, 1.8)
	for kx in [14, 22, 30]:
		_fill_rect(img, float(kx), 31, 4, 5, Color("c2ac88"))
	return _tex(img)


func _make_tunnel_sprite(stage: int) -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	if stage == 0:
		# Subtle cracked weak tile marker in the cell floor
		_fill_rrect(img, 10, 10, 44, 44, 4, Color(0.24, 0.22, 0.19, 0.25), Color("595046"), 2.0)
		_draw_seg(img, Vector2(18, 22), Vector2(36, 34), 2.2, Color("38312a"))
		_draw_seg(img, Vector2(36, 34), Vector2(46, 26), 1.8, Color("38312a"))
		_draw_seg(img, Vector2(30, 30), Vector2(24, 45), 1.8, Color("38312a"))
	elif stage == 1:
		# Stage 1: cracked pit + small dirt rim
		_fill_ellipse(img, 32, 32, 22, 19, Color("7d5c3e"), INK, 2.4)
		_fill_ellipse(img, 32, 33, 13, 10, Color("38291d"), INK, 2.0)
		for p in [Vector2(16, 20), Vector2(48, 24), Vector2(20, 46), Vector2(45, 44)]:
			_fill_circle(img, p.x, p.y, 3.2, Color("9c7854"), INK, 1.2)
	elif stage == 2:
		# Stage 2: deep excavation hole + wooden shoring plank
		_fill_ellipse(img, 32, 32, 26, 23, Color("6e4f34"), INK, 2.6)
		_fill_ellipse(img, 32, 32, 18, 15, Color("201812"), INK, 2.2)
		_fill_rrect(img, 14, 16, 36, 6, 1, Color("b0804f"), INK, 1.8)
		_fill_rrect(img, 14, 42, 36, 6, 1, Color("b0804f"), INK, 1.8)
	else:
		# Stage 3 (OPEN): iconic Prison Architect escape tunnel shaft with ladder!
		_fill_ellipse(img, 32, 32, 28, 26, Color("6b4c32"), INK, 2.8)
		_fill_ellipse(img, 32, 32, 21, 19, Color("111214"), INK, 2.4)
		# Wooden ladder descending into the tunnel shaft
		_draw_seg(img, Vector2(24, 15), Vector2(24, 49), 4.0, Color("c4925c"))
		_draw_seg(img, Vector2(40, 15), Vector2(40, 49), 4.0, Color("c4925c"))
		for ry in [21.0, 29.0, 37.0, 45.0]:
			_draw_seg(img, Vector2(24, ry), Vector2(40, ry), 3.2, Color("d9ad77"))
	return _tex(img)


func _make_tunnel_exit_closed() -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_ellipse(img, 32, 32, 20, 16, Color(0.62, 0.50, 0.34, 0.55), Color("7a6140"), 1.8)
	return _tex(img)



func _build_characters() -> void:
	char_shadow = _make_char_shadow()
	guard_torch = _make_guard_torch()
	for kind in InmateArt.PROFILES:
		characters[kind] = InmateArt.make_set(kind)
	characters["timber_carry"] = _make_timber_carry()


func _make_char_shadow() -> ImageTexture:
	var img := Image.create_empty(64, 32, false, Image.FORMAT_RGBA8)
	_fill_ellipse(img, 32, 16, 27, 12, Color(0, 0, 0, 0.08))
	_fill_ellipse(img, 32, 16, 24, 10, Color(0, 0, 0, 0.16))
	_fill_ellipse(img, 32, 16, 21, 8, Color(0, 0, 0, 0.11))
	return _tex(img)


func _make_guard_torch() -> ImageTexture:
	# Grip at (12, 16), lens pointing right. Rotate around the grip.
	var img := Image.create_empty(48, 32, false, Image.FORMAT_RGBA8)
	_fill_rrect(img, 6, 12, 20, 8, 2, Color("566673"), INK, 2.5)
	_fill_rrect(img, 20, 9, 10, 14, 2, Color("334451"), INK, 2.5)
	_fill_circle(img, 30, 16, 15, Color("ffdb5338"))
	_fill_circle(img, 30, 16, 9, Color("ffde7978"))
	_fill_rrect(img, 27, 10, 6, 12, 2, Color("fffce0"), Color("ffd66b"), 1.5)
	return _tex(img)


func _make_timber_carry() -> ImageTexture:
	var img := Image.create_empty(84, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 4, 5, 76, 14, 3, Color("b8844f"), INK, 2.6)
	_draw_seg(img, Vector2(12, 12), Vector2(72, 12), 1.6, Color("8a5d32"))
	return _tex(img)


func _build_items() -> void:
	items["concealable"] = _make_spoon_icon()
	items["discreet"] = _make_key_icon()
	items["bulky"] = _make_plank_icon()
	items["metal_spoon"] = items["concealable"]
	items["garden_trowel"] = _make_trowel_icon()
	items["duct_tape"] = _make_tape_icon()
	items["copper_wire"] = _make_wire_icon()
	items["service_key"] = items["discreet"]
	items["boat_timber"] = items["bulky"]
	items["note"] = _make_note_icon()
	items["flimsy_shovel"] = _make_long_tool("shovel")
	items["flimsy_pickaxe"] = _make_long_tool("pickaxe")
	items["crowbar"] = _make_long_tool("crowbar")
	items["inmate_uniform"] = _make_uniform_icon(Color("b47643"))
	items["guard_outfit"] = _make_uniform_icon(Color("64645a"))
	items["timber_brace"] = _make_supply_icon("brace")
	items["metal_sheet"] = _make_supply_icon("sheet")
	items["soil_bag"] = _make_supply_icon("bag")
	items["blue_ink"] = _make_supply_icon("ink")
	items["distractor"] = _make_laundry_cart()


func _make_long_tool(kind: String) -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	var shaft_a := Vector2(11, 37)
	var shaft_b := Vector2(33, 14)
	var bar := Color("a56a4c") if kind == "crowbar" else Color("b18b5f")
	_draw_seg(img, shaft_a, shaft_b, 7.0, INK)
	_draw_seg(img, shaft_a, shaft_b, 4.3, bar)
	match kind:
		"shovel":
			_fill_ellipse(img, 33, 13, 9.5, 6.6, Color("9b9e91"), INK, 2.0)
			_draw_seg(img, Vector2(29, 15), Vector2(37, 10), 1.4, Color("c2baaa"))
			_fill_ellipse(img, 10, 39, 5, 3.5, Color("7a6046"), INK, 2.0)
		"pickaxe":
			for tip in [Vector2(22, 8), Vector2(41, 24)]:
				_draw_seg(img, shaft_b, tip, 6.5, INK)
				_draw_seg(img, shaft_b, tip, 3.8, Color("9a998c"))
			_fill_circle(img, 32, 14, 3.5, Color("6c6d63"), INK, 1.0)
		"crowbar":
			_draw_seg(img, shaft_b, Vector2(38, 12), 7.0, INK)
			_draw_seg(img, Vector2(38, 12), Vector2(41, 17), 6.5, INK)
			_draw_seg(img, shaft_b, Vector2(38, 12), 4.3, bar)
			_draw_seg(img, Vector2(38, 12), Vector2(41, 17), 4.0, bar)
	return _tex(img)


func _make_uniform_icon(cloth: Color) -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	_fill_rrect(img, 6, 12, 36, 16, 5, cloth.darkened(0.25), INK, 2.0)
	_fill_rrect(img, 12, 9, 24, 31, 4, cloth, INK, 2.0)
	_draw_seg(img, Vector2(23, 16), Vector2(23, 37), 1.5, INK)
	_draw_seg(img, Vector2(16, 12), Vector2(23, 19), 2.4, cloth.lightened(0.24))
	_draw_seg(img, Vector2(31, 12), Vector2(24, 19), 2.4, cloth.lightened(0.24))
	_fill_rect(img, 26, 22, 6, 4, cloth.darkened(0.21))
	return _tex(img)


func _make_supply_icon(kind: String) -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	match kind:
		"brace":
			_fill_rrect(img, 8, 24, 32, 12, 2, Color("8c6441"), INK, 2.0)
			_fill_rrect(img, 8, 15, 32, 12, 2, Color("b78c5e"), INK, 2.0)
			for x in [14.0, 34.0]:
				_fill_rect(img, x, 14, 4, 23, Color("5f6159"))
				_fill_circle(img, x + 2, 19, 1.2, Color("c2b9a2"))
		"sheet":
			_fill_rrect(img, 8, 10, 31, 29, 2, Color("777970"), INK, 2.4)
			for x in [12.0, 20.0, 28.0]:
				_draw_seg(img, Vector2(x, 14), Vector2(x + 5, 34), 1.1, Color("a8a594"))
		"bag":
			_fill_ellipse(img, 24, 30, 14, 12, Color("988163"), INK, 2.0)
			_fill_rrect(img, 17, 11, 14, 13, 3, Color("b3a17d"), INK, 1.8)
			_draw_seg(img, Vector2(16, 21), Vector2(32, 21), 3.0, Color("5f4c38"))
			_draw_seg(img, Vector2(17, 28), Vector2(16, 35), 1.5, Color("6d5943"))
		"ink":
			_fill_rrect(img, 13, 19, 22, 21, 4, Color("526b78"), INK, 2.0)
			_fill_rrect(img, 18, 8, 12, 12, 2, Color("817767"), INK, 2.0)
			_fill_rect(img, 16, 24, 16, 9, Color("b4a98d"))
			_fill_circle(img, 24, 28, 2, Color("42576a"))
	return _tex(img)


func _make_wire_icon() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_ellipse(img, 24, 24, 13, 11, Color.TRANSPARENT, INK, 5.0)
	# Coiled copper wire
	_fill_ellipse(img, 24, 24, 12, 10, Color.TRANSPARENT, Color("d97a41"), 3.2)
	_fill_ellipse(img, 24, 24, 7.5, 6, Color.TRANSPARENT, Color("f2a566"), 2.4)
	_draw_seg(img, Vector2(12, 31), Vector2(17, 27), 2.4, Color("f2a566"))
	_draw_seg(img, Vector2(31, 20), Vector2(36, 15), 2.4, Color("f2a566"))
	return _tex(img)


func _make_spoon_icon() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_draw_seg(img, Vector2(15, 34), Vector2(28, 21), 6.0, INK)
	_draw_seg(img, Vector2(15, 34), Vector2(28, 21), 3.1, Color("a9a495"))
	_fill_ellipse(img, 31, 17, 8, 6, Color("c2baaa"), INK, 2.2)
	return _tex(img)


func _make_trowel_icon() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	# Wooden grip (top-right)
	_draw_seg(img, Vector2(27, 21), Vector2(36, 12), 7.0, INK)
	_draw_seg(img, Vector2(27, 21), Vector2(36, 12), 4.6, Color("c98a4b"))
	# Steel ferrule + wide pointed spade blade (bottom-left)
	_draw_seg(img, Vector2(23, 25), Vector2(28, 20), 4.2, Color("9eb3bf"))
	_fill_ellipse(img, 18, 30, 9.0, 6.2, Color("c4d7e0"), INK, 2.2)
	_draw_seg(img, Vector2(11, 36), Vector2(22, 26), 2.4, Color("edf6fa"))
	return _tex(img)


func _make_tape_icon() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_circle(img, 24, 24, 13.0, Color("b4c2c9"), INK, 2.4)
	_fill_circle(img, 24, 24, 6.2, Color("6e553b"), INK, 2.0)
	_fill_circle(img, 24, 24, 3.6, Color("172129"))
	_fill_rrect(img, 26, 30, 12, 6, 1, Color("d4e0e6"), INK, 1.6)
	return _tex(img)


func _make_key_icon() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_circle(img, 16, 24, 7.5, Color("f5cf5b"), INK, 2.2)
	_fill_circle(img, 16, 24, 2.8, Color("241e10"))
	_fill_rrect(img, 22, 21, 17, 6, 2, Color("f5cf5b"), INK, 2.0)
	_fill_rrect(img, 30, 26, 4, 6, 1, Color("f5cf5b"), INK, 1.5)
	_fill_rrect(img, 35, 26, 4, 5, 1, Color("f5cf5b"), INK, 1.5)
	return _tex(img)


func _make_plank_icon() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 8, 18, 32, 12, 2, Color("c48a52"), INK, 2.2)
	_draw_seg(img, Vector2(12, 24), Vector2(36, 24), 1.5, Color("7a4e26"))
	return _tex(img)


func _make_note_icon() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 11, 8, 26, 32, 3, Color("f5e9c6"), INK, 2.4)
	for ly in [16, 22, 28]:
		_draw_seg(img, Vector2(16, ly), Vector2(32, ly), 2.2, Color("7a6646"))
	return _tex(img)


func _make_light_glow(sz: int) -> ImageTexture:
	var img := Image.create_empty(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	for y in sz:
		for x in sz:
			var d := Vector2(float(x) + 0.5 - half, float(y) + 0.5 - half).length() / half
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 2.1) * 0.32
			img.set_pixel(x, y, Color(1.0, 0.55, 0.19, a))
	return _tex(img)
