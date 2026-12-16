extends Control

signal connect_requested(url: String, code: String)
signal back

const AMBER := Color("ffb800")
const INK := Color("0b0c0a")
const PALE := Color("f3f3ec")
const DIM := Color("b0b1aa")
const EDGE := Color("51524c")
const DEFAULT_URL := "ws://127.0.0.1:8765"

var address := LineEdit.new()
var code := LineEdit.new()
var form := Control.new()
var waiting := Control.new()
var invite: Label
var room_address: Label
var status: Label
var back_button := Button.new()
var copy_button := Button.new()
var title_note := "ONLINE CO-OP"
var play_hint := "Hold V to talk in game. Nearby guards can hear you."
var idle_back_caption := "Esc   Back"


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["IBM Plex Mono", "JetBrains Mono", "DejaVu Sans Mono", "Consolas", "monospace"])
	theme = Theme.new()
	theme.default_font = mono
	theme.default_font_size = 19
	var background := ColorRect.new()
	background.color = INK
	place(self, background, Rect2(0, 0, 1280, 720))
	label(self, "LOCK’EM UP", Rect2(100, 86, 560, 66), 48, PALE)
	label(self, title_note, Rect2(916, 98, 264, 42), 22, AMBER).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var rule := ColorRect.new()
	rule.color = EDGE
	place(self, rule, Rect2(100, 170, 1080, 1))
	place(self, form, Rect2(100, 198, 1080, 330))
	label(form, "Server address", Rect2(0, 0, 800, 32), 18, DIM)
	field(address, Rect2(0, 44, 1080, 54), "wss://…")
	address.text = OS.get_environment("LOCKEM_SERVER").strip_edges()
	if address.text.is_empty():
		address.text = DEFAULT_URL
	address.text_submitted.connect(func(_value: String): code.grab_focus())
	label(form, "Navigator", Rect2(0, 143, 450, 41), 28, PALE)
	label(form, "Create a room and share your code.", Rect2(0, 188, 490, 35), 18, DIM)
	button(form, Button.new(), Rect2(0, 246, 480, 60), "Create room", func(): submit(false), true)
	var divider := ColorRect.new()
	divider.color = EDGE
	place(form, divider, Rect2(540, 142, 1, 164))
	label(form, "Smuggler", Rect2(600, 143, 470, 41), 28, PALE)
	label(form, "Enter the code from your partner.", Rect2(600, 188, 480, 35), 18, DIM)
	field(code, Rect2(600, 246, 225, 60), "Room code")
	code.max_length = 6
	code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.text_submitted.connect(func(_value: String): submit(true))
	button(form, Button.new(), Rect2(840, 246, 240, 60), "Join room", func(): submit(true))
	place(self, waiting, Rect2(100, 198, 1080, 330))
	invite = label(waiting, "", Rect2(0, 20, 1080, 158), 116, AMBER)
	invite.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_address = label(waiting, "", Rect2(40, 165, 1000, 40), 18, DIM)
	room_address.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	room_address.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button(waiting, copy_button, Rect2(396, 224, 288, 54), "Copy code", copy_code)
	status = label(self, "", Rect2(100, 525, 1080, 48), 17, AMBER)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button(self, back_button, Rect2(100, 595, 210, 50), "Esc   Back", func(): back.emit())
	var hint := label(self, play_hint, Rect2(390, 595, 790, 50), 17, DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.content_margin_left = 14
	style.content_margin_right = 14
	return style


func field(item: LineEdit, bounds: Rect2, hint: String) -> void:
	item.placeholder_text = hint
	item.select_all_on_focus = true
	item.add_theme_stylebox_override("normal", surface(INK, EDGE))
	item.add_theme_stylebox_override("focus", surface(Color.TRANSPARENT, AMBER))
	item.add_theme_color_override("font_color", PALE)
	item.add_theme_color_override("caret_color", AMBER)
	place(form, item, bounds)


func button(parent: Control, item: Button, bounds: Rect2, caption: String, action: Callable, primary := false) -> void:
	item.text = caption
	item.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	item.pressed.connect(action)
	item.add_theme_stylebox_override("normal", surface(AMBER if primary else INK, AMBER if primary else EDGE))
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
	status.text = message if message else "Use the same wss:// server on both computers. 127.0.0.1 is for testing on one computer."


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
	invite.text = ""
	room_address.text = address.text
	copy_button.hide()
	back_button.text = "Esc   Cancel"
	status.text = "Connecting to the room server…"


func show_code(value: String) -> void:
	invite.text = value
	copy_button.text = "Copy code"
	copy_button.show()
	status.text = "Waiting for the Smuggler. Share the server address and code. Invites expire after 10 minutes."


func copy_code() -> void:
	DisplayServer.clipboard_set(invite.text)
	copy_button.text = "Copied"
