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


func until(condition: Callable, message: String, timeout_ms := 7000) -> void:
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
	check(not client.role.is_empty(), "%s keeps the room connected (%s)" % [
		OS.get_keycode_string(code), client.lobby.status.text
	])


func client() -> Node:
	var window := SubViewport.new()
	window.size = Vector2i(1280, 720)
	root.add_child(window)
	var scene := SCENE.instantiate()
	window.add_child(scene)
	return scene


func walk(player: Node, code: Key, condition: Callable, message: String) -> void:
	key(player, code, true)
	await until(condition, message)
	key(player, code, false)
	await tick_for(0.10)


func walk_team(code: Key, target: float) -> void:
	var axis := 0 if code in [KEY_A, KEY_D] else 1
	var direction := 1.0 if code in [KEY_D, KEY_S] else -1.0
	var players := [navigator, smuggler]
	for player: Node2D in players:
		key(player, code, true)
	await until(func() -> bool:
		var arrived := true
		for player: Node2D in players:
			if (float(player.view.position[axis]) - target) * direction >= 0:
				key(player, code, false)
			else:
				arrived = false
		return arrived,
		"Both reach %s %.1f via %s" % ["x" if axis == 0 else "y", target, OS.get_keycode_string(code)])
	if failed:
		printerr("Positions: ", navigator.view.get("position"), " / ", smuggler.view.get("position"))
	await tick_for(0.10)


func team_in(sector: String) -> void:
	for player: Node2D in [navigator, smuggler]:
		check(player.view.sector == sector, "%s is in %s, got %s" % [player.role, sector, player.view.sector])
		var title: String = player.block.sectors[sector].name
		check(player.heading.text.begins_with(title.to_upper()), "The HUD names " + title)


func tour_prison() -> void:
	await walk_team(KEY_A, 5.4)
	await walk_team(KEY_S, 36.3)
	team_in("library")
	await tap(navigator, KEY_E)
	check(navigator.status.text.contains("south of the mess hall"), "The library note gives a route clue")
	check(not smuggler.view.hud.get("reading", false), "The note is private to the reader")
	await walk_team(KEY_S, 45.4)
	team_in("director")
	await tap(smuggler, KEY_E)
	check(smuggler.status.text.contains("east coast path"), "The island plan points to the dock")
	await walk_team(KEY_W, 39.55)
	await walk_team(KEY_D, 9.35)
	check(navigator.status.text.contains("Restricted"), "Library shortcut shows its restriction")
	await tap(navigator, KEY_E)
	check("library_shortcut" not in smuggler.view.doors, "The restricted shortcut stays locked")
	await walk_team(KEY_A, 5.4)
	await walk_team(KEY_W, 28.5)
	team_in("courtyard")

	await walk_team(KEY_D, 31.6)
	await walk_team(KEY_S, 37.4)
	team_in("security")
	check(navigator.status.text.contains("Open Storage"), "Storage shows the interaction hint")
	await tap(navigator, KEY_E)
	await until(func(): return "storage_door" in smuggler.view.doors, "Opened door synchronises")
	await walk_team(KEY_S, 45.4)
	team_in("storage")
	await walk_team(KEY_A, 25.55)
	team_in("maintenance")
	await walk_team(KEY_W, 39.5)
	await walk_team(KEY_A, 17.65)
	await tap(smuggler, KEY_E)
	await until(func(): return "maintenance_door" in navigator.view.doors, "Maintenance opens from inside")
	await walk_team(KEY_W, 37.5)
	team_in("mess_hall")
	await walk_team(KEY_S, 47.45)
	await walk_team(KEY_A, 15.55)
	await walk_team(KEY_S, 52.4)
	team_in("perimeter")
	await walk_team(KEY_A, 8.55)
	await walk_team(KEY_S, 58.35)
	team_in("coast")
	await walk_team(KEY_D, 22.45)
	await walk_team(KEY_S, 64.4)
	team_in("dock")
	await walk_team(KEY_D, 23.25)
	await tap(navigator, KEY_E)
	check(navigator.status.text.contains("hull is damaged"), "The abandoned boat can be inspected")
	await tap(smuggler, KEY_C)
	await tap(smuggler, KEY_4)
	await until(func(): return navigator.view.hud.received == "NOW", "Signals reach the partner on the dock")

	await walk_team(KEY_W, 52.55)
	team_in("perimeter")
	await walk_team(KEY_A, 15.55)
	await walk_team(KEY_W, 47.55)
	team_in("maintenance")
	await walk_team(KEY_D, 17.5)
	await walk_team(KEY_W, 37.55)
	await walk_team(KEY_D, 22.45)
	await walk_team(KEY_W, 35.55)
	await walk_team(KEY_A, 17.9)
	await walk_team(KEY_W, 27.45)
	team_in("courtyard")
	await walk_team(KEY_A, 16.35)
	await walk_team(KEY_W, 19.55)
	await walk_team(KEY_D, 17.55)
	await walk_team(KEY_W, 16.55)
	team_in("corridor")
	await walk(navigator, KEY_A, func(): return navigator.view.position[0] <= 16.35, "Line up at the west gallery")
	await walk(smuggler, KEY_D, func(): return smuggler.view.position[0] >= 21.35, "Line up at the east gallery")
	await walk_team(KEY_W, 13.45)
	team_in("cell_block")

