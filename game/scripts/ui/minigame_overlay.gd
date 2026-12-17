extends PanelContainer

# Modular non-blocking real-time minigame overlay (bottom-center).
# Renders lockpicking (pin-pressure tumbler) and boat hull alignment,
# while keeping the prison visible so players can spot approaching guards.

const INK := Color("161c22")

var title_label: Label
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
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.09, 0.125, 0.94)
	style.border_color = Color("64d9be")
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(14)
	add_theme_stylebox_override("panel", style)
	custom_minimum_size = Vector2(460.0, 210.0)
	position = Vector2(410.0, 368.0)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 16)
	title_label.modulate = Color("7ef0d6")
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title_label)

	canvas = _MinigameCanvas.new()
	canvas.owner_panel = self
	canvas.custom_minimum_size = Vector2(430.0, 114.0)
	vbox.add_child(canvas)

	feedback_label = Label.new()
	feedback_label.add_theme_font_size_override("font_size", 14)
	feedback_label.modulate = Color("ffe082")
	feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(feedback_label)

	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 12)
	hint_label.modulate = Color("9ab2bd")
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
		hide()
		return
	title_label.text = str(state.get("title", "MINIGAME"))
	feedback_label.text = str(state.get("feedback", ""))
	hint_label.text = str(state.get("hint", ""))
	show()
	canvas.queue_redraw()


func _draw_minigame(c: Control) -> void:
	var kind := str(state.get("kind", ""))
	if kind == "lockpick":
		_draw_lockpick(c)
	elif kind == "boat_hull":
		_draw_boat_hull(c)


func _draw_lockpick(c: Control) -> void:
	var pins := int(state.get("pins", 3))
	var active_pin := int(state.get("pin", 0))
	var targets: Array = state.get("targets", [0.5, 0.5, 0.5])
	var height := float(state.get("height", 0.0))
	var sweet := bool(state.get("sweet", false))
	var pushing := bool(state.get("pushing", false))

	var body := Rect2(28.0, 8.0, c.size.x - 56.0, c.size.y - 16.0)
	c.draw_rect(body, Color("1d2730"))
	c.draw_rect(body, Color("465e6b"), false, 2.0)

	var slot_w := 56.0
	var gap := 42.0
	var total_w := float(pins) * slot_w + float(pins - 1) * gap
	var start_x := (c.size.x - total_w) * 0.5
	var top_y := 18.0
	var track_h := c.size.y - 36.0

	for i in pins:
		var sx := start_x + float(i) * (slot_w + gap)
		var track := Rect2(sx, top_y, slot_w, track_h)
		c.draw_rect(track, Color("10171c"))
		c.draw_rect(track, Color("3c515c"), false, 1.5)

		var target := float(targets[i]) if i < targets.size() else 0.5
		# Target sweet-spot band
		var band_h := track_h * 0.22
		var target_y := top_y + track_h * (1.0 - target)
		var band := Rect2(sx + 2.0, clampf(target_y - band_h * 0.5, top_y, top_y + track_h - band_h), slot_w - 4.0, band_h)
		var is_set := i < active_pin
		var is_active := i == active_pin
		c.draw_rect(band, Color(0.24, 0.85, 0.56, 0.42 if is_active else 0.16))
		c.draw_line(Vector2(sx + 2.0, target_y), Vector2(sx + slot_w - 2.0, target_y), Color("5fe3ae"), 2.0)

		# Pin bar (vibrates slightly when inside the sweet spot!)
		var pin_val := target if is_set else (height if is_active else 0.06)
		var jitter := sin(anim_t * 55.0) * 2.5 if (is_active and sweet and pushing) else 0.0
		var pin_h := 22.0
		var py := top_y + track_h * (1.0 - pin_val) - pin_h * 0.5
		var pin_rect := Rect2(sx + 9.0 + jitter, clampf(py, top_y + 2.0, top_y + track_h - pin_h - 2.0), slot_w - 18.0, pin_h)
		var pin_col := Color("5fe3ae") if is_set else (Color("6ef5b8") if (is_active and sweet) else (Color("f0c254") if is_active else Color("637885")))
		c.draw_rect(pin_rect, pin_col)
		c.draw_rect(pin_rect, INK, false, 2.0)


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
