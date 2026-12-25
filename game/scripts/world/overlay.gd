extends "res://scripts/world/map_part.gd"


func _draw_lower(canvas: Node2D, lower: Dictionary) -> void:
	for block: Array in lower.tiles:
		var at := Vector2(block[0] + 0.5, block[1] + 0.5) * TILE
		var tint := Color.WHITE if block[2] == "%" else Color("da9863")
		canvas.draw_texture_rect(
			world.assets.props.ore, Rect2(at - Vector2.ONE * 30, Vector2.ONE * 60), false, tint
		)
		if block[2] in ["$", "&"]:
			canvas.draw_circle(
				at + Vector2(14, -14), 6, Color("ffb448") if block[2] == "$" else Color("ff5645")
			)
	for brace: Array in lower.braces:
		var at := Vector2(brace[0] + 0.5, brace[1] + 0.5) * TILE
		canvas.draw_texture_rect(
			world.assets.props.support, Rect2(at - Vector2(24, 30), Vector2(48, 48)), false
		)
	for key in ["lower_entry", "chute", "lower_exit"]:
		var at := world.world_position(lower[key])
		var label: String = {
			"lower_entry": "CELA", "chute": "ESCORAS %d" % lower.supplies, "lower_exit": "COSTA"
		}[key]
		canvas.draw_circle(at, 21, Color("161411"))
		canvas.draw_arc(at, 21, 0, TAU, 36, Color("ffbf64"), 2, true)
		if key == "chute":
			canvas.draw_texture_rect(
				world.assets.props.support, Rect2(at - Vector2.ONE * 16, Vector2.ONE * 32), false
			)
		else:
			for side in [-10, 10]:
				canvas.draw_line(
					at + Vector2(side, -18), at + Vector2(side, 16), Color("a17450"), 4
				)
			for rung in [-12, -4, 4, 12]:
				canvas.draw_line(
					at + Vector2(-10, rung), at + Vector2(10, rung), Color("e4b979"), 3
				)
		canvas.draw_string(
			ThemeDB.fallback_font,
			at + Vector2(-39, 36),
			label,
			HORIZONTAL_ALIGNMENT_CENTER,
			78,
			11,
			Color("ffe6ac")
		)


func _draw_environment_fx(canvas: Node2D, local: Vector2) -> void:
	for post in world.ceiling_lights:
		var lamp: Node2D = post.get_parent()
		lamp.modulate.a = 0.26 if lamp.position.distance_to(local - Vector2(0, 40)) < 30 else 1.0
	if local.distance_to(world.pier_origin) < TILE * 21:
		Details.surf(canvas, world.pier_origin, world.anim_time)
		if world.boat_sprite:
			world.boat_sprite.position.y = (
				world.pier_origin.y + 5 * TILE + sin(world.anim_time * 1.7) * 2
			)
			world.boat_sprite.rotation = 0.017 * sin(world.anim_time * 1.2)
	if world.dynamic_state.get("minigame", {}).is_empty():
		for act: Dictionary in world.dynamic_state.get("activities", []):
			var point := world.world_position(act.pos)
			if point.distance_to(local) < TILE * 1.45:
				var glow := 0.5 + 0.5 * sin(world.anim_time * 4)
				canvas.draw_arc(
					point,
					21 + glow * 4,
					0.25,
					PI - 0.25,
					30,
					Color(1, 0.73, 0.34, 0.45 + glow * 0.4),
					2,
					true
				)
				break
	for trail: Array in world.dynamic_state.get("footprints", []):
		var spot := Vector2(trail[0], trail[1]) * TILE
		canvas.draw_line(
			spot, spot + Vector2(2, 5), Color(0.14, 0.20, 0.21, trail[2] * 0.8), 4, true
		)


