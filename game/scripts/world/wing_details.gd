extends RefCounted

const INK := Color("201813")
const BRASS := Color("d2a463")
const IVORY := Color("e6d7b6")
const STEEL := Color("655d50")
const ROUTES := [Color("e7ddc4"), Color("f6ae45"), Color("ec6b49")]


static func panel(c: CanvasItem, r: Rect2, face: Color) -> void:
	c.draw_rect(r.grow(1.5), INK)
	c.draw_rect(r, face)
	c.draw_line(r.position, Vector2(r.end.x, r.position.y), face.lightened(.32), 1.5)
	c.draw_line(Vector2(r.position.x, r.end.y), r.end, face.darkened(.5), 2)


static func sign(c: CanvasItem, at: Vector2, entry: Array, mini := false) -> void:
	var color: Color = ROUTES[int(entry[4])]
	var direction := Vector2.RIGHT.rotated(float(entry[3]) * PI * .5)
	var size := 3.2 if mini else 8.0
	var normal := direction.orthogonal()
	if not mini:
		var w := maxf(76, str(entry[2]).length() * 8 + 34)
		panel(c, Rect2(at - Vector2(16, 11), Vector2(w, 22)), Color("342e25"))
		c.draw_string(
			ThemeDB.fallback_font,
			at + Vector2(13, 4),
			entry[2],
			HORIZONTAL_ALIGNMENT_LEFT,
			w - 29,
			11,
			color
		)
		c.draw_line(at + Vector2(-14, 9), at + Vector2(w - 18, 9), color, 2)
	else:
		c.draw_circle(at, 4.2, INK)
	c.draw_colored_polygon(
		PackedVector2Array(
			[
				at + direction * size,
				at + (normal * .8 - direction * .8) * size,
				at - direction * .35 * size,
				at - (normal * .8 + direction * .8) * size
			]
		),
		color
	)


static func fixture(c: Node2D, kind: String, props: Dictionary) -> void:
	c.draw_rect(Rect2(-24, -8, 51, 35), Color("140f0b89"))
	var atlas := {
		"desk": "desk_chair",
		"shelf": "bookshelf",
		"locker": "locker",
		"drums": "drums",
		"linen": "laundry_cart",
		"chute": "drain_grate",
		"cabinet": "locker"
	}
	if atlas.has(kind):
		c.draw_texture_rect(props[atlas[kind]], Rect2(-24, -33, 48, 54), false)
		return
	if kind == "bench":
		for x in [-29, 23]:
			panel(c, Rect2(x, 2, 7, 17), STEEL)
		for y in [-13, -3, 7]:
			panel(c, Rect2(-37, y, 74, 8), Color("935532"))
			for x in [-32, 32]:
				c.draw_circle(Vector2(x, y + 3), 1.5, INK)
		return
	if kind == "dump":
		c.draw_texture_rect(props.crate, Rect2(-25, -22, 50, 45), false)
		for i in 12:
			c.draw_circle(Vector2(i * 3 - 17, -14 + sin(i) * 3), 6, Color("58402e"))
		return
	var enamel := Color("adc1aa") if kind in ["medicine", "washer", "clinic"] else STEEL
	panel(c, Rect2(-22, -29, 44, 47), enamel)
	panel(c, Rect2(-22, -36, 44, 9), enamel.lightened(.15))
	match kind:
		"phone", "visit":
			panel(c, Rect2(-16, -23, 32, 34), Color("334140"))
			for i in 9:
				c.draw_rect(Rect2(i % 3 * 5, -17 + floori(i / 3.0) * 6, 3, 4), IVORY)
			c.draw_polyline(
				PackedVector2Array(
					[Vector2(-7, -17), Vector2(-11, -15), Vector2(-11, 1), Vector2(-6, 4)]
				),
				BRASS,
				5
			)
		"medicine", "clinic":
			c.draw_rect(Rect2(-5, -21, 10, 29), Color("9e3829"))
			c.draw_rect(Rect2(-14, -12, 28, 10), Color("9e3829"))
			c.draw_circle(Vector2(17, 10), 2, INK)
		"washer":
			c.draw_circle(Vector2(0, -2), 16, INK)
			c.draw_circle(Vector2(0, -2), 13, STEEL)
			c.draw_circle(Vector2(0, -2), 10, Color("29393c"))
			c.draw_arc(Vector2(0, -2), 8, 3.2, 5.1, 10, IVORY, 2)
			c.draw_rect(Rect2(-15, -24, 14, 4), INK)
			c.draw_circle(Vector2(12, -22), 3, Color("378278"))
		"board":
			panel(c, Rect2(-35, -29, 70, 44), Color("824624"))
			for i in 4:
				var p := Vector2(i * 16 - 30, -23 + i % 2 * 4)
				c.draw_rect(Rect2(p, Vector2(13, 28)), IVORY)
				c.draw_circle(p + Vector2(6, 2), 1.8, Color("a7452d"))
				for j in 4:
					c.draw_line(p + Vector2(2, 7 + j * 4), p + Vector2(11, 7 + j * 4), STEEL)
		_:
			for i in 3:
				panel(c, Rect2(-18, -24 + i * 13, 36, 11), STEEL)
				c.draw_rect(Rect2(-7, -22 + i * 13, 14, 4), BRASS)


