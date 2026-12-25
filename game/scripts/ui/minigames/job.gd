extends RefCounted

const PanelState := preload("res://scripts/ui/minigames/panel_state.gd")
const Steel := PanelState.Steel
const Art := PanelState.Art
const INK := PanelState.INK


static func draw(c: Control, ui: PanelState) -> void:
	var pulse := float(ui.state.cooldown) / 0.32
	var accent := Color("87d7b0") if ui.state.result == "hit" else Color("ff7755")
	var edge := Steel.METAL.lerp(accent, pulse)
	var plate := Rect2(0, 0, 556, 276)
	c.draw_colored_polygon(Steel.chamfer(plate, 14), edge)
	c.draw_colored_polygon(Steel.chamfer(plate.grow(-2), 13), Color("171715"))
	for x in [15, 541]:
		for y in [15, 261]:
			c.draw_circle(Vector2(x, y), 5, Steel.METAL)
			c.draw_line(Vector2(x - 2, y + 2), Vector2(x + 2, y - 2), INK, 2)
	c.draw_line(Vector2(289, 20), Vector2(289, 256), Color("514739"), 2)
	var station := str(ui.state.station)
	var captions := {
		"mining": "PEDREIRA",
		"kitchen": "DOSE · %d ml" % roundi(500 * ui.state.center),
		"workshop": "PRENSA · CALOR %d%%" % roundi(100 * ui.state.heat),
		"harvest": "CANTEIRO %d · VÁLVULA %d" % [1 + ui.state.bed, 1 + ui.state.valve],
		"gardening": "CAUDAL"
	}
	if station == "workshop":
		c.draw_rect(Rect2(318, 192, 204 * ui.state.heat, 6), Color("ff7646"))
	if ui.state.assist:
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color.WHITE, false, 3)
	ui._work_text(c, Vector2(300, 36), 240, captions[station], 15, Steel.DIM)
	ui._work_text(c, Vector2(300, 82), 240, "%02d  /  03" % ui.state.step, 37, Steel.PALE)
	for i in 3:
		var r := Rect2(317 + i * 70, 99, 64, 8)
		c.draw_rect(r, Steel.AMBER if i < ui.state.step else Color("493f33"))
		if i == ui.state.step:
			c.draw_rect(Rect2(r.position, Vector2(64 * ui.state.progress, 8)), Color("87d7b0"))
	ui._work_text(
		c,
		Vector2(302, 142),
		236,
		"+$%d     /     -%d ENERGIA" % [ui.state.pay, ui.state.cost],
		17,
		Steel.AMBER
	)
	ui._work_text(
		c,
		Vector2(302, 171),
		236,
		"QUOTA   %d/%d      BONUS   $%d" % [ui.state.done, ui.state.quota, ui.state.bonus],
		14,
		Steel.DIM
	)
	c.draw_line(Vector2(318, 193), Vector2(522, 193), Steel.METAL)
	ui._work_text(c, Vector2(314, 233), 107, "FALHAS", 14, Steel.DIM)
	var limit := int(ui.state.get("max_misses", 3))
	for i in limit:
		c.draw_circle(
			Vector2(449 + (i + .5) * 80 / limit, 228),
			minf(8, 33. / limit),
			Color("f36545") if i < ui.state.misses else Steel.METAL
		)
	if ui.state.mode == "strike":
		_draw_strike(c, ui, pulse, accent)
	else:
		_draw_regulator(c, ui)


static func _draw_strike(c: Control, ui: PanelState, pulse: float, accent: Color) -> void:
	var center := Vector2(145, 138)
	var needle := TAU * float(ui.state.cursor) - PI / 2
	var seam := TAU * float(ui.state.center) - PI / 2
	var half_span := PI * float(ui.state.width)
	c.draw_circle(center, 121, Steel.METAL, true, -1, true)
	c.draw_circle(center, 118, Color("2c2b25"), true, -1, true)
	c.draw_circle(center, 92, Color("121312"), true, -1, true)
	for i in 60:
		var radial := Vector2.from_angle(i * TAU / 60)
		c.draw_line(
			center + radial * 95,
			center + radial * (114 if i % 5 == 0 else 104),
			Steel.DIM if i % 5 == 0 else Steel.METAL,
			2,
			true
		)
	c.draw_arc(center, 104, seam - half_span, seam + half_span, 48, Color("ce742e"), 22, true)
	c.draw_arc(center, 116, seam - half_span, seam + half_span, 48, Color("ffcf71"), 4, true)
	c.draw_arc(center, 104, seam - 0.022, seam + 0.022, 6, Steel.PALE, 22, true)
	c.draw_arc(center, 85, 0, TAU, 96, Steel.METAL.lerp(accent, pulse), 2, true)
	var hit := absf(angle_difference(needle, seam)) <= half_span
	var direction := Vector2.from_angle(needle)
	var light := Color("adffca") if hit else Color("fff0d6")
	c.draw_line(center + direction * 73, center + direction * 124, INK, 9, true)
	c.draw_line(center + direction * 73, center + direction * 124, light, 4, true)
	var swing := roundi(11 * sin(clampf(1. - pulse, 0, 1) * PI)) if pulse > 0 else 0
	for i in 4:
		c.draw_circle(Vector2(178 + i * 8, 152 + abs(i - 2) * 5), 12 - i, Color("655544"))
	c.draw_texture_rect(
		Art.action_pose(ui.actor, "mining", swing, 0), Rect2(92, 59, 96, 126), false
	)
	for i in 12:
		var f := 1. - pulse
		var spark := (
			Vector2(187, 143) + Vector2(cos(i * 2.4) * 43 * f, 75 * f * f - (45 + i * 4) * f)
		)
		c.draw_circle(spark, 3 * pulse, Color("c39362") if i % 2 else accent)
		c.draw_line(spark, spark + Vector2(4, -4), Color(accent, pulse), 2)
	var label := "STRIKE" if hit else ("CLOCKWISE" if ui.state.speed > 0 else "REVERSE")
	if pulse > 0:
		label = str(ui.state.result).to_upper()
		light = accent
	ui._work_text(c, Vector2(75, 193), 140, label, 16, light)


