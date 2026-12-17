extends RefCounted

# Procedural HD-2D pixel-art textures, materials, and character/item spritesheets.
# All assets are generated crisp at low resolution with NEAREST filtering.

var textures := {}
var materials := {}
var character_frames := {}
var item_textures := {}


func build_all() -> void:
	textures["floor_cell"] = _make_stone_floor(Color("34424d"), Color("28343d"), Color("3f505d"))
	textures["floor_gallery"] = _make_stone_floor(Color("45545e"), Color("35424b"), Color("536570"))
	textures["floor_yard"] = _make_yard_floor(Color("7b8554"), Color("687347"), Color("8e9962"), Color("b09b6c"))
	textures["floor_path"] = _make_stone_floor(Color("8a8778"), Color("726f61"), Color("9e9b8b"))
	textures["floor_wood"] = _make_wood_floor(Color("8b6a4e"), Color("6e523b"), Color("a17d5e"))
	textures["floor_sand"] = _make_yard_floor(Color("d6b885"), Color("c2a370"), Color("e3c898"), Color("b08e5c"))
	textures["floor_water"] = _make_water_tex()
	textures["wall_side"] = _make_brick_wall(Color("5d6c75"), Color("434f57"), Color("788891"))
	textures["wall_top"] = _make_wall_top(Color("26313a"), Color("3a4854"))
	textures["crate"] = _make_crate_tex()
	textures["table"] = _make_wood_floor(Color("997254"), Color("75543c"), Color("b58b69"))
	textures["counter"] = _make_stone_floor(Color("7c9294"), Color("5f7476"), Color("9db5b7"))
	textures["bookshelf"] = _make_bookshelf_tex()
	textures["locker"] = _make_locker_tex()
	textures["bed"] = _make_bed_tex()
	textures["door_closed"] = _make_door_tex(Color("9c7c48"), Color("6b512a"))
	textures["door_restricted"] = _make_door_tex(Color("9e5446"), Color("693228"))
	textures["panel_idle"] = _make_panel_tex(Color("4c6b78"))
	textures["panel_active"] = _make_panel_tex(Color("e8c468"))
	textures["panel_error"] = _make_panel_tex(Color("e05850"))
	textures["panel_accepted"] = _make_panel_tex(Color("5cd69a"))

	for key_var in textures:
		var key: String = str(key_var)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = textures[key]
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		mat.roughness = 0.88 if key != "floor_water" else 0.35
		mat.metallic = 0.15 if key in ["counter", "locker"] else 0.0
		materials[key] = mat

	character_frames["Navigator"] = [
		_make_character(Color("3fb59d"), Color("2a7d6c"), Color("334454"), Color("d9a97c"), Color("3a2b24"), false, 0),
		_make_character(Color("3fb59d"), Color("2a7d6c"), Color("334454"), Color("d9a97c"), Color("3a2b24"), false, 1),
	]
	character_frames["Smuggler"] = [
		_make_character(Color("e38b47"), Color("ad6028"), Color("363a45"), Color("cfa074"), Color("292320"), false, 0),
		_make_character(Color("e38b47"), Color("ad6028"), Color("363a45"), Color("cfa074"), Color("292320"), false, 1),
	]
	character_frames["Prisoner"] = [
		_make_character(Color("7b8fa3"), Color("5a6c7e"), Color("3a424d"), Color("d4a882"), Color("4a3b30"), false, 0),
		_make_character(Color("7b8fa3"), Color("5a6c7e"), Color("3a424d"), Color("d4a882"), Color("4a3b30"), false, 1),
	]
	character_frames["Guard"] = [
		_make_character(Color("263d59"), Color("18283b"), Color("1b2430"), Color("deb287"), Color("152233"), true, 0),
		_make_character(Color("263d59"), Color("18283b"), Color("1b2430"), Color("deb287"), Color("152233"), true, 1),
	]

	item_textures["concealable"] = _make_spoon_icon()
	item_textures["discreet"] = _make_key_icon()
	item_textures["bulky"] = _make_plank_icon()
	item_textures["note"] = _make_note_icon()
	item_textures["distractor"] = _make_cart_icon()


