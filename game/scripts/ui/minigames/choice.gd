extends RefCounted

const PanelState := preload("res://scripts/ui/minigames/panel_state.gd")
const Steel := PanelState.Steel
const INK := PanelState.INK
const Library := preload("res://scripts/ui/minigames/library.gd")


static func draw(c: Control, ui: PanelState) -> void:
	if ui.state.get("station_id") == "clue":
		for i in ui.state.solved.size():
			var p := Vector2(12 + i * 138, 102)
			c.draw_rect(Rect2(p, Vector2(130, 65)), Color("294856"))
			Library._plan_piece(c, p, int(ui.state.solved[i]))
	if ui.state.get("station_id") == "material":
		var repair: Dictionary = ui.state.repair
		var icon: Texture2D = ui.icons.get(repair.get("id", ""), ui.icons.get("duct_tape"))
		if icon:
			c.draw_texture_rect(icon, Rect2(12, 101, 63, 63), false)
		var line := "Sem ferramentas danificadas"
		if not repair.is_empty():
			line = "%s   %d%%  →  %d%%" % [repair.name, repair.before * 100, repair.after * 100]
			c.draw_rect(Rect2(88, 136, 310, 6), Steel.METAL)
			c.draw_rect(Rect2(88, 136, 310 * repair.after, 6), Color("79cea1"))
			c.draw_rect(Rect2(88, 136, 310 * repair.before, 6), Steel.AMBER)
		ui._work_text(c, Vector2(80, 125), 330, line, 17, Steel.PALE)
		ui._work_text(
			c,
			Vector2(80, 167),
			330,
			("Fita disponível" if ui.state.tape else "Sem fita") + "    /    $%d" % ui.state.cash,
			15,
			Steel.AMBER
		)
	for i in ui.state.options.size():
		var box := Rect2(4, i * 44 + 2, c.size.x - 8, 38)
		var hover := box.has_point(c.get_local_mouse_position())
		c.draw_colored_polygon(Steel.chamfer(box, 6), Steel.METAL if hover else Color("42372b"))
		c.draw_colored_polygon(Steel.chamfer(Rect2(box.position, Vector2(36, 38)), 6), Steel.AMBER)
		ui._work_text(c, box.position + Vector2(0, 25), 36, str(i + 1), 17, INK)
		c.draw_string(
			Steel.display_font(),
			box.position + Vector2(50, 25),
			ui.state.options[i],
			HORIZONTAL_ALIGNMENT_LEFT,
			box.size.x - 54,
			15,
			Steel.PALE
		)