func run() -> void:
	create_timer(160.0).timeout.connect(func(): check(false, "Playthrough timed out"))
	var args := OS.get_cmdline_user_args()
	var url := args[0] if not args.is_empty() else "ws://127.0.0.1:8765"
	navigator = client()
	smuggler = client()
	navigator.lobby.address.text = url
	navigator.lobby.submit(false)
	await until(func(): return navigator.room_code.length() == 6, "Create online Cell Block room")
	smuggler.lobby.address.text = url
	smuggler.lobby.code.text = navigator.room_code
	smuggler.lobby.submit(true)
	await until(func(): return not navigator.role.is_empty() and not smuggler.role.is_empty(), "Both clients join")
	check(navigator.role == "Navigator" and smuggler.role == "Smuggler", "Distinct roles")
	check(navigator.view.hud.in_cell and smuggler.view.hud.in_cell, "Start in separate cells")
	check(not navigator.view.has("partner") and not smuggler.view.has("partner"), "No partner position in the cells")

	await tap(navigator, KEY_C)
	if failed:
		return
	await until(func(): return navigator.view.hud.signal_menu, "Holding C opens the signal menu once")
	await tap(navigator, KEY_M)
	await until(func(): return not navigator.view.hud.clue.is_empty(), "Navigator can read the tattoo")
	check(not smuggler.view.hud.has("clue"), "Tattoo is never sent to the Smuggler")
	var correct := SYMBOLS.find(navigator.view.hud.clue)
	await tap(navigator, SYMBOL_KEYS[correct])
	await until(func(): return navigator.view.hud.feedback == "Signal blocked", "Signals are blocked in the cells")
	check(smuggler.view.hud.received.is_empty(), "A blocked signal is not delivered")

	key(navigator, KEY_S, true)
	key(smuggler, KEY_S, true)
	await until(func(): return navigator.view.hud.near_door and smuggler.view.hud.near_door, "Both approach the starting doors")
	await tick_for(0.45)
	check(navigator.view.hud.in_cell and smuggler.view.hud.in_cell, "Starting doors collide")
	await tap(navigator, KEY_E)
	await until(func(): return not navigator.view.hud.in_cell, "Navigator exits first")
	check(smuggler.view.hud.in_cell and not navigator.view.has("partner"), "Partner hidden while either is in a cell")
	await tap(smuggler, KEY_E)
	await until(func(): return navigator.view.position[1] >= 7.6 and smuggler.view.position[1] >= 7.6, "Enter both galleries")
	key(navigator, KEY_S, false)
	key(smuggler, KEY_S, false)
	await tick_for(0.10)
	await walk(navigator, KEY_D, func(): return navigator.view.position[0] >= 9.4, "Reach NPC cells")
	await until(func(): return navigator.view.prisoners.has("left_inner"), "NPC is visible through cell bars")

	key(navigator, KEY_S, true)
	key(smuggler, KEY_S, true)
	await until(func(): return minf(navigator.view.position[1], smuggler.view.position[1]) >= 10.4, "Go to the signal row")
	key(navigator, KEY_S, false)
	key(smuggler, KEY_S, false)
	await walk(navigator, KEY_D, func(): return navigator.view.position[0] >= 17.1, "Navigator reaches the bars")
	await walk(smuggler, KEY_A, func(): return smuggler.view.position[0] <= 20.0, "Smuggler reaches the bars")
	await until(func(): return navigator.partner_avatar.visible and smuggler.partner_avatar.visible, "Partners discover one another at the bars")
	await tap(navigator, KEY_C)
	await tap(navigator, SYMBOL_KEYS[correct])
	await until(func(): return smuggler.view.hud.received == SYMBOLS[correct], "Signal goes through the bars")

	await walk(smuggler, KEY_D, func(): return smuggler.view.position[0] >= 23.5, "Approach the panel")
	await tap(smuggler, KEY_E)
	await until(func(): return smuggler.view.hud.panel == "active", "Smuggler activates panel")
	check(not navigator.view.hud.has("panel"), "Panel entry stays private")
	await tap(smuggler, SYMBOL_KEYS[(correct + 1) % SYMBOLS.size()])
	await until(func(): return smuggler.view.hud.panel == "error", "Wrong symbol is rejected")
	check("A" not in smuggler.view.doors, "Wrong symbol keeps gate shut")
	await tap(smuggler, SYMBOL_KEYS[correct])
	await until(func(): return "A" in navigator.view.doors and "B" in smuggler.view.doors, "Both corridor gates open")

	await walk(navigator, KEY_A, func(): return navigator.view.position[0] <= 16.3, "Line up at the west gate")
	await walk(smuggler, KEY_A, func(): return smuggler.view.position[0] <= 21.3, "Line up at the east gate")
	await walk(navigator, KEY_S, func(): return navigator.view.position[1] >= 15.6, "First player reaches the lower corridor")
	check(not navigator.view.reunited, "One arrival is not a reunion")
	await walk(navigator, KEY_D, func(): return navigator.view.position[0] >= 17.7, "Find the courtyard gate")
	await walk(navigator, KEY_S, func(): return navigator.view.position[1] >= 16.6, "Approach the courtyard gate")
	check("Y" not in navigator.view.doors and navigator.view.sector == "corridor", "The courtyard gate waits for both players")
	await walk(smuggler, KEY_S, func(): return smuggler.view.position[1] >= 15.6, "Second player reaches the lower corridor")
	await until(func(): return "Y" in navigator.view.doors and "Y" in smuggler.view.doors, "The reunion opens the courtyard gate")

	await walk(navigator, KEY_S, func(): return navigator.view.position[1] >= 19.3, "Navigator enters the courtyard")
	check(navigator.view.sector == "courtyard" and smuggler.view.sector == "corridor", "Clients have independent sectors")
	check(navigator.heading.text.begins_with("COURTYARD") and smuggler.heading.text.begins_with("CORRIDOR"), "Each HUD shows its own sector")
	check(navigator.camera.position.z > smuggler.camera.position.z + 2.0, "Cameras follow their own players")
	await walk(smuggler, KEY_A, func(): return smuggler.view.position[0] <= 18.5, "Smuggler lines up at the courtyard gate")
	await walk(smuggler, KEY_S, func(): return smuggler.view.position[1] >= 19.3, "Smuggler enters the courtyard")
	await until(func(): return navigator.partner_avatar.visible and smuggler.partner_avatar.visible, "Partners see one another in the courtyard")

	await walk(navigator, KEY_A, func(): return navigator.view.position[0] <= 16.4, "Go around the courtyard crates")
	await walk(navigator, KEY_S, func(): return navigator.view.position[1] >= 23.4, "Reach the far side of the cover")
	await walk(navigator, KEY_D, func(): return navigator.view.position[0] >= 18.2, "Hide behind the crate stack")
	await until(func(): return not navigator.partner_avatar.visible and not smuggler.partner_avatar.visible, "Courtyard cover hides the partner in both views")
	check(not navigator.view.has("partner") and not smuggler.view.has("partner"), "Hidden positions stay off the wire")
	await tap(navigator, KEY_C)
	await tap(navigator, KEY_4)
	await until(func(): return navigator.view.hud.feedback == "Signal blocked", "Courtyard cover blocks signs")
	await walk(navigator, KEY_A, func(): return navigator.view.position[0] <= 15.9, "Come out of cover")
	await walk(smuggler, KEY_A, func(): return smuggler.view.position[0] <= 16.4, "Regain line of sight")
	await until(func(): return navigator.partner_avatar.visible and smuggler.partner_avatar.visible, "Partner reappears when sight is restored")
	await walk(smuggler, KEY_D, func(): return smuggler.view.position[0] >= 17.5, "Line up at the gate from the courtyard")
	await walk(smuggler, KEY_W, func(): return smuggler.view.position[1] <= 16.4, "Return to the lower corridor")
	check(smuggler.view.sector == "corridor" and navigator.view.sector == "courtyard", "Players can return independently")

	await walk(navigator, KEY_S, func(): return navigator.view.position[1] >= 27.2, "Go to the south end of the courtyard")
	await walk(navigator, KEY_D, func(): return navigator.view.position[0] >= 17.8, "Line up at the mess hall doorway")
	await walk(navigator, KEY_S, func(): return navigator.view.position[1] >= 30.4, "Navigator walks into the mess hall")
	check(navigator.view.sector == "mess_hall" and smuggler.view.sector == "corridor", "Entering the mess hall updates only that player")
	check(navigator.heading.text.begins_with("MESS HALL"), "HUD identifies the mess hall")

	await walk(smuggler, KEY_S, func(): return smuggler.view.position[1] >= 19.3, "Smuggler returns to the courtyard")
	await walk(smuggler, KEY_A, func(): return smuggler.view.position[0] <= 16.0, "Walk around the courtyard crates")
	await walk(smuggler, KEY_S, func(): return smuggler.view.position[1] >= 27.2, "Reach the south end of the courtyard")
	await walk(smuggler, KEY_D, func(): return smuggler.view.position[0] >= 17.8, "Approach the mess hall doorway")
	await walk(smuggler, KEY_S, func(): return smuggler.view.position[1] >= 30.4, "Smuggler walks into the mess hall")
	check(smuggler.view.sector == "mess_hall", "Smuggler's HUD enters the mess hall sector")
	await until(func(): return navigator.partner_avatar.visible and smuggler.partner_avatar.visible, "The partners can meet in the mess hall")

	for player: Node2D in [navigator, smuggler]:
		await walk(player, KEY_W, func(): return player.view.position[1] <= 28.6, "Return from the mess hall to the courtyard")
		check(player.view.sector == "courtyard", "The mess hall doorway stays open for the return")

	await tour_prison()
	smuggler.leave_room()
	await until(func(): return navigator.role.is_empty() and navigator.lobby.visible, "Partner leaves and the room closes")
	if not failed:
		print("PASS online cells / reunion / cover / all prison sectors / access / signs / return")
		quit(0)