static func _draw_regulator(c: Control, ui: PanelState) -> void:
	var fluid: bool = ui.state.mode == "balance"
	var tint := Color("87d7b0") if fluid else Steel.AMBER
	if fluid:
		var beds := 2 if ui.state.station == "harvest" else 1
		for i in beds:
			var x := 63 + i * 80 if beds == 2 else 103
			var chosen := i == int(ui.state.valve)
			c.draw_rect(Rect2(x - 36, 73, 72, 87), Color("272d24"))
			c.draw_rect(
				Rect2(x - 36, 73, 72, 87),
				Steel.AMBER if i == ui.state.bed else Steel.METAL,
				false,
				2
			)
			c.draw_texture_rect(ui.icons.harvest, Rect2(x - 34, 94, 68, 68), false)
			if beds == 2:
				ui._work_text(c, Vector2(x - 30, 91), 60, "[%d]" % (i + 1), 14, Steel.PALE)
			c.draw_line(Vector2(x, 26), Vector2(x, 43), Steel.METAL, 10)
			c.draw_line(
				Vector2(x - 10, 32), Vector2(x + 10, 32), Steel.AMBER if chosen else Steel.DIM, 4
			)
			c.draw_line(Vector2(x, 26), Vector2(x, 15), Steel.METAL, 8)
			c.draw_line(Vector2(20, 15), Vector2(x, 15), Steel.METAL, 8)
			if chosen:
				c.draw_line(Vector2(20, 15), Vector2(x, 15), Color("70b7d2"), 3)
				c.draw_rect(
					Rect2(x - 34, 157 - 60 * ui.state.progress, 68, 60 * ui.state.progress),
					Color("77cedf65")
				)
				for j in 9:
					var f := fmod(ui.anim_t * 1.6 + j * .11, 1.)
					c.draw_circle(
						Vector2(x + sin(j * 3.1) * f * 22, 44 + f * f * 79),
						1.2 + ui.state.cursor * 2,
						Color("7edcea")
					)
	else:
		var level := float(ui.state.cursor)
		var stage := "kitchen" if ui.state.station == "kitchen" else "workshop"
		var area := Rect2(54, 16, 96, 126) if stage == "kitchen" else Rect2(67, 5, 72, 94)
		c.draw_texture_rect(Art.action_pose(ui.actor, stage, roundi(level * 11), 0), area, false)
		if stage == "kitchen":
			c.draw_colored_polygon(
				PackedVector2Array(
					[Vector2(38, 128), Vector2(166, 128), Vector2(149, 162), Vector2(55, 162)]
				),
				Steel.METAL
			)
			var ingredient := int(ui.state.step)
			c.draw_rect(
				Rect2(54, 154 - level * 22, 96, level * 22 + 2),
				Color(["bf7527", "608340", "a54e2b"][ingredient])
			)
			ui._work_text(
				c,
				Vector2(25, 255),
				156,
				["CALDO", "LEGUMES", "GUISADO"][ingredient],
				16,
				Steel.AMBER
			)
			for k in 9:
				var f := fmod(ui.anim_t * .95 + k * .17, 1.)
				c.draw_circle(
					Vector2(62 + k * 10 + sin(7 * f) * 5, 137 - f * 45),
					3 + f * 6,
					Color(1., .92, .8, (1. - f) * level * .42)
				)
			ui._work_text(c, Vector2(43, 149), 120, "%d ml" % roundi(level * 500), 15, Steel.PALE)
		else:
			c.draw_rect(Rect2(42, 149, 120, 13), Steel.METAL)
			c.draw_rect(Rect2(56, 138, 92, 10), Steel.EDGE.lerp(Color("ff4e28"), ui.state.heat))
			c.draw_rect(Rect2(49, 92 + level * 35, 105, 14), Steel.METAL)
			for j in 7:
				c.draw_line(
					Vector2(51 + j * 14, 105 + level * 35),
					Vector2(59 + j * 14, 93 + level * 35),
					Steel.AMBER,
					5
				)
	ui._work_text(c, Vector2(28, 198), 150, "%d%%" % roundi(100 * ui.state.cursor), 27, Steel.PALE)
	ui._work_text(c, Vector2(28, 223), 150, "ESTABILIZAR" if fluid else "LARGAR", 14, tint)
	var bar := Rect2(193, 31, 44, 214)
	c.draw_rect(bar.grow(4), Steel.METAL)
	c.draw_rect(bar, Color("101414"))
	var y := bar.end.y - bar.size.y * float(ui.state.cursor)
	c.draw_rect(Rect2(193, y, 44, bar.end.y - y), tint.darkened(0.5))
	for i in 11:
		c.draw_line(
			Vector2(242, 31 + 21.4 * i), Vector2(251 if i % 5 else 258, 31 + 21.4 * i), Steel.DIM, 2
		)
	var zone := Rect2(
		190, 245 - 214 * (ui.state.center + ui.state.width / 2), 50, 214 * ui.state.width
	)
	c.draw_rect(zone, Color(tint, 0.32))
	c.draw_rect(zone, tint, false, 2)
	c.draw_line(Vector2(184, y), Vector2(246, y), Steel.PALE, 4)
