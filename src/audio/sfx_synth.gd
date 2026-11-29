class_name SfxSynth
extends RefCounted
## Procedural placeholder SFX: every cue is synthesized in memory as a
## 16-bit mono AudioStreamWAV, so the game has full audio feedback with
## ZERO external files. Real recordings (ElevenLabs .wav/.ogg) override
## these 1:1 via AudioManager's assets/audio/ lookup — no code changes.

const RATE: int = 22050

static func cue_names() -> Array:
	return ["swing", "hit_bone", "hit_heavy", "plunge_bounce", "shield_clang",
		"shield_break", "armor_strip", "armor_upgrade", "shield_throw",
		"grave_break", "warden_slam", "bell_chime"]

static func build(cue: String) -> AudioStreamWAV:
	var buf: PackedFloat32Array = _render(cue)
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	return stream

static func _render(cue: String) -> PackedFloat32Array:
	var dur: float = 0.3
	match cue:
		"shield_break", "warden_slam": dur = 0.55
		"armor_upgrade": dur = 0.45
		"bell_chime": dur = 0.7
		"grave_break", "armor_strip": dur = 0.4
	var buf := PackedFloat32Array()
	buf.resize(int(dur * RATE))
	match cue:
		"swing":
			_add_noise(buf, 0.0, 0.12, 0.45, 0.25)
			_add_tone(buf, 0.0, 900.0, 280.0, 0.09, 0.16, 26.0)
		"hit_bone":
			_add_noise(buf, 0.0, 0.05, 0.8, 0.5)
			_add_tone(buf, 0.0, 185.0, 90.0, 0.12, 0.7, 22.0)
		"hit_heavy":
			_add_tone(buf, 0.0, 112.0, 52.0, 0.25, 0.95, 13.0)
			_add_noise(buf, 0.0, 0.15, 0.5, 0.6)
		"plunge_bounce":
			_add_tone(buf, 0.0, 250.0, 680.0, 0.18, 0.6, 11.0)
		"shield_clang":
			_add_tone(buf, 0.0, 1244.0, 1244.0, 0.2, 0.32, 20.0)
			_add_tone(buf, 0.0, 1866.0, 1866.0, 0.16, 0.22, 24.0)
			_add_tone(buf, 0.0, 2489.0, 2489.0, 0.12, 0.15, 28.0)
		"shield_break":
			_add_tone(buf, 0.0, 1244.0, 900.0, 0.2, 0.35, 16.0)
			_add_noise(buf, 0.02, 0.35, 0.6, 0.35)
			_add_tone(buf, 0.05, 220.0, 60.0, 0.3, 0.6, 12.0)
		"armor_strip":
			_add_tone(buf, 0.0, 720.0, 150.0, 0.3, 0.7, 10.0)
			_add_noise(buf, 0.0, 0.2, 0.4, 0.4)
		"armor_upgrade":
			_add_tone(buf, 0.0, 523.0, 523.0, 0.2, 0.4, 9.0)
			_add_tone(buf, 0.07, 659.0, 659.0, 0.2, 0.4, 9.0)
			_add_tone(buf, 0.14, 784.0, 784.0, 0.26, 0.45, 8.0)
		"shield_throw":
			_add_noise(buf, 0.0, 0.16, 0.4, 0.3)
			_add_tone(buf, 0.0, 300.0, 940.0, 0.2, 0.3, 12.0)
			_add_tone(buf, 0.02, 1244.0, 1244.0, 0.14, 0.14, 22.0)
		"bell_chime":
			_add_tone(buf, 0.0, 1568.0, 1568.0, 0.6, 0.4, 6.0)
			_add_tone(buf, 0.0, 2093.0, 2093.0, 0.45, 0.26, 7.0)
			_add_tone(buf, 0.0, 2637.0, 2637.0, 0.3, 0.16, 8.0)
		"grave_break":
			_add_noise(buf, 0.0, 0.3, 0.8, 0.8)
			_add_tone(buf, 0.0, 140.0, 65.0, 0.25, 0.6, 12.0)
		"warden_slam":
			_add_tone(buf, 0.0, 62.0, 29.0, 0.5, 1.0, 7.0)
			_add_noise(buf, 0.0, 0.4, 0.5, 0.75)
	return buf

## Adds a sine whose frequency glides f0 -> f1, with exponential decay.
static func _add_tone(buf: PackedFloat32Array, t0: float, f0: float, f1: float, dur: float, vol: float, decay: float) -> void:
	var start: int = int(t0 * RATE)
	var count: int = mini(int(dur * RATE), buf.size() - start)
	for i in count:
		var t: float = float(i) / RATE
		var frac: float = t / dur
		var freq: float = lerpf(f0, f1, frac)
		var phase: float = TAU * (f0 * t + (f1 - f0) * t * t / (2.0 * dur))
		buf[start + i] += sin(phase) * vol * exp(-decay * t)

## Adds filtered noise (one-pole smoothing), fixed seed for stable tests.
static func _add_noise(buf: PackedFloat32Array, t0: float, dur: float, vol: float, smooth: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var start: int = int(t0 * RATE)
	var count: int = mini(int(dur * RATE), buf.size() - start)
	var last: float = 0.0
	for i in count:
		var t: float = float(i) / RATE
		last = lerpf(rng.randf_range(-1.0, 1.0), last, smooth)
		buf[start + i] += last * vol * exp(-9.0 * t) * 2.2
