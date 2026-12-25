extends "res://scripts/world/map_part.gd"


func _build_ceiling_lights() -> void:
	# Raytraced (DDA-occluded) prison lights: warm interior lamps, cool security bulbs,
	# flickering utility lamps, coastal floodlights, and red blackout emergency beacons!
	var specs := [
		# 6 Cells (warm tungsten bulbs clipped tightly to cell walls & closed cell doors!)
		{
			"pos": Vector2(3.5, 1.32),
			"radius": 4.0,
			"col": Color(1.0, 0.88, 0.62),
			"power": 0.36,
			"emergency": false
		},
		{
			"pos": Vector2(9.5, 1.32),
			"radius": 4.0,
			"col": Color(1.0, 0.88, 0.62),
			"power": 0.34,
			"emergency": false
		},
		{
			"pos": Vector2(15.5, 1.32),
			"radius": 4.0,
			"col": Color(1.0, 0.88, 0.62),
			"power": 0.34,
			"emergency": false
		},
		{
			"pos": Vector2(21.5, 1.32),
			"radius": 4.0,
			"col": Color(1.0, 0.88, 0.62),
			"power": 0.34,
			"emergency": false
		},
		{
			"pos": Vector2(27.5, 1.32),
			"radius": 4.0,
			"col": Color(1.0, 0.88, 0.62),
			"power": 0.34,
			"emergency": false
		},
		{
			"pos": Vector2(33.5, 1.32),
			"radius": 4.0,
			"col": Color(1.0, 0.88, 0.62),
			"power": 0.36,
			"emergency": false
		},
		# Lower corridor
		{
			"pos": Vector2(10.5, 15.5),
			"radius": 5.2,
			"col": Color(0.95, 0.95, 0.82),
			"power": 0.30,
			"emergency": false
		},
		{
			"pos": Vector2(18.5, 15.5),
			"radius": 5.5,
			"col": Color(0.95, 0.95, 0.82),
			"power": 0.34,
			"emergency": true
		},
		{
			"pos": Vector2(26.5, 15.5),
			"radius": 5.2,
			"col": Color(0.95, 0.95, 0.82),
			"power": 0.30,
			"emergency": false
		},
		# Courtyard floodlights (cast dramatic shadows behind crate stacks!)
		{
			"pos": Vector2(10.5, 22.5),
			"radius": 6.8,
			"col": Color(1.0, 0.94, 0.78),
			"power": 0.28,
			"emergency": false
		},
		{
			"pos": Vector2(26.5, 22.5),
			"radius": 6.8,
			"col": Color(1.0, 0.94, 0.78),
			"power": 0.28,
			"emergency": false
		},
		# Library (cozy amber lamps), Canteen, Security (crisp cool-white + red emergency)
		{
			"pos": Vector2(5.5, 34.5),
			"radius": 5.6,
			"col": Color(1.0, 0.84, 0.54),
			"power": 0.36,
			"emergency": false
		},
		{
			"pos": Vector2(15.5, 33.5),
			"radius": 6.0,
			"col": Color(1.0, 0.94, 0.78),
			"power": 0.34,
			"emergency": false
		},
		{
			"pos": Vector2(21.5, 33.5),
			"radius": 6.0,
			"col": Color(1.0, 0.94, 0.78),
			"power": 0.34,
			"emergency": false
		},
		{
			"pos": Vector2(31.5, 34.5),
			"radius": 5.8,
			"col": Color(0.76, 0.92, 1.0),
			"power": 0.36,
			"emergency": true
		},
		# Director, Utilities (flickering industrial), Storage, Perimeter, Dock
		{
			"pos": Vector2(5.5, 45.5),
			"radius": 5.4,
			"col": Color(1.0, 0.82, 0.50),
			"power": 0.36,
			"emergency": false
		},
		{
			"pos": Vector2(18.5, 45.5),
			"radius": 6.0,
			"col": Color(0.84, 0.96, 0.88),
			"power": 0.34,
			"emergency": true
		},
		{
			"pos": Vector2(31.5, 45.5),
			"radius": 5.6,
			"col": Color(1.0, 0.90, 0.68),
			"power": 0.32,
			"emergency": false
		},
		{
			"pos": Vector2(10.5, 52.5),
			"radius": 6.0,
			"col": Color(1.0, 0.94, 0.74),
			"power": 0.30,
			"emergency": false
		},
		{
			"pos": Vector2(26.5, 52.5),
			"radius": 6.0,
			"col": Color(1.0, 0.94, 0.74),
			"power": 0.30,
			"emergency": false
		},
		{
			"pos": Vector2(23.0, 65.5),
			"radius": 6.2,
			"col": Color(1.0, 0.88, 0.58),
			"power": 0.36,
			"emergency": false
		},
	]
	for point in [
		Vector2(41, 10.6),
		Vector2(54, 10.6),
		Vector2(42.5, 20.1),
		Vector2(54.5, 20.2),
		Vector2(42.5, 33.2),
		Vector2(57.7, 33.6),
		Vector2(50.2, 37.2),
		Vector2(56.6, 43.1)
	]:
		world._register_cage_lamp(point * TILE)
		specs.append(
			{"pos": point, "radius": 4.8, "col": Color("ffbf76"), "power": 0.41, "emergency": false}
		)
	for bulb: Array in world.flow.lights:
		var at := Vector2(bulb[0], bulb[1])
		world._register_cage_lamp((at - Vector2(0, 1.42)) * TILE)
		specs.append(
			{"pos": at, "radius": 4.0, "col": Color(bulb[2]), "power": .58, "emergency": false}
		)
	for idx in specs.size():
		var sp: Dictionary = specs[idx]
		var world_p: Vector2 = (sp["pos"] as Vector2) * TILE
		(
			world
			. light_sources
			. append(
				{
					"pos": world_p,
					"radius": float(sp["radius"]) * TILE,
					"col": sp["col"],
					"power": float(sp["power"]),
					"emergency": bool(sp["emergency"]),
					"seed": float(idx) * 2.17,
					"poly": PackedVector2Array(),
				}
			)
		)
	world.light_cache_dirty = true


