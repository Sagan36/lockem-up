extends RefCounted

const Steel := preload("res://scripts/ui/industrial_ui.gd")
const INK := Steel.INK
const METAL_DARK := Color("302a23")
const METAL_MID := Steel.METAL
const METAL_HI := Steel.EDGE
const INTERIOR := Steel.INTERIOR
const AMBER := Steel.AMBER
const CRIMSON := Color("db3b30")
const GOLD := Color("e8a628")


func _draw_riveted_plate(
	c: Control, r: Rect2, ch: float, fill := INTERIOR, frame := METAL_MID
) -> void:
	c.draw_colored_polygon(
		Steel.chamfer(Rect2(r.position + Vector2(0.0, 4.0), r.size), ch), Color(0.0, 0.0, 0.0, 0.50)
	)
	var outer := Steel.chamfer(r, ch)
	c.draw_colored_polygon(outer, frame)
	var inner := Steel.chamfer(r.grow(-5.0), maxf(2.0, ch - 2.0))
	c.draw_colored_polygon(inner, fill)
	var o_close := outer.duplicate()
	o_close.append(outer[0])
	c.draw_polyline(o_close, INK, 2.6)
	Steel.weather_bevel(c, r, ch)
	var i_close := inner.duplicate()
	i_close.append(inner[0])
	c.draw_polyline(i_close, Color("2e302b"), 1.4)
	for pt in [
		Vector2(r.position.x + ch + 1.0, r.position.y + 3.5),
		Vector2(r.end.x - ch - 1.0, r.position.y + 3.5),
		Vector2(r.position.x + ch + 1.0, r.end.y - 3.5),
		Vector2(r.end.x - ch - 1.0, r.end.y - 3.5),
	]:
		Steel.rivet(c, pt, 1.9)


func draw_exchange(c: Control, state: Dictionary, item_textures: Dictionary) -> void:
	var swap: Dictionary = state.get("exchange", {})
	if swap.is_empty() or not state.get("minigame", {}).is_empty():
		return
	var font := Steel.display_font()
	_draw_riveted_plate(c, Rect2(0, 0, 286, 88), 8)
	var direct: bool = swap.direct
	for i in 2:
		var entry: Dictionary = swap.incoming if i else swap.outgoing
		var text := (
			("PARCEIRO" if direct else "E  RECOLHER")
			if i
			else ("G  ENTREGAR" if direct else "G  DEPOSITAR")
		)
		var blocked: bool = not direct and not i and not swap.incoming.is_empty()
		var y := 10 + i * 36
		var icon: Texture2D = item_textures.get(entry.get("id", ""))
		if icon:
			c.draw_texture_rect(icon, Rect2(11, y, 32, 32), false)
		if blocked:
			text = "OCUPADO"
		elif entry.get("loan", false):
			text = "EMPRÉSTIMO"
		elif entry.get("full", false) and (direct or i):
			text = "SEM ESPAÇO"
			blocked = true
		elif entry.is_empty():
			text = "PARCEIRO" if direct and i else ("TABULEIRO" if i else "TU")
		c.draw_string(
			font,
			Vector2(49, y + 21),
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			99,
			13,
			CRIMSON if blocked else AMBER
		)
		c.draw_string(
			font,
			Vector2(150, y + 21),
			entry.get("name", "—"),
			HORIZONTAL_ALIGNMENT_LEFT,
			125,
			14,
			Steel.PALE
		)


