extends RefCounted

# One connection per player. JSON carries game messages and binary packets carry voice.
signal waiting(code: String)
signal snapshot(value: Dictionary)
signal audio(data: PackedByteArray)
signal failed(message: String)

var socket := WebSocketPeer.new()
var request := {}
var deadline := 0
var playing := false
var game := ""


func connect_room(url: String, code: String) -> void:
	var host := url.trim_prefix("ws://").get_slice("/", 0).get_slice(":", 0)
	var local := (
		url.begins_with("ws://") and host in ["127.0.0.1", "localhost"] and not url.contains("@")
	)
	if not url.begins_with("wss://") and not local:
		failed.emit(
			"Use a secure wss:// server address. Plain ws:// is only available on this computer."
		)
		return
	request = {"type": "create"} if code.is_empty() else {"type": "join", "code": code}
	if not game.is_empty():
		request["game"] = game
	deadline = Time.get_ticks_msec() + 12000
	socket.heartbeat_interval = 5.0
	if socket.connect_to_url(url) != OK:
		failed.emit("Check the server address and try again.")


func close() -> void:
	socket.close()
	playing = false


func poll() -> void:
	socket.poll()
	var now := Time.get_ticks_msec()
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN and not request.is_empty():
		socket.set_no_delay(true)
		if socket.send_text(JSON.stringify(request)) != OK:
			failed.emit("Could not send the room request.")
			return
		request.clear()
	while socket.get_available_packet_count() > 0:
		var data := socket.get_packet()
		if not socket.was_string_packet():
			if playing and data.size() == 641:
				audio.emit(data)
			continue
		var value: Variant = JSON.parse_string(data.get_string_from_utf8())
		if not value is Dictionary:
			failed.emit("Invalid server response.")
			return
		match value.get("type"):
			"waiting" when not playing:
				deadline = now + 610000
				waiting.emit(value.code)
			"ready" when not playing:
				var correct_game: bool = (
					value.has("room") if game.is_empty() else value.get("game") == game
				)
				if not value.get("role") in ["Navigator", "Smuggler"] or not correct_game:
					failed.emit("Incompatible game server.")
					return
				playing = true
				deadline = now + 8000
				snapshot.emit(value)
			"state" when playing:
				deadline = now + 8000
				snapshot.emit(value)
			"error":
				failed.emit(str(value.get("message", "Room unavailable.")))
				return
			_:
				failed.emit("This server is incompatible with the game.")
				return
	if socket.get_ready_state() == WebSocketPeer.STATE_CLOSED and socket.get_close_code() == 4000:
		failed.emit(socket.get_close_reason())
	elif socket.get_ready_state() == WebSocketPeer.STATE_CLOSED or now > deadline:
		failed.emit(
			(
				"Room disconnected."
				if playing
				else "Could not reach the room. Check the address and server."
			)
		)


func send_input(frame: Dictionary, role: String) -> void:
	var message: Dictionary = frame[role]
	message.type = "input"
	if frame.has("menu"):
		message.menu = frame.menu
	if socket.send_text(JSON.stringify(message)) != OK:
		failed.emit("Connection interrupted. Please rejoin.")


func send_audio(data: PackedByteArray) -> void:
	# Leave room for keyboard input when the uplink stalls.
	if playing and socket.get_current_outbound_buffered_amount() < 4096:
		socket.put_packet(data)
