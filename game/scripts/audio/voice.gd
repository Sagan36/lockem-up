extends Node

signal packet(data: PackedByteArray)

const RATE := 16000
const SAMPLES := 320  # One 20 ms packet, signed 16-bit mono.
const SILENCE_RMS := 0.003
const IDLE := "Hold V to talk"

var status := IDLE
var level := 0.0
var receiving := false
var mic := AudioStreamPlayer.new()
var speaker := AudioStreamPlayer.new()
var capture := AudioEffectCapture.new()
var talking := false
var last_input := 0
var last_voice := 0
var last_packet := 0
var queued := PackedVector2Array()
var playback: AudioStreamGeneratorPlayback


func _ready() -> void:
	mic.stream = AudioStreamMicrophone.new()
	add_child(mic)
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = RATE
	stream.buffer_length = 0.12
	speaker.stream = stream
	add_child(speaker)


func set_talking(active: bool) -> void:
	if talking == active:
		return
	talking = active
	if not active:
		mic.stop()
		capture.clear_buffer()
		level = 0.0
		status = IDLE
		return
	if mic.bus == &"Master":
		# Capture before the bus mute, so the player never monitors their own mic.
		var bus := AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(bus, "VoiceIn%d" % get_instance_id())
		AudioServer.set_bus_mute(bus, true)
		AudioServer.add_bus_effect(bus, capture)
		mic.bus = AudioServer.get_bus_name(bus)
	capture.clear_buffer()
	last_input = Time.get_ticks_msec()
	last_voice = -1000
	status = "Listening…"
	mic.play()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if talking:
		capture_voice(now)
	else:
		level = move_toward(level, 0.0, 0.15)
	receiving = now - last_packet < 200

	# Prebuffer a second packet for jitter, but play isolated syllables too.
	if now - last_packet > 180:
		queued.clear()
		if playback:
			speaker.stop()
			playback = null
	elif not queued.is_empty() and now - last_packet >= 35:
		start_playback()


func capture_voice(now: int) -> void:
	var count := roundi(AudioServer.get_mix_rate() * SAMPLES / RATE)
	var excess := capture.get_frames_available() - count * 6
	if excess > 0:
		# Prefer recent speech after a rendering stall.
		capture.get_buffer(excess)
	while capture.can_get_buffer(count):
		var data := encode(capture.get_buffer(count))
		if not data.is_empty():
			last_voice = now
			packet.emit(data)
			if not talking:
				return
	if now - last_input > 1500:
		status = "No mic input"
	elif now - last_voice < 180:
		status = "Speaking"
	else:
		status = "Listening…"


func encode(frames: PackedVector2Array) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(SAMPLES * 2)
	var energy := 0.0
	var ratio := float(frames.size()) / SAMPLES
	for i in SAMPLES:
		# Average both channels and the contributing samples at the device rate.
		var start := floori(i * ratio)
		var end := maxi(start + 1, floori((i + 1) * ratio))
		var sample := 0.0
		for j in range(start, end):
			var frame := frames[j]
			sample += frame.x + frame.y
		sample = clampf(sample / (2 * (end - start)), -1.0, 1.0)
		energy += sample * sample
		data.encode_s16(i * 2, roundi(sample * 32767))
	if energy > 0.0:
		last_input = Time.get_ticks_msec()
	var rms := sqrt(energy / float(SAMPLES))
	level = lerpf(level, clampf(rms * 14.0, 0.0, 1.0), 0.45)
	return data if energy >= SAMPLES * SILENCE_RMS * SILENCE_RMS else PackedByteArray()


func receive(data: PackedByteArray) -> void:
	if data.size() != 1 + SAMPLES * 2 or data[0] == 0:
		return
	var frames := PackedVector2Array()
	frames.resize(SAMPLES)
	var scale := data[0] / (255.0 * 32768.0)
	for i in SAMPLES:
		frames[i] = Vector2.ONE * (data.decode_s16(1 + i * 2) * scale)
	last_packet = Time.get_ticks_msec()
	if playback:
		if playback.can_push_buffer(SAMPLES) and playback.push_buffer(frames):
			return
		# Drop a backlogged queue in favour of live audio.
		speaker.stop()
		playback = null
	queued.append_array(frames)
	if queued.size() >= 2 * SAMPLES:
		start_playback()


func start_playback() -> void:
	speaker.play()
	playback = speaker.get_stream_playback()
	playback.push_buffer(queued)
	queued.clear()


func reset() -> void:
	set_talking(false)
	speaker.stop()
	playback = null
	queued.clear()


func _exit_tree() -> void:
	reset()
	var bus := AudioServer.get_bus_index(mic.bus)
	if bus > 0:
		AudioServer.remove_bus(bus)
