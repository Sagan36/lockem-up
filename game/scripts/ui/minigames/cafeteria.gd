extends RefCounted

const PanelState := preload("res://scripts/ui/minigames/panel_state.gd")


static func draw(c: Control, ui: PanelState) -> void:
	var options: Array = ui.state.get("options", ["Green Salad", "Hearty Stew", "Mashed Potatoes"])
	var portions: Array = ui.state.get("portions", [])
	var btn_w := (c.size.x - 40.0) / 3.0
	for i in 3:
		var r := Rect2(12.0 + float(i) * (btn_w + 8.0), 8.0, btn_w, 32.0)
		var label_txt: String = str(options[i]) if i < options.size() else ""
		var picked := label_txt in portions
		c.draw_rect(r, Color("2a6e54") if picked else Color("363029"))
		c.draw_rect(r, Color("6ef5b8") if picked else Color("8c7c67"), false, 2.0)
		c.draw_string(
			ThemeDB.fallback_font,
			Vector2(r.position.x + 8.0, r.position.y + 21.0),
			"[%d] %s" % [i + 1, label_txt],
			HORIZONTAL_ALIGNMENT_LEFT,
			r.size.x - 12.0,
			12,
			Color("f5f0e1")
		)