func tinted_material(base_key: String, tint: Color) -> StandardMaterial3D:
	var cache_key := base_key + "_" + tint.to_html(false)
	if not materials.has(cache_key):
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = textures[base_key]
		mat.albedo_color = tint
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		mat.roughness = 0.88
		materials[cache_key] = mat
	return materials[cache_key]


func _to_tex(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)


func _make_stone_floor(base: Color, seam: Color, hi: Color) -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(base)
	for x in 16:
		img.set_pixel(x, 0, seam)
		img.set_pixel(x, 8, seam)
		if x % 3 == 1:
			img.set_pixel(x, 1, hi)
			img.set_pixel(x, 9, hi)
	for y in 16:
		var sx := 0 if y < 8 else 8
		img.set_pixel(sx, y, seam)
	for p in [Vector2i(4, 3), Vector2i(12, 5), Vector2i(6, 12), Vector2i(14, 14)]:
		img.set_pixel(p.x, p.y, hi)
	for p in [Vector2i(10, 2), Vector2i(3, 13), Vector2i(13, 11)]:
		img.set_pixel(p.x, p.y, seam)
	return _to_tex(img)


func _make_yard_floor(base: Color, dark: Color, light: Color, dirt: Color) -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(base)
	for y in 16:
		for x in 16:
			var h := (x * 37 + y * 17) % 19
			if h == 0 or h == 5:
				img.set_pixel(x, y, dark)
			elif h == 2 or h == 9:
				img.set_pixel(x, y, light)
			elif h == 13:
				img.set_pixel(x, y, dirt)
	return _to_tex(img)


func _make_wood_floor(base: Color, seam: Color, hi: Color) -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(base)
	for y in [0, 4, 8, 12]:
		for x in 16:
			img.set_pixel(x, y, seam)
			if y + 1 < 16 and (x + y) % 4 == 0:
				img.set_pixel(x, y + 1, hi)
	img.set_pixel(5, 2, seam)
	img.set_pixel(11, 6, seam)
	img.set_pixel(3, 10, seam)
	img.set_pixel(13, 14, seam)
	return _to_tex(img)


func _make_water_tex() -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color("245c73"))
	for y in 16:
		for x in 16:
			if (y == 3 and x >= 2 and x <= 6) or (y == 11 and x >= 9 and x <= 14):
				img.set_pixel(x, y, Color("569db3"))
			elif (y == 7 and x >= 6 and x <= 9) or (y == 14 and x >= 1 and x <= 4):
				img.set_pixel(x, y, Color("387d96"))
	return _to_tex(img)


func _make_brick_wall(base: Color, mortar: Color, hi: Color) -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(base)
	for y in 16:
		var shade := 1.0 - float(y) * 0.018
		for x in 16:
			var col := base * shade
			col.a = 1.0
			img.set_pixel(x, y, col)
	for y in [0, 4, 8, 12]:
		for x in 16:
			img.set_pixel(x, y, mortar)
			if y == 0:
				img.set_pixel(x, 1, hi)
	for y in 16:
		@warning_ignore("integer_division")
		var offset := 0 if (y / 4) % 2 == 0 else 8
		img.set_pixel(offset, y, mortar)
		img.set_pixel((offset + 8) % 16, y, mortar)
	return _to_tex(img)


func _make_wall_top(base: Color, edge: Color) -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(base)
	for i in 16:
		img.set_pixel(i, 0, edge)
		img.set_pixel(i, 15, edge)
		img.set_pixel(0, i, edge)
		img.set_pixel(15, i, edge)
	return _to_tex(img)


