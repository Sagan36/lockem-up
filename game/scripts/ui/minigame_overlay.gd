extends PanelContainer

# Modular non-blocking real-time minigame overlay (bottom-center).
# Renders lockpicking (pin-pressure tumbler) and boat hull alignment,
# while keeping the prison visible so players can spot approaching guards.

const Steel := preload("res://scripts/ui/industrial_ui.gd")
const INK := Steel.INK
const Minigame3D := preload("res://scripts/ui/minigame_3d.gd")

const Art := preload("res://scripts/world/inmate_art.gd")
var actor := "Navigator"
var icons := {}
var title_label: Label
var viewport_box: SubViewportContainer
var viewport_3d: SubViewport
var scene_3d: Node3D
var feedback_label: Label
var hint_label: Label
var canvas: Control
var state := {}
var anim_t := 0.0


class _MinigameCanvas extends Control:
	var owner_panel: PanelContainer

	func _draw() -> void:
		if owner_panel:
			owner_panel._draw_minigame(self)


func _ready() -> void:
	var style := Steel.panel(Color("24211ef6"), Steel.EDGE, 14)
	theme = Steel.button_theme()
	add_theme_stylebox_override("panel", style)
	custom_minimum_size = Vector2(460.0, 210.0)
	position = Vector2(410.0, 368.0)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 16)
	title_label.modulate = Steel.AMBER
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title_label)

	# Embedded 2.5D 3D SubViewport for Pool, Gym Bench Press & Cafeteria Tray!
	viewport_box = SubViewportContainer.new()
	viewport_box.custom_minimum_size = Vector2(430.0, 172.0)
	viewport_box.stretch = true
	viewport_3d = SubViewport.new()
	viewport_3d.own_world_3d = true
	viewport_3d.msaa_3d = Viewport.MSAA_4X
	viewport_3d.size = Vector2i(430, 172)
	viewport_3d.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	scene_3d = Minigame3D.new()
	viewport_3d.add_child(scene_3d)
	viewport_box.add_child(viewport_3d)
	viewport_box.hide()
	vbox.add_child(viewport_box)

	canvas = _MinigameCanvas.new()
	canvas.owner_panel = self
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	canvas.custom_minimum_size = Vector2(430.0, 114.0)
	vbox.add_child(canvas)

	feedback_label = Label.new()
	feedback_label.add_theme_font_size_override("font_size", 14)
	feedback_label.modulate = Color("ffe082")
	feedback_label.custom_minimum_size.x = 430
	feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(feedback_label)

	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 12)
	hint_label.modulate = Steel.DIM
	hint_label.custom_minimum_size.x = 430
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(hint_label)

	hide()


func _process(delta: float) -> void:
	if visible:
		anim_t += delta
		canvas.queue_redraw()


func apply_state(next: Dictionary) -> void:
	state = next
	if state.is_empty():
		viewport_box.hide()
		hide()
		return
	var kind := str(state.get("kind", ""))
	if kind != "pool" or state.get("stage") != "aim":
		pull_start = Vector2.INF
	var is_3d := kind in ["gym", "cafeteria", "power_sabotage"]
	viewport_box.visible = is_3d
	if is_3d:
		canvas.custom_minimum_size = Vector2(430.0, 48.0)
		position = Vector2(410, 148)
		scene_3d.apply_state(state)
	else:
		canvas.custom_minimum_size = Vector2(430, 182 if kind in ["choice", "lockpick", "shop"] else 114)
		position = Vector2(410, 238)
		if kind in ["boxing","library"]:
			canvas.custom_minimum_size = Vector2(430,238)
			position.y = 150
		if kind in ["job", "pool"]:
			canvas.custom_minimum_size = Vector2(556, 276)
			position.y = 126
	title_label.text = str(state.get("title", "MINIGAME"))
	if kind == "pool":
		title_label.text = "SINUCA    /    %d de 2    ·    %d tacadas    ·    $%d" % [state.score, 4 - int(state.shots), state.bet]
		if not state.get("duel",false) and not state.shots:
			title_label.text += "    /    2 MILO   3 EDDIE"
		if state.get("duel",false):
			title_label.text = "SINUCA    /    TU  %d    ·    %s  %d      /      %s" % [state.score,str(state.opponent).to_upper(),state.rival,"RIVAL" if state.cpu else "TUA VEZ"]
	elif kind == "lockpick":
		title_label.text += "    %d / %d" % [int(state.pin) + 1, int(state.pins)]
	feedback_label.text = str(state.get("feedback", ""))
	hint_label.text = str(state.get("hint", ""))
	reset_size()
	reset_size.call_deferred()
	position.x = (1280.0 - size.x) * 0.5
	show()
	canvas.queue_redraw()


