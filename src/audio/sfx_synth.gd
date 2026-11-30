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
		"grave_break", "warden_slam", "bell_chime", "pickup", "parry",
		"heavy_swing", "enemy_attack", "enemy_die", "spitter_cast",
		"crow_swoop", "footstep", "jump", "land", "dodge",
		"ui_focus", "ui_confirm", "ui_back"]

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

static func build_ambience() -> AudioStreamWAV:
	var dur: float = 5.0
	var frames: int = int(dur * RATE)
	var buf := PackedFloat32Array()
	buf.resize(frames)
	# Haunted wind: one-pole filtered noise under a slow loop-phased swell.
	var lp: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 1379
	for i in frames:
		var t: float = float(i) / RATE
		var swell: float = 0.5 + 0.5 * sin(TAU * t / dur)
		lp += 0.035 * (rng.randf_range(-1.0, 1.0) - lp)
		buf[i] += lp * 1.5 * (0.3 + 0.7 * swell)
	# Cathedral pad: D-minor drone. Frequencies complete whole cycles in
	# 5 s (73.4*5=367, 110*5=550, 146.8*5=734, 174.6*5=873) so the loop
	# join is click-free; a 0.3 s end->start crossfade smooths the wind.
	var notes: Array = [73.4, 110.0, 146.8, 174.6]
	for ni in notes.size():
		var fq: float = notes[ni]
		var ph: float = TAU * float(ni) * 0.37
		for i in frames:
			var t: float = float(i) / RATE
			buf[i] += 0.05 * sin(TAU * fq * t + ph) * (0.85 + 0.15 * sin(TAU * t / dur + ph))
	var fade: int = int(0.3 * RATE)
	for j in fade:
		var k: float = float(j) / float(fade)
		buf[frames - fade + j] = lerpf(buf[frames - fade + j], buf[j], k)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream

static func _render(cue: String) -> PackedFloat32Array:
	var dur: float = 0.3
	match cue:
		"shield_break", "warden_slam": dur = 0.55
		"armor_upgrade": dur = 0.45
		"bell_chime": dur = 0.7
		"pickup": dur = 0.22
		"parry": dur = 0.3
		"grave_break", "armor_strip": dur = 0.4
		"enemy_die", "crow_swoop": dur = 0.5
		"spitter_cast": dur = 0.4
		"footstep": dur = 0.12
		"jump", "land": dur = 0.18
		"ui_focus": dur = 0.1
		"ui_confirm", "ui_back": dur = 0.16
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
		"parry":
			_add_tone(buf, 0.0, 2093.0, 2093.0, 0.22, 0.4, 14.0)
			_add_tone(buf, 0.0, 2960.0, 2960.0, 0.16, 0.28, 16.0)
			_add_noise(buf, 0.0, 0.03, 0.5, 0.2)
		"bell_chime":
			_add_tone(buf, 0.0, 1568.0, 1568.0, 0.6, 0.4, 6.0)
			_add_tone(buf, 0.0, 2093.0, 2093.0, 0.45, 0.26, 7.0)
			_add_tone(buf, 0.0, 2637.0, 2637.0, 0.3, 0.16, 8.0)
		"pickup":
			_add_tone(buf, 0.0, 880.0, 880.0, 0.1, 0.3, 10.0)
			_add_tone(buf, 0.05, 1318.0, 1318.0, 0.16, 0.3, 9.0)
		"grave_break":
			_add_noise(buf, 0.0, 0.3, 0.8, 0.8)
			_add_tone(buf, 0.0, 140.0, 65.0, 0.25, 0.6, 12.0)
		"warden_slam":
			_add_tone(buf, 0.0, 62.0, 29.0, 0.5, 1.0, 7.0)
			_add_noise(buf, 0.0, 0.4, 0.5, 0.75)
		"heavy_swing":
			_add_noise(buf, 0.0, 0.2, 0.55, 0.35)
			_add_tone(buf, 0.0, 300.0, 90.0, 0.2, 0.3, 12.0)
		"enemy_attack":
			_add_noise(buf, 0.0, 0.22, 0.5, 0.3)
			_add_tone(buf, 0.0, 700.0, 200.0, 0.18, 0.2, 14.0)
		"enemy_die":
			_add_noise(buf, 0.0, 0.35, 0.7, 0.55)
			_add_tone(buf, 0.02, 160.0, 55.0, 0.4, 0.65, 9.0)
		"spitter_cast":
			_add_tone(buf, 0.0, 280.0, 880.0, 0.3, 0.35, 6.0)
			_add_tone(buf, 0.06, 560.0, 1250.0, 0.22, 0.2, 7.0)
		"crow_swoop":
			_add_tone(buf, 0.0, 2100.0, 1250.0, 0.4, 0.4, 5.0)
			_add_tone(buf, 0.13, 1500.0, 900.0, 0.28, 0.3, 6.0)
		"footstep":
			_add_noise(buf, 0.0, 0.07, 0.5, 0.7)
			_add_tone(buf, 0.0, 95.0, 60.0, 0.08, 0.5, 30.0)
		"jump":
			_add_noise(buf, 0.0, 0.14, 0.3, 0.3)
			_add_tone(buf, 0.0, 300.0, 640.0, 0.14, 0.16, 10.0)
		"land":
			_add_noise(buf, 0.0, 0.1, 0.6, 0.65)
			_add_tone(buf, 0.0, 82.0, 45.0, 0.14, 0.8, 18.0)
		"dodge":
			_add_noise(buf, 0.0, 0.24, 0.42, 0.45)
		"ui_focus":
			_add_tone(buf, 0.0, 1250.0, 1250.0, 0.06, 0.25, 25.0)
		"ui_confirm":
			_add_tone(buf, 0.0, 880.0, 880.0, 0.07, 0.28, 20.0)
			_add_tone(buf, 0.05, 1319.0, 1319.0, 0.1, 0.28, 16.0)
		"ui_back":
			_add_tone(buf, 0.0, 620.0, 440.0, 0.1, 0.26, 18.0)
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
