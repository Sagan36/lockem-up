extends Control

signal menu_action(action: String)
signal choice(role: String, symbol: String)

# Coordinates in project.godot's 1280 × 720 design viewport.
const TOP := 58
const BOTTOM := 556
const NAV := "Navigator"
const SMUG := "Smuggler"
const INK := Color("0d151e")
const CARD := Color("15212d")
const BORDER := Color("324457")
const TEXT := Color("f5f4e9")
const HINT := Color("acbfce")
const TEAL := Color("64f1d2")
const ORANGE := Color("ffb662")
const GOLD := Color("f7d380")
const RED := Color("ff8074")
const CHOICES := ["Triangle", "Circle", "Square", "NOW"]
const START_BUTTON := Rect2(256, 545, 336, 50)
const RESET_BUTTON := Rect2(607, 545, 220, 50)
const EXIT_BUTTON := Rect2(844, 545, 180, 50)
const CELL_BLOCK_BUTTON := Rect2(508, 606, 264, 42)

var state := {}
var muted := false
var error_message := ""
var online_role := ""
var voice_status := "Hold V to talk"
var bold := FontVariation.new()
var hover := ""
var blink := {NAV: 0.0, SMUG: 0.0}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 0.66
	mouse_filter = Control.MOUSE_FILTER_STOP


func update_state(next: Dictionary) -> void:
	if state.has("hud"):
		for role: String in blink:
			if next.hud[role].get("count", 0) > state.hud[role].get("count", 0):
				blink[role] = 0.72
	state = next
	queue_redraw()


func _process(delta: float) -> void:
	for role: String in blink:
		if blink[role] > 0:
			blink[role] = maxf(0, blink[role] - delta)
			queue_redraw()


func button_at(pos: Vector2) -> String:
	if state.is_empty() or error_message != "":
		return ""
	if state.mode == "play":
		if state.caught:
			return ""
		var role := role_at(pos.x)
		var me: Dictionary = state.hud[role]
		if me.select or (role == SMUG and me.active):
			var count := 4 if me.select else 3
			var start := (640 if online_role else (320 if role == NAV else 960)) - 74 * count
			for i in count:
				if Rect2(start + i * 148 + 7, 488, 134, 43).has_point(pos):
					return CHOICES[i]
		if Rect2(1160, 0, 120, TOP).has_point(pos):
			return "pause"
		return ""
	if START_BUTTON.has_point(pos):
		return "restart" if state.mode == "won" else "play"
	if EXIT_BUTTON.has_point(pos):
		return "leave" if online_role else "quit"
	if RESET_BUTTON.has_point(pos):
		if state.mode == "start":
			return "online"
		return "restart" if state.mode == "paused" else "sound"
	if state.mode == "start" and CELL_BLOCK_BUTTON.has_point(pos):
		return "cell_block"
	return ""


func role_at(x: float) -> String:
	if online_role:
		return online_role
	return NAV if x < 640 else SMUG


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		hover = button_at(event.position)
		mouse_default_cursor_shape = CURSOR_ARROW if hover.is_empty() else CURSOR_POINTING_HAND
		if (
			event is InputEventMouseButton
			and event.pressed
			and event.button_index == MOUSE_BUTTON_LEFT
			and hover != ""
		):
			if hover in CHOICES:
				choice.emit(role_at(event.position.x), hover)
			else:
				menu_action.emit(hover)
		queue_redraw()


func rect(x: float, y: float, w: float, h: float, color: Color) -> void:
	draw_rect(Rect2(x, y, w, h), color)


func text(
	value: String,
	x: float,
	y: float,
	size_px: int,
	color: Color,
	strong := false,
	width := 0.0,
	alignment := HORIZONTAL_ALIGNMENT_LEFT
) -> void:
	var font: Font = bold if strong else ThemeDB.fallback_font
	if width > 0:
		while (
			size_px > 12
			and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > width
		):
			size_px -= 1
	draw_string(font, Vector2(x, y), value, alignment, width if width > 0 else -1.0, size_px, color)


func center(
	value: String, x: float, y: float, w: float, px: int, color: Color, strong := false
) -> void:
	text(value, x, y, px, color, strong, w, HORIZONTAL_ALIGNMENT_CENTER)