func _draw_minigame(c: Control) -> void:
	var kind := str(state.get("kind", ""))
	if kind == "choice":
		if state.get("station_id") == "clue":
			for i in state.solved.size():
				var p := Vector2(12+i*138,102)
				c.draw_rect(Rect2(p,Vector2(130,65)),Color("294856"))
				_plan_piece(c,p,int(state.solved[i]))
		if state.get("station_id") == "material":
			var repair: Dictionary = state.repair
			var icon: Texture2D = icons.get(repair.get("id",""),icons.get("duct_tape"))
			if icon:
				c.draw_texture_rect(icon,Rect2(12,101,63,63),false)
			var line := "Sem ferramentas danificadas"
			if not repair.is_empty():
				line = "%s   %d%%  →  %d%%" % [repair.name,repair.before*100,repair.after*100]
				c.draw_rect(Rect2(88,136,310,6), Steel.METAL)
				c.draw_rect(Rect2(88,136,310*repair.after,6), Color("79cea1"))
				c.draw_rect(Rect2(88,136,310*repair.before,6), Steel.AMBER)
			_work_text(c,Vector2(80,125),330,line,17,Steel.PALE)
			_work_text(c,Vector2(80,167),330,("Fita disponível" if state.tape else "Sem fita") + "    /    $%d" % state.cash,15,Steel.AMBER)
		for i in state.options.size():
			var box := Rect2(4, i * 44 + 2, c.size.x - 8, 38)
			var hover := box.has_point(c.get_local_mouse_position())
			c.draw_colored_polygon(Steel.chamfer(box, 6), Steel.METAL if hover else Color("42372b"))
			c.draw_colored_polygon(Steel.chamfer(Rect2(box.position,Vector2(36,38)),6),Steel.AMBER)
			_work_text(c,box.position + Vector2(0,25),36,str(i+1),17,INK)
			c.draw_string(Steel.display_font(), box.position + Vector2(50, 25), state.options[i], HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 54, 15, Steel.PALE)
	elif kind == "lockpick":
		_draw_lockpick(c)
	elif kind == "shop":
		_draw_shop(c)
	elif kind == "job":
		_draw_work(c)
	elif kind == "boat_pressure":
		c.draw_rect(Rect2(15,23,400,34), Steel.INTERIOR)
		c.draw_rect(Rect2(183,23,136,34), Color("34735b"))
		c.draw_rect(Rect2(391,23,24,34), Color("9b3824"))
		for i in 21:
			c.draw_rect(Rect2(15+i*20,23,1,12 if i%5==0 else 6), Steel.PALE)
		c.draw_rect(Rect2(12+400*float(state.pressure),17,6,46), Steel.AMBER)
		c.draw_rect(Rect2(15,74,400,9), Steel.METAL)
		c.draw_rect(Rect2(15,74,400*float(state.seal),9), Color("86e1ae"))
		_work_text(c,Vector2(15,105),400,"VEDAÇÃO   %d%%" % roundi(state.seal*100),16,Steel.PALE)
	elif kind == "boat_hull":
		_draw_boat_hull(c)
	elif kind in ["gym", "boxing"]:
		_draw_gym_meter(c)
	elif kind == "pool":
		_draw_pool_meter(c)
	elif kind == "cafeteria":
		_draw_cafeteria_bar(c)
	elif kind == "library":
		_draw_library_bar(c)
	elif kind == "power_sabotage":
		_draw_power_bar(c)


