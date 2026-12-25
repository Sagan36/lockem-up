extends RefCounted

# Procedural props, escape stations, character accessories, and item icons.

const P := preload("res://scripts/world/pa_primitives.gd")
const INK := P.INK


static func build_props() -> Dictionary:
	var props := {}
	var atlas: Texture2D = preload("res://assets/industrial/shift-props.png")
	var names := [
		"ore", "support", "drums", "boxing", "workshop", "kitchen", "crate", "bed", "locker"
	]
	for i in names.size():
		var icon := AtlasTexture.new()
		icon.atlas = atlas
		@warning_ignore("integer_division")
		icon.region = Rect2(i % 3 * 418, i / 3 * 418, 418, 418)
		icon.filter_clip = true
		props[names[i]] = icon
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
	return props


static func build_items(props: Dictionary) -> Dictionary:
	var items := {}
	_load_item_grid(
		items,
		preload("res://assets/industrial/inmate-kit.png"),
		[
			"service_key",
			"keyring",
			"knife",
			"copper_wire",
			"flimsy_pickaxe",
			"flimsy_shovel",
			"screwdriver",
			"wrench",
			"hammer",
			"pliers",
			"duct_tape",
			"flashlight",
			"padlock",
			"note",
			"id_card",
			"water",
			"bandage",
			"soap",
			"canned_food",
			"inmate_uniform",
		],
		[0, 284, 554, 817, 1103, 1402],
		[0, 289, 579, 836, 1122]
	)
	_load_item_grid(
		items,
		preload("res://assets/industrial/shift-tools.png"),
		[
			"",
			"",
			"garden_trowel",
			"crowbar",
			"",
			"",
			"",
			"metal_spoon",
			"",
			"metal_sheet",
			"boat_timber",
			"",
			"mining",
			"tool_rack",
			"shop",
			"harvest",
		],
		[0, 313, 625, 943, 1254],
		[0, 318, 623, 930, 1254]
	)
	for key in ["boxing", "workshop", "kitchen"]:
		items[key] = props[key]
	items["concealable"] = items.metal_spoon
	items["discreet"] = items.service_key
	items["bulky"] = items.boat_timber
	items["guard_outfit"] = _make_uniform_icon(Color("64645a"))
	items["timber_brace"] = _make_supply_icon("brace")
	items["soil_bag"] = _make_supply_icon("bag")
	items["blue_ink"] = _make_supply_icon("ink")
	items["distractor"] = props["laundry_cart"]
	return items


static func make_char_shadow() -> ImageTexture:
	var img := Image.create_empty(64, 32, false, Image.FORMAT_RGBA8)
	P.fill_ellipse(img, 32, 16, 27, 12, Color(0, 0, 0, 0.08))
	P.fill_ellipse(img, 32, 16, 24, 10, Color(0, 0, 0, 0.16))
	P.fill_ellipse(img, 32, 16, 21, 8, Color(0, 0, 0, 0.11))
	return P.tex(img)


static func make_guard_torch() -> ImageTexture:
	var img := Image.create_empty(48, 32, false, Image.FORMAT_RGBA8)
	P.fill_rrect(img, 6, 12, 20, 8, 2, Color("566673"), INK, 2.5)
	P.fill_rrect(img, 20, 9, 10, 14, 2, Color("334451"), INK, 2.5)
	P.fill_circle(img, 30, 16, 15, Color("ffdb5338"))
	P.fill_circle(img, 30, 16, 9, Color("ffde7978"))
	P.fill_rrect(img, 27, 10, 6, 12, 2, Color("fffce0"), Color("ffd66b"), 1.5)
	return P.tex(img)


static func make_timber_carry() -> ImageTexture:
	var img := Image.create_empty(84, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 4, 5, 76, 14, 3, Color("b8844f"), INK, 2.6)
	P.draw_seg(img, Vector2(12, 12), Vector2(72, 12), 1.6, Color("8a5d32"))
	return P.tex(img)


