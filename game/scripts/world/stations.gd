extends "res://scripts/world/map_part.gd"


func _update_camera_nodes(cameras: Array) -> void:
	var seen := {}
	for c_var in cameras:
		var cam: Dictionary = c_var
		var cid := str(cam.id)
		seen[cid] = true
		if not world.camera_nodes.has(cid):
			var holder := Node2D.new()
			holder.z_index = 21
			var sp := Sprite2D.new()
			sp.name = "Lens"
			sp.texture = world.assets.props["cctv_cam"]
			sp.scale = Vector2(0.75, 0.75) if str(cam.kind) == "cctv" else Vector2(0.95, 0.95)
			holder.add_child(sp)
			var clbl := Label.new()
			clbl.name = "Tag"
			world._style_tag(clbl, 10)
			clbl.z_index = 6
			clbl.size = Vector2(120.0, 16.0)
			clbl.position = Vector2(-60.0, -32.0)
			holder.add_child(clbl)
			world.add_child(holder)
			world.camera_nodes[cid] = holder
		var cnode: Node2D = world.camera_nodes[cid]
		cnode.position = world.world_position(cam.pos)
		var lens: Sprite2D = cnode.get_node("Lens")
		var dir := Vector2(float(cam.dir[0]), float(cam.dir[1]))
		lens.rotation = dir.angle()
		var powered := bool(cam.get("powered", true))
		var alert := float(cam.get("alert", 0.0))
		lens.modulate = (
			Color("556470") if not powered else (Color("ff665c") if alert > 0.2 else Color.WHITE)
		)
		var clbl: Label = cnode.get_node("Tag")
		if not powered:
			clbl.text = "OFFLINE"
			clbl.modulate = Color("6de8ff")
		elif alert > 0.2:
			clbl.text = "ALARM!"
			clbl.modulate = Color("ff4d42")
		else:
			clbl.text = "SPOTLIGHT" if str(cam.kind) == "spotlight" else "CCTV"
			clbl.modulate = Color("ffe082") if str(cam.kind) == "spotlight" else Color("ff9e96")
		cnode.show()
	for cid in world.camera_nodes:
		if not seen.has(cid):
			world.camera_nodes[cid].hide()


func _update_power_label(power: Dictionary) -> void:
	if not world.power_label:
		world.power_label = Label.new()
		world.power_label.add_theme_font_size_override("font_size", 11)
		world.power_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		world.power_label.size = Vector2(190.0, 20.0)
		world.power_label.z_index = 22
		world.add_child(world.power_label)
	world.power_label.position = world.world_position(power.pos) + Vector2(-95.0, -57.0)
	world.power_label.add_theme_color_override("font_outline_color", INK)
	world.power_label.add_theme_constant_override("outline_size", 4)
	if bool(power.get("blackout", false)):
		world.power_label.text = "BLACKOUT (%ds)" % int(ceil(float(power.get("remaining", 0.0))))
		world.power_label.modulate = Color("6de8ff")
	elif float(power.get("cooldown", 0.0)) > 0.0:
		world.power_label.text = (
			"BREAKERS RESETTING (%ds)" % int(ceil(float(power.get("cooldown", 0.0))))
		)
		world.power_label.modulate = Color("9ab2bd")
	else:
		world.power_label.text = "POWER BREAKERS [E]"
		world.power_label.modulate = Color("ffe042")
	world.power_label.show()


func _draw_workstation(c: Node2D, kind: String) -> void:
	var art := "harvest" if kind == "gardening" else kind
	var size: float = (
		{"shop": 108, "boxing": 106, "harvest": 76, "workshop": 104, "kitchen": 67}.get(art, 87)
	)
	c.draw_set_transform(Vector2(0, 6), 0, Vector2(1, 0.22))
	c.draw_circle(Vector2.ZERO, size * 0.46, Color("180f0bbb"))
	c.draw_set_transform(Vector2.ZERO)
	c.draw_texture_rect(world.assets.items[art], Rect2(-size / 2, 14 - size, size, size), false)


const SERVICE_ART := {
	"board": "note",
	"clinic": "bandage",
	"visit": "id_card",
	"bench": "water",
	"depot": "padlock",
	"permit": "id_card",
	"cabinet": "service_key",
	"linen": "inmate_uniform",
	"craft": "hammer",
	"chute": "timber_brace",
	"dump": "soil_bag",
	"locker": "flimsy_pickaxe"
}