func _collect_status_chips(
	state: Dictionary, hud: Dictionary, vitals: Dictionary, voice_talking: bool
) -> Array:
	var chips: Array = []
	var day: Dictionary = state.get("routine", {})
	var life: Dictionary = state.get("life", {})
	var voice: Dictionary = state.get("voice", {})
	var pheat := int(vitals.get("personal_heat", 0))
	var money := int(vitals.get("money", 0))
	if state.get("pipe", "") != "":
		chips.append({"txt": "SINAL · " + str(state.pipe), "col": AMBER})
	if day.get("delivery", false):
		chips.append({"txt": "EXPEDIÇÃO ABERTA", "col": GOLD})
	if int(day.get("permit", 0)) > 0:
		chips.append({"txt": "PASSE %ds" % day.permit, "col": GOLD})
	if int(life.get("impound", 0)) > 0:
		chips.append({"txt": "DEPÓSITO %d" % life.impound, "col": AMBER})
	if int(life.get("linen", 0)) > 0:
		chips.append({"txt": "ROUPA %ds" % life.linen, "col": GOLD})
	if int(day.get("emergency", 0)) > 0 or int(day.get("alert", 0)) > 0:
		chips.append({"txt": "ALERTA %ds" % maxi(day.emergency, day.alert), "col": AMBER})
	if state.get("doors_override", false):
		chips.append({"txt": "DEBUG / OPEN", "col": AMBER})
	if state.get("guards_disabled", false):
		chips.append({"txt": "DEBUG / GUARDS OFF", "col": AMBER})
	if pheat > 0:
		chips.append({"txt": "HEAT %d" % pheat, "col": Color("ff5c52") if pheat >= 70 else AMBER})
	if money > 0:
		chips.append({"txt": "$%d" % money, "col": GOLD})
	if voice_talking or bool(voice.get("talking", false)):
		chips.append({"txt": "[V] FALANDO", "col": Color("6ef5b8")})
	elif bool(voice.get("guard_risk", false)):
		chips.append({"txt": "VOZ ARRISCADA", "col": AMBER})
	if bool(hud.get("crouching", false)):
		chips.append({"txt": "AGACHADO", "col": Color("7ed6f0")})
	if float(hud.get("strength", 0.0)) > 0.0:
		chips.append({"txt": "+FORÇA", "col": Color("85ebbc")})
	if float(hud.get("meal_alibi", 0.0)) > 0.0:
		chips.append({"txt": "ÁLIBI", "col": GOLD})
	return chips


func _draw_vitals_plate(
	c: Control,
	font: Font,
	dock_y: float,
	role: String,
	portraits: Dictionary,
	hud: Dictionary,
	vitals: Dictionary
) -> Rect2:
	var vit_r := Rect2(0.0, dock_y, 326.0, 99.0)
	_draw_riveted_plate(c, vit_r, 9.0)
	var port_r := Rect2(vit_r.position.x + 12.0, dock_y + 10.0, 62.0, 79.0)
	c.draw_rect(port_r.grow(1.0), INK)
	c.draw_rect(port_r, Color("342c22"))
	c.draw_rect(port_r, METAL_HI, false, 1.4)
	var portrait: Texture2D = portraits.get(role)
	if portrait:
		c.draw_texture_rect_region(portrait, port_r.grow(-3.0), Rect2(26, 0, 84, 118))
	var role_color := Color("71c6b7") if role == "Navigator" else Steel.AMBER
	c.draw_rect(Rect2(port_r.position + Vector2(4, 72), Vector2(port_r.size.x - 8, 3)), role_color)
	var bx := port_r.end.x + 12.0
	var bw := vit_r.end.x - bx - 14.0
	_draw_segmented_bar(
		c,
		font,
		Vector2(bx, dock_y + 10.0),
		bw,
		"hp",
		"VIDA",
		int(vitals.get("hp", 100)),
		maxi(1, int(vitals.get("max_hp", 100))),
		CRIMSON,
		Color("2e1d1d")
	)
	_draw_segmented_bar(
		c,
		font,
		Vector2(bx, dock_y + 46.0),
		bw,
		"en",
		"ENERGIA",
		int(vitals.get("energy", 100)),
		maxi(1, int(vitals.get("max_energy", 100))),
		GOLD,
		Color("2e281a")
	)
	var stats: Dictionary = hud.get("stats", {})
	if not stats.is_empty():
		var caption := (
			"STR %d   INT %d   SPD %d"
			% [
				int(stats.get("strength", 0)),
				int(stats.get("intellect", 0)),
				int(stats.get("speed", 0))
			]
		)
		c.draw_string(
			font,
			Vector2(bx + 26, dock_y + 89),
			caption,
			HORIZONTAL_ALIGNMENT_LEFT,
			bw - 26,
			11,
			Steel.DIM
		)
	return vit_r


