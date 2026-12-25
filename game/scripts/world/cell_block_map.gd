extends "res://scripts/world/map_state.gd"

var terrain := preload("res://scripts/world/terrain.gd").new(self)
var furniture := preload("res://scripts/world/furniture.gd").new(self)
var gates_renderer := preload("res://scripts/world/doors.gd").new(self)
var lighting := preload("res://scripts/world/lighting.gd").new(self)
var characters := preload("res://scripts/world/characters.gd").new(self)
var stations := preload("res://scripts/world/stations.gd").new(self)
var vision := preload("res://scripts/world/vision.gd").new(self)
var overlay := preload("res://scripts/world/overlay.gd").new(self)
var _last_ceiling_blackout := false


func _load_map_data(data: Dictionary) -> void:
	power_pos = data.power_station.position
	flow = data.flow
	furnishings.clear()
	pier_origin = world_position(data.flow.pier)
	for part: Array in flow.fixtures:
		furnishings[Vector2i(part[0], part[1])] = part[2]
	map_version = int(data.version)
	layout = data.layout
	sectors = data.sectors
	points = data.points
	raw_doors = data.doors
	map_h = layout.size()
	map_w = 0
	for line_var in layout:
		map_w = maxi(map_w, str(line_var).length())
	floor_sectors.clear()
	for sector_var in sectors:
		var sector_name: String = str(sector_var)
		var tiles_str: String = str(sectors[sector_name].tiles)
		for i in tiles_str.length():
			floor_sectors[tiles_str[i]] = sector_name
	door_defs.clear()
	door_nodes.clear()
	inmate_grilles.clear()
	door_cells.clear()
	sight_grid.resize((map_w + 2) * (map_h + 2))
	sight_grid.fill(1)
	for mark_var in data.doors:
		var definition: Dictionary = data.doors[mark_var]
		var did := str(definition.id)
		door_defs[did] = definition
		door_nodes[did] = []
		door_cells[did] = []


func _setup_materials() -> void:
	assets.build_all()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	ray_light_mat = ShaderMaterial.new()
	ray_light_mat.shader = RayLightShader
	ray_light_mat.set_shader_parameter("intensity", 0.78)
	dynamic_light_mat = ShaderMaterial.new()
	dynamic_light_mat.shader = RayLightShader
	dynamic_light_mat.set_shader_parameter("intensity", 0.44)
	world_tint = CanvasModulate.new()
	world_tint.color = Color("e1d3c4")
	add_child(world_tint)
	ocean_backdrop = ColorRect.new()
	ocean_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ocean_backdrop.position = Vector2(-14.0 * TILE, -14.0 * TILE)
	ocean_backdrop.size = Vector2(float(map_w + 28) * TILE, float(map_h + 28) * TILE)
	ocean_backdrop.z_index = 1
	ocean_mat = ShaderMaterial.new()
	ocean_mat.shader = WaterShader
	ocean_mat.set_shader_parameter("deep_color", Color("192329"))
	ocean_mat.set_shader_parameter("shallow_color", Color("303e3e"))
	ocean_backdrop.material = ocean_mat
	add_child(ocean_backdrop)


func _add_draw_layer(z_val: int, cb: Callable, mat: Material = null) -> _DrawLayer:
	var layer := _DrawLayer.new()
	layer.z_index = z_val
	layer.draw_cb = cb
	if mat:
		layer.material = mat
	add_child(layer)
	return layer


func _build_layers(doors_data: Dictionary) -> void:
	floor_layer = _add_draw_layer(2, terrain._draw_floors_and_exterior)
	terrain.add_chunks(floor_layer, terrain._draw_tiles)
	static_shadow_layer = _add_draw_layer(7, lighting._draw_static_shadows)
	shadow_layer = _add_draw_layer(8, lighting._draw_character_shadows)
	terrain._build_floor_stencils()
	entities_layer = Node2D.new()
	entities_layer.z_index = 20
	entities_layer.y_sort_enabled = true
	add_child(entities_layer)
	terrain._build_exterior_props()
	furniture._build_layout_props(doors_data, gates_renderer)
	furniture._build_room_decor()
	wall_layer = _DrawLayer.new()
	wall_layer.z_index = 15
	terrain.add_chunks(wall_layer, terrain._draw_wall_chunk)
	add_child(wall_layer)
	cone_layer = _add_draw_layer(14, vision._draw_vision, unshaded)
	ray_light_layer = _add_draw_layer(6, lighting._draw_raytraced_lights, ray_light_mat)
	dynamic_light_layer = _add_draw_layer(9, lighting._draw_dynamic_ray_lights, dynamic_light_mat)
	overlay_layer = _add_draw_layer(26, overlay._draw_dynamic_overlay, unshaded)
	speech_layer = Node2D.new()
	speech_layer.z_index = 28
	speech_layer.material = unshaded
	add_child(speech_layer)
	furniture._build_points()
	lighting._build_ceiling_lights()