static func _load_item_grid(
	items: Dictionary, atlas: Texture2D, names: Array, xs: Array, ys: Array
) -> void:
	var columns := xs.size() - 1
	for i in names.size():
		if names[i] == "":
			continue
		var icon := AtlasTexture.new()
		icon.atlas = atlas
		var col := i % columns
		@warning_ignore("integer_division")
		var row := i / columns
		icon.region = Rect2(xs[col], ys[row], xs[col + 1] - xs[col], ys[row + 1] - ys[row])
		icon.filter_clip = true
		items[names[i]] = icon


static func _make_cage_lamp() -> ImageTexture:
	var img := Image.create_empty(68, 56, false, Image.FORMAT_RGBA8)
	P.fill_rrect(img, 27, 0, 14, 21, 2, Color("6b4732"), INK, 3.0)
	P.fill_ellipse(img, 34, 37, 28, 15, Color("29170ee0"))
	P.fill_rrect(img, 8, 15, 52, 33, 12, Color("a75923"), INK, 3.0)
	P.fill_rrect(img, 11, 21, 46, 23, 9, Color("e49d48"), Color("523019"), 2.0)
	P.fill_ellipse(img, 34, 32, 13, 10, Color("ffda81"))
	P.draw_seg(img, Vector2(11, 30), Vector2(57, 30), 3.0, Color("4a2d1f"))
	for x in [20.0, 34.0, 48.0]:
		P.draw_seg(img, Vector2(x, 21), Vector2(x, 43), 2.3, Color("493022"))
	P.fill_rrect(img, 13, 13, 42, 9, 3, Color("76533a"), INK, 2.0)
	return P.tex(img)


static func _make_toilet_sink() -> ImageTexture:
	var img := Image.create_empty(62, 70, false, Image.FORMAT_RGBA8)
	P.fill_rrect(img, 10, 12, 46, 55, 9, Color("1c1613a0"))
	P.fill_rrect(img, 9, 5, 42, 25, 4, Color("867f70"), INK, 2.5)
	P.fill_rrect(img, 12, 7, 36, 14, 3, Color("b4a994"), Color("645d52"), 1.8)
	P.fill_ellipse(img, 30, 14, 11, 3, Color("777468"))
	P.draw_seg(img, Vector2(29, 6), Vector2(29, 13), 3.0, Color("d0c3ac"))
	P.fill_rrect(img, 20, 30, 22, 33, 6, Color("776e60"), INK, 2.0)
	P.fill_ellipse(img, 31, 41, 16, 15, Color("b1a895"), INK, 2.5)
	P.fill_ellipse(img, 31, 41, 10, 9, Color("555b56"), Color("756d5e"), 1.6)
	P.fill_ellipse(img, 31, 44, 5, 3, Color("707970"))
	return P.tex(img)


static func _make_rug_red() -> ImageTexture:
	var img := Image.create_empty(96, 68, false, Image.FORMAT_RGBA8)
	P.fill_rrect(img, 5, 4, 86, 60, 2, Color("483631"), INK, 2.0)
	P.fill_rrect(img, 9, 8, 78, 52, 1, Color("604338"), Color("8c6b4c"), 2.0)
	for y in range(12, 58, 4):
		P.fill_rect(img, 12, y, 72, 1, Color("af80532e"))
	return P.tex(img)


static func _make_desk_chair() -> ImageTexture:
	var img := Image.create_empty(68, 56, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 4, 4, 60, 26, 3, Color("a67c52"), INK, 2.4)
	P.fill_rrect(img, 12, 9, 16, 14, 1, Color("f5f0e1"), INK, 1.4)
	P.fill_rrect(img, 36, 9, 18, 12, 2, Color("626353"), INK, 1.5)
	P.fill_rrect(img, 20, 32, 26, 19, 5, Color("5f5e54"), INK, 2.4)
	P.fill_rrect(img, 22, 44, 22, 7, 3, Color("3b3e39"), INK, 1.8)
	return P.tex(img)