func _rebuild_light_polygons() -> void:
	world.light_cache_dirty = false
	var rays := 28
	for ls in world.light_sources:
		var origin: Vector2 = ls["pos"]
		var reach: float = float(ls["radius"])
		var pts := PackedVector2Array()
		pts.resize(rays)
		for i in rays:
			var ang := TAU * float(i) / float(rays)
			pts[i] = world._sight_ray(origin, Vector2.from_angle(ang), reach)
		ls["poly"] = pts


func _draw_ray_fan(
	canvas: Node2D,
	center: Vector2,
	ring: PackedVector2Array,
	reach: float,
	col: Color,
	center_alpha: float
) -> void:
	# Batched soft radial fan: only 1 draw call per wedge with low warm amber alpha (zero white blowout!)
	var n := ring.size()
	if n < 3 or center_alpha <= 0.004:
		return
	var c_col := Color(col.r, col.g, col.b, center_alpha)
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		if (
			a.distance_squared_to(b) < 1.0
			or center.distance_squared_to(a) < 1.0
			or center.distance_squared_to(b) < 1.0
		):
			continue
		var fa := clampf(1.0 - center.distance_to(a) / reach, 0.0, 1.0)
		var fb := clampf(1.0 - center.distance_to(b) / reach, 0.0, 1.0)
		var ca := Color(col.r, col.g, col.b, center_alpha * fa * fa * 0.40)
		var cb := Color(col.r, col.g, col.b, center_alpha * fb * fb * 0.40)
		canvas.draw_polygon(PackedVector2Array([center, a, b]), PackedColorArray([c_col, ca, cb]))