func _make_crate_tex() -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	var wood := Color("9c6c42")
	var dark := Color("694526")
	var hi := Color("bf8d5e")
	img.fill(wood)
	for i in 16:
		img.set_pixel(i, 0, dark)
		img.set_pixel(i, 15, dark)
		img.set_pixel(0, i, dark)
		img.set_pixel(15, i, dark)
		img.set_pixel(i, 1, hi)
		img.set_pixel(1, i, hi)
		img.set_pixel(i, 14, dark)
		img.set_pixel(14, i, dark)
	for i in range(2, 14):
		img.set_pixel(i, i, dark)
		img.set_pixel(15 - i, i, dark)
		if i + 1 < 14:
			img.set_pixel(i, i + 1, hi)
	return _to_tex(img)


func _make_bookshelf_tex() -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	var wood := Color("6b4932")
	img.fill(wood)
	var books := [Color("b84a39"), Color("3e7a6d"), Color("d4a84f"), Color("4a6382"), Color("9c6482")]
	for row in [2, 9]:
		for x in range(2, 14):
			var c: Color = books[(x + row) % books.size()]
			for dy in 5:
				img.set_pixel(x, row + dy, c if dy > 0 else c.lightened(0.2))
	return _to_tex(img)


func _make_locker_tex() -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color("667c80"))
	for i in 16:
		img.set_pixel(i, 0, Color("3c4c4f"))
		img.set_pixel(i, 15, Color("3c4c4f"))
		img.set_pixel(0, i, Color("3c4c4f"))
		img.set_pixel(15, i, Color("3c4c4f"))
	for y in [3, 5, 7]:
		for x in range(4, 12):
			img.set_pixel(x, y, Color("2d3a3d"))
	img.set_pixel(12, 10, Color("c8d6d9"))
	img.set_pixel(12, 11, Color("c8d6d9"))
	return _to_tex(img)


func _make_bed_tex() -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color("637365"))
	for y in 16:
		for x in 16:
			if x == 0 or x == 15 or y == 0 or y == 15:
				img.set_pixel(x, y, Color("394542"))
			elif x >= 2 and x <= 5 and y >= 3 and y <= 12:
				img.set_pixel(x, y, Color("e6dec5"))
			elif x == 6:
				img.set_pixel(x, y, Color("8a9987"))
	return _to_tex(img)


func _make_door_tex(base: Color, dark: Color) -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(base)
	for i in 16:
		img.set_pixel(i, 0, dark)
		img.set_pixel(i, 15, dark)
		img.set_pixel(0, i, dark)
		img.set_pixel(15, i, dark)
		img.set_pixel(i, 8, dark)
	for x in [4, 8, 12]:
		for y in range(2, 7):
			img.set_pixel(x, y, Color("1f2a30"))
	return _to_tex(img)


func _make_panel_tex(screen: Color) -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color("344048"))
	for y in range(3, 10):
		for x in range(3, 13):
			img.set_pixel(x, y, screen)
	for x in [4, 8, 11]:
		img.set_pixel(x, 12, Color("d6e2e6"))
	return _to_tex(img)