static func _make_drain_grate() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 4, 4, 40, 40, 3, Color("665c4d"), INK, 2.2)
	for x in range(10, 40, 6):
		P.fill_rect(img, float(x), 9, 3, 30, Color("262d32"))
	P.fill_rect(img, 8, 22, 32, 4, Color("8a7961"))
	return P.tex(img)


static func _make_pool_table() -> ImageTexture:
	var img := Image.create_empty(84, 132, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 6, 8, 76, 122, 6, Color(0, 0, 0, 0.24))
	P.fill_rrect(img, 4, 4, 76, 122, 6, Color("6e492c"), INK, 3.0)
	P.fill_rrect(img, 13, 13, 58, 104, 3, Color("1d6651"), INK, 2.0)
	P.fill_rrect(img, 17, 17, 50, 96, 3, Color("23765f"), Color("104838"), 2.0)
	P.draw_seg(img, Vector2(18, 90), Vector2(66, 90), 0.9, Color("c4d5b68f"))
	for x in [8, 76]:
		for y in range(25, 115, 13):
			P.fill_circle(img, x, y, 1.4, Color("d5bd85"))
	for pt in [
		Vector2(15, 15),
		Vector2(69, 15),
		Vector2(14, 65),
		Vector2(70, 65),
		Vector2(15, 115),
		Vector2(69, 115),
	]:
		P.fill_circle(img, pt.x, pt.y, 4.5, INK)
	P.fill_circle(img, 42, 92, 3.8, Color("f5f4f0"), INK, 1.2)
	P.fill_circle(img, 42, 44, 3.6, Color("e6c843"), INK, 1.2)
	P.fill_circle(img, 36, 38, 3.6, Color("d94538"), INK, 1.2)
	P.fill_circle(img, 48, 38, 3.6, Color("3c7bd9"), INK, 1.2)
	P.draw_seg(img, Vector2(20, 108), Vector2(64, 52), 3.0, Color("d9b37c"))
	return P.tex(img)


static func _make_ping_pong() -> ImageTexture:
	var img := Image.create_empty(84, 132, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 6, 8, 76, 122, 4, Color(0, 0, 0, 0.22))
	P.fill_rrect(img, 4, 4, 76, 122, 4, Color("1f7d94"), INK, 3.0)
	P.fill_rrect(img, 9, 9, 66, 112, 1, Color.TRANSPARENT, Color("eef4f5"), 2.0)
	P.fill_rect(img, 41, 9, 2, 112, Color("eef4f5"))
	P.fill_rect(img, 2, 62, 80, 6, Color("c2ac88"))
	P.fill_rrect(img, 2, 62, 80, 6, 1, Color.TRANSPARENT, INK, 1.8)
	return P.tex(img)


static func _make_foosball() -> ImageTexture:
	var img := Image.create_empty(76, 116, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 8, 4, 60, 108, 4, Color("8a613c"), INK, 2.8)
	P.fill_rrect(img, 14, 10, 48, 96, 2, Color("328c4e"), INK, 1.8)
	P.fill_circle(img, 38, 58, 9, Color.TRANSPARENT, Color("eef2eb"), 1.6)
	for i in 6:
		var ry := 22.0 + float(i) * 14.5
		P.draw_seg(img, Vector2(2, ry), Vector2(74, ry), 2.4, Color("b8c4c9"))
		var team := Color("d94538") if i % 2 == 0 else Color("3b78cf")
		for px in [24.0, 38.0, 52.0]:
			P.fill_circle(img, px, ry, 3.6, team, INK, 1.2)
	return P.tex(img)


