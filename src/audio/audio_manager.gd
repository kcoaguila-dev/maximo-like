class_name AudioManager
extends Node
## Signal-driven SFX player (Phase 5). Subscribes to gameplay feedback
## signals on ready and plays cues through a small AudioStreamPlayer pool.
## Signals up only: it never reads or mutates gameplay state beyond the
## signal payloads. Cue sources: res://assets/audio/<cue>.wav|.ogg when a
## real recording exists, otherwise the procedural SfxSynth placeholder.

var cfg: TuningConfig
var streams: Dictionary = {}
var pool: Array = []
var last_cue: String = ""
var _last_tier: int = -1
var ambience_player: AudioStreamPlayer
var _low_hp_frame: int = -1

func _ready() -> void:
	add_to_group("audio_manager")
	cfg = load("res://config/tuning.tres")
	for i in 8:
		var pl := AudioStreamPlayer.new()
		add_child(pl)
		pool.append(pl)
	for cue in SfxSynth.cue_names():
		streams[cue] = _load_or_synth(cue)
	ambience_player = AudioStreamPlayer.new()
	ambience_player.stream = _load_ambience()
	ambience_player.volume_db = -16.0
	add_child(ambience_player)
	ambience_player.play()
	var players: Array = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		_connect_player(players[0])
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_signal("slam_impacted"):
			e.slam_impacted.connect(func(_pos: Vector3) -> void: play("warden_slam"))
		if e.has_signal("damaged"):
			e.damaged.connect(_on_enemy_damaged)
		if e.has_signal("hit_blocked"):
			e.hit_blocked.connect(func(_pos: Vector3, broke: bool) -> void:
				play("shield_break" if broke else "shield_clang"))
	for b in get_tree().get_nodes_in_group("breakable"):
		if b.has_signal("shattered"):
			b.shattered.connect(func() -> void: play("grave_break"))

## Late-spawned enemies (Ambush Graves) hook their feedback signals here.
func hook_enemy(e) -> void:
	if e.has_signal("slam_impacted"):
		e.slam_impacted.connect(func(_pos: Vector3) -> void: play("warden_slam"))
	if e.has_signal("damaged"):
		e.damaged.connect(_on_enemy_damaged)
	if e.has_signal("hit_blocked"):
		e.hit_blocked.connect(func(_pos: Vector3, broke: bool) -> void:
			play("shield_break" if broke else "shield_clang"))

func _load_or_synth(cue: String) -> AudioStream:
	for ext in ["wav", "ogg"]:
		var path: String = "res://assets/audio/%s.%s" % [cue, ext]
		if ResourceLoader.exists(path):
			return load(path)
	return SfxSynth.build(cue)

func _load_ambience() -> AudioStream:
	for ext in ["ogg", "wav"]:
		var path: String = "res://assets/audio/ambience.%s" % ext
		if ResourceLoader.exists(path):
			return load(path)
	return SfxSynth.build_ambience()

func _connect_player(p) -> void:
	_last_tier = p.armor.tier
	p.swing_performed.connect(func(_step: int) -> void: play("swing"))
	p.shield_thrown.connect(func() -> void: play("shield_throw"))
	p.hit_landed.connect(func(_pos: Vector3, heavy: bool, plunge: bool) -> void:
		# A hit that just pushed its target to <= 50% HP crunches +12%
		# higher — damaged() fires inside take_hit, hit_landed right
		# after, same physics frame.
		var mult: float = 1.12 if _low_hp_frame == Engine.get_physics_frames() else 1.0
		play("hit_heavy" if (heavy or plunge) else "hit_bone", mult))
	p.plunge_bounced.connect(func(_pos: Vector3) -> void: play("plunge_bounce"))
	p.shield_blocked.connect(func(_pos: Vector3, broken: bool) -> void:
		play("shield_break" if broken else "shield_clang"))
	p.parry_landed.connect(func(_pos: Vector3) -> void: play("parry"))
	p.armor_changed.connect(func(tier: int, _hp: int) -> void:
		if _last_tier >= 0 and tier < _last_tier:
			play("armor_strip")
		elif _last_tier >= 0 and tier > _last_tier:
			play("armor_upgrade")
		_last_tier = tier)


func _on_enemy_damaged(low_hp: bool) -> void:
	if low_hp:
		_low_hp_frame = Engine.get_physics_frames()

func play(cue: String, pitch_mult: float = 1.0) -> void:
	if not streams.has(cue):
		return
	last_cue = cue
	for pl in pool:
		if not pl.playing:
			pl.stream = streams[cue]
			pl.pitch_scale = randf_range(1.0 - cfg.sfx_pitch_variance, 1.0 + cfg.sfx_pitch_variance) * pitch_mult
			pl.play()
			return