func _make_character(shirt: Color, shade: Color, pants: Color, skin: Color, hair: Color, is_guard: bool, step: int) -> ImageTexture:
	var img := Image.create_empty(16, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var outline := Color("121920")

	# Helper closure to paint a pixel safely.
	var px := func(x: int, y: int, c: Color) -> void:
		if x >= 0 and x < 16 and y >= 0 and y < 24:
			img.set_pixel(x, y, c)

	# Head & hair/cap (y: 3..10)
	for y in range(4, 11):
		for x in range(5, 11):
			px.call(x, y, skin)
	# Hair or guard cap
	for x in range(4, 12):
		px.call(x, 3, hair)
		px.call(x, 4, hair)
	if is_guard:
		for x in range(5, 11):
			px.call(x, 2, hair.lightened(0.15))
		for x in range(4, 12):
			px.call(x, 5, Color("111822"))  # cap visor
		px.call(7, 3, Color("f0c850"))      # cap badge
		px.call(8, 3, Color("f0c850"))
	else:
		px.call(5, 5, hair)
		px.call(10, 5, hair)
	# Eyes
	px.call(6, 7, outline)
	px.call(9, 7, outline)

	# Torso & arms (y: 11..17)
	for y in range(11, 18):
		for x in range(4, 12):
			var c := shade if (x == 4 or x == 11 or y == 17) else shirt
			px.call(x, y, c)
	if is_guard:
		px.call(9, 13, Color("f0c850"))  # chest badge
		for x in range(5, 11):
			px.call(x, 16, Color("141a21"))  # belt
	# Hands
	px.call(4, 16, skin)
	px.call(11, 16, skin)

	# Legs & shoes (y: 18..22), alternating step offset
	var left_y := 18 if step == 0 else 17
	var right_y := 18 if step == 1 else 17
	for dy in 4:
		px.call(5, left_y + dy, pants)
		px.call(6, left_y + dy, pants)
		px.call(9, right_y + dy, pants)
		px.call(10, right_y + dy, pants)
	px.call(5, left_y + 4, outline)
	px.call(6, left_y + 4, outline)
	px.call(9, right_y + 4, outline)
	px.call(10, right_y + 4, outline)

	# Crisp 1px dark outline around non-transparent silhouette.
	var copy: Image = img.duplicate()
	for y in 24:
		for x in 16:
			if copy.get_pixel(x, y).a > 0.0:
				continue
			var adj := false
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and nx < 16 and ny >= 0 and ny < 24 and copy.get_pixel(nx, ny).a > 0.0:
					adj = true
					break
			if adj:
				img.set_pixel(x, y, outline)
	return _to_tex(img)


func _make_spoon_icon() -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var hi := Color("e6f2f5")
	var mid := Color("9bb4bd")
	var out := Color("162026")
	for y in range(3, 8):
		for x in range(6, 10):
			img.set_pixel(x, y, hi if x == 7 else mid)
	for y in range(8, 14):
		img.set_pixel(7, y, hi)
		img.set_pixel(8, y, mid)
	return _outline_icon(img, out)


func _make_key_icon() -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var gold := Color("f5cf5b")
	var dark := Color("b88b28")
	for y in range(4, 9):
		for x in range(3, 8):
			if not (x == 5 and y == 6):
				img.set_pixel(x, y, gold)
	for x in range(8, 14):
		img.set_pixel(x, 6, gold)
		img.set_pixel(x, 7, dark)
	img.set_pixel(11, 8, gold)
	img.set_pixel(13, 8, gold)
	img.set_pixel(13, 9, dark)
	return _outline_icon(img, Color("1a150b"))


func _make_plank_icon() -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(5, 11):
		for x in range(2, 14):
			img.set_pixel(x, y, Color("c48d58") if y == 6 else Color("9e6b3d"))
	img.set_pixel(4, 7, Color("3d2918"))
	img.set_pixel(11, 8, Color("3d2918"))
	return _outline_icon(img, Color("1c120a"))


func _make_note_icon() -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(3, 13):
		for x in range(4, 12):
			img.set_pixel(x, y, Color("f0deb0"))
	for y in [5, 7, 9]:
		for x in range(5, 11):
			img.set_pixel(x, y, Color("7a6343"))
	return _outline_icon(img, Color("1f1911"))


func _make_cart_icon() -> ImageTexture:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(5, 11):
		for x in range(3, 13):
			img.set_pixel(x, y, Color("d4a44a") if y == 5 else Color("8b9ca3"))
	img.set_pixel(4, 12, Color("20282e"))
	img.set_pixel(11, 12, Color("20282e"))
	return _outline_icon(img, Color("141a20"))


func _outline_icon(img: Image, outline: Color) -> ImageTexture:
	var copy: Image = img.duplicate()
	for y in 16:
		for x in 16:
			if copy.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and nx < 16 and ny >= 0 and ny < 16 and copy.get_pixel(nx, ny).a > 0.0:
					img.set_pixel(x, y, outline)
					break
	return _to_tex(img)