func _draw_hotbar_slots(
	c: Control,
	font: Font,
	sx0: float,
	sy: float,
	slots: Array,
	sel: int,
	bulky: String,
	item_textures: Dictionary
) -> void:
	var slot_sz := 82.0
	var gap := 8.0
	for i in 6:
		var sx := sx0 + float(i) * (slot_sz + gap)
		var sr := Rect2(sx, sy, slot_sz, slot_sz)
		var entry: Dictionary = slots[i] if i < slots.size() and slots[i] is Dictionary else {}
		var is_sel := i == sel
		_draw_riveted_plate(
			c,
			sr,
			8.0,
			Color("332b23") if is_sel else INTERIOR,
			Color("8b6d4e") if is_sel else METAL_MID
		)
		c.draw_string(
			font,
			Vector2(sx + 10.0, sy + 21.0),
			str(i + 1),
			HORIZONTAL_ALIGNMENT_LEFT,
			16.0,
			14,
			Steel.PALE if is_sel else Steel.DIM
		)
		if not entry.is_empty():
			var tex: Texture2D = item_textures.get(
				str(entry.get("id", "")),
				item_textures.get(str(entry.get("category", "discreet")), null)
			)
			if tex:
				c.draw_texture_rect(tex, Rect2(sx + 17.0, sy + 16.0, 48.0, 48.0), false)
			if bool(entry.get("concealed", false)):
				c.draw_string(
					font,
					Vector2(sx + 38.0, sy + 19.0),
					"HID",
					HORIZONTAL_ALIGNMENT_RIGHT,
					34.0,
					9,
					Color("6ef5b8")
				)
			elif bool(entry.get("contraband", false)):
				c.draw_circle(Vector2(sx + slot_sz - 12.0, sy + 14.0), 3.4, CRIMSON)
			var dur_pct := int(entry.get("durability_pct", -1))
			if dur_pct >= 0:
				var dcol := (
					Color("6ef5b8") if dur_pct > 50 else (AMBER if dur_pct > 25 else CRIMSON)
				)
				var dbar := Rect2(sx + 11.0, sr.end.y - 11.0, slot_sz - 22.0, 4.0)
				c.draw_rect(dbar, INK)
				c.draw_rect(
					Rect2(
						dbar.position.x,
						dbar.position.y,
						dbar.size.x * clampf(float(dur_pct) / 100.0, 0.0, 1.0),
						dbar.size.y
					),
					dcol
				)
				c.draw_string(
					font,
					Vector2(sx + 34.0, sr.end.y - 14.0),
					"%d%%" % dur_pct,
					HORIZONTAL_ALIGNMENT_RIGHT,
					38.0,
					10,
					dcol
				)
		if is_sel:
			var rim := Steel.chamfer(sr.grow(1.0), 9.0)
			for k in [1, 3, 5, 7]:
				var bracket := PackedVector2Array(
					[
						rim[k].move_toward(rim[posmod(k - 1, 8)], 12.0),
						rim[k],
						rim[(k + 1) % 8],
						rim[(k + 1) % 8].move_toward(rim[(k + 2) % 8], 12.0),
					]
				)
				c.draw_polyline(bracket, Color("f49e494c"), 6.0, true)
				c.draw_polyline(bracket, AMBER, 2.8, true)
	if not bulky.is_empty():
		var hx := sx0 + 6.0 * (slot_sz + gap)
		var hr := Rect2(hx, sy, slot_sz, slot_sz)
		_draw_riveted_plate(c, hr, 8.0, Color("291f17"), Color("78583c"))
		var htex: Texture2D = item_textures.get("boat_timber", item_textures.get("bulky", null))
		if htex:
			c.draw_texture_rect(htex, Rect2(hx + 17.0, sy + 16.0, 48.0, 48.0), false)
		c.draw_string(
			font,
			Vector2(hx + 4.0, hr.end.y - 9.0),
			"CARGA",
			HORIZONTAL_ALIGNMENT_CENTER,
			slot_sz - 8.0,
			10,
			AMBER
		)