static func _make_canteen_counter() -> ImageTexture:
	var img := Image.create_empty(256, 80, false, Image.FORMAT_RGBA8)
	P.fill_rrect(img, 9, 24, 245, 55, 6, Color("14100db5"))
	P.fill_rrect(img, 5, 37, 245, 36, 3, Color("595749"), INK, 3.0)
	for x in [9.0, 70.0, 131.0, 192.0]:
		P.fill_rrect(img, x, 47, 54, 22, 1, Color("67614e"), Color("30261c"), 1.4)
		P.fill_circle(img, x + 47, 54, 1.8, Color("b18a5e"))
	P.fill_rrect(img, 3, 5, 250, 45, 4, Color("8f8776"), INK, 3.0)
	P.fill_rect(img, 8, 41, 240, 4, Color("b3a087"))
	var foods := [
		Color("c49b58"), Color("9b6039"), Color("af8747"), Color("746f4c"), Color("905535")
	]
	for i in 5:
		var x := 13.0 + i * 47.0
		P.fill_rrect(img, x, 11, 42, 27, 3, Color("6f6759"), INK, 2.0)
		P.fill_rrect(img, x + 4, 15, 34, 18, 2, foods[i], Color("493926"), 1.4)
		for j in 17:
			var morsel := Vector2(x + 7 + P.hash_2d(i, j, 23) * 28, 17 + P.hash_2d(j, i, 19) * 13)
			var food: Color = foods[i]
			P.fill_circle(img, morsel.x, morsel.y, 1.0 + P.hash_2d(j, i, 42), food.lightened(0.17))
	return P.tex(img)


static func _make_canteen_table() -> ImageTexture:
	var img := Image.create_empty(192, 88, false, Image.FORMAT_RGBA8)
	P.fill_rrect(img, 14, 14, 175, 72, 4, Color("13100cab"))
	for leg in [24.0, 155.0]:
		P.fill_rrect(img, leg, 32, 12, 52, 2, Color("524237"), INK, 2.0)
	for y in [6.0, 68.0]:
		P.fill_rrect(img, 10, y, 172, 12, 2, Color("83634b"), INK, 2.0)
		P.draw_seg(img, Vector2(17, y + 3), Vector2(175, y + 3), 1.0, Color("ab8762"))
		for screw in [17.0, 175.0]:
			P.fill_circle(img, screw, y + 6, 1.6, Color("c6ae8d"), INK, 0.9)
	P.fill_rrect(img, 4, 23, 184, 39, 3, Color("443b31"), INK, 2.8)
	P.fill_rrect(img, 4, 21, 184, 33, 3, Color("71695a"), INK, 2.2)
	P.draw_seg(img, Vector2(8, 23), Vector2(184, 23), 1.3, Color("ab9479"))
	for i in 80:
		var x := 9 + P.hash_2d(i, 2, 31) * 171
		var y := 25 + P.hash_2d(i, 5, 32) * 24
		P.fill_rect(img, x, y, 1 + P.hash_2d(i, 7, 33) * 4, 1, Color("ad805560"))
	for tx in [22.0, 74.0, 128.0]:
		P.fill_rrect(img, tx, 28, 24, 15, 2, Color("b7ae9a"), INK, 1.2)
		P.fill_rect(img, tx + 3, 30, 7, 10, Color("b5934e"))
		P.fill_rect(img, tx + 12, 30, 8, 10, Color("778253"))
		P.fill_ellipse(img, tx + 31, 35, 3.4, 4.3, Color("a89a81"), INK, 1.2)
		P.fill_ellipse(img, tx + 31, 33.2, 2.1, 1.3, Color("504435"))
	return P.tex(img)


static func _make_bookshelf() -> ImageTexture:
	var img := Image.create_empty(112, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 4, 4, 104, 40, 3, Color("7a5436"), INK, 2.8)
	var cols := [
		Color("c4473b"),
		Color("387d6b"),
		Color("deb047"),
		Color("3e6494"),
		Color("995c7e"),
		Color("d47c42"),
	]
	for i in 11:
		P.fill_rrect(img, 10.0 + float(i) * 8.5, 10, 7.2, 28, 1, cols[i % cols.size()], INK, 1.2)
	return P.tex(img)


