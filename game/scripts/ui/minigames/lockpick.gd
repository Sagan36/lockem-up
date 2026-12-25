extends RefCounted

const PanelState := preload("res://scripts/ui/minigames/panel_state.gd")
const Steel := PanelState.Steel
const INK := PanelState.INK


static func draw(c: Control, ui: PanelState) -> void:
	var pins := int(ui.state.get("pins", 3))
	var active_pin := int(ui.state.get("pin", 0))
	var targets: Array = ui.state.get("targets", [0.5, 0.5, 0.5])
	var height := float(ui.state.get("height", 0.0))
	var sweet := bool(ui.state.get("sweet", false))
	var pushing := bool(ui.state.get("pushing", false))

	var housing := Rect2(6, 5, c.size.x - 12, c.size.y - 10)
	c.draw_colored_polygon(Steel.chamfer(housing, 12), Steel.METAL)
	c.draw_colored_polygon(Steel.chamfer(housing.grow(-4), 10), Color("30261e"))
	Steel.weather_bevel(c, housing, 12)
	for x in [22, c.size.x - 22]:
		for y in [20, c.size.y - 20]:
			Steel.rivet(c, Vector2(x, y), 3)
	if pins <= 3 and ui.icons.has("padlock"):
		c.draw_texture_rect(ui.icons.padlock, Rect2(26, 51, 56, 56), false)
		c.draw_texture_rect(
			ui.icons.get(ui.state.get("tool", ""), ui.icons.keyring),
			Rect2(c.size.x - 82, 51, 56, 56),
			false
		)
	var spacing := minf(94.0, (housing.size.x - 68) / pins)
	var travel := c.size.y - 70
	var tolerance := float(ui.state.get("tolerance", 0.11))
	for i in pins:
		var x := c.size.x / 2 + (i - (pins - 1) * 0.5) * spacing
		var active := i == active_pin
		var locked := i < active_pin
		var target := float(targets[i])
		var value := target if locked else (height if active else 0.0)
		var y := 30 + travel * (1.0 - value)
		var zone := 30 + travel * (1.0 - target)
		var channel := Rect2(x - 25, 16, 50, travel + 30)
		c.draw_rect(channel, INK)
		c.draw_rect(channel, Steel.AMBER if active else Steel.METAL, false, 2)
		c.draw_rect(
			Rect2(x - 22, zone - tolerance * travel, 44, tolerance * travel * 2), Color("428363")
		)
		c.draw_line(Vector2(x - 22, zone), Vector2(x + 22, zone), Color("88f3b1"), 2)
		var spring := PackedVector2Array()
		for j in 13:
			spring.append(Vector2(x + (7 if j % 2 else -7), lerpf(19, y - 10, j / 12.0)))
		c.draw_polyline(spring, Steel.DIM, 1.6, true)
		var metal := Color("72dba9") if locked or (active and sweet) else Color("c08c4b")
		var pin := Rect2(x - 12, y - 10, 24, 20)
		c.draw_colored_polygon(Steel.chamfer(pin, 4), metal if active or locked else Steel.METAL)
		c.draw_rect(Rect2(x - 8, y - 8, 3, 16), Color("fff3bc99"))
		c.draw_line(Vector2(x - 11, y), Vector2(x + 11, y), INK, 2)
		if active:
			var base := Vector2(x, c.size.y - 22)
			var tip := Vector2(x, y + 10)
			c.draw_line(base, tip, Color("c3b9a2"), 4)
			if pushing:
				for k in 5:
					var f := fmod(ui.anim_t * 3 + k * .2, 1.)
					var spark := tip + Vector2.from_angle(k * 2.7) * 16 * f
					c.draw_line(spark, spark + Vector2(2, 3), Color(metal, 1. - f), 2)
			c.draw_circle(base, 5, Steel.EDGE)
			c.draw_line(base, base + Vector2(43, 0), Steel.AMBER if pushing else Steel.DIM, 6)