func _draw_guards_overlay(canvas: Node2D) -> void:
	var guards: Dictionary = world.dynamic_state.get("guards", {})
	for gid in guards:
		var g: Dictionary = guards[gid]
		var center := world._guard_position(gid, g)
		if bool(g.get("radioing", false)):
			var rw := 16.0 + fmod(world.anim_time * 48.0, 32.0)
			canvas.draw_arc(
				center + Vector2(0.0, -18.0), rw, 0.0, TAU, 32, Color(0.35, 0.94, 1.0, 0.85), 2.5
			)
		if g.has("patrol_preview"):
			var preview: Dictionary = g.patrol_preview
			var nxt := world.world_position(preview.next)
			var col := Color("ff7545ed") if preview.get("chasing", false) else Color("52f2d6e6")
			canvas.draw_arc(nxt, 15.0, 0.0, TAU, 24, col, 2.5)
			if center.distance_to(nxt) > 24.0:
				var dir := center.direction_to(nxt)
				var tip := nxt - dir * 15.0
				var wing := dir.orthogonal() * 5.0
				var base := tip - dir * 9.0
				canvas.draw_line(center, base, col, 2.5)
				canvas.draw_colored_polygon(
					PackedVector2Array([tip, base + wing, base - wing]), col
				)
		var suspicion := clampf(float(g.get("suspicion", 0.0)), 0.0, 1.0)
		if suspicion > 0.05:
			var bar := Rect2(center + Vector2(-17, -67), Vector2(34, 4))
			var col := Color("ffe264").lerp(Color("ff923b"), minf(1.0, suspicion * 2.0))
			col = col.lerp(Color("ff4039"), maxf(0.0, suspicion * 2.0 - 1.0))
			canvas.draw_rect(bar.grow(1.5), Color("101921"))
			canvas.draw_rect(bar, Color("47505b"))
			bar.size.x *= suspicion
			canvas.draw_rect(bar, col)


func _draw_acoustics(canvas: Node2D, local: Vector2) -> void:
	for mask_var in world.dynamic_state.get("ambient_masks", []):
		var mask: Dictionary = mask_var
		if bool(mask.get("active", false)):
			var mp := world.world_position(mask.pos)
			if local.distance_to(mp) < float(mask.radius) * TILE:
				for i in 3:
					canvas.draw_arc(
						mp + Vector2(21, -22),
						6 + i * 5,
						-0.8,
						0.8,
						10,
						Color("81cfc8a0"),
						1.7,
						true
					)
	for dist_var in world.dynamic_state.get("distractors", []):
		var dist: Dictionary = dist_var
		if bool(dist.get("active", false)):
			var dp := world.world_position(dist.pos)
			var dr := float(dist.radius) * TILE
			canvas.draw_circle(dp, dr, Color(0.98, 0.78, 0.28, 0.10))
			canvas.draw_arc(dp, dr, 0.0, TAU, 36, Color(0.98, 0.78, 0.28, 0.72), 2.5)
	for noise_var in world.dynamic_state.get("noises", []):
		var noise: Dictionary = noise_var
		var alpha := clampf(float(noise.get("alpha", 0.5)), 0.0, 1.0)
		var nr := maxf(float(noise.radius) * (1.0 - alpha * 0.45), 0.3) * TILE
		var col := (
			Color(0.32, 0.85, 0.95, alpha * 0.85)
			if bool(noise.get("masked", false))
			else Color(0.98, 0.44, 0.24, alpha * 0.92)
		)
		canvas.draw_arc(world.world_position(noise.pos), nr, 0.0, TAU, 28, col, 2.8)


func _draw_storage_and_panel(canvas: Node2D, local: Vector2) -> void:
	for stash_var in world.dynamic_state.get("stashes", []):
		var stash: Dictionary = stash_var
		var at := world.world_position(stash.pos) + Vector2(43, -30)
		var pocket := Rect2(at - Vector2(10, 6), Vector2(20, 12))
		canvas.draw_rect(pocket.grow(2), INK)
		canvas.draw_rect(pocket, Color("967a56"))
		canvas.draw_dashed_line(at - Vector2(9, 2), at + Vector2(9, -2), Color("ead0a0"), 1.0, 3.0)
		if not (stash.get("items", []) as Array).is_empty():
			canvas.draw_circle(at + Vector2(10, -5), 4, Color("ffd16e"))
	var hud: Dictionary = world.dynamic_state.get("hud", {})
	if world.panel_sprite and (hud.has("panel_repaired") or hud.has("panel_progress")):
		_draw_panel_status(canvas, world.panel_sprite.position, hud)
	var has_wire := false
	for item: Dictionary in hud.get("inventory", []):
		if item.get("id") == "copper_wire":
			has_wire = true
			break
	for pt_var in world.dynamic_state.get("pass_throughs", []):
		var pt: Dictionary = pt_var
		var has_item := not str(pt.get("item", "")).is_empty()
		var center := world.world_position(pt.pos)
		var accent := Color("95e3b0") if has_item else Color("ffb64f")
		var tray := Rect2(center - Vector2(22, 14), Vector2(44, 28))
		canvas.draw_rect(tray.grow(3), INK)
		canvas.draw_rect(tray, Color("7d674c"))
		canvas.draw_rect(tray.grow(-4), Color("30261d"))
		canvas.draw_line(tray.position, tray.position + Vector2(44, 0), Color("d2b88b"), 2)
		for side in [-1, 1]:
			var edge := center + Vector2(side * 20, 0)
			canvas.draw_line(edge - Vector2(0, 9), edge + Vector2(0, 9), accent, 3)
		if has_item:
			var icon: Texture2D = world.assets.items.get(
				pt.get("item_id", ""), world.assets.items["note"]
			)
			canvas.draw_texture_rect(icon, Rect2(center - Vector2(16, 16), Vector2(32, 32)), false)
		else:
			canvas.draw_line(center - Vector2(11, 0), center + Vector2(11, 0), accent, 2)
			for side in [-1, 1]:
				var tip := center + Vector2(side * 11, 0)
				canvas.draw_polyline(
					PackedVector2Array(
						[tip + Vector2(-side * 5, -4), tip, tip + Vector2(-side * 5, 4)]
					),
					accent,
					2
				)
		if not has_item and center.distance_to(local) < TILE * 1.6:
			Details.exchange(
				canvas,
				center,
				world.assets.items,
				hud,
				world.dynamic_state.get("partner_info", {}),
				world.anim_time
			)
		if (
			(has_wire and str(pt.id) == "gallery_bars")
			or has_item
			or center.distance_to(local) < TILE * 2
		):
			var label := "TAKE  /  " + str(pt.item) if has_item else "PASS ITEM"
			var width := (
				ThemeDB.fallback_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
				+ 16
			)
			var base := center - Vector2(width / 2, 96)
			canvas.draw_rect(Rect2(base, Vector2(width, 20)), INK)
			canvas.draw_string(
				ThemeDB.fallback_font,
				base + Vector2(0, 14),
				label,
				HORIZONTAL_ALIGNMENT_CENTER,
				width,
				12,
				accent
			)