func _draw_lockpick(c: Control) -> void:
	var pins := int(state.get("pins", 3))
	var active_pin := int(state.get("pin", 0))
	var targets: Array = state.get("targets", [0.5, 0.5, 0.5])
	var height := float(state.get("height", 0.0))
	var sweet := bool(state.get("sweet", false))
	var pushing := bool(state.get("pushing", false))

	var housing := Rect2(6, 5, c.size.x - 12, c.size.y - 10)
	c.draw_colored_polygon(Steel.chamfer(housing, 12), Steel.METAL)
	c.draw_colored_polygon(Steel.chamfer(housing.grow(-4), 10), Color("30261e"))
	Steel.weather_bevel(c, housing, 12)
	for x in [22, c.size.x - 22]:
		for y in [20, c.size.y - 20]:
			Steel.rivet(c, Vector2(x, y), 3)
	if pins <= 3 and icons.has("padlock"):
		c.draw_texture_rect(icons.padlock, Rect2(26, 51, 56, 56), false)
		c.draw_texture_rect(icons.get(state.get("tool",""),icons.keyring), Rect2(c.size.x - 82, 51, 56, 56), false)
	var spacing := minf(94.0, (housing.size.x - 68) / pins)
	var travel := c.size.y - 70
	var tolerance := float(state.get("tolerance", 0.11))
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
		c.draw_rect(Rect2(x - 22, zone - tolerance * travel, 44, tolerance * travel * 2), Color("428363"))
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
					var f := fmod(anim_t*3+k*.2,1.)
					var spark := tip + Vector2.from_angle(k*2.7)*16*f
					c.draw_line(spark,spark+Vector2(2,3),Color(metal,1.-f),2)
			c.draw_circle(base,5,Steel.EDGE)
			c.draw_line(base, base + Vector2(43, 0), Steel.AMBER if pushing else Steel.DIM, 6)


func shop_slot() -> int:
	if not visible:
		return -1
	if state.get("kind") == "library" and not state.preview:
		for i in 3:
			if Rect2(12+i*138,104,130,120).has_point(canvas.get_local_mouse_position()):
				return i
	if state.get("kind") == "boxing":
		for i in 3:
			if Rect2(10+i*139,154,132,52).has_point(canvas.get_local_mouse_position()):
				return i
	if state.get("kind") == "choice":
		for i in state.options.size():
			if Rect2(4, i * 44 + 2, canvas.size.x - 8, 38).has_point(canvas.get_local_mouse_position()):
				return i
	if state.get("kind") == "boxing":
		for i in 3:
			if Rect2(10 + i * 139, 154, 132, 52).has_point(canvas.get_local_mouse_position()):
				return i
	if state.get("kind") != "shop":
		return -1
	var point := canvas.get_local_mouse_position()
	for i in state.stock.size():
		if Rect2(3 + 107 * i, 6, 102, 174).has_point(point):
			return i
	return -1


func _draw_shop(c: Control) -> void:
	var font := Steel.display_font()
	for i in state.stock.size():
		var entry: Dictionary = state.stock[i]
		var x: float = 3.0 + i * 107
		var rect := Rect2(x, 6, 102, 174)
		c.draw_colored_polygon(Steel.chamfer(rect, 8), Steel.AMBER if i == shop_slot() else Steel.METAL)
		c.draw_colored_polygon(Steel.chamfer(rect.grow(-2), 7), Steel.INTERIOR)
		c.draw_string(font, Vector2(x + 9, 26), "[%d]" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, 42, 14, Steel.DIM)
		if icons.has(entry.item_id):
			c.draw_texture_rect(icons[entry.item_id], Rect2(x + 21, 28, 60, 60), false)
		c.draw_string(font, Vector2(x, 107), entry.name, HORIZONTAL_ALIGNMENT_CENTER, 102, 12, Steel.PALE)
		c.draw_string(font, Vector2(x, 134), "$%d" % entry.price, HORIZONTAL_ALIGNMENT_CENTER, 102, 19, Steel.AMBER)
		var status := "CHEIO" if entry.full else ("FALTA $%d" % -entry.after if entry.after < 0 else "SOBRA $%d" % entry.after)
		_work_text(c, Vector2(x, 152), 102, status, 12, Steel.PALE)
		var risk := "REVISTA" if entry.risk else "LIVRE"
		_work_text(c, Vector2(x, 169), 102, risk + (" · %d" % entry.wear if entry.wear else ""), 11, Steel.AMBER if entry.risk else Steel.DIM)


func _work_text(c: Control, pos: Vector2, width: float, text: String, size: int, color: Color) -> void:
	c.draw_string(Steel.display_font(), pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)


