extends RefCounted

# Procedural Prison Architect 1-inspired high-resolution 2D vector/ink assets.
# Generates clean anti-aliased textures with bold dark outlines (#181c22),
# weathered concrete/tile floors, brick-fronted walls, detailed room furniture,
# overhead ceiling light glows, and multi-directional Prison Architect characters.

const INK := Color("181c22")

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
	floors["cell"] = _make_concrete(Color("c6bfb4"), Color("aca496"), Color("d4cec4"), 11, true)
	floors["gallery"] = _make_concrete(Color("c2bbb0"), Color("a49c8e"), Color("d0cac0"), 23, true)
	floors["corridor"] = _make_concrete(Color("bab3a8"), Color("9d9587"), Color("c8c1b6"), 37, true)
	floors["canteen"] = _make_checker(Color("d4cdc2"), Color("c5bdb0"), Color("b2aa9c"), 41)
	floors["wood"] = _make_wood_floor(Color("b6936c"), Color("9f7c56"), Color("785a3c"))
	floors["yard"] = _make_grass(Color("7b8c56"), Color("657544"), Color("8e9f66"), Color("9e906b"))
	floors["path"] = _make_paving(Color("bfb8ac"), Color("a69f93"), Color("d1cbc0"))
	floors["security"] = _make_checker(Color("b8c1c7"), Color("aab4ba"), Color("8e989e"), 53)
	floors["maintenance"] = _make_concrete(Color("b5b1a5"), Color("948f82"), Color("c5c1b5"), 67, true)
	floors["storage"] = _make_concrete(Color("bfb49d"), Color("9f947e"), Color("cdc3ae"), 79, true)
	floors["perimeter"] = _make_paving(Color("aeb5b8"), Color("939b9e"), Color("c0c7ca"))
	floors["sand"] = _make_grass(Color("d9c293"), Color("c5ac7c"), Color("e6d2a6"), Color("b89d6c"))
	floors["dock"] = _make_dock_planks()
	floors["water"] = _make_water()


func _make_concrete(base: Color, grime: Color, hi: Color, seed_val: int, joints: bool) -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var n1 := _smooth_noise(float(x), float(y), 0.08, seed_val)
			var n2 := _smooth_noise(float(x), float(y), 0.22, seed_val + 5)
			var c := base.lerp(grime, clampf((n1 - 0.45) * 1.4, 0.0, 0.55))
			c = c.lerp(hi, clampf((0.42 - n2) * 0.6, 0.0, 0.25))
			if joints and (x == 0 or y == 0):
				c = c.darkened(0.11)
			img.set_pixel(x, y, c)
	return _tex(img)


func _make_checker(a: Color, b: Color, grout: Color, seed_val: int) -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var tile_a := ((x / 32) + (y / 32)) % 2 == 0
			var base := a if tile_a else b
			var n := _smooth_noise(float(x), float(y), 0.12, seed_val)
			var c := base.darkened((n - 0.5) * 0.08)
			if x % 32 == 0 or y % 32 == 0:
				c = grout
			img.set_pixel(x, y, c)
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


func _make_paving(base: Color, seam: Color, hi: Color) -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var n := _smooth_noise(float(x), float(y), 0.15, 131)
			var c := base.darkened((n - 0.5) * 0.09)
			if x == 0 or y == 0 or x == 32 or y == 32:
				c = seam
			elif x == 1 or y == 1 or x == 33 or y == 33:
				c = hi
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


func _make_water() -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var w := sin(float(x) * 0.18 + float(y) * 0.08) * 0.5 + 0.5
			var n := _smooth_noise(float(x) * 0.5, float(y) * 1.5, 0.14, 173)
			var c := Color("34687d").lerp(Color("458299"), w * 0.45 + n * 0.25)
			if (y == 14 and x >= 10 and x <= 28) or (y == 44 and x >= 34 and x <= 56):
				c = Color("7bb5c9")
			img.set_pixel(x, y, c)
	return _tex(img)


