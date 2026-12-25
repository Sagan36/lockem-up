extends RefCounted

# Pause and victory overlay screens for Cell Block matches.

const Steel := preload("res://scripts/ui/industrial_ui.gd")

var pause_overlay: ColorRect
var victory_overlay: ColorRect
var victory_route_label: Label
var victory_stats_label: Label


func build(
	hud_root: Node,
	on_resume: Callable,
	on_restart: Callable,
	on_toggle_mute: Callable,
	on_leave: Callable
) -> void:
	_build_pause(hud_root, on_resume, on_restart, on_toggle_mute, on_leave)
	_build_victory(hud_root, on_restart, on_leave)


func hide_all() -> void:
	if pause_overlay:
		pause_overlay.hide()
	if victory_overlay:
		victory_overlay.hide()


func apply_mode(mode: String, victory_info: Dictionary) -> void:
	if pause_overlay:
		pause_overlay.visible = mode == "paused"
	if victory_overlay:
		if mode == "won":
			show_victory(victory_info)
		else:
			victory_overlay.hide()


func show_victory(info: Dictionary) -> void:
	var route_name := str(info.get("route_name", "Spoon & Tunnel"))
	var elapsed := int(round(float(info.get("elapsed", 0.0))))
	@warning_ignore("integer_division")
	var mins := elapsed / 60
	var secs := elapsed % 60
	var caps := int(info.get("captures", 0))
	var stages := int(info.get("stages", 3))
	victory_route_label.text = "Route: %s" % route_name
	victory_stats_label.text = (
		"Time  %02d:%02d   ·   Captures  %d   ·   Tunnel  %d/%d"
		% [mins, secs, caps, stages, stages]
	)
	victory_overlay.show()


func _menu_header(parent: Control, heading_text: String, summary: String) -> void:
	var band := HBoxContainer.new()
	band.alignment = BoxContainer.ALIGNMENT_CENTER
	band.add_theme_constant_override("separation", 20)
	parent.add_child(band)
	for text in ["///", heading_text, "///"]:
		var stamp := Label.new()
		stamp.text = text
		stamp.modulate = Steel.AMBER if text == "///" else Steel.PALE
		stamp.add_theme_font_size_override("font_size", 15)
		band.add_child(stamp)
	var detail := Label.new()
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.modulate = Steel.DIM
	detail.text = summary
	detail.add_theme_font_size_override("font_size", 13)
	parent.add_child(detail)
	parent.add_child(HSeparator.new())


func _make_button(label: String, min_size: Vector2, cb: Callable, primary := false) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = min_size
	if primary:
		btn.add_theme_stylebox_override("normal", Steel.panel(Steel.AMBER, Steel.EDGE, 7))
		btn.add_theme_color_override("font_color", Steel.INK)
	btn.pressed.connect(cb)
	return btn


func _build_pause(
	hud_root: Node,
	on_resume: Callable,
	on_restart: Callable,
	on_toggle_mute: Callable,
	on_leave: Callable
) -> void:
	pause_overlay = ColorRect.new()
	pause_overlay.color = Color("18100bd0")
	pause_overlay.theme = Steel.button_theme()
	pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Steel.panel(Steel.INTERIOR, Steel.EDGE, 26))
	card.custom_minimum_size = Vector2(440.0, 0.0)
	center.add_child(card)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)
	_menu_header(
		vbox, "BLOCK A   /   CONTROL", "WASD   Move      E   Interact      G   Pass      C   Signal"
	)
	var title := Label.new()
	title.text = "GAME PAUSED"
	title.add_theme_font_size_override("font_size", 26)
	title.modulate = Color("f2ebd9")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	vbox.add_child(_make_button("Resume (Esc)", Vector2(240.0, 38.0), on_resume, true))
	vbox.add_child(_make_button("Restart Match (R)", Vector2(240.0, 38.0), on_restart))
	vbox.add_child(_make_button("Toggle Sound (F2)", Vector2(240.0, 38.0), on_toggle_mute))
	vbox.add_child(_make_button("Leave Room", Vector2(240.0, 38.0), on_leave))
	pause_overlay.hide()
	hud_root.add_child(pause_overlay)


func _build_victory(hud_root: Node, on_restart: Callable, on_leave: Callable) -> void:
	victory_overlay = ColorRect.new()
	victory_overlay.color = Color("18100bdf")
	victory_overlay.theme = Steel.button_theme()
	victory_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	victory_overlay.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Steel.panel(Steel.INTERIOR, Steel.AMBER, 28))
	card.custom_minimum_size = Vector2(520.0, 0.0)
	center.add_child(card)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	card.add_child(vbox)
	_menu_header(vbox, "RELEASE RECORD", "NAVIGATOR     +     SMUGGLER")
	var title := Label.new()
	title.text = "ESCAPED TOGETHER!"
	title.add_theme_font_size_override("font_size", 32)
	title.modulate = Steel.AMBER
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	victory_route_label = Label.new()
	victory_route_label.text = "Route: Spoon & Tunnel"
	victory_route_label.add_theme_font_size_override("font_size", 20)
	victory_route_label.modulate = Color("f2ebd9")
	victory_route_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(victory_route_label)
	victory_stats_label = Label.new()
	victory_stats_label.add_theme_font_size_override("font_size", 17)
	victory_stats_label.modulate = Steel.DIM
	victory_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(victory_stats_label)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 18)
	vbox.add_child(buttons)
	buttons.add_child(_make_button("Play Again (R)", Vector2(180.0, 42.0), on_restart))
	buttons.add_child(_make_button("Leave Room (Esc)", Vector2(180.0, 42.0), on_leave))
	victory_overlay.hide()
	hud_root.add_child(victory_overlay)