func _update_activity_labels(activities: Array) -> void:
	var nearest := ""
	var distance := TILE * 1.65
	var here := world.world_position(world.dynamic_state.position)
	for act: Dictionary in activities:
		var d := here.distance_to(world.world_position(act.pos))
		if d <= distance:
			distance = d
			nearest = str(act.id)
	for a_var in activities:
		var act: Dictionary = a_var
		var aid := str(act.id)
		if not world.activity_labels.has(aid):
			if SERVICE_ART.has(aid):
				var at := world.world_position(act.pos) - Vector2(0, 32)
				if aid in ["permit", "depot"]:
					world._add_sprite(world.assets.props.office_desk, at, Vector2(74, 34), 10)
					world._add_sprite(
						world.assets.items[SERVICE_ART[aid]],
						at - Vector2(0, 9),
						Vector2(28, 28),
						11
					)
				elif aid == "craft":
					world._add_sprite(world.assets.props.workshop, at, Vector2(85, 65), 11)
				elif aid not in ["visit", "clinic"]:
					world._place_fixture(at, aid)
			if (
				aid
				in [
					"gardening",
					"kitchen",
					"workshop",
					"harvest",
					"mining",
					"shop",
					"tool_rack",
					"boxing"
				]
			):
				var station := _DrawLayer.new()
				station.position = world.world_position(act.pos)
				station.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				station.position.y += 34.0 if aid == "kitchen" else -42.0
				station.z_index = 11
				station.draw_cb = _draw_workstation.bind(aid)
				world.add_child(station)
			var lbl := Label.new()
			world._style_tag(lbl, 11)
			lbl.size = Vector2(180.0, 20.0)
			lbl.z_index = 21
			lbl.modulate = Color("e6d5b5")
			world.add_child(lbl)
			world.activity_labels[aid] = lbl
		var l: Label = world.activity_labels[aid]
		l.position = world.world_position(act.pos) + Vector2(-90.0, 18.0)
		l.text = "%s [E]" % str(act.name).to_upper()
		if aid in ["gardening", "kitchen", "workshop", "harvest", "mining", "shop"]:
			l.modulate = Color("ffc272")
			l.text = "$  " + l.text
		l.visible = aid == nearest


func _update_tunnel_nodes(tunnel: Dictionary) -> void:
	if not world.tunnel_entry_node:
		world.tunnel_entry_node = Node2D.new()
		world.tunnel_entry_node.z_index = 14
		var sp := Sprite2D.new()
		sp.name = "Sprite"
		sp.scale = Vector2(0.82, 0.82)
		world.tunnel_entry_node.add_child(sp)
		var lbl := Label.new()
		lbl.name = "Tag"
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.size = Vector2(140.0, 18.0)
		lbl.position = Vector2(-70.0, 22.0)
		world.tunnel_entry_node.add_child(lbl)
		world.add_child(world.tunnel_entry_node)

	if not world.tunnel_exit_node:
		world.tunnel_exit_node = Node2D.new()
		world.tunnel_exit_node.z_index = 14
		var sp2 := Sprite2D.new()
		sp2.name = "Sprite"
		sp2.scale = Vector2(0.88, 0.88)
		world.tunnel_exit_node.add_child(sp2)
		var lbl2 := Label.new()
		lbl2.name = "Tag"
		lbl2.add_theme_font_size_override("font_size", 12)
		lbl2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl2.size = Vector2(170.0, 20.0)
		lbl2.position = Vector2(-85.0, 26.0)
		world.tunnel_exit_node.add_child(lbl2)
		world.add_child(world.tunnel_exit_node)

	var is_open := bool(tunnel.get("open", false))
	var is_covered := bool(tunnel.get("covered", false))
	var stage := int(tunnel.get("stage", 0))
	var stages := int(tunnel.get("stages", 3))
	world.tunnel_entry_node.position = world.world_position(tunnel.entry)
	var esp: Sprite2D = world.tunnel_entry_node.get_node("Sprite")
	var elbl: Label = world.tunnel_entry_node.get_node("Tag")
	if is_covered:
		esp.texture = world.assets.props["rug_red"]
		esp.scale = Vector2(0.74, 0.74)
		elbl.text = "RUG COVERED [T]"
		elbl.modulate = Color("8ef0c8")
	elif is_open:
		esp.texture = world.assets.props["tunnel_open"]
		esp.scale = Vector2(0.82, 0.82)
		elbl.text = "TUNNEL OPEN [E] · [T] COVER"
		elbl.modulate = Color("6ef5b8")
	elif stage == 0:
		esp.texture = world.assets.props["tunnel_mark"]
		esp.scale = Vector2(0.82, 0.82)
		elbl.text = "0/%d" % stages
		elbl.modulate = Color("d9ceb8")
	elif stage == 1:
		esp.texture = world.assets.props["tunnel_stage1"]
		esp.scale = Vector2(0.82, 0.82)
		elbl.text = "EXPOSED (%d/%d) · [T] COVER" % [stage, stages]
		elbl.modulate = Color("f2d06b")
	else:
		esp.texture = world.assets.props["tunnel_stage2"]
		esp.scale = Vector2(0.82, 0.82)
		elbl.text = "EXPOSED (%d/%d) · [T] COVER" % [stage, stages]
		elbl.modulate = Color("ffa85c")
	world.tunnel_entry_node.show()

	world.tunnel_exit_node.position = world.world_position(tunnel.exit)
	var xsp: Sprite2D = world.tunnel_exit_node.get_node("Sprite")
	var xlbl: Label = world.tunnel_exit_node.get_node("Tag")
	var ready_list: Array = tunnel.get("ready", [])
	if is_open:
		xsp.texture = world.assets.props["tunnel_open"]
		xlbl.text = "ESCAPE EXIT (%d/2)" % ready_list.size()
		xlbl.modulate = Color("6ef5b8")
	else:
		xsp.texture = world.assets.props["tunnel_exit_closed"]
		xlbl.text = ""
	world.tunnel_exit_node.show()


