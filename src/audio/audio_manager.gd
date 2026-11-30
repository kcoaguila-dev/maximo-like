class_name AudioManager
extends Node
## Signal-driven audio: SFX pool (14 players), ambience, and the
## looping gothic BGM. Subscribes via audio_hooks.gd and never
## mutates gameplay state. Cue sources: res://assets/audio/<cue>
## .ogg|.wav recordings when present, else SfxSynth placeholders.
## Volumes come from GameSettings (BGM also drives ambience);
## the BGM ducks -6 dB while the tree is paused (menus).

var cfg: TuningConfig
var streams: Dictionary = {}
var pool: Array = []
var cue_log: Array = []
var last_cue: String = ""
var ambience_player: AudioStreamPlayer
var bgm_player: AudioStreamPlayer
var _last_tier: int = -1
var _low_hp_frame: int = -1
var _player: Node = null
var _last_state: String = ""
var _step_t: float = 0.0
var _fall_min: float = 0.0
var _duck: float = 0.0
## LootOrb chime chain (Phase B): pickups landing inside
## cfg.orb_chime_window of the previous one climb the pitch.
var _chime_chain: int = 0
var _chime_last_msec: int = -1000000
var last_pickup_pitch: float = 1.0
var _bgm_base_db: float = 0.0
var _vol_bgm: float = -1.0
var _vol_sfx: float = -1.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("audio_manager")
	GameSettings.ensure_loaded()
	cfg = load("res://config/tuning.tres")
	for i in 14:
		var pl := AudioStreamPlayer.new()
		add_child(pl)
		pool.append(pl)
	for cue in SfxSynth.cue_names():
		streams[cue] = _load_or_synth(cue)
	ambience_player = AudioStreamPlayer.new()
	ambience_player.stream = _load_ambience()
	add_child(ambience_player)
	ambience_player.play()
	bgm_player = AudioStreamPlayer.new()
	bgm_player.stream = _load_bgm()
	add_child(bgm_player)
	if bgm_player.stream != null:
		bgm_player.play()
	_apply_volumes()
	# World hookup is DEFERRED (and retried in _process): this
	# node readies before the Player and the enemies in tree
	# order, and their groups only fill in their own _ready —
	# scanning here found an empty world, and the shipped stage
	# played BGM with every signal-driven cue unconnected.
	_connect_world.call_deferred()

var _world_connected: bool = false

func _connect_world() -> void:
	if _world_connected:
		return
	var players: Array = get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return
	_world_connected = true
	AudioHooks.connect_player(self, players[0])
	for e in get_tree().get_nodes_in_group("enemies"):
		AudioHooks.connect_enemy(self, e)
	for b in get_tree().get_nodes_in_group("breakable"):
		if b.has_signal("shattered"):
			b.shattered.connect(func() -> void: play("grave_break"))

## Late-spawned enemies (Ambush Graves) hook their cues here.
func hook_enemy(e) -> void:
	AudioHooks.connect_enemy(self, e)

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

func _load_bgm() -> AudioStream:
	var path := "res://assets/audio/bgm_stage1.ogg"
	if not ResourceLoader.exists(path):
		return null
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		# Ogg Vorbis loops via the `loop` bool (offset 0 = the
		# whole file, which is how the track was composed).
		s.loop = true
	return s

func _input(_event: InputEvent) -> void:
	# WebGL audio unlock: if the browser held playback at boot,
	# the first interaction (re)starts the BGM.
	if bgm_player != null and bgm_player.stream != null and not bgm_player.playing:
		bgm_player.play()

func _process(delta: float) -> void:
	if not _world_connected:
		_connect_world()
	if GameSettings.bgm_volume != _vol_bgm or GameSettings.sfx_volume != _vol_sfx:
		_apply_volumes()
	var duck_target: float = -6.0 if get_tree().paused else 0.0
	_duck = move_toward(_duck, duck_target, delta * 24.0)
	if bgm_player != null:
		bgm_player.volume_db = _bgm_base_db + _duck
	_poll_player(delta)

## Read-only player polling for the sounds no signal announces:
## footsteps, jump, hard landing, and the dodge whoosh.
func _poll_player(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var st: String = _player.fsm.current_name
	if st == "dead":
		return
	if st != _last_state:
		if st == "dodge":
			play("dodge")
		elif st == "aerial" and _last_state != "plunge" and _player.velocity.y > 2.0:
			play("jump")
		elif _last_state == "aerial" and _player.is_on_floor() and _fall_min < -9.0:
			play("land")
		_last_state = st
		_fall_min = 0.0
	if not _player.is_on_floor():
		_fall_min = minf(_fall_min, _player.velocity.y)
		return
	_step_t -= delta
	var h := Vector2(_player.velocity.x, _player.velocity.z).length()
	if st == "locomotion" and h > 2.0 and _step_t <= 0.0:
		_step_t = 0.30
		play("footstep", randf_range(0.92, 1.08))

func _apply_volumes() -> void:
	_vol_bgm = GameSettings.bgm_volume
	_vol_sfx = GameSettings.sfx_volume
	var sfx_db: float = linear_to_db(maxf(_vol_sfx, 0.001))
	for pl in pool:
		pl.volume_db = sfx_db
	_bgm_base_db = linear_to_db(maxf(_vol_bgm, 0.001))
	if ambience_player != null:
		ambience_player.volume_db = _bgm_base_db - 10.0

func _on_enemy_damaged(low_hp: bool) -> void:
	if low_hp:
		_low_hp_frame = Engine.get_physics_frames()

## Pickup chime with escalation (Phase B): each orb collected
## within cfg.orb_chime_window of the last raises the pitch by
## cfg.orb_chime_step, capped at cfg.orb_chime_max_mult; a quiet
## gap longer than the window resets the chain to the base note.
func play_pickup() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _chime_last_msec <= int(cfg.orb_chime_window * 1000.0):
		_chime_chain += 1
	else:
		_chime_chain = 0
	_chime_last_msec = now
	last_pickup_pitch = minf(1.0 + cfg.orb_chime_step * float(_chime_chain),
			cfg.orb_chime_max_mult)
	play("pickup", last_pickup_pitch)

func play(cue: String, pitch_mult: float = 1.0) -> void:
	if not streams.has(cue):
		return
	last_cue = cue
	cue_log.append(cue)
	if cue_log.size() > 48:
		cue_log.pop_front()
	for pl in pool:
		if not pl.playing:
			pl.stream = streams[cue]
			pl.pitch_scale = randf_range(1.0 - cfg.sfx_pitch_variance, 1.0 + cfg.sfx_pitch_variance) * pitch_mult
			pl.play()
			return
