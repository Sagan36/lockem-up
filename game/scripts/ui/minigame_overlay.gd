extends PanelContainer

# Modular non-blocking real-time minigame overlay (bottom-center).
# Renders lockpicking (pin-pressure tumbler) and boat hull alignment,
# while keeping the prison visible so players can spot approaching guards.

const Steel := preload("res://scripts/ui/industrial_ui.gd")
const INK := Steel.INK
const Minigame3D := preload("res://scripts/ui/minigame_3d.gd")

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
	var is_3d := kind in ["pool", "gym", "cafeteria", "power_sabotage"]
	viewport_box.visible = is_3d
	if is_3d:
		canvas.custom_minimum_size = Vector2(430.0, 48.0)
		position = Vector2(410, 148)
		scene_3d.apply_state(state)
	else:
		canvas.custom_minimum_size = Vector2(430, 158 if kind in ["lockpick", "shop"] else 114)
		position = Vector2(410, 238)
		if kind == "job":
			canvas.custom_minimum_size = Vector2(556, 276)
			position.y = 126
	title_label.text = str(state.get("title", "MINIGAME"))
	if kind == "pool":
		title_label.text = "YARD BILLIARDS    /    " + str(state.stage).to_upper()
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
	if kind == "lockpick":
		_draw_lockpick(c)
	elif kind == "shop":
		_draw_shop(c)
	elif kind == "job":
		_draw_work(c)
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
		c.draw_texture_rect(icons.keyring, Rect2(c.size.x - 82, 51, 56, 56), false)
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
			c.draw_line(base, base + Vector2(43, 0), Steel.AMBER if pushing else Steel.DIM, 6)


func shop_slot() -> int:
	if not visible or state.get("kind") != "shop":
		return -1
	var point := canvas.get_local_mouse_position()
	for i in state.stock.size():
		if Rect2(3 + 107 * i, 6, 102, 144).has_point(point):
			return i
	return -1


func _draw_shop(c: Control) -> void:
	var font := Steel.display_font()
	for i in state.stock.size():
		var entry: Dictionary = state.stock[i]
		var x: float = 3.0 + i * 107
		var rect := Rect2(x, 6, 102, 144)
		c.draw_colored_polygon(Steel.chamfer(rect, 8), Steel.AMBER if i == shop_slot() else Steel.METAL)
		c.draw_colored_polygon(Steel.chamfer(rect.grow(-2), 7), Steel.INTERIOR)
		c.draw_string(font, Vector2(x + 9, 26), "[%d]" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, 42, 14, Steel.DIM)
		if icons.has(entry.item_id):
			c.draw_texture_rect(icons[entry.item_id], Rect2(x + 21, 28, 60, 60), false)
		c.draw_string(font, Vector2(x, 107), entry.name, HORIZONTAL_ALIGNMENT_CENTER, 102, 12, Steel.PALE)
		c.draw_string(font, Vector2(x, 134), "$%d" % entry.price, HORIZONTAL_ALIGNMENT_CENTER, 102, 19, Steel.AMBER)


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
	var captions := {"mining": "ROCK FACE", "kitchen": "PORTION SIZE", "workshop": "HYDRAULIC PRESS",
		"harvest": "IRRIGATION", "gardening": "WATER FLOW"}
	_work_text(c, Vector2(300, 36), 240, captions[station], 15, Steel.DIM)
	_work_text(c, Vector2(300, 82), 240, "%02d  /  03" % state.step, 37, Steel.PALE)
	for i in 3:
		var r := Rect2(317 + i * 70, 99, 64, 8)
		c.draw_rect(r, Steel.AMBER if i < state.step else Color("493f33"))
		if i == state.step:
			c.draw_rect(Rect2(r.position, Vector2(64 * state.progress, 8)), Color("87d7b0"))
	_work_text(c, Vector2(302, 142), 236, "+$%d     /     -%d ENERGY" % [state.pay, state.cost], 17, Steel.AMBER)
	_work_text(c, Vector2(302, 171), 236, "QUOTA   %d/%d      BONUS   $%d" % [state.done, state.quota, state.bonus], 14, Steel.DIM)
	c.draw_line(Vector2(318, 193), Vector2(522, 193), Steel.METAL)
	_work_text(c, Vector2(314, 233), 107, "MISTAKES", 14, Steel.DIM)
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
	var icon_center := center + Vector2(0, -13 + pulse * 8)
	c.draw_set_transform(icon_center, -pulse * 0.45)
	c.draw_texture_rect(icons.flimsy_pickaxe, Rect2(-44, -44, 88, 88), false)
	c.draw_set_transform(Vector2.ZERO)
	var label := "STRIKE" if hit else ("CLOCKWISE" if state.speed > 0 else "REVERSE")
	if pulse > 0:
		label = str(state.result).to_upper()
		light = accent
	_work_text(c, Vector2(75, 193), 140, label, 16, light)