func _update_boat_nodes(boat: Dictionary) -> void:
	var repaired := bool(boat.get("repaired", false))
	var delivered := bool(boat.get("timber_delivered", false))
	var slot := int(boat.get("slot", 0))
	var test_res := str(boat.get("test_result", ""))
	var boarded: Array = boat.get("boarded", [])

	if world.boat_sprite:
		world.boat_sprite.texture = (
			world.assets.props["boat_repaired"] if repaired else world.assets.props["boat"]
		)

	if not world.boat_hull_label:
		world.boat_hull_label = Label.new()
		world.boat_hull_label.add_theme_font_size_override("font_size", 12)
		world.boat_hull_label.add_theme_color_override("font_outline_color", INK)
		world.boat_hull_label.add_theme_constant_override("outline_size", 5)
		world.boat_hull_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		world.boat_hull_label.size = Vector2(220.0, 22.0)
		world.boat_hull_label.z_index = 22
		world.add_child(world.boat_hull_label)
	var hull_pos := world.world_position(boat.hull_station)
	world.boat_hull_label.position = hull_pos + Vector2(-70.0, -52.0)
	if repaired:
		world.boat_hull_label.text = "BOARD BOAT [E] (%d/2)" % boarded.size()
		world.boat_hull_label.modulate = Color("6ef5b8")
	elif delivered:
		world.boat_hull_label.text = "ALIGN PLANK [E] (Slot %s)" % (str(slot) if slot > 0 else "-")
		world.boat_hull_label.modulate = Color("ffe082")
	else:
		world.boat_hull_label.text = "DAMAGED BOAT · BRING TIMBER"
		world.boat_hull_label.modulate = Color("f0a875")
	world.boat_hull_label.show()

	if not world.boat_test_node:
		world.boat_test_node = Node2D.new()
		world.boat_test_node.z_index = 14
		var sp := Sprite2D.new()
		sp.texture = world.assets.props["dock_lever"]
		sp.scale = Vector2(0.85, 0.85)
		world.boat_test_node.add_child(sp)
		var lbl := Label.new()
		lbl.name = "Tag"
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.size = Vector2(180.0, 20.0)
		lbl.position = Vector2(-90.0, 22.0)
		world.boat_test_node.add_child(lbl)
		world.add_child(world.boat_test_node)

	world.boat_test_node.position = world.world_position(boat.test_station)
	var tlbl: Label = world.boat_test_node.get_node("Tag")
	if repaired:
		tlbl.text = "HULL TEST: OK!"
		tlbl.modulate = Color("6ef5b8")
	elif delivered:
		if test_res == "too_bow":
			tlbl.text = "TEST [E] · SHIFT STERN ->"
			tlbl.modulate = Color("ff8c5a")
		elif test_res == "too_stern":
			tlbl.text = "TEST [E] · <- SHIFT BOW"
			tlbl.modulate = Color("ff8c5a")
		else:
			tlbl.text = "DOCK TEST LEVER [E]"
			tlbl.modulate = Color("ffe082")
	else:
		tlbl.text = "TEST LEVER"
		tlbl.modulate = Color("9ab2bd")
	world.boat_test_node.show()
