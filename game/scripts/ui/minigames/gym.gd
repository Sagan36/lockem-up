extends RefCounted

const PanelState := preload("res://scripts/ui/minigames/panel_state.gd")
const Steel := PanelState.Steel
const Art := PanelState.Art


static func draw(c: Control, ui: PanelState) -> void:
	var reps := int(ui.state.get("reps", 0))
	var target_reps := int(ui.state.get("target_reps", 3))
	var cursor := float(ui.state.get("cursor", 0.5))
	var zmin := float(ui.state.get("zone_min", 0.36))
	var zmax := float(ui.state.get("zone_max", 0.64))

	if ui.state.kind == "boxing":
		c.draw_rect(Rect2(10, 4, 410 * cursor, 5), Steel.AMBER)
		c.draw_rect(Rect2(10, 17, 410, 128), Color("382d26"))
		for i in 3:
			c.draw_line(Vector2(10, 45 + i * 30), Vector2(420, 45 + i * 30), Color("8a5942"), 3)
		var incoming := int(ui.state.get("move", 0))
		var windup := clampf((1. - cursor) * 1.6, 0, 1)
		var attack := 0 if incoming == 2 else roundi(11 * windup)
		var reaction := sin(PI * float(ui.state.recovery))
		var success: bool = ui.state.reply == incoming
		var lean := reaction * (30 if success and incoming == 2 else -24)
		var dip := reaction * 16 if success and incoming == 1 else 0.
		var frame := (
			roundi(11 * reaction)
			if success and incoming == 2
			else roundi(2 + 2 * sin(ui.anim_t * 4))
		)
		c.draw_texture_rect(
			Art.action_pose(ui.actor, "boxing", frame, 0),
			Rect2(116 + lean, 22 + dip, 94, 124 - dip),
			false
		)
		if success and incoming == 0:
			c.draw_arc(Vector2(165 + lean, 75), 36, -1., 1., 18, Color(Steel.AMBER, reaction), 6)
		if success and incoming == 2:
			windup -= reaction * 1.1
		elif not success:
			c.draw_rect(Rect2(10, 17, 410, 128), Color(.95, .12, .02, reaction * .32))
		c.draw_set_transform(
			Vector2(301 - windup * 32, 22), .16 * windup if incoming == 1 else 0., Vector2(-1, 1)
		)
		c.draw_texture_rect(
			Art.action_pose("Brawler", "boxing", attack, 0), Rect2(0, 0, 94, 124), false
		)
		c.draw_set_transform(Vector2.ZERO)
		if incoming == 2:
			c.draw_arc(Vector2(225, 71), 15, 0, TAU, 24, Steel.AMBER, 2)
		for i in 3:
			var r := Rect2(10 + i * 139, 154, 132, 52)
			c.draw_rect(r, Steel.INTERIOR)
			c.draw_rect(r, Steel.AMBER if i < reps else Steel.METAL, false, 2)
			ui._work_text(
				c,
				r.position + Vector2(0, 32),
				132,
				["1  BLOQUEIO", "2  ESQUIVA", "3  GOLPE"][i],
				15,
				Steel.PALE
			)
		ui._work_text(
			c,
			Vector2(10, 230),
			410,
			"ACERTOS   %d / 3       •       SOFRIDOS   %d / 3" % [reps, ui.state.hits],
			16,
			Steel.AMBER
		)
		return
	var bar := Rect2(18.0, 12.0, c.size.x - 110.0, 24.0)
	c.draw_rect(bar, Color("29221c"))
	c.draw_rect(bar, Color("84735e"), false, 2.0)
	var green := Rect2(
		bar.position.x + bar.size.x * zmin,
		bar.position.y + 2.0,
		bar.size.x * (zmax - zmin),
		bar.size.y - 4.0
	)
	c.draw_rect(green, Color(0.26, 0.88, 0.56, 0.72))
	var cx := bar.position.x + bar.size.x * clampf(cursor, 0.0, 1.0)
	var in_zone := cursor >= zmin and cursor <= zmax
	c.draw_rect(
		Rect2(cx - 4.0, bar.position.y - 3.0, 8.0, bar.size.y + 6.0),
		Color("ffffff") if in_zone else Color("ffae42")
	)
	c.draw_string(
		ThemeDB.fallback_font,
		Vector2(bar.end.x + 14.0, bar.position.y + 18.0),
		"REPS %d/%d" % [reps, target_reps],
		HORIZONTAL_ALIGNMENT_LEFT,
		85.0,
		15,
		Color("ffe082")
	)