func _draw_escapes_and_stations(canvas: Node2D, local: Vector2) -> void:
	if world.dynamic_state.has("tunnel"):
		var tunnel: Dictionary = world.dynamic_state["tunnel"]
		var is_open := bool(tunnel.get("open", false))
		var progress := float(tunnel.get("progress", 0.0))
		if not is_open and (progress > 0.001 or bool(tunnel.get("digging", false))):
			var rect := Rect2(
				world.world_position(tunnel.entry) + Vector2(-34.0, -36.0), Vector2(68.0, 10.0)
			)
			canvas.draw_rect(rect.grow(2.0), INK)
			canvas.draw_rect(rect, Color("20282e"))
			var fill_col := (
				Color("58e0c0") if str(tunnel.get("mode", "")) == "quiet" else Color("ffae42")
			)
			canvas.draw_rect(
				Rect2(rect.position, Vector2(68.0 * clampf(progress, 0.0, 1.0), 10.0)), fill_col
			)
		if is_open:
			var exit_pos := world.world_position(tunnel.exit)
			var ready_count: int = (tunnel.get("ready", []) as Array).size()
			var pulse := 0.16 + 0.07 * sin(world.anim_time * 4.0)
			canvas.draw_circle(
				exit_pos, 2.4 * TILE, Color(0.28, 0.92, 0.62, pulse if ready_count > 0 else 0.10)
			)
			canvas.draw_arc(exit_pos, 2.4 * TILE, 0.0, TAU, 36, Color(0.42, 0.96, 0.72, 0.90), 3.0)
	if world.dynamic_state.has("boat") and bool(world.dynamic_state["boat"].get("repaired", false)):
		var boat: Dictionary = world.dynamic_state["boat"]
		var bpos := world.world_position(boat.board_pos)
		var pulse2 := 0.16 + 0.07 * sin(world.anim_time * 4.0)
		var alpha := pulse2 if (boat.get("boarded", []) as Array).size() > 0 else 0.10
		canvas.draw_circle(bpos, 2.0 * TILE, Color(0.28, 0.92, 0.62, alpha))
		canvas.draw_arc(bpos, 2.0 * TILE, 0.0, TAU, 36, Color(0.42, 0.96, 0.72, 0.90), 3.0)
	for a_var in world.dynamic_state.get("activities", []):
		var apos := world.world_position((a_var as Dictionary).pos)
		if apos.distance_to(local) < TILE * 1.8:
			for side in [-1, 1]:
				var corner := apos + Vector2(side * 26, 13)
				canvas.draw_polyline(
					PackedVector2Array(
						[corner - Vector2(side * 10, 0), corner, corner - Vector2(0, 10)]
					),
					Color("ffbc57"),
					2,
					true
				)
	var brawl: Dictionary = world.dynamic_state.get("brawl", {})
	if bool(brawl.get("active", false)):
		var br_pos := world.world_position(brawl.pos)
		var r_wave := (1.1 + 0.35 * sin(world.anim_time * 9.0)) * TILE
		canvas.draw_circle(br_pos, r_wave, Color(0.98, 0.28, 0.22, 0.22))
		canvas.draw_arc(br_pos, r_wave, 0.0, TAU, 28, Color(1.0, 0.42, 0.26, 0.92), 3.2)
	var power: Dictionary = world.dynamic_state.get("power", {})
	if not power.is_empty():
		var pcol := Color("6de8ff") if bool(power.get("blackout", false)) else Color("ffe042")
		canvas.draw_circle(world.world_position(power.pos) + Vector2(23, -22), 3.0, pcol)