func mark(symbol: String, x: float, y: float, radius: float, tint: Color) -> void:
	var at := Vector2(x, y)
	match symbol:
		"Triangle":
			var a := at + Vector2.UP * radius
			var b := at + Vector2(1, 0.80) * radius
			var c := at + Vector2(-1, 0.80) * radius
			draw_polyline(PackedVector2Array([a, b, c, a]), tint, 2.8, true)
		"Circle":
			draw_arc(at, radius * 0.92, 0, TAU, 40, tint, 2.8, true)
		"Square":
			var r := radius * 0.85
			draw_rect(Rect2(x - r, y - r, 2 * r, 2 * r), tint, false, 2.8, true)
		"NOW":
			center("NOW", x - 24, y + 5, 48, 15, tint, true)
		_:
			draw_line(at + Vector2.LEFT * 6, at + Vector2.RIGHT * 6, HINT, 2)


func logo(x: float, y: float, scale_by: float, color: Color) -> void:
	for i in 4:
		rect(x + i * 7 * scale_by, y, 3 * scale_by, 24 * scale_by, color)
	draw_line(
		Vector2(x - 3 * scale_by, y + 20 * scale_by),
		Vector2(x + 27 * scale_by, y + 4 * scale_by),
		color,
		3.0 * scale_by,
		true
	)


func clock_text() -> String:
	var seconds := int(state.time)
	return "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]


func _draw() -> void:
	if state.is_empty() or error_message != "":
		rect(0, 0, 1280, 720, INK)
		center("LOCK’EM UP", 0, 332, 1280, 46, TEXT, true)
		center(
			"Starting local co-op…" if error_message.is_empty() else error_message,
			0,
			390,
			1280,
			20,
			GOLD
		)
		if error_message != "":
			center("ESC   Back", 0, 442, 1280, 16, HINT)
		return
	if state.mode != "play":
		menu()
		return
	header()
	if online_role:
		role_hud(0 if online_role == NAV else 1)
		online_hud()
	else:
		for i in 2:
			role_hud(i)
	if state.caught:
		rect(0, TOP, 1280, BOTTOM - TOP, Color("260d16ad"))
		rect(372, 240, 536, 133, INK)
		rect(372, 240, 536, 4, RED)
		center("CAUGHT", 372, 296, 536, 36, RED, true)
		center("Both players return to the Service Gate", 372, 337, 536, 19, TEXT)
	elif state.armed and not state.open:
		var any_hold: bool = state.hud[NAV].holding or state.hud[SMUG].holding
		if any_hold:
			rect(415, 72, 450, 62, INK)
			var title := (
				"Hold together"
				if state.hold > 0
				else "Waiting for lever " + ("B" if state.hud[NAV].holding else "A")
			)
			center(title + "    %d%%" % int(state.hold * 100), 430, 101, 420, 19, TEXT, true)
			rect(439, 114, 402, 7, BORDER)
			rect(439, 114, 402 * state.hold, 7, TEAL)


func header() -> void:
	rect(0, 0, 1280, TOP, INK)
	logo(26, 17, 1, GOLD)
	text("LOCK’EM UP", 66, 37, 21, TEXT, true)
	rect(224, 14, 2, 30, BORDER)
	var stage_name := "01   /   CELL BLOCK" if state.stage == 1 else "02   /   SERVICE GATE"
	text(stage_name, 248, 36, 17, GOLD, true)
	var objective := "Relay the code"
	if state.open:
		objective = "Meet in the lift" if state.stage == 1 else "Reach the exit"
	elif state.armed:
		objective = "Pull both levers"
	center(objective, 470, 36, 235, 18, TEXT, true)
	var status := "SAFE ZONE"
	var tint := TEAL
	if state.stage == 2:
		status = "INVESTIGATING" if state.guard.investigating else "ON PATROL"
		tint = GOLD
		if state.guard.alert > 0:
			status = "SPOTTED  %d%%" % ceili(state.guard.alert * 100)
			tint = RED
			rect(741, 49, 220 * state.guard.alert, 5, RED)
	center(status, 730, 36, 240, 16, tint, true)
	center(clock_text(), 990, 37, 120, 21, TEXT, true)
	text("ESC   Pause", 1164, 36, 15, GOLD if hover == "pause" else HINT)


