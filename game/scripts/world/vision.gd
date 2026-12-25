extends "res://scripts/world/map_part.gd"


func _draw_cone(
	canvas: Node2D,
	center: Vector2,
	source: Dictionary,
	reach: float,
	fov: float,
	rays: int,
	color: Color,
	stroke: float
) -> void:
	var dir := Vector2(float(source.dir[0]), float(source.dir[1]))
	if dir.is_zero_approx() or reach <= 0.0 or fov <= 0.0:
		return
	var angle := dir.angle() - fov * 0.5
	var pts := PackedVector2Array([center])
	for i in rays:
		var ray := Vector2.from_angle(angle + fov * i / (rays - 1))
		var hit := world._sight_ray(center, ray, reach)
		if hit != center:
			pts.append(hit)
	if pts.size() < 3:
		return
	canvas.draw_colored_polygon(pts, color)
	pts.append(center)
	canvas.draw_polyline(pts, Color(color, minf(color.a + 0.30, 0.88)), stroke)


func _draw_vision(canvas: Node2D) -> void:
	var guards: Dictionary = world.dynamic_state.get("guards", {})
	for gid in guards:
		var g: Dictionary = guards[gid]
		var center := world._guard_position(gid, g)
		var flashlight := bool(g.get("flashlight", false))
		var col := Color(1.0, 0.85, 0.58, 0.29) if flashlight else Color(0.96, 0.75, 0.40, 0.14)
		match g.get("state", "patrol"):
			"curious":
				col = Color(1.0, 0.74, 0.22, 0.34 if flashlight else 0.30)
			"investigating":
				col = Color(1.0, 0.42, 0.20, 0.38 if flashlight else 0.34)
			"frisking":
				col = Color(0.96, 0.20, 0.22, 0.42)
		var hud_state: Dictionary = world.dynamic_state.get("hud", {})
		var crouch_scale := (
			0.72
			if (
				bool(hud_state.get("crouching", false))
				and str(hud_state.get("bulky", "")).is_empty()
			)
			else 1.0
		)
		_draw_cone(
			canvas,
			center,
			g,
			float(g.get("vision_range", 6.0)) * crouch_scale * TILE,
			deg_to_rad(float(g.get("fov_deg", 85.0))),
			36,
			col,
			1.6
		)
		canvas.draw_arc(center, TILE * 0.4, 0.0, TAU, 32, Color(col, 0.62), 1.6)

	for cam: Dictionary in world.dynamic_state.get("cameras", []):
		if not bool(cam.get("powered", true)):
			continue
		var alert := clampf(float(cam.get("alert", 0.0)), 0.0, 1.0)
		var spot := str(cam.get("kind", "cctv")) == "spotlight"
		var col := Color(1.0, 0.94, 0.68, 0.28) if spot else Color(0.98, 0.28, 0.30, 0.14)
		if alert > 0.3:
			col = Color(1.0, 0.24, 0.20, 0.30)
		col.a += alert * 0.28
		_draw_cone(
			canvas,
			world.world_position(cam.pos),
			cam,
			float(cam.get("range", 7.0)) * TILE,
			deg_to_rad(float(cam.get("fov_deg", 50.0))),
			28,
			col,
			1.8
		)