func draw_dock(
	c: Control,
	state: Dictionary,
	role: String,
	portraits: Dictionary,
	item_textures: Dictionary,
	voice_talking: bool
) -> void:
	var font := Steel.display_font()
	var hud: Dictionary = state.get("hud", {})
	var vitals: Dictionary = hud.get("vitals", {})
	var hotbar: Dictionary = hud.get("hotbar", {})
	var chip_x := 4.0
	for ch in _collect_status_chips(state, hud, vitals, voice_talking):
		var cw := font.get_string_size(ch["txt"], HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
		var cr := Rect2(chip_x, 0.0, cw, 16.0)
		c.draw_rect(cr.grow(1.0), INK)
		c.draw_rect(cr, Color(0.13, 0.10, 0.08, 0.90))
		c.draw_rect(cr, ch["col"], false, 1.0)
		c.draw_string(
			font,
			Vector2(cr.position.x, cr.position.y + 12.0),
			ch["txt"],
			HORIZONTAL_ALIGNMENT_CENTER,
			cw,
			10,
			ch["col"]
		)
		chip_x += cw + 5.0
	var dock_y := 20.0
	var vit_r := _draw_vitals_plate(c, font, dock_y, role, portraits, hud, vitals)
	_draw_hotbar_slots(
		c,
		font,
		vit_r.end.x + 14.0,
		dock_y + 14.0,
		hotbar.get("slots", []),
		int(hotbar.get("selected", 0)),
		str(hud.get("bulky", "")),
		item_textures
	)


func _draw_segmented_bar(
	c: Control,
	font: Font,
	pos: Vector2,
	width: float,
	kind: String,
	label_txt: String,
	val: int,
	max_val: int,
	fill_col: Color,
	empty_col: Color
) -> void:
	var ic := Vector2(pos.x + 9.0, pos.y + 15.0)
	if kind == "hp":
		c.draw_circle(ic + Vector2(-3.6, -2.2), 4.4, fill_col)
		c.draw_circle(ic + Vector2(3.6, -2.2), 4.4, fill_col)
		c.draw_colored_polygon(
			PackedVector2Array(
				[ic + Vector2(-8.0, -0.5), ic + Vector2(8.0, -0.5), ic + Vector2(0.0, 8.2)]
			),
			fill_col
		)
	else:
		(
			c
			. draw_colored_polygon(
				PackedVector2Array(
					[
						ic + Vector2(2.2, -9.0),
						ic + Vector2(-6.0, 1.0),
						ic + Vector2(0.0, 1.0),
						ic + Vector2(-2.2, 9.0),
						ic + Vector2(6.0, -1.0),
						ic + Vector2(0.0, -1.0),
					]
				),
				fill_col
			)
		)
	var bx := pos.x + 26.0
	var bw := width - 26.0
	c.draw_string(
		font, Vector2(bx, pos.y + 11.0), label_txt, HORIZONTAL_ALIGNMENT_LEFT, 90.0, 12, Steel.PALE
	)
	c.draw_string(
		font,
		Vector2(bx, pos.y + 11.0),
		"%d/%d" % [val, max_val],
		HORIZONTAL_ALIGNMENT_RIGHT,
		bw,
		12,
		Steel.PALE
	)
	var segs := 10
	var gap := 3.0
	var seg_w := (bw - gap * float(segs - 1)) / float(segs)
	var filled_f := clampf(float(val) / float(maxi(1, max_val)), 0.0, 1.0) * float(segs)
	for i in segs:
		var sr := Rect2(bx + float(i) * (seg_w + gap), pos.y + 16.0, seg_w, 12.0)
		c.draw_rect(sr.grow(1.0), INK)
		c.draw_rect(sr, empty_col)
		var part := clampf(filled_f - float(i), 0.0, 1.0)
		if part > 0.01:
			c.draw_rect(Rect2(sr.position.x, sr.position.y, sr.size.x * part, sr.size.y), fill_col)
			c.draw_rect(
				Rect2(sr.position.x, sr.position.y, sr.size.x * part, 3.0),
				Color(1.0, 1.0, 1.0, 0.22)
			)