func build() -> bool:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	if (
		not data is Dictionary
		or not data.get("layout") is Array
		or not data.has("version")
		or not data.get("sectors") is Dictionary
		or not data.get("doors") is Dictionary
		or not data.get("points") is Dictionary
		or not data.get("flow") is Dictionary
		or not data.flow.get("fixtures") is Array
		or not data.flow.get("signs") is Array
		or not data.flow.get("lights") is Array
		or not data.get("boat") is Dictionary
	):
		push_error("Cell Block map is missing or incompatible.")
		return false
	_load_map_data(data)
	_setup_materials()
	_build_layers(data.doors)
	floor_layer.queue_redraw()
	static_shadow_layer.queue_redraw()
	shadow_layer.queue_redraw()
	wall_layer.queue_redraw()
	lighting._rebuild_light_polygons()
	ray_light_layer.queue_redraw()
	return true


func _update_mood_and_ocean(delta: float) -> void:
	if world_tint:
		var target_col := Color("e1d3c4")
		var target_sv := Vector2(10.0, 12.0)
		var target_sa := 0.28
		if blackout_active:
			target_col = Color("615c59")
			target_sv = Vector2(-6.0, 14.0)
			target_sa = 0.36
		elif int(dynamic_state.get("layer", 1)) == -1:
			target_col = Color("987759")
		elif target_phase in ["roll_call", "free_time"]:
			target_sv = Vector2(26, 6)
			target_col = Color("f3d9b8")
		elif target_phase == "recreation":
			target_sv = Vector2(-32, 16)
			target_sa = 0.42
			target_col = Color("cf9868")
		elif target_phase in ["meal_time", "meal_call"]:
			target_col = Color("edc8a2")
			target_sv = Vector2(14.0, 9.0)
			target_sa = 0.30
		elif target_phase in ["night_call", "lockdown"]:
			target_col = Color("818fb3") if target_phase == "lockdown" else Color("ca9477")
			target_sv = Vector2(-9.0, 13.0)
			target_sa = 0.32
		var lerp_rate := clampf(delta * (4.0 if blackout_active else 2.2), 0.0, 1.0)
		world_tint.color = world_tint.color.lerp(target_col, lerp_rate)
		shadow_vec = shadow_vec.lerp(target_sv, lerp_rate)
		shadow_alpha = lerpf(shadow_alpha, target_sa, lerp_rate)
	if ocean_mat:
		if blackout_active:
			ocean_mat.set_shader_parameter("shimmer_strength", 0.12)
		elif target_phase in ["meal_time", "meal_call"]:
			ocean_mat.set_shader_parameter("glint_color", Color("ffd494"))
			ocean_mat.set_shader_parameter("shimmer_strength", 0.34)
		elif target_phase in ["night_call", "lockdown"]:
			ocean_mat.set_shader_parameter("glint_color", Color("8fb8e8"))
			ocean_mat.set_shader_parameter("shimmer_strength", 0.20)
		else:
			ocean_mat.set_shader_parameter("glint_color", Color("a4b7b3"))
			ocean_mat.set_shader_parameter("shimmer_strength", 0.28)


func _process(delta: float) -> void:
	anim_time += delta
	_update_mood_and_ocean(delta)
	for guard_var in guard_nodes.values():
		var gnode: Node2D = guard_var
		if gnode.visible and gnode.has_meta("target_pos"):
			characters.animate_character(
				gnode,
				gnode.get_meta("target_pos"),
				delta,
				false,
				false,
				gnode.get_meta("target_dir", Vector2(0.0, 1.0))
			)
	for nid in npc_nodes:
		var nnode: Node2D = npc_nodes[nid]
		if nnode.visible and nnode.has_meta("target_pos"):
			characters.animate_character(
				nnode,
				nnode.get_meta("target_pos"),
				delta,
				false,
				false,
				nnode.get_meta("target_dir", Vector2(0.0, 1.0))
			)
			if speech_bubbles.has(nid):
				characters._position_speech(speech_bubbles[nid], nnode.position, delta)
	if (
		light_cache_dirty
		or last_light_phase != target_phase
		or last_light_blackout != blackout_active
		or blackout_active
	):
		if light_cache_dirty:
			lighting._rebuild_light_polygons()
		last_light_phase = target_phase
		last_light_blackout = blackout_active
		if ray_light_layer:
			ray_light_layer.queue_redraw()
	if not dynamic_state.is_empty():
		if shadow_layer:
			shadow_layer.queue_redraw()
		if dynamic_light_layer:
			dynamic_light_layer.queue_redraw()
		if overlay_layer:
			cone_layer.queue_redraw()
			overlay_layer.queue_redraw()
	for item_var in item_nodes.values():
		var inode: Node2D = item_var
		if inode.visible and inode.has_meta("base_y"):
			inode.position.y = (
				float(inode.get_meta("base_y"))
				+ sin(anim_time * 3.6 + inode.position.x * 0.04) * 2.5
			)


