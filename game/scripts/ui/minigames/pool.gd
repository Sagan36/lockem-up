extends RefCounted

const PanelState := preload("res://scripts/ui/minigames/panel_state.gd")
const Steel := PanelState.Steel
const INK := PanelState.INK


static func draw(c: Control, ui: PanelState) -> void:
	var origin := Vector2(38, 17)
	var scale_px := 1.2
	var table := Rect2(origin, Vector2(400, 180) * scale_px)
	c.draw_rect(table.grow(14), Color("452917"))
	c.draw_rect(table.grow(9), Steel.AMBER, false, 2)
	c.draw_rect(table, Color("195143"))
	c.draw_rect(table, Color("256453"), false, 6)
	for x in [0, 200, 400]:
		for y in [0, 180]:
			var pocket := origin + Vector2(x, y) * scale_px
			c.draw_circle(pocket, 16, Color("ae8450"))
			c.draw_circle(pocket, 14, Color("100f0d"))
	var balls: Array = ui.state.balls
	var cue := Vector2.ZERO if balls[0].is_empty() else Vector2(balls[0][0], balls[0][1])
	var direction := Vector2.RIGHT.rotated(deg_to_rad(float(ui.state.angle)))
	var power := float(ui.state.power)
	if ui.pull_start != Vector2.INF:
		var pull := ui.pull_start - c.get_local_mouse_position()
		direction = pull.normalized()
		power = minf(1, pull.length() / 150)
	if ui.state.stage == "aim":
		var point := cue
		for i in 450:
			point += direction
			var hit := false
			for j in range(1, balls.size()):
				if (
					not balls[j].is_empty()
					and point.distance_to(Vector2(balls[j][0], balls[j][1])) <= 16
				):
					hit = true
					break
			if hit or not Rect2(8, 8, 384, 164).has_point(point):
				break
		c.draw_dashed_line(origin + cue * scale_px, origin + point * scale_px, Steel.PALE, 1.8, 6)
		c.draw_circle(origin + point * scale_px, 9.6, Steel.PALE, false, 1.3)
		var tip := origin + cue * scale_px - direction * (14 + power * 30)
		c.draw_line(tip, tip - direction * 46, Color("edb665"), 5)
	var colors := ["fffde8", "d93521", "216eae", "e4a126", "7c4791", "1c2623"]
	for i in balls.size():
		if balls[i].is_empty():
			continue
		var b := Vector2(balls[i][0], balls[i][1])
		var center: Vector2 = origin + b * scale_px
		c.draw_circle(center + Vector2(1, 3), 11, Color("10110e90"))
		c.draw_circle(center, 9.6, Color(colors[i]))
		if i:
			c.draw_circle(center, 6, Color("fff6db"))
			ui._work_text(c, center + Vector2(-6, 4), 12, str(i), 11, INK)
		c.draw_circle(center - Vector2(3, 3), 3, Color("ffffff99"))
	c.draw_rect(Rect2(38, 257, 480, 8), Steel.INTERIOR)
	c.draw_rect(Rect2(38, 257, 480 * power, 8), Steel.AMBER)
