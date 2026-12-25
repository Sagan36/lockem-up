extends RefCounted

const PanelState := preload("res://scripts/ui/minigames/panel_state.gd")
const Steel := PanelState.Steel


static func draw(c: Control, ui: PanelState) -> void:
	ui._work_text(
		c,
		Vector2(10, 20),
		410,
		"MEMORIZA O TRAÇADO" if ui.state.preview else "RECONSTRÓI A PLANTA    /    +8 INT",
		15,
		Steel.PALE
	)
	for i in 3:
		var x := 12 + i * 138
		var solved: Array = ui.state.solved
		var r := Rect2(x, 104, 130, 120)
		var lit: bool = ui.state.target == i + 1
		c.draw_rect(r, Color("326679") if lit else Color("203941"))
		c.draw_rect(r, Steel.AMBER if lit or ui.shop_slot() == i else Steel.METAL, false, 3)
		_plan_piece(c, Vector2(x, 111), i + 1)
		ui._work_text(
			c, Vector2(x, 208), 130, "%d   %s" % [i + 1, ui.state.topics[i]], 14, Steel.PALE
		)
		c.draw_rect(Rect2(x, 30, 130, 65), Color("294856") if i < solved.size() else Steel.INTERIOR)
		if i < solved.size():
			_plan_piece(c, Vector2(x, 30), int(solved[i]))
		else:
			ui._work_text(c, Vector2(x, 69), 130, "%02d" % (i + 1), 19, Steel.DIM)


static func _plan_piece(c: Control, p: Vector2, part: int) -> void:
	for i in 12:
		c.draw_line(p + Vector2(10 * i + 10, 5), p + Vector2(10 * i + 10, 60), Color("ffffff16"))
	var y := 10. + 22 * (part - 1)
	for j in 3:
		c.draw_rect(
			Rect2(p + Vector2(29 + j * 24, 35 if part == 1 else 10), Vector2(20, 19)),
			Steel.PALE,
			false,
			1
		)
	var path := PackedVector2Array()
	for v in [
		Vector2(0, 32),
		Vector2(20, 32),
		Vector2(20, y),
		Vector2(110, y),
		Vector2(110, 32),
		Vector2(130, 32)
	]:
		path.append(p + v)
	c.draw_polyline(path, Steel.AMBER, 3)