# --- Prison Architect 1 Walls (Concrete Top + Brick Front Facade) ---

func _build_walls() -> void:
	walls["top"] = _make_wall_tile(false)
	walls["front"] = _make_wall_tile(true)


func _make_wall_tile(show_brick_front: bool) -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	var cap_col := Color("dcd8d0")
	var cap_shade := Color("ccc7be")
	var split_y := 42 if show_brick_front else 64

	# Top concrete cap
	for y in split_y:
		for x in 64:
			var n := _smooth_noise(float(x), float(y), 0.14, 211)
			img.set_pixel(x, y, cap_col.lerp(cap_shade, n * 0.45))

	if show_brick_front:
		# Crisp dark horizontal line separating top cap from terracotta brick face
		_fill_rect(img, 0, split_y - 2, 64, 3, INK)
		# Classic Prison Architect terracotta brick facade (3 courses)
		var mortar := Color("d6cab8")
		var bricks := [Color("b56441"), Color("a35435"), Color("c2734c"), Color("944a2e")]
		_fill_rect(img, 0, split_y + 1, 64, 64 - split_y - 1, mortar)
		var row_h := 7
		for r in 3:
			var ry := split_y + 1 + r * row_h
			var offset := 0 if r % 2 == 0 else 8
			for bx in range(-8, 64, 16):
				var bc: Color = bricks[(r * 3 + ((bx + 16) / 16)) % bricks.size()]
				_fill_rect(img, float(bx + offset + 1), float(ry), 14.0, float(row_h - 1), bc)
		# Crisp dark bottom ink edge
		_fill_rect(img, 0, 61, 64, 3, INK)
	return _tex(img)


# --- Detailed Prison Architect 1 Props ---

func _build_props() -> void:
	props["bed"] = _make_bed()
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
	props["office_desk"] = _make_office_desk()
	props["watchtower"] = _make_watchtower()
	props["pine_tree"] = _make_pine_tree()
	props["boat"] = _make_boat()
	props["boat_repaired"] = _make_boat_repaired()
	props["dock_lever"] = _make_dock_lever()
	props["gym_bench"] = _make_gym_bench()
	props["gym_rack"] = _make_gym_rack()
	props["cctv_cam"] = _make_cctv_cam()
	props["panel_idle"] = _make_panel(Color("4c788a"))
	props["panel_active"] = _make_panel(Color("f2cc5a"))
	props["panel_error"] = _make_panel(Color("e8564a"))
	props["panel_accepted"] = _make_panel(Color("4fd992"))
	props["tunnel_mark"] = _make_tunnel_sprite(0)
	props["tunnel_stage1"] = _make_tunnel_sprite(1)
	props["tunnel_stage2"] = _make_tunnel_sprite(2)
	props["tunnel_open"] = _make_tunnel_sprite(3)
	props["tunnel_exit_closed"] = _make_tunnel_exit_closed()


