extends RefCounted

const PanelState := preload("res://scripts/ui/minigames/panel_state.gd")
const Steel := PanelState.Steel


static func draw(c: Control, ui: PanelState) -> void:
	c.draw_rect(Rect2(15, 23, 400, 34), Steel.INTERIOR)
	c.draw_rect(Rect2(183, 23, 136, 34), Color("34735b"))
	c.draw_rect(Rect2(391, 23, 24, 34), Color("9b3824"))
	for i in 21:
		c.draw_rect(Rect2(15 + i * 20, 23, 1, 12 if i % 5 == 0 else 6), Steel.PALE)
	c.draw_rect(Rect2(12 + 400 * float(ui.state.pressure), 17, 6, 46), Steel.AMBER)
	c.draw_rect(Rect2(15, 74, 400, 9), Steel.METAL)
	c.draw_rect(Rect2(15, 74, 400 * float(ui.state.seal), 9), Color("86e1ae"))
	ui._work_text(
		c, Vector2(15, 105), 400, "VEDAÇÃO   %d%%" % roundi(ui.state.seal * 100), 16, Steel.PALE
	)