func online_hud() -> void:
	var me: Dictionary = state.hud[online_role]
	var partner := SMUG if online_role == NAV else NAV
	var tint := TEAL if online_role == NAV else ORANGE
	rect(640, BOTTOM, 640, 720 - BOTTOM, CARD)
	rect(640, BOTTOM, 640, 3, tint)
	rect(640, 577, 2, 120, BORDER)
	text("PROXIMITY VOICE", 674, 593, 18, tint, true)
	text(voice_status, 674, 630, 21, TEXT, true)
	var distance := "Within earshot" if state.sight else "Muffled by cover"
	if not state.range:
		distance = "Out of range"
	text(partner + "   /   " + distance, 674, 657, 16, HINT)
	text(
		"The guard can hear you" if me.risk else "Outside guard hearing range",
		674,
		696,
		16,
		RED if me.risk else HINT
	)


func role_hud(i: int) -> void:
	var first := i == 0
	var role := NAV if first else SMUG
	var me: Dictionary = state.hud[role]
	var x := 0 if online_role else i * 640
	var tint := TEAL if first else ORANGE
	rect(x, BOTTOM, 640, 720 - BOTTOM, CARD)
	rect(x, BOTTOM, 640, 3, tint)
	if i == 1 and not online_role:
		rect(639, BOTTOM, 2, 720 - BOTTOM, INK)
	rect(x + 22, 573, 36, 25, tint)
	center("P%d" % (i + 1), x + 22, 592, 36, 16, INK, true)
	text(role.to_upper(), x + 70, 593, 20, tint, true)
	if me.crouch:
		text("CROUCHED", x + 228, 592, 13, TEAL, true)
	if blink[role] > 0:
		rect(x + 374, 566, 247, 37, Color(tint, 0.28 * blink[role]))
	if me.count == 0:
		text("No signal yet", x + 388, 592, 16, HINT)
	else:
		text("Received  ×%d" % int(me.count), x + 384, 592, 14, HINT)
		mark(me.received, x + 516, 586, 10, TEXT)
		if me.received != "NOW":
			text(me.received, x + 539, 592, 15, TEXT, true)

	var detail := instructions(first, me)
	text(detail[0], x + 22, 628, 20, RED if me.seen else TEXT, true, 597)
	text(detail[1], x + 22, 655, 16, HINT, false, 597)
	rect(x + 22, 669, 596, 1, BORDER)
	text(
		"Sight clear" if state.sight else "Sight blocked",
		x + 22,
		699,
		15,
		TEAL if state.sight else RED
	)
	if online_role:
		text("WASD  Move      Q  Crouch      E  Use", 161, 699, 15, HINT)
		x = 320  # Centre the in-world signal and feedback prompts.
	else:
		text("In voice range" if state.range else "Out of range", x + 155, 699, 15, HINT)
		var noise := "V" if first else "U"
		var risk := "audible" if me.risk else "safe"
		text(
			("%s  Noise test  /  %s" % [noise, risk]) if not me.noise else "Making noise",
			x + 316,
			699,
			15,
			RED if me.risk else HINT
		)
	var signal_key := "C" if first or online_role else "P"
	text(signal_key + "  Signal", 539 if online_role else x + 539, 699, 15, tint, true)
	if me.select or (not first and me.active):
		choice_bar(x, first, me.select)
	if first and not me.clue.is_empty():
		slots(0, "TATTOO   /   PRIVATE", me.clue, tint)
	if not first and not state.armed:
		slots(640, "PANEL   /   %d OF %d" % [me.slots.size(), int(state.length)], me.slots, tint)
	if me.feedback != "":
		var bad: bool = (
			me.feedback.begins_with("Blocked")
			or me.feedback.begins_with("Wrong")
			or me.feedback.begins_with("Released")
		)
		var at := 391 if me.select or (not first and me.active) else 485
		if state.open or state.armed:
			at = 156
		rect(x + 95, at, 450, 42, Color("0d151ef5"))
		center(me.feedback, x + 104, at + 28, 432, 17, RED if bad else TEXT, true)