func _draw_work(c: Control) -> void:
	var pulse := float(state.cooldown) / 0.32
	var accent := Color("87d7b0") if state.result == "hit" else Color("ff7755")
	var edge := Steel.METAL.lerp(accent, pulse)
	var plate := Rect2(0, 0, 556, 276)
	c.draw_colored_polygon(Steel.chamfer(plate, 14), edge)
	c.draw_colored_polygon(Steel.chamfer(plate.grow(-2), 13), Color("171715"))
	for x in [15, 541]:
		for y in [15, 261]:
			c.draw_circle(Vector2(x, y), 5, Steel.METAL)
			c.draw_line(Vector2(x - 2, y + 2), Vector2(x + 2, y - 2), INK, 2)
	c.draw_line(Vector2(289, 20), Vector2(289, 256), Color("514739"), 2)
	var station := str(state.station)
	var captions := {"mining": "PEDREIRA", "kitchen": "DOSE · %d ml" % roundi(500 * state.center),
		"workshop": "PRENSA · CALOR %d%%" % roundi(100 * state.heat),
		"harvest": "CANTEIRO %d · VÁLVULA %d" % [1 + state.bed, 1 + state.valve], "gardening": "CAUDAL"}
	if station == "workshop":
		c.draw_rect(Rect2(318, 192, 204 * state.heat, 6), Color("ff7646"))
	if state.assist:
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color.WHITE, false, 3)
	_work_text(c, Vector2(300, 36), 240, captions[station], 15, Steel.DIM)
	_work_text(c, Vector2(300, 82), 240, "%02d  /  03" % state.step, 37, Steel.PALE)
	for i in 3:
		var r := Rect2(317 + i * 70, 99, 64, 8)
		c.draw_rect(r, Steel.AMBER if i < state.step else Color("493f33"))
		if i == state.step:
			c.draw_rect(Rect2(r.position, Vector2(64 * state.progress, 8)), Color("87d7b0"))
	_work_text(c, Vector2(302, 142), 236, "+$%d     /     -%d ENERGIA" % [state.pay, state.cost], 17, Steel.AMBER)
	_work_text(c, Vector2(302, 171), 236, "QUOTA   %d/%d      BONUS   $%d" % [state.done, state.quota, state.bonus], 14, Steel.DIM)
	c.draw_line(Vector2(318, 193), Vector2(522, 193), Steel.METAL)
	_work_text(c, Vector2(314, 233), 107, "FALHAS", 14, Steel.DIM)
	for i in 3:
		c.draw_circle(Vector2(453 + i * 27, 228), 8, Color("f36545") if i < state.misses else Steel.METAL)
	if state.mode == "strike":
		_draw_strike(c, pulse, accent)
	else:
		_draw_regulator(c)


func _draw_strike(c: Control, pulse: float, accent: Color) -> void:
	var center := Vector2(145, 138)
	var needle := TAU * float(state.cursor) - PI / 2
	var seam := TAU * float(state.center) - PI / 2
	var half_span := PI * float(state.width)
	c.draw_circle(center, 121, Steel.METAL, true, -1, true)
	c.draw_circle(center, 118, Color("2c2b25"), true, -1, true)
	c.draw_circle(center, 92, Color("121312"), true, -1, true)
	for i in 60:
		var radial := Vector2.from_angle(i * TAU / 60)
		c.draw_line(center + radial * 95, center + radial * (114 if i % 5 == 0 else 104),
			Steel.DIM if i % 5 == 0 else Steel.METAL, 2, true)
	c.draw_arc(center, 104, seam - half_span, seam + half_span, 48, Color("ce742e"), 22, true)
	c.draw_arc(center, 116, seam - half_span, seam + half_span, 48, Color("ffcf71"), 4, true)
	c.draw_arc(center, 104, seam - 0.022, seam + 0.022, 6, Steel.PALE, 22, true)
	c.draw_arc(center, 85, 0, TAU, 96, Steel.METAL.lerp(accent, pulse), 2, true)
	var hit := absf(angle_difference(needle, seam)) <= half_span
	var direction := Vector2.from_angle(needle)
	var light := Color("adffca") if hit else Color("fff0d6")
	c.draw_line(center + direction * 73, center + direction * 124, INK, 9, true)
	c.draw_line(center + direction * 73, center + direction * 124, light, 4, true)
	var swing := roundi(11*sin(clampf(1.-pulse,0,1)*PI)) if pulse > 0 else 0
	for i in 4:
		c.draw_circle(Vector2(178+i*8,152+abs(i-2)*5),12-i,Color("655544"))
	c.draw_texture_rect(Art.action_pose(actor,"mining",swing,0),Rect2(92,59,96,126),false)
	for i in 12:
		var f := 1.-pulse
		var spark := Vector2(187,143) + Vector2(cos(i*2.4)*43*f,75*f*f-(45+i*4)*f)
		c.draw_circle(spark,3*pulse,Color("c39362") if i%2 else accent)
		c.draw_line(spark, spark+Vector2(4,-4),Color(accent,pulse),2)
	var label := "STRIKE" if hit else ("CLOCKWISE" if state.speed > 0 else "REVERSE")
	if pulse > 0:
		label = str(state.result).to_upper()
		light = accent
	_work_text(c, Vector2(75, 193), 140, label, 16, light)