func _make_bed() -> ImageTexture:
	var img := Image.create_empty(128, 56, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	# Soft drop shadow
	_fill_rrect(img, 6, 8, 118, 44, 5, Color(0, 0, 0, 0.22))
	# Wooden bed frame
	_fill_rrect(img, 4, 4, 120, 46, 5, Color("8c6543"), INK, 3.0)
	# White sheet mattress
	_fill_rrect(img, 10, 9, 108, 36, 3, Color("ebe7dc"), INK, 2.0)
	# Iconic Prison Architect sky-blue blanket
	_fill_rrect(img, 42, 9, 76, 36, 3, Color("5da8cc"), INK, 2.0)
	# Folded sheet cuff & blanket shadow fold
	_fill_rect(img, 42, 10, 8, 34, Color("8ac6e0"))
	_draw_seg(img, Vector2(49, 10), Vector2(49, 44), 1.8, Color("3c7c9c"))
	# Plump white pillow
	_fill_rrect(img, 14, 12, 24, 30, 6, Color("f7f4ec"), INK, 2.0)
	_draw_seg(img, Vector2(20, 18), Vector2(30, 36), 1.5, Color("d4cfc3"))
	return _tex(img)


func _make_toilet_sink() -> ImageTexture:
	var img := Image.create_empty(56, 56, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	# Porcelain cistern against north wall
	_fill_rrect(img, 10, 4, 36, 15, 3, Color("e6e4de"), INK, 2.4)
	# Porcelain toilet bowl
	_fill_ellipse(img, 28, 33, 14, 17, Color("f2f0ea"), INK, 2.4)
	_fill_ellipse(img, 28, 34, 8, 10, Color("9cb8c9"), INK, 1.6)
	# Flush knob
	_fill_circle(img, 28, 11, 2.5, Color("8f9ca3"), INK, 1.2)
	return _tex(img)


func _make_rug_red() -> ImageTexture:
	var img := Image.create_empty(96, 68, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	# Tassel fringe on left & right
	for y in range(6, 62, 6):
		_fill_rect(img, 2, float(y), 6, 3, Color("e8d297"))
		_fill_rect(img, 88, float(y), 6, 3, Color("e8d297"))
	# Crimson Persian rug body
	_fill_rrect(img, 7, 4, 82, 60, 2, Color("b83428"), INK, 2.2)
	# Gold ornate border & central diamond medallion
	_fill_rrect(img, 13, 10, 70, 48, 2, Color("d44032"), Color("e6b84c"), 3.0)
	_fill_rrect(img, 21, 18, 54, 32, 2, Color("9e2920"), Color("e6b84c"), 2.0)
	_fill_circle(img, 48, 34, 9.5, Color("e6b84c"), Color("821f17"), 2.0)
	_fill_circle(img, 48, 34, 4.5, Color("b83428"))
	return _tex(img)


func _make_desk_chair() -> ImageTexture:
	var img := Image.create_empty(68, 56, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	# Wooden desk
	_fill_rrect(img, 4, 4, 60, 26, 3, Color("a67c52"), INK, 2.4)
	# Paper & pen on desk
	_fill_rrect(img, 12, 9, 16, 14, 1, Color("f5f0e1"), INK, 1.4)
	_fill_rrect(img, 36, 9, 18, 12, 2, Color("48637a"), INK, 1.5)
	# Tucked-in blue prison chair
	_fill_rrect(img, 20, 32, 26, 19, 5, Color("3b6a94"), INK, 2.4)
	_fill_rrect(img, 22, 44, 22, 7, 3, Color("294e70"), INK, 1.8)
	return _tex(img)


func _make_drain_grate() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 4, 4, 40, 40, 3, Color("5a6369"), INK, 2.2)
	for x in range(10, 40, 6):
		_fill_rect(img, float(x), 9, 3, 30, Color("262d32"))
	_fill_rect(img, 8, 22, 32, 4, Color("6c767d"))
	return _tex(img)


func _make_pool_table() -> ImageTexture:
	var img := Image.create_empty(84, 132, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 6, 8, 76, 122, 6, Color(0, 0, 0, 0.24))
	_fill_rrect(img, 4, 4, 76, 122, 6, Color("6e492c"), INK, 3.0)
	_fill_rrect(img, 13, 13, 58, 104, 3, Color("28874b"), INK, 2.0)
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
	_fill_rect(img, 2, 62, 80, 6, Color("dce5e8"))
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
	var img := Image.create_empty(256, 56, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 4, 6, 248, 46, 4, Color(0, 0, 0, 0.22))
	_fill_rrect(img, 4, 4, 248, 44, 4, Color("b4c0c4"), INK, 3.0)
	_fill_rect(img, 8, 38, 240, 6, Color("8f9ca1"))
	var foods := [Color("6da649"), Color("c95a3c"), Color("e3c252"), Color("9e6b43"), Color("d98c45")]
	for i in 5:
		var tx := 14.0 + float(i) * 47.0
		_fill_rrect(img, tx, 9, 40, 26, 3, Color("7d8b91"), INK, 2.0)
		_fill_rrect(img, tx + 4, 13, 32, 18, 2, foods[i], INK, 1.4)
	return _tex(img)


func _make_canteen_table() -> ImageTexture:
	var img := Image.create_empty(192, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	# Top & bottom benches (classic Prison Architect canteen bench)
	_fill_rrect(img, 10, 2, 172, 11, 2, Color("a68868"), INK, 2.0)
	_fill_rrect(img, 10, 51, 172, 11, 2, Color("a68868"), INK, 2.0)
	# Tabletop
	_fill_rrect(img, 4, 16, 184, 32, 3, Color("c4a47e"), INK, 2.8)
	# Silver food trays
	for tx in [22.0, 74.0, 128.0]:
		_fill_rrect(img, tx, 22, 30, 18, 2, Color("d4dee0"), INK, 1.6)
		_fill_rect(img, tx + 4, 25, 9, 11, Color("e0c058"))
		_fill_rect(img, tx + 16, 25, 9, 11, Color("6ca34b"))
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
	_fill_rrect(img, 4, 4, 104, 40, 3, Color("6f838c"), INK, 2.8)
	for i in 3:
		var lx := 8.0 + float(i) * 33.0
		_fill_rrect(img, lx, 8, 30, 32, 2, Color("8499a3"), INK, 1.8)
		_fill_rect(img, lx + 6, 13, 18, 3, Color("3c494f"))
		_fill_rect(img, lx + 6, 19, 18, 3, Color("3c494f"))
		_fill_rect(img, lx + 22, 33, 4, 5, Color("dce5e8"))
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
	_fill_rrect(img, 6, 6, 32, 32, 4, Color("e6ecee"), INK, 2.4)
	_fill_circle(img, 22, 22, 11, Color("6ec7eb"), INK, 2.0)
	_fill_circle(img, 19, 19, 4, Color("b8ebff"))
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
	var img := Image.create_empty(56, 44, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 5, 5, 46, 34, 4, Color("a6ad4e"), INK, 2.6)
	_fill_rrect(img, 10, 10, 32, 24, 2, Color("d4d689"), INK, 1.8)
	_fill_rect(img, 45, 9, 5, 26, Color("485259"))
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
	_fill_rrect(img, 14, 15, 24, 18, 4, Color("e6ecee"), INK, 2.4)
	_fill_rrect(img, 36, 17, 7, 14, 2, Color("20282e"), INK, 2.0)
	_fill_circle(img, 24, 24, 3.2, Color("ff4742"))
	return _tex(img)


func _make_panel(screen: Color) -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 6, 6, 36, 36, 4, Color("3d4952"), INK, 2.6)
	_fill_rrect(img, 11, 10, 26, 16, 2, screen, INK, 1.8)
	for kx in [14, 22, 30]:
		_fill_rect(img, float(kx), 31, 4, 5, Color("dce5e8"))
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


# --- Prison Architect 1 Characters (Crisp 96x96 Vector/Ink Sprites) ---

func _build_characters() -> void:
	char_shadow = _make_char_shadow()
	guard_torch = _make_guard_torch()
	characters["Navigator"] = _make_character_set(Color("2fa891"), Color("217a69"), Color("e3b891"), Color("33261f"), false)
	characters["Smuggler"] = _make_character_set(Color("e67d32"), Color("b85a1c"), Color("d9ad84"), Color("24201d"), false)
	characters["Guard"] = _make_character_set(Color("244154"), Color("182d3b"), Color("e6bd95"), Color("162636"), true)
	characters["Prisoner"] = _make_character_set(Color("d68849"), Color("a6632d"), Color("d9b08c"), Color("4a382c"), false)
	characters["Athlete"] = _make_character_set(Color("5d788c"), Color("3f5566"), Color("d6a47c"), Color("292320"), false)
	characters["Hustler"] = _make_character_set(Color("8f7b44"), Color("66562b"), Color("e3b994"), Color("2b1f1a"), false)
	characters["Brawler"] = _make_character_set(Color("b34836"), Color("7d2d20"), Color("d19f78"), Color("1c1918"), false)
	characters["Bookworm"] = _make_character_set(Color("9c8565"), Color("735f45"), Color("e6be9a"), Color("4a3b2c"), false)
	characters["Cook"] = _make_character_set(Color("edeae0"), Color("c4bfb0"), Color("e3b891"), Color("f5f3ec"), false)
	characters["hand_light"] = _make_hand(Color("e3b891"))
	characters["hand_med"] = _make_hand(Color("d9ad84"))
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


func _make_hand(skin: Color) -> ImageTexture:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_circle(img, 12, 12, 7.5, skin, INK, 2.6)
	return _tex(img)


func _make_timber_carry() -> ImageTexture:
	var img := Image.create_empty(84, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_rrect(img, 4, 5, 76, 14, 3, Color("b8844f"), INK, 2.6)
	_draw_seg(img, Vector2(12, 12), Vector2(72, 12), 1.6, Color("8a5d32"))
	return _tex(img)


func _make_character_set(shirt: Color, shade: Color, skin: Color, hair: Color, is_guard: bool) -> Dictionary:
	return {
		"front": _make_pa_char(shirt, shade, skin, hair, is_guard, "front"),
		"back": _make_pa_char(shirt, shade, skin, hair, is_guard, "back"),
		"side": _make_pa_char(shirt, shade, skin, hair, is_guard, "side"),
	}


func _make_pa_char(shirt: Color, shade: Color, skin: Color, hair: Color, is_guard: bool, facing: String) -> ImageTexture:
	var img := Image.create_empty(96, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)

	# Rounded pill torso/jumpsuit body (Prison Architect 1 classic silhouette)
	if facing == "side":
		_fill_rrect(img, 32, 42, 32, 40, 14, shirt, INK, 3.2)
		_fill_rrect(img, 34, 68, 28, 12, 5, shade)
		if is_guard:
			_fill_rect(img, 34, 65, 28, 6, Color("141a21"))
	else:
		_fill_rrect(img, 24, 42, 48, 40, 16, shirt, INK, 3.2)
		# Subtle lower tunic/belt shading
		_fill_rrect(img, 27, 68, 42, 12, 6, shade)
		if is_guard:
			_fill_rect(img, 26, 65, 44, 6, Color("141a21"))
			if facing == "front":
				_fill_rect(img, 45, 65, 6, 6, Color("e8c454"))
				_fill_circle(img, 58, 54, 4.5, Color("f0c850"), INK, 1.5)
				# White undershirt V-collar
				_fill_ellipse(img, 48, 45, 7, 4, Color("e6ecee"))
		elif facing == "front":
			# Prison jumpsuit collar V & pocket line
			_fill_ellipse(img, 48, 45, 8, 4, shade)
			_fill_rrect(img, 54, 52, 10, 8, 2, shade, INK, 1.4)

	# Crisp round Prison Architect head (y center ~ 28)
	_fill_circle(img, 48, 29, 17.5, skin, INK, 3.2)

	if is_guard:
		# Iconic Prison Architect Police Cap (flat wide crown + shiny dark visor + gold badge)
		_fill_ellipse(img, 48, 18, 21, 9, Color("1e3547"), INK, 3.0)
		_fill_rrect(img, 30, 18, 36, 8, 3, Color("162736"), INK, 2.4)
		if facing == "front":
			_fill_ellipse(img, 48, 26, 17, 4.5, Color("111820"), INK, 2.0)
			_fill_circle(img, 48, 17, 3.8, Color("f2cb52"), INK, 1.2)
			# Eyes under visor
			_fill_circle(img, 41, 33, 2.5, INK)
			_fill_circle(img, 55, 33, 2.5, INK)
		elif facing == "side":
			_fill_ellipse(img, 58, 25, 13, 4.0, Color("111820"), INK, 2.0)
			_fill_circle(img, 56, 17, 3.2, Color("f2cb52"), INK, 1.2)
			_fill_circle(img, 56, 33, 2.5, INK)
	else:
		# Hair / beanie cap
		if facing == "back":
			_fill_circle(img, 48, 26, 16.5, hair, INK, 2.6)
		elif facing == "side":
			_fill_ellipse(img, 44, 18, 16, 9, hair, INK, 2.6)
			_fill_circle(img, 57, 31, 2.6, INK)
		else:
			_fill_ellipse(img, 48, 17, 16.5, 8.5, hair, INK, 2.6)
			# Expressive Prison Architect eyes
			_fill_circle(img, 41, 31, 2.6, INK)
			_fill_circle(img, 55, 31, 2.6, INK)

	return _tex(img)


# --- Crisp Outlined Item Icons (48x48) ---

func _build_items() -> void:
	items["concealable"] = _make_spoon_icon()
	items["discreet"] = _make_key_icon()
	items["bulky"] = _make_plank_icon()
	items["metal_spoon"] = items["concealable"]
	items["copper_wire"] = _make_wire_icon()
	items["service_key"] = items["discreet"]
	items["boat_timber"] = items["bulky"]
	items["note"] = _make_note_icon()
	items["distractor"] = _make_laundry_cart()


func _make_wire_icon() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_circle(img, 24, 24, 20, Color(0.08, 0.14, 0.18, 0.72), Color("7ae8c8"), 2.4)
	# Gleaming coiled copper wire rings
	_fill_ellipse(img, 24, 24, 12, 10, Color.TRANSPARENT, Color("d97a41"), 3.2)
	_fill_ellipse(img, 24, 24, 7.5, 6, Color.TRANSPARENT, Color("f2a566"), 2.4)
	_draw_seg(img, Vector2(12, 31), Vector2(17, 27), 2.4, Color("f2a566"))
	_draw_seg(img, Vector2(31, 20), Vector2(36, 15), 2.4, Color("f2a566"))
	return _tex(img)


func _make_spoon_icon() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_circle(img, 24, 24, 20, Color(0.08, 0.14, 0.18, 0.72), Color("7ae8c8"), 2.4)
	_draw_seg(img, Vector2(15, 34), Vector2(28, 21), 5.0, Color("d4e2e6"))
	_draw_seg(img, Vector2(15, 34), Vector2(28, 21), 2.0, INK)
	_fill_ellipse(img, 31, 17, 8, 6, Color("ebf5f7"), INK, 2.2)
	return _tex(img)


func _make_key_icon() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_circle(img, 24, 24, 20, Color(0.14, 0.12, 0.06, 0.75), Color("f5cf5b"), 2.4)
	_fill_circle(img, 16, 24, 7.5, Color("f5cf5b"), INK, 2.2)
	_fill_circle(img, 16, 24, 2.8, Color("241e10"))
	_fill_rrect(img, 22, 21, 17, 6, 2, Color("f5cf5b"), INK, 2.0)
	_fill_rrect(img, 30, 26, 4, 6, 1, Color("f5cf5b"), INK, 1.5)
	_fill_rrect(img, 35, 26, 4, 5, 1, Color("f5cf5b"), INK, 1.5)
	return _tex(img)


func _make_plank_icon() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	_fill_circle(img, 24, 24, 20, Color(0.18, 0.10, 0.06, 0.75), Color("ff9e6b"), 2.4)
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
			img.set_pixel(x, y, Color(1.0, 0.94, 0.72, a))
	return _tex(img)
