extends RefCounted

const PanelState := preload("res://scripts/ui/minigames/panel_state.gd")
const Steel := PanelState.Steel
const INK := PanelState.INK


static func draw(c: Control, ui: PanelState) -> void:
	var positions := int(ui.state.get("positions", 3))
	var selected := int(ui.state.get("selected", 0))
	var last_test := str(ui.state.get("last_test", ""))

	# Stylized top-down wooden hull schematic
	var hull := Rect2(24.0, 14.0, c.size.x - 48.0, c.size.y - 28.0)
	c.draw_colored_polygon(Steel.chamfer(hull, 24), Color("5c3f2a"))
	Steel.weather_bevel(c, hull, 24)
	for i in 17:
		c.draw_line(
			hull.position + Vector2(26 + i * 20, 3),
			hull.position + Vector2(26 + i * 20, hull.size.y - 3),
			Color("b88053"),
			1
		)

	var names := ["1 · BOW", "2 · MIDSHIP", "3 · STERN"]
	var slot_w := (hull.size.x - 40.0) / float(positions)
	for i in positions:
		var slot_num := i + 1
		var r := Rect2(
			hull.position.x + 12.0 + float(i) * (slot_w + 8.0),
			hull.position.y + 12.0,
			slot_w,
			hull.size.y - 24.0
		)
		var is_sel := slot_num == selected
		var fill := Color("e6a94e") if is_sel else Color("38281c")
		if is_sel and last_test in ["too_bow", "too_stern"]:
			fill = Color("e0664a")
		c.draw_rect(r, fill)
		c.draw_rect(
			r, Color("ffe082") if is_sel else Color("806349"), false, 2.5 if is_sel else 1.5
		)
		var font := ThemeDB.fallback_font
		var txt: String = names[i] if i < names.size() else ("SLOT %d" % slot_num)
		c.draw_string(
			font,
			Vector2(r.position.x + 12.0, r.position.y + r.size.y * 0.56),
			txt,
			HORIZONTAL_ALIGNMENT_LEFT,
			r.size.x - 16.0,
			14,
			INK if is_sel else Color("d6c3a5")
		)
