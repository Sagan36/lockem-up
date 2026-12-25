extends SceneTree

const SCENE := preload("res://scenes/cell_block.tscn")
const SYMBOLS := ["Triangle", "Circle", "Square"]
const SYMBOL_KEYS := [KEY_1, KEY_2, KEY_3]

var navigator: Node
var smuggler: Node
var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", message)
		quit(1)


func until(condition: Callable, message: String, timeout_ms := 12000) -> void:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not failed and not condition.call() and Time.get_ticks_msec() < deadline:
		await physics_frame
	if not failed:
		check(condition.call(), message)


func tick_for(seconds: float) -> void:
	await create_timer(seconds).timeout


func key(client: Node, code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	client._input(event)


func tap(client: Node, code: Key) -> void:
	key(client, code, true)
	# Keep the key down across network sends, as happens with a physical keyboard.
	await tick_for(0.10)
	key(client, code, false)
	check(
		not client.role.is_empty(),
		"%s keeps the room connected (%s)" % [OS.get_keycode_string(code), client.lobby.status.text]
	)


func client() -> Node:
	var window := SubViewport.new()
	window.size = Vector2i(1280, 720)
	root.add_child(window)
	var scene := SCENE.instantiate()
	window.add_child(scene)
	return scene


func walk(player: Node, code: Key, condition: Callable, message: String, crouch := false) -> void:
	if crouch:
		key(player, KEY_Q, true)
	key(player, code, true)
	await until(condition, message, 14000)
	key(player, code, false)
	if crouch:
		key(player, KEY_Q, false)
	await tick_for(0.08)


func wait_guard(
	player: Node, guard_id: String, predicate: Callable, label: String, timeout_ms := 22000
) -> void:
	await until(
		func() -> bool:
			var guards: Dictionary = player.view.get("guards", {})
			if not guards.has(guard_id):
				return true
			return bool(predicate.call(guards[guard_id])),
		"%s waits for %s (%s)" % [player.role, guard_id, label],
		timeout_ms
	)


func guard_far_from(player: Node, guard_id: String, min_dist := 5.2, timeout_ms := 18000) -> void:
	await wait_guard(
		player,
		guard_id,
		func(g: Dictionary) -> bool:
			var gpos: Array = g.pos
			var ppos: Array = player.view.position
			return (
				Vector2(float(gpos[0]) - float(ppos[0]), float(gpos[1]) - float(ppos[1])).length()
				>= min_dist
			),
		"far >= %.1f" % min_dist,
		timeout_ms
	)


func pick_lock(player: Node, timeout_ms := 15000) -> void:
	var deadline := Time.get_ticks_msec() + timeout_ms
	key(player, KEY_E, false)
	await tick_for(0.18)
	while not failed and Time.get_ticks_msec() < deadline:
		var mg: Dictionary = player.view.get("minigame", {})
		if mg.is_empty() or str(mg.get("kind", "")) != "lockpick":
			key(player, KEY_E, false)
			return
		key(player, KEY_E, true)
		await until(
			func() -> bool:
				var cur: Dictionary = player.view.get("minigame", {})
				return cur.is_empty() or bool(cur.get("sweet", false)),
			"%s lifts lockpick pin into the green zone" % player.role,
			5000
		)
		key(player, KEY_E, false)
		await tick_for(0.20)
	key(player, KEY_E, false)
	check(
		player.view.get("minigame", {}).is_empty(),
		"%s completes the lockpick minigame" % player.role
	)


func send_symbol(sender: Node, sym: String) -> void:
	var idx := SYMBOLS.find(sym)
	check(idx >= 0, "Valid tattoo symbol: " + sym)
	await tap(sender, KEY_C)
	await until(func(): return bool(sender.view.hud.get("signal_menu", false)), "Signal menu opens")
	await tap(sender, SYMBOL_KEYS[idx])


func npc_speech(player: Node, npc_id: String) -> String:
	for npc_var in player.view.get("npcs", []):
		var npc: Dictionary = npc_var
		if str(npc.get("id", "")) == npc_id:
			return str(npc.get("speech", ""))
	return ""


func run() -> void:
	create_timer(180.0).timeout.connect(func(): check(false, "Playthrough timed out"))
	var args := OS.get_cmdline_user_args()
	var url := args[0] if not args.is_empty() else "ws://127.0.0.1:8765"
	navigator = client()
	smuggler = client()
	navigator.lobby.address.text = url
	navigator.lobby.submit(false)
	await until(func(): return navigator.room_code.length() == 6, "Create online Cell Block room")
	smuggler.lobby.address.text = url
	check(navigator.lobby.invite == navigator.room_code, "Full invitation code displayed")
	smuggler.lobby.code.text = navigator.room_code
	smuggler.lobby.submit(true)
	await until(
		func(): return not navigator.role.is_empty() and not smuggler.role.is_empty(),
		"Both clients join"
	)
	check(navigator.role == "Navigator" and smuggler.role == "Smuggler", "Distinct roles")
	check(navigator.view.hud.in_cell and smuggler.view.hud.in_cell, "Start in separate cells")
	check(
		navigator.block.door_nodes["n"][0].get_node("Leaf").visible,
		"Navigator cell starts with visible bars"
	)
	check(
		smuggler.block.door_nodes["s"][0].get_node("Leaf").visible,
		"Smuggler cell starts with visible bars"
	)
	check(
		not navigator.view.has("partner") and not smuggler.view.has("partner"),
		"Partner hidden while in cells"
	)
	check(
		not bool(navigator.view.get("partner_in_sight", true)), "partner_in_sight is false in cells"
	)
	check(
		str(navigator.view.hud.get("objective", "")).begins_with("Act 1"),
		"Server sends Act 1 objective"
	)
	check(navigator.objective.text.begins_with("Act 1"), "HUD uses authoritative Act 1 objective")

	var debug_key := InputEventKey.new()
	debug_key.keycode = KEY_X
	debug_key.ctrl_pressed = true
	debug_key.meta_pressed = true
	debug_key.pressed = true
	navigator._input(debug_key)
	await until(
		func():
			return (
				navigator.view.guards.is_empty()
				and smuggler.view.guards.is_empty()
				and navigator.view.get("guards_disabled", false)
			),
		"Debug disables patrols for both clients"
	)
	debug_key.meta_pressed = false
	debug_key.shift_pressed = true
	navigator._input(debug_key)
	await until(
		func():
			return (
				not navigator.view.get("guards_disabled", true)
				and not smuggler.view.get("guards_disabled", true)
			),
		"Restore patrols with alternative shortcut"
	)

	# Read the 3-symbol tattoo and verify privacy + icon formatting.
	await tap(navigator, KEY_M)
	await until(
		func(): return not navigator.view.hud.get("clue_sequence", []).is_empty(),
		"Navigator reads 3-symbol tattoo"
	)
	var seq: Array = navigator.view.hud.clue_sequence
	check(seq.size() == 3, "Tattoo sequence has 3 symbols")
	check(
		not smuggler.view.hud.has("clue") and smuggler.view.hud.get("clue_sequence", []).is_empty(),
		"Tattoo sequence is private to the Navigator"
	)
	check(navigator.status.text.contains("→"), "HUD formats 3-symbol tattoo sequence with icons")

	# Blocked signal while inside starting cells.
	await send_symbol(navigator, str(seq[0]))
	await until(
		func(): return navigator.view.hud.feedback == "Signal blocked",
		"Signals blocked inside cells"
	)
	check(smuggler.view.hud.received.is_empty(), "Blocked signal is not delivered")

	# NPC dialogue through the shared cell wall produces hud.dialogue, card UI, and speech bubble.
	await walk(
		navigator,
		KEY_D,
		func(): return float(navigator.view.position[0]) >= 5.3,
		"Approach Inmate 102 wall"
	)
	await until(
		func(): return str(navigator.view.hud.get("prompt", "")).contains("Inmate 102"),
		"Context prompt offers to talk to Inmate 102"
	)
	await tap(navigator, KEY_E)
	await until(
		func(): return not navigator.view.hud.get("dialogue", {}).is_empty(),
		"NPC talk populates hud.dialogue"
	)
	check(navigator.prison_hud.dialogue_card.visible, "Dialogue card is visible in PrisonHUD")
	check(
		str(navigator.view.hud.dialogue.get("speaker", "")) == "Inmate 102",
		"Dialogue names Inmate 102"
	)
	check(not npc_speech(navigator, "left_inner").is_empty(), "NPC emits world speech bubble text")
	await tap(navigator, KEY_G)
	await until(
		func(): return navigator.view.hud.get("dialogue", {}).is_empty(), "G closes NPC dialogue"
	)
	check(not navigator.prison_hud.dialogue_card.visible, "Dialogue card hides after closing")

	# ACT 1: Asymmetric cell exits — Navigator opens door n, Smuggler picks 2-pin lock s.
	await walk(
		navigator,
		KEY_A,
		func(): return float(navigator.view.position[0]) <= 3.7,
		"Line up at Navigator cell door"
	)
	await walk(
		navigator,
		KEY_S,
		func(): return bool(navigator.view.hud.near_door),
		"Reach Navigator cell door"
	)
	await walk(
		smuggler,
		KEY_S,
		func(): return bool(smuggler.view.hud.near_door),
		"Reach Smuggler cell door"
	)
	check(
		str(smuggler.view.hud.get("prompt", "")).contains("2 pins"),
		"Smuggler cell door prompt announces 2-pin lockpick"
	)
	await tap(smuggler, KEY_E)
	await until(
		func(): return str(smuggler.view.get("minigame", {}).get("kind", "")) == "lockpick",
		"Smuggler opens cell door lockpick minigame"
	)
	check(int(smuggler.view.minigame.get("pins", 0)) == 2, "Cell lock has 2 pins")
	await pick_lock(smuggler)
	await until(func(): return "s" in smuggler.view.doors, "Smuggler unlocks door s")
	check(
		not smuggler.block.door_nodes["s"][0].get_node("Leaf").visible,
		"Unlocked cell hides its bars and leaves the jambs in place"
	)

	# ACT 2a: Navigator waits inside safe cell until gallery_west is heading east on the north lane,
	# slips behind it to grab Copper Wire, then heads straight to central bars while guard moves south/west.
	await tap(navigator, KEY_E)
	await until(func(): return "n" in navigator.view.doors, "Navigator opens door n")
	check(
		not navigator.block.door_nodes["n"][0].get_node("Leaf").visible,
		"Unlocked cell hides its bars and leaves the jambs in place"
	)
	await wait_guard(
		navigator,
		"gallery_west",
		func(g: Dictionary) -> bool:
			return (
				float(g.pos[1]) <= 9.0
				and float(g.pos[0]) >= 7.0
				and float(g.pos[0]) <= 11.5
				and float(g.dir[0]) > 0.5
			),
		"heading east on north lane"
	)
	await walk(
		navigator,
		KEY_S,
		func(): return float(navigator.view.position[1]) >= 12.6,
		"Navigator slips behind west guard to south lane"
	)
	await walk(
		navigator,
		KEY_D,
		func(): return float(navigator.view.position[0]) >= 6.4,
		"Navigator approaches Copper Wire"
	)
	await tap(navigator, KEY_E)
	await until(
		func(): return not navigator.view.hud.get("inventory", []).is_empty(),
		"Navigator picks up Copper Wire"
	)
	await walk(
		navigator,
		KEY_D,
		func(): return float(navigator.view.position[0]) >= 17.2,
		"Navigator crosses south lane to east side"
	)
	await wait_guard(
		navigator,
		"gallery_west",
		func(g: Dictionary) -> bool: return float(g.dir[0]) <= 0.1,
		"not facing east"
	)
	await walk(
		navigator,
		KEY_W,
		func(): return float(navigator.view.position[1]) <= 10.6,
		"Navigator reaches central bars"
	)
	await tap(navigator, KEY_E)
	await until(
		func(): return navigator.view.hud.get("inventory", []).is_empty(),
		"Navigator passes Copper Wire into Gallery Bars slot"
	)

	# Right now gallery_west is heading west along z=12.5 and gallery_east is heading east along z=12.5.
	# Smuggler immediately slips down the north/east clear path to Panel P (above gallery_east at z=12.5).
	await wait_guard(
		smuggler,
		"gallery_east",
		func(g: Dictionary) -> bool: return float(g.pos[1]) >= 11.8 and float(g.pos[0]) <= 28.0,
		"gallery_east on south lane"
	)
	await walk(
		smuggler,
		KEY_S,
		func(): return float(smuggler.view.position[1]) >= 7.6,
		"Smuggler enters East Gallery north lane"
	)
	await walk(
		smuggler,
		KEY_A,
		func(): return float(smuggler.view.position[0]) <= 24.5,
		"Smuggler crosses north lane above Panel P"
	)
	await walk(
		smuggler,
		KEY_S,
		func(): return float(smuggler.view.position[1]) >= 8.4,
		"Smuggler reaches severed Panel P"
	)
	check(not bool(smuggler.view.hud.get("panel_repaired", true)), "Panel starts severed")
	check(
		str(smuggler.view.hud.get("prompt", "")).contains("Copper Wire"),
		"Severed panel prompt asks for Copper Wire"
	)
	check(
		not bool(navigator.view.get("partner_in_sight", true)), "Signal out of range from Panel P"
	)
	check(not navigator.view.has("partner"), "Partner position omitted when out of sight")
	await send_symbol(navigator, str(seq[0]))
	await until(
		func(): return navigator.view.hud.feedback == "Signal blocked",
		"Visual signal blocked when partner is at Panel P"
	)

	# Smuggler continues straight west to central bars (gallery_east is still on east/north side).
	await walk(
		smuggler,
		KEY_A,
		func(): return float(smuggler.view.position[0]) <= 19.6,
		"Smuggler crosses to central bars"
	)
	await walk(
		smuggler,
		KEY_S,
		func(): return float(smuggler.view.position[1]) >= 10.3,
		"Smuggler reaches central bars"
	)
	await until(
		func():
			return (
				bool(navigator.view.get("partner_in_sight", false))
				and navigator.partner_avatar.visible
				and smuggler.partner_avatar.visible
			),
		"Partners see each other at the central bars"
	)
	check(
		navigator.contact.text.contains("Partner in sight · Signals clear"),
		"Contact indicator shows signals clear at bars"
	)
	await tap(smuggler, KEY_E)
	await until(
		func(): return not smuggler.view.hud.get("inventory", []).is_empty(),
		"Smuggler takes Copper Wire from central bars"
	)

	# Relay all 3 tattoo symbols in order across the bars.
	for sym_var in seq:
		var sym := str(sym_var)
		await send_symbol(navigator, sym)
		await until(
			func(): return str(smuggler.view.hud.get("received", "")) == sym,
			"Smuggler receives symbol %s through bars" % sym
		)

	# Smuggler slips back to Panel P (south side z=10.5) to wire it and enter the 3 symbols.
	await walk(
		smuggler,
		KEY_D,
		func(): return float(smuggler.view.position[0]) >= 24.3,
		"Smuggler reaches Panel P with wire"
	)
	await tap(smuggler, KEY_E)
	await until(
		func(): return bool(smuggler.view.hud.get("panel_repaired", false)),
		"Copper Wire repairs Gallery Panel P"
	)
	await tap(smuggler, KEY_E)
	await until(
		func(): return str(smuggler.view.hud.get("panel", "")) == "active",
		"Repaired panel activates"
	)
	check(not navigator.view.hud.has("panel"), "Panel entry stays private to Smuggler")
	check(smuggler.status.text.contains("_ _ _"), "Active panel displays 3 empty slots")
	await tap(smuggler, SYMBOL_KEYS[(SYMBOLS.find(str(seq[0])) + 1) % SYMBOLS.size()])
	await until(
		func(): return str(smuggler.view.hud.get("panel", "")) == "error",
		"Wrong first symbol resets panel"
	)
	check("A" not in smuggler.view.doors, "Wrong symbol keeps corridor gates shut")
	for i in seq.size():
		var s := str(seq[i])
		await tap(smuggler, SYMBOL_KEYS[SYMBOLS.find(s)])
		if i < seq.size() - 1:
			await until(
				func(): return int(smuggler.view.hud.get("panel_progress", 0)) == i + 1,
				"Panel progress reaches %d/3" % (i + 1)
			)
			check(smuggler.status.text.contains("_"), "Panel shows remaining blank slots live")
	await until(
		func(): return "A" in navigator.view.doors and "B" in smuggler.view.doors,
		"3-symbol sequence opens corridor gates A and B"
	)

	# ACT 3: Both slip through A and B into lower corridor and hold E together to unbolt Courtyard Gate Y.
	await walk(
		navigator,
		KEY_A,
		func(): return float(navigator.view.position[0]) <= 16.3,
		"Navigator lines up at gate A"
	)
	await walk(
		navigator,
		KEY_S,
		func(): return float(navigator.view.position[1]) >= 15.8,
		"Navigator enters lower corridor"
	)
	await walk(
		smuggler,
		KEY_A,
		func(): return float(smuggler.view.position[0]) <= 21.3,
		"Smuggler lines up at gate B"
	)
	await walk(
		smuggler,
		KEY_S,
		func(): return float(smuggler.view.position[1]) >= 15.8,
		"Smuggler enters lower corridor"
	)
	await walk(
		navigator,
		KEY_D,
		func(): return float(navigator.view.position[0]) >= 17.5,
		"Navigator lines up at Courtyard Gate",
		true
	)
	await walk(
		smuggler,
		KEY_A,
		func(): return float(smuggler.view.position[0]) <= 18.4,
		"Smuggler approaches Courtyard Gate",
		true
	)
	await until(
		func():
			return (
				bool(navigator.view.hud.get("reunion_ready", false))
				and bool(smuggler.view.hud.get("reunion_ready", false))
			),
		"Courtyard Gate Y is ready for synchronized hold"
	)
	check(navigator.prison_hud.reunion_card.visible, "Reunion progress card appears in PrisonHUD")
	check("Y" not in navigator.view.doors, "Courtyard Gate waits for synchronized hold")
	check(
		navigator.block.door_nodes["Y"].size() == 1, "Two-tile courtyard opening uses a single gate"
	)
	check(
		navigator.block.door_nodes["Y"][0].get_node("Leaf").visible,
		"Closed courtyard gate blocks the full opening"
	)

	key(navigator, KEY_E, true)
	key(smuggler, KEY_E, true)
	await until(
		func(): return float(navigator.view.hud.get("reunion_hold", 0.0)) > 0.1,
		"Reunion hold progress increases"
	)
	await until(
		func():
			return (
				bool(navigator.view.reunited)
				and "Y" in navigator.view.doors
				and "Y" in smuggler.view.doors
			),
		"Synchronized E hold unbolts Courtyard Gate Y and finishes reunion"
	)
	key(navigator, KEY_E, false)
	key(smuggler, KEY_E, false)
	check(not navigator.prison_hud.reunion_card.visible, "Reunion card hides after gate opens")
	check(
		not navigator.block.door_nodes["Y"][0].get_node("Leaf").visible,
		"Courtyard gate clears the opening on both tiles"
	)

	# Quick courtyard check confirming independent cameras/sectors (2D y-axis).
	await walk(
		navigator,
		KEY_S,
		func(): return float(navigator.view.position[1]) >= 19.3,
		"Navigator enters courtyard"
	)
	check(
		navigator.view.sector == "courtyard" and smuggler.view.sector == "corridor",
		"Clients have independent sectors"
	)
	check(
		navigator.camera.position.y > smuggler.camera.position.y + 32.0,
		"2D cameras follow their own players"
	)

	check(navigator.view.map_version == 11, "Client uses the new map")
	check(navigator.view.routine.phase == "roll_call", "Opening does not consume work time")
	await walk(
		navigator,
		KEY_D,
		func(): return float(navigator.view.position[0]) >= 20.25,
		"Reach work board"
	)
	await tap(navigator, KEY_E)
	await until(func(): return navigator.view.minigame.get("kind") == "choice", "Choose a shift")
	await tap(navigator, KEY_1)
	await until(func(): return navigator.view.routine.shift == "mining", "Mining shift confirmed")
	check(smuggler.view.routine.shift == "", "Partner retains independent assignment")

	debug_key.keycode = KEY_O
	navigator._input(debug_key)
	await until(
		func():
			return (
				navigator.view.get("doors_override", false)
				and smuggler.view.get("doors_override", false)
			),
		"Ctrl+Shift+O opens doors for both players"
	)
	for door_id in navigator.block.door_defs:
		check(door_id in smuggler.view.doors, "Debug opens " + str(door_id))
	check(not navigator.block.inmate_grilles[0].visible, "Inmate grilles open in debug")
	navigator._input(debug_key)
	await until(
		func():
			return (
				not navigator.view.get("doors_override", true)
				and not smuggler.view.get("doors_override", true)
			),
		"Restore normal locks"
	)
	check(
		"Y" in navigator.view.doors and "service_exit" not in navigator.view.doors,
		"Normal progress survives debug"
	)
	check(navigator.block.inmate_grilles[0].visible, "Inmate grilles restored")
	smuggler.leave_room()
	await until(
		func(): return navigator.role.is_empty() and navigator.lobby.visible,
		"Partner leaves and the room closes"
	)
	navigator.queue_free()
	smuggler.queue_free()
	await process_frame
	await process_frame
	if not failed:
		print(
			"PASS Level 1 3-Act flow / lockpick / NPC dialogue / wire pass-through / 3-symbol panel / synchronized gate Y"
		)
		quit(0)