func _draw_regulator(c: Control) -> void:
	var fluid: bool = state.mode == "balance"
	var tint := Color("87d7b0") if fluid else Steel.AMBER
	var art := "harvest" if fluid else str(state.station)
	c.draw_texture_rect(icons[art], Rect2(49, 56, 106, 106), false)
	_work_text(c, Vector2(28, 198), 150, "%d%%" % roundi(100 * state.cursor), 27, Steel.PALE)
	_work_text(c, Vector2(28, 223), 150, "STABILIZE" if fluid else "RELEASE", 14, tint)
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
	c.draw_rect(hull, Color("5c3f2a"))
	c.draw_rect(hull, Color("c49664"), false, 3.0)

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

	var bar := Rect2(18.0, 12.0, c.size.x - 110.0, 24.0)
	c.draw_rect(bar, Color("29221c"))
	c.draw_rect(bar, Color("84735e"), false, 2.0)
	var green := Rect2(bar.position.x + bar.size.x * zmin, bar.position.y + 2.0, bar.size.x * (zmax - zmin), bar.size.y - 4.0)
	c.draw_rect(green, Color(0.26, 0.88, 0.56, 0.72))
	var cx := bar.position.x + bar.size.x * clampf(cursor, 0.0, 1.0)
	var in_zone := cursor >= zmin and cursor <= zmax
	c.draw_rect(Rect2(cx - 4.0, bar.position.y - 3.0, 8.0, bar.size.y + 6.0), Color("ffffff") if in_zone else Color("ffae42"))
	c.draw_string(ThemeDB.fallback_font, Vector2(bar.end.x + 14.0, bar.position.y + 18.0), "REPS %d/%d" % [reps, target_reps], HORIZONTAL_ALIGNMENT_LEFT, 85.0, 15, Color("ffe082"))


func _draw_pool_meter(c: Control) -> void:
	var score := int(state.get("score", 0))
	var target_score := int(state.get("target_score", 2))
	var stage := str(state.get("stage", "aim"))
	var aim := float(state.get("aim", 0.0))
	var target_aim := float(state.get("target_aim", 0.0))
	var power := float(state.get("power", 0.15))

	var bar := Rect2(12, 14, c.size.x - 100, 20)
	c.draw_colored_polygon(Steel.chamfer(bar.grow(3), 5), Steel.METAL)
	c.draw_rect(bar, INK)
	var aiming := stage == "aim"
	var low := (target_aim + 1.0 - 0.23) * 0.5 if aiming else 0.42
	var high := low + 0.23 if aiming else 1.0
	var value := (aim + 1) * 0.5 if aiming else power
	if stage == "roll":
		value = float(state.roll_progress)
		c.draw_rect(Rect2(bar.position, Vector2(bar.size.x * value, 20)), Steel.METAL)
	else:
		c.draw_rect(Rect2(bar.position.x + low * bar.size.x, 14, (high - low) * bar.size.x, 20), Color("387d5d"))
		for i in 21:
			var tick := bar.position + Vector2(i * bar.size.x / 20, 0)
			c.draw_line(tick, tick + Vector2(0, 7 if i % 5 == 0 else 3), Steel.DIM)
	var point := bar.position + Vector2(value * bar.size.x, 10)
	c.draw_circle(point, 8, INK)
	c.draw_circle(point, 6, Steel.PALE)
	c.draw_circle(point - Vector2(2, 2), 2, Color.WHITE)
	for i in target_score:
		var ball := Vector2(bar.end.x + 25 + i * 28, 24)
		c.draw_circle(ball, 12, INK)
		c.draw_circle(ball, 10, Color("bf4934") if i < score else Steel.METAL)
		c.draw_string(Steel.display_font(), ball + Vector2(-9, 4), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 18, 12, Steel.PALE)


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
	var topics: Array = state.get("topics", ["Blueprints", "Locksmithing", "Tunneling"])
	var target := int(state.get("target", 1))
	var step := int(state.get("step", 0))
	var total := int(state.get("total", 3))
	var font := ThemeDB.fallback_font

	# Chapter progress pips on top
	for i in total:
		var pr := Rect2(14.0 + float(i) * 44.0, 10.0, 36.0, 10.0)
		c.draw_rect(pr, Color("64f1d2") if i < step else Color("30281f"))
		c.draw_rect(pr, Color("826d51"), false, 1.4)
	c.draw_string(font, Vector2(156.0, 20.0), "CHAPTER %d/%d  ·  REWARD: +8 INT" % [step, total], HORIZONTAL_ALIGNMENT_LEFT, 260.0, 12, Color("8ef5de"))

	var btn_w := (c.size.x - 40.0) / 3.0
	for i in 3:
		var num := i + 1
		var r := Rect2(12.0 + float(i) * (btn_w + 8.0), 34.0, btn_w, 56.0)
		var is_target := num == target
		var bg := Color("56402a") if is_target else Color("2c2620")
		var bd := Color("64f1d2") if is_target else Color("6e5945")
		c.draw_rect(r, bg)
		c.draw_rect(r, bd, false, 2.4 if is_target else 1.5)
		var tname: String = str(topics[i]) if i < topics.size() else ("Topic %d" % num)
		c.draw_string(font, Vector2(r.position.x + 10.0, r.position.y + 24.0), "[%d] MANUAL" % num, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0, 11, Color("ffe082") if is_target else Color("ad977a"))
		c.draw_string(font, Vector2(r.position.x + 10.0, r.position.y + 44.0), tname, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0, 13, Color("ffffff") if is_target else Color("d7c7ae"))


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
