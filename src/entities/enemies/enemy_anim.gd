class_name EnemyAnim
extends Node
## Animation driver for KayKit-rigged enemies. Created by EnemyBase
## when the visual carries an AnimationPlayer; plays the parent's
## attack-pattern clips, hit reactions (Hit_A/Hit_B alternating),
## Block_Hit on deflections, a first-aggro Taunt, block-advance
## locomotion, and the death collapse. Visual only: it reads parent
## state and never mutates gameplay.

var e: Node = null
var ap: AnimationPlayer = null
var _oneshot_left: float = 0.0
var _pre_freeze_speed: float = -1.0
var _hit_flip: bool = false
var _taunted: bool = false
var _was_broken: bool = false
var _was_staggered: bool = false

func _ready() -> void:
	e = get_parent()
	ap = e.get_node_or_null("Visual/AnimationPlayer") as AnimationPlayer
	if ap == null:
		queue_free()
		return
	e.attack_started.connect(_on_attack)
	e.damaged.connect(func(_low: bool) -> void:
		_hit_flip = not _hit_flip
		_start_oneshot("Hit_A" if _hit_flip else "Hit_B"))
	e.hit_blocked.connect(func(_pos: Vector3, broke: bool) -> void:
		if not broke:
			_start_oneshot("Block_Hit"))
	if e.has_signal("spat"):
		e.spat.connect(func() -> void: _start_oneshot("Spellcast_Shoot"))

func _play(clip: String, blend: float = 0.1) -> bool:
	if clip == "" or not ap.has_animation(clip):
		return false
	ap.play(clip, blend)
	ap.speed_scale = 1.0
	return true

func _start_oneshot(clip: String) -> void:
	if _play(clip):
		_oneshot_left = minf(ap.get_animation(clip).length, 1.1)

## Attack sync: scale the clip so its strike apex (~60% through a
## KayKit attack) lands exactly when the gameplay hit fires — at
## e.cur_telegraph. _oneshot_left tracks the SCALED duration so
## the pose neither freezes after the swing nor cuts it early.
func _on_attack(v: int) -> void:
	var clip: String = e.attack_clip(v)
	if clip == "" or not ap.has_animation(clip):
		return
	ap.play(clip, 0.06)
	var len: float = ap.get_animation(clip).length
	ap.speed_scale = clampf((len * 0.60) / maxf(e.cur_telegraph, 0.2), 0.9, 3.0)
	_oneshot_left = len / ap.speed_scale

func play_death() -> void:
	_oneshot_left = 0.0
	_play(e.death_clip(), 0.05)

func _process(delta: float) -> void:
	if e == null or not is_instance_valid(e) or ap == null or e.dead:
		return
	# Dual-sided hitstop (Phase B): while the parent is frozen,
	# the clip hangs mid-pose and the one-shot clock pauses; the
	# pre-freeze speed comes back untouched when it thaws.
	if e.get("hitstop_left") != null and float(e.hitstop_left) > 0.0:
		if ap.speed_scale != 0.0:
			_pre_freeze_speed = ap.speed_scale
		ap.speed_scale = 0.0
		return
	if _pre_freeze_speed >= 0.0:
		ap.speed_scale = _pre_freeze_speed
		_pre_freeze_speed = -1.0
	# Boneguard stagger bookkeeping runs even mid-one-shot so the
	# rising edge is never lost: a parry or shield crack that
	# staggers him (no HP lost, so no damaged signal) still earns
	# the Hit_B reaction the moment a reaction slot is free.
	var stag_edge: bool = false
	if e.get("shield_broken_guard") != null:
		var stag: bool = e.stagger > 0.0
		stag_edge = stag and not _was_staggered
		_was_staggered = stag
	if _oneshot_left > 0.0:
		_oneshot_left -= delta
		return
	if stag_edge:
		_start_oneshot("Hit_B")
		return
	# Boneguard shield-break reaction: Hit_B the moment it shatters.
	var broken = e.get("shield_broken_guard")
	if broken != null:
		if bool(broken) and not _was_broken:
			_was_broken = true
			_start_oneshot("Hit_B")
			return
		_was_broken = bool(broken)
	# First-aggro taunt (skeletons with the clip + the temperament).
	if not _taunted and e.has_taunt() and e.player != null \
			and is_instance_valid(e.player) \
			and e.global_position.distance_to(e.player.global_position) <= e.aggro_range:
		_taunted = true
		e.aggroed.emit()
		_start_oneshot("Taunt")
		return
	# Locomotion: block-advance for the Boneguard, walk, or idle.
	var target := "Idle"
	var h := Vector2(e.velocity.x, e.velocity.z).length()
	if e.block_advance() and not bool(broken) and h > 0.3 and e.windup < 0.0 \
			and e.strike_left < 0.0 and e.recover_left < 0.0:
		target = "Blocking"
	elif h > 0.6:
		target = "Walking_A"
	if ap.current_animation != target or not ap.is_playing():
		_play(target, 0.15)