static func _make_water_cooler() -> ImageTexture:
	var img := Image.create_empty(44, 44, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 6, 6, 32, 32, 4, Color("c1bba8"), INK, 2.4)
	P.fill_circle(img, 22, 22, 11, Color("788f91"), INK, 2.0)
	P.fill_circle(img, 19, 19, 4, Color("bbcbc7"))
	return P.tex(img)


static func _make_vending() -> ImageTexture:
	var img := Image.create_empty(48, 60, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 4, 4, 40, 52, 4, Color("3c5947"), INK, 2.6)
	P.fill_rrect(img, 9, 9, 24, 34, 2, Color("9ce8cf"), INK, 1.8)
	var row_cols := {15: Color("d9594c"), 23: Color("e3b949"), 31: Color("3c82c4")}
	for y in row_cols:
		P.fill_rect(img, 12, float(y), 18, 4, row_cols[y])
	P.fill_rect(img, 36, 14, 5, 18, Color("222b2e"))
	return P.tex(img)


static func _make_plant() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_circle(img, 25, 26, 17, Color(0, 0, 0, 0.20))
	P.fill_circle(img, 24, 24, 15, Color("8f5336"), INK, 2.2)
	for a in 6:
		var ang := float(a) * TAU / 6.0
		P.fill_circle(
			img, 24.0 + cos(ang) * 9.0, 24.0 + sin(ang) * 9.0, 8.5, Color("3f824a"), INK, 1.8
		)
	P.fill_circle(img, 24, 24, 7.5, Color("56a35e"), INK, 1.5)
	return P.tex(img)


static func _make_power_gen() -> ImageTexture:
	var img := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 6, 6, 116, 116, 6, Color("b8c0c4"), INK, 3.0)
	P.fill_rrect(img, 22, 22, 84, 84, 12, Color("7d8a91"), INK, 2.8)
	P.fill_circle(img, 64, 64, 34, Color("d69d3a"), INK, 2.6)
	P.fill_circle(img, 64, 64, 24, Color("5a666e"), INK, 2.0)
	P.draw_seg(img, Vector2(68, 44), Vector2(56, 64), 7.0, Color("ffe042"))
	P.draw_seg(img, Vector2(56, 64), Vector2(70, 64), 6.0, Color("ffe042"))
	P.draw_seg(img, Vector2(70, 64), Vector2(58, 84), 7.0, Color("ffe042"))
	for pt in [Vector2(16, 16), Vector2(112, 16), Vector2(16, 112), Vector2(112, 112)]:
		P.fill_circle(img, pt.x, pt.y, 7.0, Color("f2d049"), INK, 2.0)
	return P.tex(img)


static func _make_laundry_cart() -> ImageTexture:
	var img := Image.create_empty(64, 60, false, Image.FORMAT_RGBA8)
	for x in [14.0, 49.0]:
		P.fill_circle(img, x, 49, 5, Color("4a4239"), INK, 2.0)
	P.fill_rrect(img, 7, 9, 50, 37, 4, Color("535649"), INK, 3.0)
	P.fill_rrect(img, 10, 11, 44, 27, 4, Color("7a735f"), INK, 2.0)
	P.fill_rrect(img, 15, 14, 33, 20, 3, Color("bbab8d"), Color("776754"), 1.8)
	for y in [20, 26]:
		P.draw_seg(img, Vector2(18, y), Vector2(45, y), 1.4, Color("887b64"))
	P.fill_rect(img, 11, 38, 42, 3, Color("8c7c63"))
	return P.tex(img)


static func _make_tray_rack() -> ImageTexture:
	var img := Image.create_empty(64, 60, false, Image.FORMAT_RGBA8)
	P.fill_rrect(img, 6, 8, 52, 48, 3, Color("524b41"), INK, 3.0)
	for y in [13.0, 25.0, 37.0]:
		P.fill_rrect(img, 13, y, 37, 8, 2, Color("b0a18a"), INK, 1.6)
		P.fill_rect(img, 16, y + 2, 31, 2, Color("dbcaac"))
	P.fill_rect(img, 8, 12, 4, 38, Color("81745f"))
	P.fill_rect(img, 53, 12, 3, 38, Color("81745f"))
	return P.tex(img)


