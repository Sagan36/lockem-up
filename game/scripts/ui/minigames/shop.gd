extends RefCounted

const PanelState := preload("res://scripts/ui/minigames/panel_state.gd")
const Steel := PanelState.Steel


static func draw(c: Control, ui: PanelState) -> void:
	var font := Steel.display_font()
	for i in ui.state.stock.size():
		var entry: Dictionary = ui.state.stock[i]
		var x: float = 3.0 + i * 107
		var rect := Rect2(x, 6, 102, 174)
		c.draw_colored_polygon(
			Steel.chamfer(rect, 8), Steel.AMBER if i == ui.shop_slot() else Steel.METAL
		)
		c.draw_colored_polygon(Steel.chamfer(rect.grow(-2), 7), Steel.INTERIOR)
		c.draw_string(
			font, Vector2(x + 9, 26), "[%d]" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, 42, 14, Steel.DIM
		)
		if ui.icons.has(entry.item_id):
			c.draw_texture_rect(ui.icons[entry.item_id], Rect2(x + 21, 28, 60, 60), false)
		c.draw_string(
			font, Vector2(x, 107), entry.name, HORIZONTAL_ALIGNMENT_CENTER, 102, 12, Steel.PALE
		)
		c.draw_string(
			font,
			Vector2(x, 134),
			"$%d" % entry.price,
			HORIZONTAL_ALIGNMENT_CENTER,
			102,
			19,
			Steel.AMBER
		)
		var status := (
			"CHEIO"
			if entry.full
			else ("FALTA $%d" % -entry.after if entry.after < 0 else "SOBRA $%d" % entry.after)
		)
		ui._work_text(c, Vector2(x, 152), 102, status, 12, Steel.PALE)
		var risk := "REVISTA" if entry.risk else "LIVRE"
		ui._work_text(
			c,
			Vector2(x, 169),
			102,
			risk + (" · %d" % entry.wear if entry.wear else ""),
			11,
			Steel.AMBER if entry.risk else Steel.DIM
		)