func _draw_regulator(c: Control) -> void:
	var fluid: bool = state.mode == "balance"
	var tint := Color("87d7b0") if fluid else Steel.AMBER
	if fluid:
		var beds := 2 if state.station == "harvest" else 1
		for i in beds:
			var x := 63 + i * 80 if beds == 2 else 103
			var chosen := i == int(state.valve)
			c.draw_rect(Rect2(x-36,73,72,87), Color("272d24"))
			c.draw_rect(Rect2(x-36,73,72,87),Steel.AMBER if i == state.bed else Steel.METAL,false,2)
			c.draw_texture_rect(icons.harvest, Rect2(x-34,94,68,68),false)
			if beds == 2:
				_work_text(c,Vector2(x-30,91),60,"[%d]" % (i+1),14,Steel.PALE)
			c.draw_line(Vector2(x,26),Vector2(x,43),Steel.METAL,10)
			c.draw_line(Vector2(x-10,32),Vector2(x+10,32),Steel.AMBER if chosen else Steel.DIM,4)
			c.draw_line(Vector2(x,26),Vector2(x,15),Steel.METAL,8)
			c.draw_line(Vector2(20,15),Vector2(x,15),Steel.METAL,8)
			if chosen:
				c.draw_line(Vector2(20,15),Vector2(x,15),Color("70b7d2"),3)
				c.draw_rect(Rect2(x-34,157-60*state.progress,68,60*state.progress),Color("77cedf65"))
				for j in 9:
					var f := fmod(anim_t*1.6+j*.11,1.)
					c.draw_circle(Vector2(x+sin(j*3.1)*f*22,44+f*f*79),1.2+state.cursor*2,Color("7edcea"))
	else:
		var level := float(state.cursor)
		var stage := "kitchen" if state.station == "kitchen" else "workshop"
		var area := Rect2(54,16,96,126) if stage == "kitchen" else Rect2(67,5,72,94)
		c.draw_texture_rect(Art.action_pose(actor,stage,roundi(level*11),0),area,false)
		if stage == "kitchen":
			c.draw_colored_polygon(PackedVector2Array([Vector2(38,128),Vector2(166,128),Vector2(149,162),Vector2(55,162)]),Steel.METAL)
			var ingredient := int(state.step)
			c.draw_rect(Rect2(54,154-level*22,96,level*22+2),Color(["bf7527","608340","a54e2b"][ingredient]))
			_work_text(c,Vector2(25,255),156,["CALDO","LEGUMES","GUISADO"][ingredient],16,Steel.AMBER)
			for k in 9:
				var f := fmod(anim_t*.95+k*.17,1.)
				c.draw_circle(Vector2(62+k*10+sin(7*f)*5,137-f*45),3+f*6,Color(1.,.92,.8,(1.-f)*level*.42))
			_work_text(c,Vector2(43,149),120,"%d ml" % roundi(level*500),15,Steel.PALE)
		else:
			c.draw_rect(Rect2(42,149,120,13),Steel.METAL)
			c.draw_rect(Rect2(56,138,92,10),Steel.EDGE.lerp(Color("ff4e28"),state.heat))
			c.draw_rect(Rect2(49,92+level*35,105,14),Steel.METAL)
			for j in 7:
				c.draw_line(Vector2(51+j*14,105+level*35),Vector2(59+j*14,93+level*35),Steel.AMBER,5)
	_work_text(c, Vector2(28, 198), 150, "%d%%" % roundi(100 * state.cursor), 27, Steel.PALE)
	_work_text(c, Vector2(28, 223), 150, "ESTABILIZAR" if fluid else "LARGAR", 14, tint)
	var bar := Rect2(193, 31, 44, 214)
	c.draw_rect(bar.grow(4), Steel.METAL)
	c.draw_rect(bar, Color("101414"))
	var y := bar.end.y - bar.size.y * float(state.cursor)
	c.draw_rect(Rect2(193, y, 44, bar.end.y - y), tint.darkened(0.5))
	for i in 11:
		c.draw_line(Vector2(242, 31 + 21.4 * i), Vector2(251 if i % 5 else 258, 31 + 21.4 * i), Steel.DIM, 2)
	var zone := Rect2(190, 245 - 214 * (state.center + state.width / 2), 50, 214 * state.width)
	c.draw_rect(zone, Color(tint, 0.32))
	c.draw_rect(zone, tint, false, 2)
	c.draw_line(Vector2(184, y), Vector2(246, y), Steel.PALE, 4)


