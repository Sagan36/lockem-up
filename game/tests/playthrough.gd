extends SceneTree
# Drive the actual scene, keyboard handler and Python child without a display.
# Neither the controller nor this test can write to the simulation state.

const NAV := "Navigator"
const SMUG := "Smuggler"
const SYMBOLS := ["Triangle", "Circle", "Square"]
var game: Node
var pad := false
var down: Key
var left: Key
var use: Key
var crouch: Key
var codes: Array


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message, " ", game.state)
		quit(1)


func until(test: Callable, message: String, limit := 180) -> void:
	for i in limit:
		await physics_frame
		if test.call():
			return
	check(false, message)


func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	root.push_input(event)


func tap(code: Key) -> void:
	key(code, true)
	key(code, false)


func walk_to(z: float) -> void:
	key(KEY_S, true)
	key(down, true)
	await until(
		func(): return game.state.players[NAV][1] >= z and game.state.players[SMUG][1] >= z,
		"Walk to %s" % z
	)
	key(KEY_S, false)
	key(down, false)


func relay(stage: int) -> void:
	tap(KEY_M)
	tap(use)
	await until(
		func(): return game.state.hud[SMUG].active and game.state.hud[NAV].clue.size() > 0,
		"Read map & activate panel"
	)
	var clue: Array = game.state.hud[NAV].clue.duplicate()
	check(clue.size() == (1 if stage == 1 else 3), "Code length")
	check(not game.state.hud[SMUG].has("clue"), "Private code leaked")
	var outgoing := [KEY_1, KEY_2, KEY_3]
	for i in clue.size():
		tap(codes[(SYMBOLS.find(clue[i]) + 1) % 3])
	await until(
		func(): return game.state.hud[SMUG].feedback.begins_with("Wrong"), "Reject incorrect input"
	)
	check(game.state.hud[SMUG].slots.is_empty(), "Clear wrong code")
	for i in clue.size():
		tap(KEY_C)
		await until(func(): return game.state.hud[NAV].select, "Open signals")
		tap(outgoing[SYMBOLS.find(clue[i])])
		await until(func(): return game.state.hud[SMUG].count == i + 1, "Receive symbol")
		var heard: String = game.state.hud[SMUG].received
		check(heard == clue[i], "Received wrong symbol")
		tap(codes[SYMBOLS.find(heard)])
		await until(func(): return game.state.hud[SMUG].slots.size() == i + 1, "Enter symbol")
	await until(func(): return game.state.armed, "Arm levers")


func levers() -> void:
	await walk_to(2.56)
	tap(KEY_KP_ADD if pad else KEY_P)
	tap(KEY_KP_9 if pad else KEY_I)
	await until(func(): return game.state.hud[NAV].received == "NOW", "Signal NOW")
	key(KEY_E, true)
	await until(func(): return game.state.hud[NAV].holding, "Hold A")
	for frame in 64:
		await physics_frame
	check(not game.state.open and game.state.hold == 0, "No solo unlock")
	key(use, true)
	await until(func(): return game.state.hold >= 0.3, "Shared hold")
	key(KEY_E, false)
	await until(func(): return game.state.hold == 0, "Release resets progress")
	key(KEY_E, true)
	await until(func(): return game.state.open, "Open gates")
	key(KEY_E, false)
	key(use, false)
	await until(
		func():
			return game.wing.gates[0].position.y < -1.2 and game.wing.gates[1].position.y < -1.2,
		"Both gates visibly lowered"
	)


func exit_together(stage: int) -> void:
	if stage == 2:
		await until(func(): return absf(game.state.guard.x) < 0.36, "Safe crossing", 520)
	key(KEY_Q, false)
	key(crouch, false)
	await walk_to(6.23)
	key(KEY_D, true)
	await until(func(): return game.state.hud[NAV].exit, "P1 on exit pad")
	key(KEY_D, false)
	check(game.state.stage == stage and game.state.mode == "play", "Solo win")
	key(left, true)
	await until(func(): return game.shared, "Cameras merge")
	await until(
		func(): return game.state.stage == 2 if stage == 1 else game.state.mode == "won",
		"Shared exit"
	)
	key(left, false)


func click(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		root.push_input(event, true)


func mouse_run() -> void:
	click(Vector2(340, 570))
	await until(func(): return game.state.mode == "play", "Replay button")
	tap(KEY_M)
	tap(KEY_C)
	tap(KEY_ENTER)
	await until(
		func(): return game.state.hud[NAV].select and game.state.hud[SMUG].active, "Symbol menus"
	)
	var choice := SYMBOLS.find(game.state.hud[NAV].clue[0])
	click(Vector2(100 + choice * 148, 509))
	await until(func(): return game.state.hud[SMUG].count == 1, "Click signal")
	click(Vector2(810 + choice * 148, 509))
	await until(func(): return game.state.armed, "Click panel")
	click(Vector2(1200, 35))
	await until(func(): return game.state.mode == "paused", "Pause button")
	click(Vector2(710, 570))
	await until(func(): return game.state.mode == "play", "Restart button")
	check(not game.state.armed and game.state.sent == 0, "Restart puzzle reset")
	game.on_focus_lost()
	await until(func(): return game.state.mode == "paused", "Auto pause")
	print("PASS mouse input / pause / restart / focus")


func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await until(func(): return game.state.get("mode") == "start", "Startup", 480)
	for numeric in [true, false]:
		pad = numeric
		down = KEY_KP_5 if pad else KEY_DOWN
		left = KEY_KP_4 if pad else KEY_LEFT
		use = KEY_KP_0 if pad else KEY_ENTER
		crouch = KEY_KP_PERIOD if pad else KEY_SHIFT
		codes = [KEY_KP_1, KEY_KP_2, KEY_KP_3] if pad else [KEY_J, KEY_K, KEY_L]
		tap(KEY_ENTER if pad else KEY_R)
		await until(
			func(): return game.state.mode == "play" and game.state.stage == 1, "Start/restart"
		)
		check(
			game.state.captures == 0 and not game.state.open and game.state.sent == 0, "Fresh run"
		)
		tap(KEY_ESCAPE)
		await until(func(): return game.state.mode == "paused", "Pause")
		tap(KEY_ESCAPE)
		await until(func(): return game.state.mode == "play", "Resume")
		await relay(1)
		await levers()
		await exit_together(1)
		check(not game.shared and game.wing.officer.visible, "Split and spawn guard")
		tap(KEY_C)
		tap(KEY_2)
		await until(
			func(): return game.state.hud[NAV].feedback.begins_with("Blocked"), "Obstructed signal"
		)
		if pad:
			await walk_to(0.0)
			key(KEY_V, true)
			await until(func(): return game.state.guard.investigating, "Noise investigation")
			key(KEY_V, false)
			await until(func(): return game.state.caught, "Capture", 550)
			await until(func(): return not game.state.caught, "Recover")
			check(
				game.state.stage == 2 and not game.state.armed and game.state.captures == 1,
				"Keep tutorial clear"
			)
		key(KEY_Q, true)
		key(crouch, true)
		await walk_to(-0.25)
		await relay(2)
		await levers()
		await exit_together(2)
		check(game.state.sent == 6 and game.state.missed == 1, "Signal counters")
		check(game.state.captures == (1 if pad else 0), "Unexpected capture")
		print(
			"PASS ",
			"numpad" if pad else "arrows",
			" / both puzzles / shared escape / ",
			game.state.captures,
			" captures"
		)
		for frame in 65:
			await physics_frame
	await mouse_run()
	for frame in 40:
		await physics_frame
	quit(0)