func _hide_dynamic_nodes() -> void:
	for group in [
		speech_bubbles,
		guard_nodes,
		npc_nodes,
		item_nodes,
		distractor_nodes,
		activity_labels,
		camera_nodes
	]:
		for node in group.values():
			node.hide()
	for optional in [
		power_label, tunnel_entry_node, tunnel_exit_node, boat_hull_label, boat_test_node
	]:
		if optional:
			optional.hide()
	blackout_active = false
	_last_ceiling_blackout = false
	for cl in ceiling_lights:
		cl.visible = true
		cl.get_parent().self_modulate = Color.WHITE


func _apply_guard_labels(gnode: Node2D, state: String, radioing: bool) -> void:
	var alert_lbl: Label = gnode.get_node("Alert")
	var tag_lbl: Label = gnode.get_node("Tag")
	if radioing:
		alert_lbl.text = "RADIO!"
		alert_lbl.modulate = Color("5ef0ff")
		tag_lbl.text = "Calling..."
		tag_lbl.modulate = Color("5ef0ff")
	elif state == "escort":
		alert_lbl.text = ""
		tag_lbl.text = "Escort"
		tag_lbl.modulate = Color("ffc272")
	elif state == "curious":
		alert_lbl.text = "?"
		alert_lbl.modulate = Color("ffcf4d")
		tag_lbl.text = "Curious"
		tag_lbl.modulate = Color("ffcf4d")
	elif state == "investigating":
		alert_lbl.text = "!"
		alert_lbl.modulate = Color("ff7847")
		tag_lbl.text = "Alert!"
		tag_lbl.modulate = Color("ff7847")
	elif state == "frisking":
		alert_lbl.text = "FRISK!"
		alert_lbl.modulate = Color("ff4d4d")
		tag_lbl.text = "Frisking"
		tag_lbl.modulate = Color("ff4d4d")
	else:
		alert_lbl.text = ""
		tag_lbl.text = "Patrol"
		tag_lbl.modulate = Color("c9d8e0")


func _update_guards(guards: Dictionary) -> void:
	for id_var in guard_nodes:
		var gid := str(id_var)
		if not guards.has(gid):
			(guard_nodes[gid] as Node2D).hide()
	for id_var in guards:
		var gid := str(id_var)
		var g: Dictionary = guards[gid]
		if not guard_nodes.has(gid):
			var created_g := characters.make_character("Guard")
			var alert := Label.new()
			alert.name = "Alert"
			_style_tag(alert, 18)
			alert.size = Vector2(90.0, 28.0)
			alert.position = Vector2(-45.0, -93.0)
			alert.z_index = 7
			created_g.add_child(alert)
			guard_nodes[gid] = created_g
		var gnode: Node2D = guard_nodes[gid]
		var gpos := world_position(g.pos)
		if not gnode.visible:
			gnode.position = gpos
		gnode.set_meta("target_pos", gpos)
		gnode.set_meta("target_dir", Vector2(float(g.dir[0]), float(g.dir[1])))
		var radioing := bool(g.get("radioing", false))
		gnode.set_meta("radioing", radioing)
		gnode.set_meta("flashlight", bool(g.get("flashlight", false)))
		_apply_guard_labels(gnode, str(g.get("state", "patrol")), radioing)
		gnode.show()


