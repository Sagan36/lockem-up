extends RefCounted

const PanelState := preload("res://scripts/ui/minigames/panel_state.gd")


static func draw(c: Control, ui: PanelState) -> void:
	var target_b := int(ui.state.get("target", 0))
	var flipped: Array = ui.state.get("flipped", [false, false, false])
	var btn_w := (c.size.x - 40.0) / 3.0
	for i in 3:
		var num := i + 1
		var r := Rect2(12.0 + float(i) * (btn_w + 8.0), 8.0, btn_w, 32.0)
		var is_cut := i < flipped.size() and bool(flipped[i])
		var is_target := num == target_b and not is_cut
		var bg := Color("1e5945") if is_cut else (Color("7a2420") if is_target else Color("363029"))
		var bd := Color("6ef5b8") if is_cut else (Color("ff5247") if is_target else Color("8c7c67"))
		c.draw_rect(r, bg)
		c.draw_rect(r, bd, false, 2.4 if is_target else 1.8)
		var txt := (
			"[%d] CUT" % num
			if is_cut
			else ("[%d] OVERLOAD!" % num if is_target else "[%d] BREAKER" % num)
		)
		c.draw_string(
			ThemeDB.fallback_font,
			Vector2(r.position.x + 10.0, r.position.y + 21.0),
			txt,
			HORIZONTAL_ALIGNMENT_LEFT,
			r.size.x - 14.0,
			12,
			Color("ffffff") if is_target else Color("d6e2e8")
		)
