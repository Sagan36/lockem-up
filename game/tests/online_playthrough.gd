extends SceneTree
# Two real game clients, each receiving only its own keyboard events.
# Start server/server.py first. Pass -- <url> to exercise another server.

const NAV := "Navigator"
const SMUG := "Smuggler"
const SYMBOL_KEYS := {"Triangle": KEY_1, "Circle": KEY_2, "Square": KEY_3}
var host: Node
var guest: Node


func _initialize() -> void:
	# A lost connection or a script error must fail a headless run, not hang it.
	create_timer(60).timeout.connect(func(): check(false, "Online walkthrough timed out"))
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message, "\nHost: ", host.state, "\nGuest: ", guest.state)
		quit(1)


func until(condition: Callable, message: String, timeout_ms := 5000) -> void:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		await physics_frame
		if condition.call():
			return
	check(false, message)


func key(client: Node, code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	client._input(event)


func tap(client: Node, code: Key) -> void:
	key(client, code, true)
	key(client, code, false)


func both(code: Key, pressed: bool) -> void:
	key(host, code, pressed)
	key(guest, code, pressed)


func walk_to(z: float) -> void:
	both(KEY_S, true)
	await until(
		func(): return host.state.players[NAV][1] >= z and guest.state.players[SMUG][1] >= z,
		"Walk to %s" % z
	)
	both(KEY_S, false)


func check_voice() -> void:
	# A generated tone replaces the physical microphone, including on CI.
	host.voice.mic.stream = host.cues.synth([440], 0.5)
	key(host, KEY_V, true)
	await until(func(): return guest.voice.speaker.playing, "Play relayed voice on the guest")
	key(host, KEY_V, false)
	check(not host.voice.speaker.playing, "Server echoed voice to the sender")


func solve(stage: int) -> void:
	tap(host, KEY_M)
	tap(guest, KEY_E)
	await until(
		func(): return guest.state.hud[SMUG].active and not host.state.hud[NAV].clue.is_empty(),
		"Map and panel"
	)
	var clue: Array = host.state.hud[NAV].clue
	check(clue.size() == (1 if stage == 1 else 3), "Unexpected code length")
	check(not guest.state.hud[NAV].has("clue"), "Navigator's tattoo leaked to Smuggler")
	check(not host.state.hud[SMUG].has("slots"), "Panel contents leaked to Navigator")
	for i in clue.size():
		tap(host, KEY_C)
		tap(host, SYMBOL_KEYS[clue[i]])
		await until(func(): return guest.state.hud[SMUG].count == i + 1, "Receive symbol")
		var received: String = guest.state.hud[SMUG].received
		check(received == clue[i], "Incorrect symbol")
		tap(guest, SYMBOL_KEYS[received])
		await until(func(): return guest.state.hud[SMUG].slots.size() == i + 1, "Enter symbol")
	await until(func(): return host.state.armed and guest.state.armed, "Arm both levers")
	await walk_to(2.4)
	tap(guest, KEY_C)
	tap(guest, KEY_4)
	await until(func(): return host.state.hud[NAV].received == "NOW", "Signal back to Navigator")
	both(KEY_E, true)
	await until(func(): return host.state.open and guest.state.open, "Open both gates")
	both(KEY_E, false)


func escape(stage: int) -> void:
	if stage == 2:
		await until(func(): return absf(host.state.guard.x) < 0.35, "Safe crossing", 9000)
		both(KEY_Q, false)
	await walk_to(6.1)
	key(host, KEY_D, true)
	await until(func(): return guest.state.hud[NAV].exit, "Guest sees Navigator on pad")
	key(host, KEY_D, false)
	check(guest.state.stage == stage and guest.state.mode == "play", "Solo exit")
	key(guest, KEY_A, true)
	if stage == 1:
		await until(func(): return host.state.stage == 2 and guest.state.stage == 2, "Shared lift")
	else:
		await until(
			func(): return host.state.mode == "won" and guest.state.mode == "won", "Shared victory"
		)
	key(guest, KEY_A, false)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var url := args[0] if not args.is_empty() else "ws://127.0.0.1:8765"
	var scene := load("res://scenes/main.tscn") as PackedScene
	host = scene.instantiate()
	guest = scene.instantiate()
	root.add_child(host)
	root.add_child(guest)
	both(KEY_O, true)
	both(KEY_O, false)
	check(host.lobby.visible and guest.lobby.visible, "Open online menu")
	host.lobby.address.text = url
	host.lobby.submit(false)
	await until(func(): return host.room_code.length() == 6, "Create room on %s" % url)
	guest.lobby.address.text = url
	guest.lobby.code.text = host.room_code.to_lower()
	guest.lobby.submit(true)
	await until(
		func(): return host.state.get("mode") == "play" and guest.state.get("mode") == "play",
		"Join room"
	)
	check(host.online_role == NAV and guest.online_role == SMUG, "Assign roles")
	check(
		not host.views[1].visible and not guest.views[1].visible,
		"Online players should have one view each"
	)
	await check_voice()
	tap(host, KEY_ESCAPE)
	await until(
		func(): return host.state.mode == "paused" and guest.state.mode == "paused", "Shared pause"
	)
	tap(host, KEY_ESCAPE)
	await until(func(): return host.state.mode == "play" and guest.state.mode == "play", "Resume")
	await solve(1)
	await escape(1)
	both(KEY_Q, true)
	await walk_to(-0.25)
	await solve(2)
	await escape(2)
	check(host.state.captures == 0 and guest.state.sent == 6, "Unexpected escape stats")
	await until(
		func(): return not host.cues.sounds.win.playing and not guest.cues.sounds.win.playing,
		"Finish victory cues"
	)
	tap(guest, KEY_X)
	await until(
		func(): return host.online_role.is_empty() and guest.online_role.is_empty(), "Leave room"
	)
	check(host.lobby.visible and guest.lobby.visible, "Return both clients to lobby")
	print(
		"PASS online invite / voice / private clues / shared pause / two puzzles / shared escape / disconnect"
	)
	quit(0)
