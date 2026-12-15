extends SceneTree

# Substitute a tone for the physical mic. Exercise Godot's audio buses, the
# packet format, distance gain, and playback without recording the tester.
const Voice := preload("res://scripts/audio/voice.gd")
var voice := Voice.new()
var packets: Array[PackedByteArray] = []
var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message)
		failed = true


func peak(frames: PackedVector2Array) -> float:
	var maximum := 0.0
	for frame in frames:
		maximum = maxf(maximum, absf(frame.x))
	return maximum


func run() -> void:
	var buses := AudioServer.bus_count
	root.add_child(voice)
	voice.packet.connect(func(data: PackedByteArray): packets.append(data))
	var silence := PackedVector2Array()
	silence.resize(960)
	check(voice.encode(silence).is_empty(), "Silence must not send packets")
	for count in [882, 960]:
		var frames := PackedVector2Array()
		frames.resize(count)
		frames.fill(Vector2(-0.25, -0.75))
		var data := voice.encode(frames)
		check(data.size() == 640 and data.decode_s16(638) == -16384, "20 ms signed mono")

	var output := AudioEffectCapture.new()
	output.buffer_length = 0.5
	AudioServer.add_bus_effect(0, output)
	var cues := preload("res://scripts/audio/cues.gd").new()
	voice.mic.stream = cues.synth([440], 0.22)
	cues.free()
	voice.set_talking(true)
	await create_timer(0.27).timeout
	voice.set_talking(false)
	check(packets.size() >= 4, "Muted capture bus receives the synthetic mic")
	check(peak(output.get_buffer(output.get_frames_available())) == 0, "No local echo")
	var count := packets.size()
	await create_timer(0.06).timeout
	check(count == packets.size() and not voice.mic.playing, "Release stops transmission")
	voice.receive(PackedByteArray([255, 0]))
	check(voice.queued.is_empty(), "Invalid packet discarded")
	if count >= 4:
		var data := PackedByteArray([64])
		data.append_array(packets[floori(count * 0.5)])
		voice.receive(data)
		check(not voice.speaker.playing, "Jitter buffer")
		voice.receive(data)
		check(voice.speaker.playing, "Start playback with two packets")
		await create_timer(0.16).timeout
		var level := peak(output.get_buffer(output.get_frames_available()))
		check(level > 0.08 and level < 0.23, "Reduced playback level %f" % level)
	voice.reset()
	check(not voice.speaker.playing and voice.queued.is_empty(), "No audio after reset")
	voice.free()
	check(AudioServer.bus_count == buses, "Release microphone bus")
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	# Let the audio thread finish releasing the stopped streams.
	await create_timer(0.3).timeout
	if not failed:
		print("PASS voice capture, silence gate, packet format, proximity gain and cleanup")
	quit(1 if failed else 0)