func _draw_boat_hull(c: Control) -> void:
	var positions := int(state.get("positions", 3))
	var selected := int(state.get("selected", 0))
	var last_test := str(state.get("last_test", ""))

	# Stylized top-down wooden hull schematic
	var hull := Rect2(24.0, 14.0, c.size.x - 48.0, c.size.y - 28.0)
	c.draw_colored_polygon(Steel.chamfer(hull,24), Color("5c3f2a"))
	Steel.weather_bevel(c,hull,24)
	for i in 17:
		c.draw_line(hull.position + Vector2(26+i*20,3),hull.position+Vector2(26+i*20,hull.size.y-3),Color("b88053"),1)

	var names := ["1 · BOW", "2 · MIDSHIP", "3 · STERN"]
	var slot_w := (hull.size.x - 40.0) / float(positions)
	for i in positions:
		var slot_num := i + 1
		var r := Rect2(hull.position.x + 12.0 + float(i) * (slot_w + 8.0), hull.position.y + 12.0, slot_w, hull.size.y - 24.0)
		var is_sel := slot_num == selected
		var fill := Color("e6a94e") if is_sel else Color("38281c")
		if is_sel and last_test in ["too_bow", "too_stern"]:
			fill = Color("e0664a")
		c.draw_rect(r, fill)
		c.draw_rect(r, Color("ffe082") if is_sel else Color("806349"), false, 2.5 if is_sel else 1.5)
		var font := ThemeDB.fallback_font
		var txt: String = names[i] if i < names.size() else ("SLOT %d" % slot_num)
		c.draw_string(font, Vector2(r.position.x + 12.0, r.position.y + r.size.y * 0.56), txt, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0, 14, INK if is_sel else Color("d6c3a5"))


