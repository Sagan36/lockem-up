extends Node

# Short original sine tones. No audio files, microphone, or network required.
const RATE := 22050
var muted := false
var sounds := {}


func _ready() -> void:
	for name in ["signal", "error", "accept", "open", "win", "alert", "click"]:
		var notes: Array = {
			"signal": [680, 930],
			"error": [248, 166],
			"accept": [440, 554, 660],
			"open": [330, 494, 660, 988],
			"win": [440, 554, 660, 880, 1109, 1320],
			"alert": [349, 261, 196, 146],
			"click": [480],
		}[name]
		var audio := AudioStreamPlayer.new()
		audio.stream = synth(notes, 0.06 if name in ["click", "signal"] else 0.115)
		audio.volume_db = -13
		add_child(audio)
		sounds[name] = audio


func synth(notes: Array, duration: float) -> AudioStreamWAV:
	var voice := AudioStreamWAV.new()
	voice.format = AudioStreamWAV.FORMAT_16_BITS
	voice.mix_rate = RATE
	var frames := int(RATE * duration)
	var data := PackedByteArray()
	data.resize(frames * notes.size() * 2)
	for i in notes.size():
		for j in frames:
			var t := float(j) / RATE
			var envelope := sin(PI * j / frames)
			var sample := sin(TAU * t * notes[i]) * envelope * envelope
			data.encode_s16((i * frames + j) * 2, int(sample * 26000))
	voice.data = data
	return voice


func compare(old: Dictionary, now: Dictionary, role := "") -> void:
	if muted or now.mode == "paused":
		return
	var cue := ""
	var mine: String = role if role else "Smuggler"
	var feedback: String = now.hud[mine].feedback
	if now.mode == "won" and old.mode != "won":
		cue = "win"
	elif now.caught and not old.caught:
		cue = "alert"
	elif now.open and not old.open:
		cue = "open"
	elif (now.armed and not old.armed) or now.stage > old.stage:
		cue = "accept"
	elif (
		now.missed > old.missed
		or (feedback.begins_with("Wrong") and old.hud[mine].feedback != feedback)
	):
		cue = "error"
	elif now.sent > old.sent:
		cue = "signal"
	elif (
		now.hud.Smuggler.get("slots", []).size() > old.hud.Smuggler.get("slots", []).size()
		or (now.hold > 0 and old.hold == 0)
	):
		cue = "click"
	if cue != "":
		sounds[cue].play()
