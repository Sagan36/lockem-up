extends Control

signal connect_requested(url: String, code: String)
signal back

const Steel := preload("res://scripts/ui/industrial_ui.gd")
const GALLERY_ART := preload("res://assets/industrial/lobby-gallery.png")
const AMBER := Steel.AMBER
const INK := Steel.INK
const PALE := Steel.PALE
const DIM := Steel.DIM
const EDGE := Steel.METAL
const DEFAULT_URL := "ws://127.0.0.1:8765"

var sweep := Control.new()
var clock := 0.0


func _process(delta: float) -> void:
	if visible:
		clock += delta
		sweep.queue_redraw()


func _draw_dossier() -> void:
	var c := sweep
	# Light from the gallery lamp catches airborne dust.
	for i in 55:
		var t := fmod(clock * .12 + i * .713, 1.)
		var p := Vector2(746 + fposmod(i * 113.7, 520) + sin(i + clock) * 10, 620 - t * 490)
		c.draw_circle(p, 1 + i % 2, Color(1, .79, .43, .32 * sin(t * PI)))
	var card := Rect2(48, 34, 642, 652)
	c.draw_colored_polygon(Steel.chamfer(card, 18), Color("171410e8"))
	Steel.weather_bevel(c, card, 18)
	for corner in [Vector2(70, 56), Vector2(668, 56), Vector2(70, 664), Vector2(668, 664)]:
		Steel.rivet(c, corner, 3)
	for i in 9:
		var at := Vector2(527 + i * 13, 145)
		c.draw_line(at, at + Vector2(8, -16), Color("b67b33"), 6)
	if form.visible:
		for i in 2:
			var r := Rect2(82, 295 + i * 129, 576, 121)
			c.draw_colored_polygon(Steel.chamfer(r, 8), Color("302a23"))
			c.draw_rect(Rect2(r.position, Vector2(4, 51)), AMBER if not i else Color("75baab"))
			var icon := "Navigator" if not i else "Smuggler"
			if portraits.has(icon):
				c.draw_texture_rect(
					portraits[icon], Rect2(r.position + Vector2(9, 1), Vector2(48, 62)), false
				)
	else:
		c.draw_rect(Rect2(90, 219, 560, 126), Color("29241e"))
		for i in 6:
			var x := 102 + i * 91
			c.draw_line(Vector2(x, 341), Vector2(x + 71, 341), AMBER, 3)
			if i < invite.length():
				c.draw_string(
					Steel.display_font(),
					Vector2(x, 312),
					invite[i],
					HORIZONTAL_ALIGNMENT_CENTER,
					71,
					74,
					AMBER
				)
	c.draw_line(Vector2(89, 609), Vector2(650, 609), EDGE, 1)
	var id_plate := Rect2(902, 622, 324, 49)
	c.draw_colored_polygon(Steel.chamfer(id_plate, 8), Color("17130fe8"))
	c.draw_string(
		Steel.display_font(),
		Vector2(914, 653),
		"BLOCK A     /     02   ·   ONLINE CO-OP",
		HORIZONTAL_ALIGNMENT_CENTER,
		300,
		17,
		PALE
	)


