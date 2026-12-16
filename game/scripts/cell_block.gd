extends Node2D

const Controls := preload("res://scripts/controls.gd")
const CellBlockMap := preload("res://scripts/world/cell_block_map.gd")
const Lobby := preload("res://scripts/online/lobby.gd")
const Online := preload("res://scripts/online/online.gd")
const GAME := "cell-block-1"
const ICONS := {"Triangle": "△", "Circle": "○", "Square": "□"}
const SECTOR_NAMES := {
	"cell_block": "CELL BLOCK", "corridor": "CORRIDOR",
	"courtyard": "COURTYARD", "mess_hall": "MESS HALL",
}

var controls := Controls.new()
var lobby := Lobby.new()
var online: Online
var view := {}
var role := ""
var room_code := ""
var local_avatar: Sprite2D
var partner_avatar: Sprite2D
var prisoners := {}

@onready var block: CellBlockMap = $Block
@onready var camera: Camera2D = $Block/Camera2D
@onready var heading: Label = %Heading
@onready var objective: Label = %Objective
@onready var contact: Label = %Contact
@onready var player_role: Label = %PlayerRole
@onready var status: Label = %Status
@onready var bindings: Label = %Bindings


func _ready() -> void:
	get_window().title = "Lock’em Up"
	get_window().min_size = Vector2i(800, 450)
	get_window().focus_exited.connect(controls.clear)
	lobby.title_note = "PRISON 2D"
	lobby.play_hint = "Two players · one client per player · visual signals"
	lobby.idle_back_caption = "Esc   Quit"
	$HUD.add_child(lobby)
	lobby.connect_requested.connect(connect_room)
	lobby.back.connect(back)
	if block.build():
		var bounds := block.world_size()
		camera.limit_right = bounds.x
		camera.limit_bottom = bounds.y
		lobby.show_form()
	else:
		lobby.show_form("The Cell Block map could not load.")
		lobby.form.hide()


func connect_room(url: String, code: String) -> void:
	lobby.connecting()
	room_code = code
	online = Online.new()
	online.game = GAME
	online.waiting.connect(func(value: String):
		room_code = value
		lobby.show_code(value)
	)
	online.snapshot.connect(apply_view)
	online.failed.connect(leave_room)
	online.connect_room(url, code)


func leave_room(message := "") -> void:
	if online:
		online.close()
	online = null
	controls.clear()
	view.clear()
	role = ""
	room_code = ""
	for avatar: Sprite2D in prisoners.values():
		avatar.hide()
	if local_avatar:
		local_avatar.hide()
	if partner_avatar:
		partner_avatar.hide()
	lobby.show_form(message)


func back() -> void:
	if online:
		leave_room()
	else:
		get_tree().quit()


func _exit_tree() -> void:
	if online:
		online.close()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if key == KEY_ESCAPE and event.pressed:
		back()
		get_viewport().set_input_as_handled()
	elif not role.is_empty():
		controls.handle(key, event.pressed, role)


func _physics_process(_delta: float) -> void:
	if online:
		online.poll()
	if online and not role.is_empty():
		online.send_input(controls.frame(), role)


func apply_view(next: Dictionary) -> void:
	if next.type == "ready":
		if int(next.get("map_version", -1)) != block.map_version:
			leave_room("The server uses a different Cell Block map. Update the client or server.")
			return
		role = next.role
		if local_avatar:
			local_avatar.queue_free()
			partner_avatar.queue_free()
		var index := 0 if role == Controls.NAV else 1
		local_avatar = block.avatar(index)
		local_avatar.position = block.world_position(next.position)
		local_avatar.show()
		partner_avatar = block.avatar(1 - index)
		camera.position = local_avatar.position
		camera.reset_smoothing()
		lobby.hide()
	view = next
	var panel: String = next.hud.get("panel", "accepted" if "A" in next.doors else "idle")
	block.update_props(next.doors, panel)
	for id: String in prisoners:
		prisoners[id].visible = next.prisoners.has(id)
	for id: String in next.prisoners:
		if not prisoners.has(id):
			prisoners[id] = block.avatar(2)
		prisoners[id].position = block.world_position(next.prisoners[id])
		prisoners[id].show()
	if next.has("partner") and not partner_avatar.visible:
		partner_avatar.position = block.world_position(next.partner)
	partner_avatar.visible = next.has("partner")
	update_hud()


func _process(delta: float) -> void:
	if role.is_empty():
		return
	var weight := 1.0 - exp(-22.0 * delta)
	local_avatar.position = local_avatar.position.lerp(block.world_position(view.position), weight)
	camera.position = local_avatar.position
	if partner_avatar.visible:
		partner_avatar.position = partner_avatar.position.lerp(block.world_position(view.partner), weight)


func update_hud() -> void:
	var hud: Dictionary = view.hud
	var navigator := role == Controls.NAV
	var sector: String = view.sector
	heading.text = "%s  /  ROOM %s" % [SECTOR_NAMES[sector], room_code]
	player_role.text = role.to_upper()
	player_role.modulate = Color("95dcc9") if navigator else Color("fac590")
	bindings.text = "WASD  Move    ·    E  Interact    ·    C  Signals    ·    1 / 2 / 3  Symbols    ·    4  NOW"
	if navigator:
		bindings.text += "    ·    M  Tattoo"
	contact.text = "Partner in sight" if view.has("partner") else "Partner out of sight"
	if hud.in_cell:
		objective.text = "Leave your cell"
	elif sector == "courtyard":
		objective.text = "Follow the path south to the mess hall"
	elif sector == "mess_hall":
		objective.text = "Explore the mess hall"
	elif view.reunited:
		objective.text = "The courtyard gate is open"
	elif sector == "corridor":
		objective.text = "Wait for your partner at the courtyard gate"
	elif "A" in view.doors:
		objective.text = "Meet in the lower corridor"
	elif view.has("partner"):
		objective.text = "Relay one symbol to unlock the corridor"
	else:
		objective.text = "Find your partner at the gallery bars"

	var hints := PackedStringArray()
	if hud.in_cell:
		hints.append("E   Open your cell door" if hud.near_door else "Go to the cell door")
	elif sector == "cell_block" and not view.reunited and not navigator:
		match hud.panel:
			"active": hints.append("Enter 1 △   2 ○   3 □")
			"error": hints.append("Wrong symbol · try again")
			"accepted": hints.append("Accepted · corridor gates open")
			_:
				if hud.near_panel:
					hints.append("E   Open the panel")
	if navigator and not hud.clue.is_empty():
		hints.append("Tattoo  " + symbol_caption(hud.clue))
	if not hud.received.is_empty():
		hints.append("Received  " + symbol_caption(hud.received))
	if hud.signal_menu:
		hints.append("Send 1 △   2 ○   3 □   4 NOW")
	elif not hud.feedback.is_empty():
		hints.append(hud.feedback)
	if hints.is_empty():
		if sector == "courtyard":
			hints.append("The crate stacks block line of sight")
		elif sector == "mess_hall":
			hints.append("The north doorway leads back to the courtyard")
		elif "Y" in view.doors:
			hints.append("The passage is open in both directions")
		elif "A" in view.doors:
			hints.append("Both players must reach the lower corridor")
		else:
			hints.append("Use M to read your tattoo" if navigator else "Find the panel in your gallery")
	status.text = "    ·    ".join(hints)


func symbol_caption(symbol: String) -> String:
	return "%s %s" % [ICONS[symbol], symbol] if ICONS.has(symbol) else symbol