func instructions(first: bool, me: Dictionary) -> Array:
	var hold := "E" if first or online_role else "Enter / Num 0"
	var crouch := "Ctrl or Q" if first or online_role else "Shift"
	if me.seen:
		return [
			(
				"Spotted!  Keep moving through the gate."
				if state.open
				else "Spotted!  Hold %s to crouch." % crouch
			),
			"Get away from the guard and out of the yellow beam."
		]
	if me.select:
		return [
			"Pick one signal to send",
			(
				"Press C again to cancel."
				if first or online_role
				else "Press P or Num + again to cancel."
			)
		]
	if state.open:
		if me.exit:
			return [
				"Stay here until your partner arrives.", "Both players must stand on the green pad."
			]
		var place := "lift" if state.stage == 1 else "exit"
		if me.corridor:
			return [
				"Meet at the green %s pad." % place,
				(
					"Stay below the patrol and head towards the centre."
					if state.stage == 2
					else "Head towards the centre of the corridor."
				)
			]
		if state.stage == 2 and not me.clear:
			return [
				"Stay crouched. Wait for the guard to pass.",
				"Keep holding %s inside the cell." % crouch
			]
		return [
			"Go through your gate and meet at the %s." % place,
			(
				"Move down, then towards the centre."
				if state.stage == 1
				else "Stand up and move down past the guard, then turn towards the centre."
			)
		]
	if state.armed:
		var hint := "Signal NOW, then hold both levers for one second."
		if state.stage == 2:
			hint = "Hold %s to hide from the beam. Coordinate with NOW." % crouch
		if me.holding:
			return ["Keep holding " + hold + " until both gates open.", hint]
		if me.lever:
			return ["Hold %s to pull your lever." % hold, hint]
		return ["Move down to lever A." if first else "Move down to lever B.", hint]
	if not state.sight:
		return [
			"Move down past the solid divider.",
			"Signal through the bars. Hold %s to crouch." % crouch
		]
	if first:
		if me.clue.is_empty():
			return ["Press M to read your tattoo.", "Use WASD to move. Only you can see the code."]
		return [
			"Press C and choose a symbol.",
			"Send the code in order, one symbol at a time.  M  Hide tattoo"
		]
	if me.active:
		return [
			"Enter each symbol your partner sends.",
			(
				"Use 1 / 2 / 3. A wrong code clears every slot."
				if online_role
				else "Use J / K / L or Num 1 / 2 / 3. A wrong code clears every slot."
			)
		]
	if me.panel:
		return [
			"Press %s to use the panel." % hold,
			"Wait for your partner’s signal, then match the symbol."
		]
	return [
		"Move to the orange panel.",
		(
			"Use WASD to move. Hold Q to crouch."
			if online_role
			else "Use arrows or Num 8 / 4 / 5 / 6.  Hold Shift to crouch."
		)
	]


func slots(x: int, title: String, symbols: Array, tint: Color) -> void:
	var n := int(state.length)
	var w := 208 + n * 45
	var start := x + 22 if x == 0 else x + 618 - w
	rect(start, 77, w, 53, Color("0d151ef2"))
	rect(start, 77, 3, 53, tint)
	text(title, start + 18, 109, 15, tint, true)
	for j in n:
		rect(start + 193 + j * 45, 85, 37, 37, CARD)
		mark(symbols[j] if j < symbols.size() else "", start + 211 + j * 45, 103, 11, TEXT)


func choice_bar(x: int, first: bool, sending: bool) -> void:
	var tint := TEAL if first else ORANGE
	var n := 4 if sending else 3
	var width := 148 * n
	var start := x + 320 - width * 0.5
	var keys := (
		["1", "2", "3", "4"] if first or online_role else ["J / 1", "K / 2", "L / 3", "I / 9"]
	)
	rect(start, 452, width, 87, Color("0d151ef7"))
	center("SEND SIGNAL" if sending else "ENTER CODE", start, 478, width, 14, tint, true)
	for j in n:
		var offset := start + j * 148
		var hovered: bool = (
			hover == CHOICES[j]
			and (online_role != "" or (get_local_mouse_position().x < 640) == first)
		)
		rect(offset + 7, 488, 134, 43, BORDER if hovered else CARD)
		center(keys[j], offset + 13, 516, 54, 17, tint, true)
		mark(CHOICES[j], offset + 100, 510, 12, TEXT)


func menu_button(bounds: Rect2, caption: String, action: String, primary := false) -> void:
	var bg := GOLD if primary else BORDER
	if hover == action:
		bg = TEXT if primary else Color("4a5e72")
	draw_rect(bounds, bg)
	center(
		caption,
		bounds.position.x,
		bounds.position.y + 32,
		bounds.size.x,
		18,
		INK if primary else TEXT,
		true
	)