static func cell(c: Node2D, index: int) -> void:
	# Rear concrete lintel and steam pipe. The doorway remains centred on the grid.
	panel(c, Rect2(-120, -29, 240, 28), Color("594438"))
	c.draw_line(Vector2(-119, -9), Vector2(119, -9), INK, 9)
	c.draw_line(Vector2(-119, -10), Vector2(119, -10), Color("9d5a35"), 5)
	for x in [-95, -42, 42, 95]:
		panel(c, Rect2(x, -16, 6, 12), STEEL)
	for i in (index % 4) + 1:
		var x := 50 + 10 * i
		c.draw_line(Vector2(x, -26), Vector2(x - 2, -17), IVORY, 1)
	# Faded threshold paint and lateral grille pockets.
	for side in [-1, 1]:
		var start := Vector2(side * 26, 244)
		panel(c, Rect2(start.x - 5, start.y - 10, 10, 46), STEEL)
		for k in 4:
			c.draw_circle(start + Vector2(0, k * 9), 2.1, INK)
	for i in 6:
		c.draw_line(Vector2(-22 + i * 8, 276), Vector2(-18 + i * 8, 270), Color("cb8739"), 3)


static func pier(c: Node2D, origin: Vector2, width: float, length: float) -> void:
	c.draw_set_transform(origin)
	for side in [0, width]:
		var inward := 1 if side == 0 else -1
		c.draw_rect(Rect2(side - 5, 0, 10, length), Color("342821"))
		c.draw_rect(Rect2(side - 3, 0, 6, length), Color("856146"))
		for i in 4:
			var at := Vector2(side, 18 + (length - 40) * i / 3)
			c.draw_circle(at + Vector2(3, 10), 14, Color("110f0d99"))
			c.draw_circle(at, 12, INK)
			c.draw_circle(at - Vector2(0, 2), 9, Color("906747"))
			c.draw_circle(at - Vector2(0, 2), 6, Color("553824"), false, 1.3)
			c.draw_circle(at - Vector2(0, 2), 2, BRASS)
			if i in [0, 2]:
				var ring := at + Vector2(22 * inward, 21)
				c.draw_circle(ring, 15, INK)
				c.draw_arc(ring, 10, 0, TAU, 32, Color("bf522e"), 7)
				c.draw_circle(ring, 6, Color("674831"))
				for k in 4:
					c.draw_arc(ring, 10, k * PI * .5, k * PI * .5 + .36, 6, IVORY, 7)
		for j in 17:
			c.draw_circle(Vector2(side + 10 * inward, 10 + j * 19), 1.6, INK)
	for i in 10:
		var a := Vector2(i * 18 + 7, length - 3)
		c.draw_line(a, a + Vector2(8, -10), INK, 7)
		c.draw_line(a + Vector2(8, 0), a + Vector2(16, -10), BRASS, 6)
	c.draw_set_transform(Vector2.ZERO)


static func surf(c: Node2D, pos: Vector2, time: float) -> void:
	for i in 60:
		var side := 1 if i % 2 else -1
		var offset := 22 + posmod(hash(Vector2i(i, 74)), 380) + sin(time * 1.6 + i) * 7
		var center := pos + Vector2(side * (96 + offset), 20 + posmod(hash(Vector2i(i, 17)), 386))
		if side > 0 and center.y > pos.y + 174 and center.y < pos.y + 290 and offset < 200:
			continue
		var half := Vector2(6 + sin(i + time) * 4, 1)
		c.draw_line(
			center - half,
			center + half,
			Color(.72, .86, .81, .13 + .09 * sin(i + time * 2)),
			1.6,
			true
		)


static func exchange(
	c: Node2D, point: Vector2, icons: Dictionary, hud: Dictionary, partner: Dictionary, time: float
) -> void:
	var bag: Array = hud.get("inventory", [])
	if bag.is_empty():
		return
	var slot := mini(int(hud.get("selected_slot", 0)), bag.size() - 1)
	var item: Dictionary = bag[slot]
	var count := int(partner.get("inventory", []).size())
	var accent := Color("78cda1") if count < 6 else Color("f58252")
	var base := point + Vector2(-105, -150)
	panel(c, Rect2(base, Vector2(210, 46)), Color("282019"))
	if icons.has(item.id):
		c.draw_texture_rect(icons[item.id], Rect2(base + Vector2(5, 4), Vector2(36, 36)), false)
	for i in 3:
		var a := base + Vector2(49 + i * 9 + sin(time * 5) * 2, 23)
		c.draw_polyline(PackedVector2Array([a - Vector2(4, 5), a, a + Vector2(-4, 5)]), accent, 2)
	c.draw_string(
		ThemeDB.fallback_font,
		base + Vector2(82, 18),
		str(partner.get("role", "")),
		HORIZONTAL_ALIGNMENT_LEFT,
		110,
		12,
		IVORY
	)
	for i in 6:
		c.draw_rect(
			Rect2(base + Vector2(82 + i * 19, 25), Vector2(15, 10)), accent if i < count else STEEL
		)