func _draw_raytraced_lights(canvas: Node2D) -> void:
	# Warm moody amber pools (never clipping floor to white!)
	var phase_boost := (
		0.95
		if world.target_phase == "lockdown"
		else (1.0 if world.target_phase == "meal_time" else 0.76)
	)
	for ls in world.light_sources:
		var origin: Vector2 = ls["pos"]
		var reach: float = float(ls["radius"]) * 0.85
		var ring: PackedVector2Array = ls["poly"]
		if ring.size() < 3:
			continue
		if world.blackout_active:
			if not bool(ls["emergency"]):
				continue
			var pulse := 0.55 + 0.45 * sin(world.anim_time * 4.5 + float(ls["seed"]))
			_draw_ray_fan(canvas, origin, ring, reach, Color(0.95, 0.24, 0.16), 0.26 * pulse)
		else:
			var warm: Color = (ls["col"] as Color).lerp(Color(1.0, 0.58, 0.22), 0.45)
			_draw_ray_fan(
				canvas,
				origin,
				ring,
				reach,
				warm,
				clampf(float(ls["power"]) * phase_boost, 0.0, 0.36)
			)


func _draw_ray_beam(
	canvas: Node2D,
	origin: Vector2,
	dir: Vector2,
	reach: float,
	fov: float,
	rays: int,
	col: Color,
	alpha: float
) -> void:
	if dir.is_zero_approx() or reach <= 0.0 or alpha <= 0.005:
		return
	var start_ang := dir.angle() - fov * 0.5
	var hits := PackedVector2Array()
	hits.resize(rays)
	for i in rays:
		var ray := Vector2.from_angle(start_ang + fov * float(i) / float(rays - 1))
		hits[i] = world._sight_ray(origin, ray, reach)
	var c0 := Color(col.r, col.g, col.b, alpha)
	for i in rays - 1:
		var a := hits[i]
		var b := hits[i + 1]
		if (
			a.distance_squared_to(b) < 1.0
			or origin.distance_squared_to(a) < 1.0
			or origin.distance_squared_to(b) < 1.0
		):
			continue
		var edge_fade := sin(PI * (float(i) + 0.5) / float(rays - 1))
		var da := clampf(1.0 - origin.distance_to(a) / reach, 0.0, 1.0)
		var db := clampf(1.0 - origin.distance_to(b) / reach, 0.0, 1.0)
		var ca := Color(col.r, col.g, col.b, alpha * da * 0.30 * edge_fade)
		var cb := Color(col.r, col.g, col.b, alpha * db * 0.30 * edge_fade)
		canvas.draw_polygon(PackedVector2Array([origin, a, b]), PackedColorArray([c0, ca, cb]))