static func _make_air_compressor() -> ImageTexture:
	var img := Image.create_empty(64, 60, false, Image.FORMAT_RGBA8)
	P.fill_rrect(img, 9, 40, 46, 13, 3, Color("3c352e"), INK, 2.0)
	P.fill_rrect(img, 5, 23, 54, 25, 11, Color("926342"), INK, 3.0)
	P.draw_seg(img, Vector2(15, 28), Vector2(50, 28), 2.6, Color("bc906a"))
	P.fill_rrect(img, 12, 10, 27, 18, 3, Color("615950"), INK, 2.0)
	for i in [17.0, 23.0, 29.0]:
		P.fill_rect(img, i, 13, 3, 9, Color("302922"))
	P.fill_circle(img, 47, 21, 7, Color("c0ae8a"), INK, 2.0)
	P.draw_seg(img, Vector2(46, 22), Vector2(49, 18), 1.5, Color("945041"))
	return P.tex(img)


static func _make_office_desk() -> ImageTexture:
	var img := Image.create_empty(144, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 6, 8, 134, 46, 4, Color(0, 0, 0, 0.22))
	P.fill_rrect(img, 4, 6, 136, 44, 4, Color("996e47"), INK, 2.8)
	P.fill_rrect(img, 42, 14, 52, 28, 2, Color("2c453a"), INK, 1.8)
	P.fill_rrect(img, 14, 14, 20, 24, 1, Color("f5efd8"), INK, 1.4)
	P.fill_rrect(img, 104, 14, 26, 20, 3, Color("3c4952"), INK, 1.8)
	P.fill_rrect(img, 108, 18, 18, 12, 1, Color("6de0bf"))
	return P.tex(img)


static func _make_watchtower() -> ImageTexture:
	var img := Image.create_empty(112, 112, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 10, 12, 96, 96, 6, Color(0, 0, 0, 0.28))
	P.fill_rrect(img, 8, 8, 96, 96, 6, Color("5e696e"), INK, 3.2)
	P.fill_rrect(img, 18, 18, 76, 76, 4, Color("3b444a"), INK, 2.4)
	P.fill_circle(img, 56, 56, 18, Color("ffe294"), INK, 2.4)
	return P.tex(img)