func menu() -> void:
	rect(0, 0, 1280, 720, Color("070f19b8"))
	rect(202, 76, 876, 568, INK)
	rect(202, 76, 438, 4, TEAL)
	rect(640, 76, 438, 4, ORANGE)
	var paused: bool = state.mode == "paused"
	var won: bool = state.mode == "won"
	logo(260, 120, 1.65, GOLD)
	text("ESCAPED" if won else ("PAUSED" if paused else "LOCK’EM UP"), 329, 163, 55, TEXT, true)
	text(
		"ONLINE   /   " + online_role.to_upper() if online_role else "CO-OP    /    2 PLAYERS",
		782,
		148,
		16,
		GOLD,
		true
	)
	if won:
		text("Both prisoners made it out.", 256, 214, 24, TEAL, true)
		rect(256, 250, 768, 157, CARD)
		var values := [
			clock_text(), str(int(state.sent)), str(int(state.missed)), str(int(state.captures))
		]
		var names := ["TIME", "SIGNALS", "BLOCKED", "CAPTURES"]
		for i in 4:
			center(values[i], 256 + i * 192, 329, 192, 43, TEXT, true)
			center(names[i], 256 + i * 192, 372, 192, 16, HINT, true)
		var first := (
			"No signals used"
			if state.first == null
			else "First successful signal at %.1f s" % state.first
		)
		text(first, 256, 458, 20, HINT)
		text("Play again to try another code.", 256, 493, 20, HINT)
	else:
		text(
			"Trade symbols through the bars. Pull both levers. Get out together.",
			256,
			211,
			20,
			TEXT
		)
		for i in 2:
			var x := 256 + i * 392
			var tint := TEAL if i == 0 else ORANGE
			rect(x, 239, 376, 195, CARD)
			rect(x, 239, 4, 195, tint)
			text("01   NAVIGATOR" if i == 0 else "02   SMUGGLER", x + 21, 275, 21, tint, true)
			var lines := [
				[
					"WASD    Move       Ctrl / Q    Crouch",
					"M    Read the tattoo",
					"C    Signal, then 1 / 2 / 3 / 4",
					"E    Hold lever A"
				],
				[
					"Arrows or Num 8 / 4 / 5 / 6    Move",
					"Enter / Num 0    Panel or lever B",
					"J / K / L   or   Num 1 / 2 / 3    Code",
					"P    Signal       Shift    Crouch"
				],
			]
			if online_role:
				lines[1] = [
					"WASD    Move       Ctrl / Q    Crouch",
					"E    Open panel or hold lever B",
					"1 / 2 / 3    Enter code",
					"C    Signal, then 1 / 2 / 3 / 4"
				]
			for j in 4:
				text(lines[i][j], x + 21, 314 + 32 * j, 17, TEXT, false, 337)
		text(
			"Hold both levers for 1 second. Crouch in the light and avoid the guard.",
			256,
			472,
			18,
			TEXT,
			true,
			768
		)
		var hint := "V / U    Simulate noise near the guard. No microphone is used."
		if online_role:
			hint = "Hold V to talk. The guard can hear you. Pausing and restarting affect both players."
		elif not paused:
			hint = "Play on one keyboard, or create or join an online room."
		text(hint, 256, 505, 17, HINT, false, 768)
	var primary := (
		"ENTER    Play again" if won else ("ENTER    Resume" if paused else "ENTER    Local co-op")
	)
	menu_button(START_BUTTON, primary, "restart" if won else "play", true)
	if state.mode == "start":
		menu_button(RESET_BUTTON, "O    Online", "online")
	else:
		menu_button(
			RESET_BUTTON,
			"R    Restart" if paused else ("F2    Sound off" if muted else "F2    Sound on"),
			"restart" if paused else "sound"
		)
	menu_button(
		EXIT_BUTTON,
		"X    Leave" if online_role else "X    Quit",
		"leave" if online_role else "quit"
	)
	if state.mode == "start":
		menu_button(CELL_BLOCK_BUTTON, "F3    2D Cell Block", "cell_block")
	text("F11    Full screen", 256, 627, 14, HINT)
	if paused:
		text("F2    Sound off" if muted else "F2    Sound on", 899, 627, 14, HINT)
	else:
		text("ESC    Pause", 921, 627, 14, HINT)