func _draw_dynamic_ray_lights(canvas: Node2D) -> void:
	if world.dynamic_state.is_empty():
		return
	# The personal lamp also follows the player in the underground galleries.
	if (
		(world.blackout_active or int(world.dynamic_state.get("layer", 1)) == -1)
		and world.dynamic_state.has("position")
	):
		var role := str(world.dynamic_state.get("role", ""))
		var ppos := world._player_position(role, world.dynamic_state.position)
		var p_reach := 4.0 * TILE
		var pring := PackedVector2Array()
		pring.resize(24)
		for i in 24:
			pring[i] = world._sight_ray(ppos, Vector2.from_angle(TAU * float(i) / 24.0), p_reach)
		_draw_ray_fan(canvas, ppos, pring, p_reach, Color(1.0, 0.78, 0.44), 0.24)

	# 2. Lightweight Raytraced Guard Flashlights (warm amber, clipped by walls)
	var guards: Dictionary = world.dynamic_state.get("guards", {})
	for gid in guards:
		var g: Dictionary = guards[gid]
		var center := world._guard_position(gid, g)
		var dir := Vector2(float(g.dir[0]), float(g.dir[1])).normalized()
		var flash := bool(g.get("flashlight", false)) or world.target_phase == "lockdown"
		if not flash:
			continue
		var reach := float(g.get("vision_range", 6.0)) * TILE
		var fov := deg_to_rad(float(g.get("fov_deg", 82.0)))
		var gcol := (
			Color(1.0, 0.56, 0.32)
			if str(g.get("state", "patrol")) in ["investigating", "frisking"]
			else Color(1.0, 0.84, 0.48)
		)
		_draw_ray_beam(canvas, center, dir, reach, fov, 20, gcol, 0.30)

	# 3. Raytraced Coastal Watchtower Spotlight only
	for cam: Dictionary in world.dynamic_state.get("cameras", []):
		if not bool(cam.get("powered", true)) or str(cam.get("kind", "cctv")) != "spotlight":
			continue
		var cpos := world.world_position(cam.pos)
		var cdir := Vector2(float(cam.dir[0]), float(cam.dir[1])).normalized()
		var reach := float(cam.get("range", 7.0)) * TILE
		var fov := deg_to_rad(float(cam.get("fov_deg", 50.0)))
		var alert := float(cam.get("alert", 0.0))
		var scol := Color(1.0, 0.38, 0.28) if alert > 0.3 else Color(1.0, 0.86, 0.54)
		_draw_ray_beam(canvas, cpos, cdir, reach, fov, 20, scol, 0.32)


func _draw_static_shadows(canvas: Node2D) -> void:
	# Baked ONCE on build() — crisp directional prison shadows at zero per-frame CPU cost!
	var scol := Color(0.03, 0.035, 0.045, 0.26)
	var sv := Vector2(10.0, 12.0)
	for z in world.map_h:
		var line := str(world.layout[z])
		for x in line.length():
			var mark := line[x]
			if mark == "#":
				var r := Rect2(float(x) * TILE, float(z) * TILE, TILE, TILE)
				if not world._is_wall(x + 1, z):
					(
						canvas
						. draw_colored_polygon(
							PackedVector2Array(
								[
									Vector2(r.end.x, r.position.y),
									Vector2(r.end.x + sv.x, r.position.y + sv.y),
									Vector2(r.end.x + sv.x, r.end.y + sv.y),
									Vector2(r.end.x, r.end.y),
								]
							),
							scol
						)
					)
				if not world._is_wall(x, z + 1):
					(
						canvas
						. draw_colored_polygon(
							PackedVector2Array(
								[
									Vector2(r.position.x, r.end.y),
									Vector2(r.end.x, r.end.y),
									Vector2(r.end.x + sv.x, r.end.y + sv.y),
									Vector2(r.position.x + sv.x, r.end.y + sv.y),
								]
							),
							scol
						)
					)
			elif mark in "XFUOTKL":
				var r := Rect2(float(x) * TILE + 4.0, float(z) * TILE + 4.0, TILE - 8.0, TILE - 8.0)
				canvas.draw_rect(
					Rect2(r.position + sv * 0.58, r.size), Color(0.03, 0.035, 0.045, 0.22)
				)


func _draw_character_shadows(canvas: Node2D) -> void:
	# Lightweight character ground shadows only (~20 circles total)
	var csh := Color(0.02, 0.025, 0.035, world.shadow_alpha * 0.85)
	var offset := world.shadow_vec * 0.45
	for pnode: Node2D in world.player_nodes.values():
		if is_instance_valid(pnode) and pnode.visible:
			canvas.draw_circle(pnode.position + Vector2.ZERO + offset, 13.0, csh)
	for gnode: Node2D in world.guard_nodes.values():
		if is_instance_valid(gnode) and gnode.visible:
			canvas.draw_circle(gnode.position + Vector2.ZERO + offset, 14.0, csh)
	for nnode: Node2D in world.npc_nodes.values():
		if is_instance_valid(nnode) and nnode.visible:
			canvas.draw_circle(nnode.position + Vector2.ZERO + offset, 12.0, csh)