static func _make_pine_tree() -> ImageTexture:
	var img := Image.create_empty(96, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_circle(img, 51, 52, 36, Color(0, 0, 0, 0.22))
	for i in 7:
		var a := float(i) * TAU / 7.0
		P.fill_circle(
			img, 48.0 + cos(a) * 18.0, 48.0 + sin(a) * 18.0, 20.0, Color("3a5e3c"), INK, 2.4
		)
	P.fill_circle(img, 48, 48, 23, Color("4c784b"), INK, 2.0)
	P.fill_circle(img, 45, 44, 13, Color("61915c"))
	return P.tex(img)


static func _make_boat() -> ImageTexture:
	var img := Image.create_empty(192, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_ellipse(img, 98, 52, 86, 38, Color(0, 0, 0, 0.25))
	P.fill_ellipse(img, 96, 48, 86, 38, Color("6b4a32"), INK, 3.5)
	P.fill_ellipse(img, 96, 48, 74, 28, Color("99704d"), INK, 2.2)
	P.fill_ellipse(img, 96, 48, 16, 11, Color("261d17"), INK, 2.0)
	for bx in [62.0, 126.0]:
		P.fill_rrect(img, bx - 9, 20, 18, 56, 2, Color("b88d63"), INK, 2.0)
	P.draw_seg(img, Vector2(46, 30), Vector2(142, 66), 5.0, Color("d4b587"))
	return P.tex(img)


static func _make_boat_repaired() -> ImageTexture:
	var img := Image.create_empty(192, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_ellipse(img, 98, 52, 86, 38, Color(0, 0, 0, 0.28))
	P.fill_ellipse(img, 96, 48, 86, 38, Color("7d5536"), INK, 3.5)
	P.fill_ellipse(img, 96, 48, 74, 28, Color("b5875c"), INK, 2.2)
	P.fill_rrect(img, 74, 34, 44, 28, 3, Color("e3b464"), INK, 2.2)
	for bx in [62.0, 126.0]:
		P.fill_rrect(img, bx - 9, 20, 18, 56, 2, Color("d1a574"), INK, 2.0)
	P.draw_seg(img, Vector2(44, 28), Vector2(144, 68), 5.0, Color("f0d29c"))
	return P.tex(img)


static func _make_dock_lever() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 8, 10, 32, 28, 4, Color("485963"), INK, 2.6)
	P.fill_rect(img, 20, 14, 8, 20, Color("20282e"))
	P.fill_circle(img, 24, 18, 6.5, Color("f2c44e"), INK, 2.2)
	return P.tex(img)


static func _make_gym_bench() -> ImageTexture:
	var img := Image.create_empty(96, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 4, 4, 88, 56, 5, Color("2c343b"), INK, 2.4)
	P.fill_rrect(img, 18, 20, 60, 24, 4, Color("a83228"), INK, 2.4)
	P.draw_seg(img, Vector2(28, 8), Vector2(28, 56), 4.0, Color("d4e0e6"))
	P.fill_rrect(img, 21, 7, 14, 8, 2, Color("181d22"), INK, 1.8)
	P.fill_rrect(img, 21, 49, 14, 8, 2, Color("181d22"), INK, 1.8)
	return P.tex(img)


static func _make_gym_rack() -> ImageTexture:
	var img := Image.create_empty(84, 40, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 4, 6, 76, 28, 4, Color("46545e"), INK, 2.4)
	for dx in [16.0, 34.0, 52.0, 68.0]:
		P.fill_circle(img, dx, 14.0, 5.5, Color("1d2329"), INK, 1.6)
		P.fill_circle(img, dx, 26.0, 5.5, Color("1d2329"), INK, 1.6)
		P.draw_seg(img, Vector2(dx, 14.0), Vector2(dx, 26.0), 3.0, Color("ccd8de"))
	return P.tex(img)


static func _make_cctv_cam() -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_circle(img, 14, 24, 7.5, Color("3c4952"), INK, 2.2)
	P.fill_rrect(img, 14, 15, 24, 18, 4, Color("c1bba8"), INK, 2.4)
	P.fill_rrect(img, 36, 17, 7, 14, 2, Color("20282e"), INK, 2.0)
	P.fill_circle(img, 24, 24, 3.2, Color("ff4742"))
	return P.tex(img)


static func _make_panel(screen: Color) -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_rrect(img, 6, 6, 36, 36, 4, Color("3d4952"), INK, 2.6)
	P.fill_rrect(img, 11, 10, 26, 16, 2, screen, INK, 1.8)
	for kx in [14, 22, 30]:
		P.fill_rect(img, float(kx), 31, 4, 5, Color("c2ac88"))
	return P.tex(img)


static func _make_tunnel_sprite(stage: int) -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	if stage == 0:
		P.fill_rrect(img, 10, 10, 44, 44, 4, Color(0.24, 0.22, 0.19, 0.25), Color("595046"), 2.0)
		P.draw_seg(img, Vector2(18, 22), Vector2(36, 34), 2.2, Color("38312a"))
		P.draw_seg(img, Vector2(36, 34), Vector2(46, 26), 1.8, Color("38312a"))
		P.draw_seg(img, Vector2(30, 30), Vector2(24, 45), 1.8, Color("38312a"))
	elif stage == 1:
		P.fill_ellipse(img, 32, 32, 22, 19, Color("7d5c3e"), INK, 2.4)
		P.fill_ellipse(img, 32, 33, 13, 10, Color("38291d"), INK, 2.0)
		for pt in [Vector2(16, 20), Vector2(48, 24), Vector2(20, 46), Vector2(45, 44)]:
			P.fill_circle(img, pt.x, pt.y, 3.2, Color("9c7854"), INK, 1.2)
	elif stage == 2:
		P.fill_ellipse(img, 32, 32, 26, 23, Color("6e4f34"), INK, 2.6)
		P.fill_ellipse(img, 32, 32, 18, 15, Color("201812"), INK, 2.2)
		P.fill_rrect(img, 14, 16, 36, 6, 1, Color("b0804f"), INK, 1.8)
		P.fill_rrect(img, 14, 42, 36, 6, 1, Color("b0804f"), INK, 1.8)
	else:
		P.fill_ellipse(img, 32, 32, 28, 26, Color("6b4c32"), INK, 2.8)
		P.fill_ellipse(img, 32, 32, 21, 19, Color("111214"), INK, 2.4)
		P.draw_seg(img, Vector2(24, 15), Vector2(24, 49), 4.0, Color("c4925c"))
		P.draw_seg(img, Vector2(40, 15), Vector2(40, 49), 4.0, Color("c4925c"))
		for ry in [21.0, 29.0, 37.0, 45.0]:
			P.draw_seg(img, Vector2(24, ry), Vector2(40, ry), 3.2, Color("d9ad77"))
	return P.tex(img)


static func _make_tunnel_exit_closed() -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	P.fill_ellipse(img, 32, 32, 20, 16, Color(0.62, 0.50, 0.34, 0.55), Color("7a6140"), 1.8)
	return P.tex(img)


static func _make_uniform_icon(cloth: Color) -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	P.fill_rrect(img, 6, 12, 36, 16, 5, cloth.darkened(0.25), INK, 2.0)
	P.fill_rrect(img, 12, 9, 24, 31, 4, cloth, INK, 2.0)
	P.draw_seg(img, Vector2(23, 16), Vector2(23, 37), 1.5, INK)
	P.draw_seg(img, Vector2(16, 12), Vector2(23, 19), 2.4, cloth.lightened(0.24))
	P.draw_seg(img, Vector2(31, 12), Vector2(24, 19), 2.4, cloth.lightened(0.24))
	P.fill_rect(img, 26, 22, 6, 4, cloth.darkened(0.21))
	return P.tex(img)


static func _make_supply_icon(kind: String) -> ImageTexture:
	var img := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	match kind:
		"brace":
			P.fill_rrect(img, 8, 24, 32, 12, 2, Color("8c6441"), INK, 2.0)
			P.fill_rrect(img, 8, 15, 32, 12, 2, Color("b78c5e"), INK, 2.0)
			for x in [14.0, 34.0]:
				P.fill_rect(img, x, 14, 4, 23, Color("5f6159"))
				P.fill_circle(img, x + 2, 19, 1.2, Color("c2b9a2"))
		"bag":
			P.fill_ellipse(img, 24, 30, 14, 12, Color("988163"), INK, 2.0)
			P.fill_rrect(img, 17, 11, 14, 13, 3, Color("b3a17d"), INK, 1.8)
			P.draw_seg(img, Vector2(16, 21), Vector2(32, 21), 3.0, Color("5f4c38"))
			P.draw_seg(img, Vector2(17, 28), Vector2(16, 35), 1.5, Color("6d5943"))
		"ink":
			P.fill_rrect(img, 13, 19, 22, 21, 4, Color("526b78"), INK, 2.0)
			P.fill_rrect(img, 18, 8, 12, 12, 2, Color("817767"), INK, 2.0)
			P.fill_rect(img, 16, 24, 16, 9, Color("b4a98d"))
			P.fill_circle(img, 24, 28, 2, Color("42576a"))
	return P.tex(img)