func _draw_voice_waves(canvas: Node2D) -> void:
	var voice: Dictionary = world.dynamic_state.get("voice", {})
	if voice.is_empty() or not world.dynamic_state.has("position"):
		return
	var role := str(world.dynamic_state.get("role", ""))
	var my_pos := world._player_position(role, world.dynamic_state.position)
	if world.local_talking or bool(voice.get("talking", false)):
		var vr_px := float(voice.get("range", 12.0)) * TILE
		var vcol := (
			Color(0.32, 0.94, 0.76, 0.30)
			if bool(voice.get("in_range", false))
			else Color(0.65, 0.72, 0.78, 0.20)
		)
		canvas.draw_arc(my_pos, vr_px, 0.0, TAU, 48, vcol, 2.0)
		var w1 := 18.0 + fmod(world.anim_time * 52.0, 34.0)
		var w2 := 18.0 + fmod(world.anim_time * 52.0 + 17.0, 34.0)
		var wave_col := (
			Color(1.0, 0.56, 0.28, 0.85)
			if bool(voice.get("guard_risk", false))
			else Color(0.36, 0.96, 0.78, 0.85)
		)
		canvas.draw_arc(my_pos, w1, 0.0, TAU, 22, wave_col, 2.4)
		canvas.draw_arc(
			my_pos, w2, 0.0, TAU, 22, Color(wave_col.r, wave_col.g, wave_col.b, 0.45), 1.8
		)
	if bool(voice.get("partner_talking", false)) and world.dynamic_state.has("partner"):
		var partner_role := "Smuggler" if role == "Navigator" else "Navigator"
		var p_pos := world._player_position(partner_role, world.dynamic_state.partner)
		var pw := 18.0 + fmod(world.anim_time * 52.0, 34.0)
		canvas.draw_arc(p_pos, pw, 0.0, TAU, 22, Color(0.45, 0.95, 1.0, 0.85), 2.4)


func _draw_dynamic_overlay(canvas: Node2D) -> void:
	if world.dynamic_state.is_empty():
		return
	var pit := Rect2(Vector2(39, 50) * TILE, Vector2(21, 15) * TILE)
	var dark := Color("171410")
	if int(world.dynamic_state.get("layer", 1)) == -1:
		canvas.draw_rect(Rect2(-5000, -5000, 10000, 5000 + pit.position.y), dark)
		canvas.draw_rect(Rect2(-5000, pit.end.y, 10000, 5000), dark)
		canvas.draw_rect(Rect2(-5000, pit.position.y, 5000 + pit.position.x, pit.size.y), dark)
		canvas.draw_rect(Rect2(pit.end.x, pit.position.y, 5000, pit.size.y), dark)
		_draw_lower(canvas, world.dynamic_state.foundations)
		return
	canvas.draw_rect(pit, dark)
	var local := world.world_position(world.dynamic_state.position)
	_draw_environment_fx(canvas, local)
	_draw_guards_overlay(canvas)
	_draw_acoustics(canvas, local)
	_draw_storage_and_panel(canvas, local)
	_draw_escapes_and_stations(canvas, local)
	_draw_voice_waves(canvas)


func _draw_panel_status(canvas: Node2D, center: Vector2, hud: Dictionary) -> void:
	if not hud.get("panel_repaired", true):
		var screen := center + Vector2(0, -5)
		canvas.draw_rect(Rect2(screen - Vector2(11, 6), Vector2(22, 12)), Color("842c30"))
		var bolt := PackedVector2Array(
			[
				screen + Vector2(3, -5),
				screen + Vector2(-3, 0),
				screen + Vector2(3, 0),
				screen + Vector2(-3, 5),
			]
		)
		var spark := 0.65 + 0.35 * sin(world.anim_time * 12.0)
		canvas.draw_polyline(bolt, Color(1.0, 0.8, 0.44, spark), 2.0)
	var progress := clampi(int(hud.get("panel_progress", 0)), 0, 3)
	for i in 3:
		var led := center + Vector2((i - 1) * 7.5, 9.0)
		canvas.draw_circle(led, 3.5, INK)
		canvas.draw_circle(led, 2.2, Color("65ffd0") if i < progress else Color("63717c"))
