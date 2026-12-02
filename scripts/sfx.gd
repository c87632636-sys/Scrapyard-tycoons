class_name Sfx
extends Node
## Every sound in the game, worked out in code when first needed, so there are no audio files.

const RATE := 22050

static var _made := {}

var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _loops := {}


func _ready() -> void:
	for i in 14:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)


## Plays a one-off sound. `loud` is 0 to 1.
func play(name_: String, loud := 1.0, pitch := 1.0) -> void:
	if not Profile.settings.get("sound", true) or loud < 0.03 or _voices.is_empty():
		return
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = stream(name_)
	voice.volume_db = linear_to_db(clampf(loud, 0.0, 1.0))
	voice.pitch_scale = pitch
	voice.play()


## Keeps a looping sound going at a given strength; call every frame.
func loop(name_: String, loud: float, pitch := 1.0) -> void:
	if not _loops.has(name_):
		var voice := AudioStreamPlayer.new()
		voice.stream = stream(name_)
		add_child(voice)
		_loops[name_] = voice
	var player: AudioStreamPlayer = _loops[name_]
	if not Profile.settings.get("sound", true) or loud < 0.02:
		player.stop()
		return
	player.volume_db = linear_to_db(clampf(loud, 0.0, 1.0))
	player.pitch_scale = clampf(pitch, 0.3, 3.0)
	if not player.playing:
		player.play()


static func stream(name_: String) -> AudioStreamWAV:
	if not _made.has(name_):
		_made[name_] = _make(name_)
	return _made[name_]


static func _make(name_: String) -> AudioStreamWAV:
	var seconds: float = {"shot": 0.16, "hit": 0.07, "boom": 1.3, "pickup": 0.28, "buy": 0.4, "horn": 1.4, "engine": 1.0,
			"hurt": 0.12, "step": 0.09}.get(name_, 0.2)
	var count := int(seconds * RATE)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name_)
	var low := 0.0
	for i in count:
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		var v := 0.0
		match name_:
			"shot":
				low = lerpf(low, noise, 0.5)
				v = low * exp(-t * 32.0) * 0.8 + sin(TAU * (150.0 - t * 500.0) * t) * exp(-t * 26.0) * 0.5
			"hit":
				v = noise * exp(-t * 70.0) * 0.5 + sin(TAU * 900.0 * t) * exp(-t * 55.0) * 0.3
			"hurt":
				low = lerpf(low, noise, 0.25)
				v = low * exp(-t * 35.0) * 0.9 + sin(TAU * 220.0 * t) * exp(-t * 40.0) * 0.4
			"boom":
				low = lerpf(low, noise, 0.08)
				v = low * exp(-t * 3.2) * 2.2 + sin(TAU * (58.0 - t * 22.0) * t) * exp(-t * 4.0) * 0.6
			"pickup":
				var note := 620.0 if t < 0.11 else 930.0
				v = sin(TAU * note * t) * 0.35 * exp(-fmod(t, 0.11) * 12.0)
			"buy":
				var note: float = [392.0, 523.0, 659.0][mini(int(t / 0.11), 2)]
				v = (sin(TAU * note * t) + 0.3 * sin(TAU * note * 2.0 * t)) * 0.28 * minf((seconds - t) * 6.0, 1.0)
			"horn":
				for note: float in [233.0, 294.0, 349.0]:
					v += (fmod(t * note, 1.0) - 0.5) * 0.22
				v *= minf(t * 12.0, 1.0) * minf((seconds - t) * 4.0, 1.0)
			"step":
				low = lerpf(low, noise, 0.18)
				v = low * exp(-t * 55.0) * 0.8
			"engine":
				# whole numbers of cycles in one second, so the loop has no click
				low = lerpf(low, noise, 0.06)
				var fire := fmod(t * 46.0, 1.0)
				v = (fire - 0.5) * 0.42 + sin(TAU * 23.0 * t) * 0.3 + sin(TAU * 92.0 * t) * 0.1 + low * 0.35 * (1.0 - fire)
		bytes.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	if name_ == "engine":
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = count
	return wav