var portraits := {}
var address := LineEdit.new()
var code := LineEdit.new()
var form := Control.new()
var waiting := Control.new()
var invite: String = ""
var room_address: Label
var status: Label
var back_button := Button.new()
var copy_button := Button.new()
var title_note := "ONLINE CO-OP"
var play_hint := "Hold V to talk in game. Nearby guards can hear you."
var idle_back_caption := "Esc   Back"


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Steel.button_theme()
	var background := TextureRect.new()
	background.texture = GALLERY_ART
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(self, background, Rect2(0, 0, 1280, 720))

	var shade := GradientTexture2D.new()
	shade.gradient = Gradient.new()
	shade.gradient.offsets = PackedFloat32Array([0.0, 0.39, 0.72, 1.0])
	shade.gradient.colors = PackedColorArray(
		[Color("15100dfb"), Color("15100deb"), Color("15100d9a"), Color("15100d45")]
	)
	shade.fill_to = Vector2.RIGHT
	var scrim := TextureRect.new()
	scrim.texture = shade
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(self, scrim, Rect2(0, 0, 1280, 720))

	sweep.mouse_filter = MOUSE_FILTER_IGNORE
	sweep.draw.connect(_draw_dossier)
	place(self, sweep, Rect2(0, 0, 1280, 720))
	var emblem := TextureRect.new()
	emblem.texture = preload("res://assets/icon.svg")
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(self, emblem, Rect2(88, 75, 65, 65))
	label(self, "LOCK\u2019EM UP", Rect2(166, 60, 560, 66), 56, PALE)
	label(self, title_note, Rect2(171, 126, 400, 23), 16, AMBER)
	var rule := ColorRect.new()
	rule.color = EDGE
	place(self, rule, Rect2(90, 169, 560, 2))

	place(self, form, Rect2(90, 199, 560, 330))
	label(form, "Server address", Rect2(0, 0, 560, 25), 16, DIM)
	field(address, Rect2(0, 31, 560, 49), "wss://")
	address.text = OS.get_environment("LOCKEM_SERVER").strip_edges()
	if address.text.is_empty():
		address.text = DEFAULT_URL
	address.text_submitted.connect(func(_value: String): code.grab_focus())
	label(form, "Navigator", Rect2(58, 103, 490, 28), 23, PALE)
	label(form, "Create a room and share your code.", Rect2(58, 135, 490, 22), 15, DIM)
	button(form, Button.new(), Rect2(0, 166, 560, 46), "Create room", func(): submit(false), true)

	label(form, "Smuggler", Rect2(58, 232, 490, 28), 23, PALE)
	label(form, "Enter the code from your partner.", Rect2(58, 264, 490, 22), 15, DIM)
	field(code, Rect2(0, 295, 270, 46), "Room code")
	code.max_length = 6
	code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.text_submitted.connect(func(_value: String): submit(true))
	button(form, Button.new(), Rect2(284, 295, 276, 46), "Join room", func(): submit(true))

	place(self, waiting, Rect2(90, 219, 560, 312))
	waiting.mouse_filter = MOUSE_FILTER_IGNORE
	room_address = label(waiting, "", Rect2(0, 147, 560, 40), 18, DIM)
	room_address.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button(waiting, copy_button, Rect2(0, 213, 250, 48), "Copy code", copy_code)

	status = label(self, "", Rect2(90, 553, 560, 46), 15, PALE)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button(self, back_button, Rect2(90, 623, 146, 40), "Esc   Back", func(): back.emit())
	label(self, play_hint, Rect2(253, 620, 392, 44), 14, DIM)
	hide()


func place(parent: Control, item: Control, bounds: Rect2) -> void:
	parent.add_child(item)
	item.position = bounds.position
	item.size = bounds.size


func label(parent: Control, caption: String, bounds: Rect2, pixels: int, color: Color) -> Label:
	var item := Label.new()
	item.text = caption
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.add_theme_font_size_override("font_size", pixels)
	item.add_theme_color_override("font_color", color)
	place(parent, item, bounds)
	return item


func surface(fill: Color, border: Color) -> StyleBoxFlat:
	return Steel.panel(fill, border, 12)


func field(item: LineEdit, bounds: Rect2, hint: String) -> void:
	item.placeholder_text = hint
	item.select_all_on_focus = true
	item.add_theme_stylebox_override("normal", surface(INK, EDGE))
	item.add_theme_stylebox_override("focus", surface(Color.TRANSPARENT, AMBER))
	item.add_theme_color_override("font_color", PALE)
	item.add_theme_color_override("caret_color", AMBER)
	place(form, item, bounds)


func button(
	parent: Control,
	item: Button,
	bounds: Rect2,
	caption: String,
	action: Callable,
	primary := false
) -> void:
	item.text = caption
	item.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	item.pressed.connect(action)
	item.add_theme_stylebox_override(
		"normal", surface(AMBER if primary else INK, AMBER if primary else EDGE)
	)
	item.add_theme_stylebox_override("hover", surface(PALE if primary else INK, AMBER))
	item.add_theme_stylebox_override("pressed", surface(PALE, PALE))
	item.add_theme_stylebox_override("focus", surface(Color.TRANSPARENT, PALE))
	item.add_theme_color_override("font_color", INK if primary else PALE)
	item.add_theme_color_override("font_focus_color", INK if primary else PALE)
	item.add_theme_color_override("font_hover_color", INK if primary else AMBER)
	item.add_theme_color_override("font_pressed_color", INK)
	place(parent, item, bounds)


func show_form(message := "") -> void:
	show()
	form.show()
	waiting.hide()
	back_button.text = idle_back_caption
	status.text = (
		message
		if message
		else "Use the same wss:// server on both computers. 127.0.0.1 is for testing on one computer."
	)


func submit(join: bool) -> void:
	var value := code.text.strip_edges().to_upper() if join else ""
	if join and value.length() != 6:
		status.text = "Enter the six letters or digits of the room code."
		return
	var url := address.text.strip_edges()
	if url.begins_with("https://"):
		url = "wss://" + url.trim_prefix("https://")
	address.text = url
	connect_requested.emit(url, value)


func connecting() -> void:
	show()
	form.hide()
	waiting.show()
	invite = ""
	room_address.text = address.text
	copy_button.hide()
	back_button.text = "Esc   Cancel"
	status.text = "Connecting to the room server…"


func show_code(value: String) -> void:
	invite = value
	copy_button.text = "Copy code"
	copy_button.show()
	status.text = "Waiting for the Smuggler. Share the server address and code. Invites expire after 10 minutes."


func copy_code() -> void:
	DisplayServer.clipboard_set(invite)
	copy_button.text = "Copied"