func _update_world_items(world_items: Array, player_pos: Vector2) -> void:
	var seen_items := {}
	for item_var in world_items:
		var item: Dictionary = item_var
		var iid := str(item.id)
		seen_items[iid] = true
		if not item_nodes.has(iid):
			var holder := Node2D.new()
			holder.z_index = 19
			var cat := str(item.get("category", "discreet"))
			var marker := _DrawLayer.new()
			marker.draw_cb = func(c: Node2D) -> void:
				c.draw_circle(Vector2.ZERO, 15.0, Color("241b16cb"), true, -1.0, true)
				c.draw_arc(Vector2.ZERO, 14.0, 0.0, TAU, 30, Color("d0ab71"), 1.3, true)
			holder.add_child(marker)
			var sp := Sprite2D.new()
			sp.texture = assets.items.get(
				item.get("item_id", iid), assets.items.get(cat, assets.items["discreet"])
			)
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			sp.scale = Vector2.ONE * (37.0 / maxf(sp.texture.get_width(), sp.texture.get_height()))
			holder.add_child(sp)
			var ilbl := Label.new()
			ilbl.name = "Caption"
			ilbl.text = str(item.get("name", iid))
			_style_tag(ilbl, 11)
			ilbl.modulate = (
				Color("8ef0c8")
				if cat == "concealable"
				else (Color("ffe082") if cat == "discreet" else Color("ff9e6b"))
			)
			ilbl.size = Vector2(120.0, 18.0)
			ilbl.position = Vector2(-60.0, 18.0)
			holder.add_child(ilbl)
			add_child(holder)
			item_nodes[iid] = holder
		var inode: Node2D = item_nodes[iid]
		var ipos := world_position(item.pos)
		inode.position = ipos
		inode.get_node("Caption").visible = ipos.distance_to(player_pos) < TILE * 1.7
		inode.set_meta("base_y", ipos.y)
		inode.show()
	for id_var in item_nodes:
		var iid := str(id_var)
		if not seen_items.has(iid):
			(item_nodes[iid] as Node2D).hide()


func _update_distractors(distractors: Array, player_pos: Vector2) -> void:
	for dist_var in distractors:
		var dist: Dictionary = dist_var
		var did := str(dist.id)
		if not distractor_nodes.has(did):
			var dholder := Node2D.new()
			dholder.z_index = 13
			var sp := Sprite2D.new()
			sp.name = "Icon"
			sp.texture = assets.props.get(did, assets.items["distractor"])
			sp.scale = Vector2(0.92, 0.92)
			dholder.add_child(sp)
			var dlbl := Label.new()
			dlbl.name = "Caption"
			dlbl.text = str(dist.get("name", did))
			dlbl.add_theme_font_size_override("font_size", 11)
			dlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			dlbl.modulate = Color("ffd97d")
			dlbl.size = Vector2(130.0, 18.0)
			dlbl.position = Vector2(-65.0, 20.0)
			dholder.add_child(dlbl)
			add_child(dholder)
			distractor_nodes[did] = dholder
		var dnode: Node2D = distractor_nodes[did]
		dnode.position = world_position(dist.pos)
		dnode.get_node("Caption").visible = dnode.position.distance_to(player_pos) < TILE * 1.7
		var dicon: Sprite2D = dnode.get_node("Icon")
		dicon.modulate = (
			Color("ffe082")
			if bool(dist.get("active", false))
			else (Color.WHITE if float(dist.get("cooldown", 0.0)) <= 0.0 else Color("8a9aa3"))
		)
		dnode.show()


func update_dynamic(next: Dictionary) -> void:
	dynamic_state = next
	for grille in inmate_grilles:
		grille.visible = not next.get("doors_override", false)
	if next.is_empty():
		_hide_dynamic_nodes()
		if overlay_layer:
			cone_layer.queue_redraw()
			overlay_layer.queue_redraw()
		return
	target_phase = str(next.get("routine", {}).get("phase", "free_time"))
	var power: Dictionary = next.get("power", {})
	blackout_active = bool(power.get("blackout", false))
	if blackout_active != _last_ceiling_blackout:
		_last_ceiling_blackout = blackout_active
		for cl in ceiling_lights:
			cl.visible = not blackout_active
			cl.get_parent().self_modulate = Color("695b4e") if blackout_active else Color.WHITE
	var player_pos := world_position(next.position)
	_update_guards(next.get("guards", {}))
	_update_world_items(next.get("items", []), player_pos)
	_update_distractors(next.get("distractors", []), player_pos)
	if next.has("tunnel"):
		stations._update_tunnel_nodes(next["tunnel"])
	if next.has("boat"):
		stations._update_boat_nodes(next["boat"])
	characters._update_npc_nodes(next.get("npcs", []))
	if next.has("activities"):
		stations._update_activity_labels(next["activities"])
	stations._update_camera_nodes(next.get("cameras", []))
	if not power.is_empty():
		stations._update_power_label(power)