func _draw_gym_meter(c: Control) -> void:
	var reps := int(state.get("reps", 0))
	var target_reps := int(state.get("target_reps", 3))
	var cursor := float(state.get("cursor", 0.5))
	var zmin := float(state.get("zone_min", 0.36))
	var zmax := float(state.get("zone_max", 0.64))

	if state.kind == "boxing":
		c.draw_rect(Rect2(10, 4, 410 * cursor, 5), Steel.AMBER)
		c.draw_rect(Rect2(10,17,410,128),Color("382d26"))
		for i in 3:
			c.draw_line(Vector2(10,45+i*30),Vector2(420,45+i*30),Color("8a5942"),3)
		var incoming := int(state.get("move",0))
		var windup := clampf((1.-cursor)*1.6,0,1)
		var attack := 0 if incoming == 2 else roundi(11*windup)
		var reaction := sin(PI*float(state.recovery))
		var success: bool = state.reply == incoming
		var lean := reaction*(30 if success and incoming==2 else -24)
		var dip := reaction*16 if success and incoming==1 else 0.
		var frame := roundi(11*reaction) if success and incoming==2 else roundi(2+2*sin(anim_t*4))
		c.draw_texture_rect(Art.action_pose(actor,"boxing",frame,0),Rect2(116+lean,22+dip,94,124-dip),false)
		if success and incoming==0:
			c.draw_arc(Vector2(165+lean,75),36,-1.,1.,18,Color(Steel.AMBER,reaction),6)
		if success and incoming==2:
			windup -= reaction*1.1
		elif not success:
			c.draw_rect(Rect2(10,17,410,128),Color(.95,.12,.02,reaction*.32))
		c.draw_set_transform(Vector2(301-windup*32,22),.16*windup if incoming==1 else 0.,Vector2(-1,1))
		c.draw_texture_rect(Art.action_pose("Brawler","boxing",attack,0),Rect2(0,0,94,124),false)
		c.draw_set_transform(Vector2.ZERO)
		if incoming == 2:
			c.draw_arc(Vector2(225,71),15,0,TAU,24,Steel.AMBER,2)
		for i in 3:
			var r := Rect2(10 + i * 139, 154, 132, 52)
			c.draw_rect(r, Steel.INTERIOR)
			c.draw_rect(r, Steel.AMBER if i < reps else Steel.METAL, false, 2)
			_work_text(c, r.position + Vector2(0, 32), 132, ["1  BLOQUEIO", "2  ESQUIVA", "3  GOLPE"][i], 15, Steel.PALE)
		_work_text(c, Vector2(10, 230), 410, "ACERTOS   %d / 3       •       SOFRIDOS   %d / 3" % [reps,state.hits], 16, Steel.AMBER)
		return
	var bar := Rect2(18.0, 12.0, c.size.x - 110.0, 24.0)
	c.draw_rect(bar, Color("29221c"))
	c.draw_rect(bar, Color("84735e"), false, 2.0)
	var green := Rect2(bar.position.x + bar.size.x * zmin, bar.position.y + 2.0, bar.size.x * (zmax - zmin), bar.size.y - 4.0)
	c.draw_rect(green, Color(0.26, 0.88, 0.56, 0.72))
	var cx := bar.position.x + bar.size.x * clampf(cursor, 0.0, 1.0)
	var in_zone := cursor >= zmin and cursor <= zmax
	c.draw_rect(Rect2(cx - 4.0, bar.position.y - 3.0, 8.0, bar.size.y + 6.0), Color("ffffff") if in_zone else Color("ffae42"))
	c.draw_string(ThemeDB.fallback_font, Vector2(bar.end.x + 14.0, bar.position.y + 18.0), "REPS %d/%d" % [reps, target_reps], HORIZONTAL_ALIGNMENT_LEFT, 85.0, 15, Color("ffe082"))


var pull_start := Vector2.INF


func cue_event(pressed: bool) -> String:
	if not visible or state.get("kind") != "pool" or state.stage != "aim":
		pull_start = Vector2.INF
		return ""
	var pointer := canvas.get_local_mouse_position()
	if pressed:
		pull_start = pointer if Rect2(Vector2.ZERO, canvas.size).has_point(pointer) else Vector2.INF
	elif pull_start != Vector2.INF:
		var pull := pull_start - pointer
		pull_start = Vector2.INF
		if pull.length() > 5:
			return "cue:%d:%d" % [posmod(roundi(rad_to_deg(pull.angle()) * 10), 3600), mini(100, roundi(pull.length() / 1.5))]
	return ""


func _draw_pool_meter(c: Control) -> void:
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
	var balls: Array = state.balls
	var cue := Vector2.ZERO if balls[0].is_empty() else Vector2(balls[0][0], balls[0][1])
	var direction := Vector2.RIGHT.rotated(deg_to_rad(float(state.angle)))
	var power := float(state.power)
	if pull_start != Vector2.INF:
		var pull := pull_start - c.get_local_mouse_position()
		direction = pull.normalized()
		power = minf(1, pull.length() / 150)
	if state.stage == "aim":
		var point := cue
		for i in 450:
			point += direction
			var hit := false
			for j in range(1,balls.size()):
				if not balls[j].is_empty() and point.distance_to(Vector2(balls[j][0],balls[j][1])) <= 16:
					hit = true
					break
			if hit or not Rect2(8, 8, 384, 164).has_point(point):
				break
		c.draw_dashed_line(origin + cue * scale_px, origin + point * scale_px, Steel.PALE, 1.8, 6)
		c.draw_circle(origin + point * scale_px, 9.6, Steel.PALE, false, 1.3)
		var tip := origin + cue * scale_px - direction * (14 + power * 30)
		c.draw_line(tip, tip - direction * 46, Color("edb665"), 5)
	var colors := ["fffde8","d93521","216eae","e4a126","7c4791","1c2623"]
	for i in balls.size():
		if balls[i].is_empty():
			continue
		var b := Vector2(balls[i][0],balls[i][1])
		var center: Vector2 = origin + b * scale_px
		c.draw_circle(center + Vector2(1, 3), 11, Color("10110e90"))
		c.draw_circle(center, 9.6, Color(colors[i]))
		if i:
			c.draw_circle(center,6,Color("fff6db"))
			_work_text(c,center+Vector2(-6,4),12,str(i),11,INK)
		c.draw_circle(center - Vector2(3, 3), 3, Color("ffffff99"))
	c.draw_rect(Rect2(38, 257, 480, 8), Steel.INTERIOR)
	c.draw_rect(Rect2(38, 257, 480 * power, 8), Steel.AMBER)


func _draw_cafeteria_bar(c: Control) -> void:
	var options: Array = state.get("options", ["Green Salad", "Hearty Stew", "Mashed Potatoes"])
	var portions: Array = state.get("portions", [])
	var btn_w := (c.size.x - 40.0) / 3.0
	for i in 3:
		var r := Rect2(12.0 + float(i) * (btn_w + 8.0), 8.0, btn_w, 32.0)
		var label_txt: String = str(options[i]) if i < options.size() else ""
		var picked := label_txt in portions
		c.draw_rect(r, Color("2a6e54") if picked else Color("363029"))
		c.draw_rect(r, Color("6ef5b8") if picked else Color("8c7c67"), false, 2.0)
		c.draw_string(ThemeDB.fallback_font, Vector2(r.position.x + 8.0, r.position.y + 21.0), "[%d] %s" % [i + 1, label_txt], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 12.0, 12, Color("f5f0e1"))


func _draw_library_bar(c: Control) -> void:
	_work_text(c,Vector2(10,20),410,"MEMORIZA O TRAÇADO" if state.preview else "RECONSTRÓI A PLANTA    /    +8 INT",15,Steel.PALE)
	for i in 3:
		var x := 12+i*138
		var solved: Array = state.solved
		var r := Rect2(x,104,130,120)
		var lit: bool = state.target == i+1
		c.draw_rect(r,Color("326679") if lit else Color("203941"))
		c.draw_rect(r,Steel.AMBER if lit or shop_slot()==i else Steel.METAL,false,3)
		_plan_piece(c, Vector2(x,111), i+1)
		_work_text(c,Vector2(x,208),130,"%d   %s" % [i+1,state.topics[i]],14,Steel.PALE)
		c.draw_rect(Rect2(x,30,130,65),Color("294856") if i<solved.size() else Steel.INTERIOR)
		if i<solved.size():
			_plan_piece(c,Vector2(x,30),int(solved[i]))
		else:
			_work_text(c,Vector2(x,69),130,"%02d" % (i+1),19,Steel.DIM)


func _plan_piece(c: Control, p: Vector2, part: int) -> void:
	for i in 12:
		c.draw_line(p+Vector2(10*i+10,5),p+Vector2(10*i+10,60),Color("ffffff16"))
	var y := 10.+22*(part-1)
	for j in 3:
		c.draw_rect(Rect2(p+Vector2(29+j*24,35 if part==1 else 10),Vector2(20,19)),Steel.PALE,false,1)
	var path := PackedVector2Array()
	for v in [Vector2(0,32),Vector2(20,32),Vector2(20,y),Vector2(110,y),Vector2(110,32),Vector2(130,32)]:
		path.append(p+v)
	c.draw_polyline(path,Steel.AMBER,3)


func _draw_power_bar(c: Control) -> void:
	var target_b := int(state.get("target", 0))
	var flipped: Array = state.get("flipped", [false, false, false])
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
		var txt := "[%d] CUT" % num if is_cut else ("[%d] OVERLOAD!" % num if is_target else "[%d] BREAKER" % num)
		c.draw_string(ThemeDB.fallback_font, Vector2(r.position.x + 10.0, r.position.y + 21.0), txt, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 14.0, 12, Color("ffffff") if is_target else Color("d6e2e8"))
