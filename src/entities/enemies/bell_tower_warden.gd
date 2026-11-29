class_name BellTowerWarden
extends EnemyBase
## Mini-boss: slow bell-hammer slam -> expanding shockwave ring, then a
## long exposed recovery (stagger) where hits deal double damage.

const ShockwaveScene := preload("res://src/entities/enemies/shockwave.tscn")
signal boss_died
signal hp_changed(hp: int, hp_max: int)
signal slam_impacted(world_pos: Vector3)

## Stage 1 is an elite gatekeeper skirmish, not an Act Boss: no boss
## HP bar (Act Bosses at the end of Stage 4 set this to true). Its
## state reads diegetically — wound darkening + violet wound sparks.
@export var show_boss_bar: bool = false

var _spark_t: float = 0.0

func _init() -> void:
	hp_max = 95
	move_speed = 1.4
	attack_range = 2.6
	aggro_range = 16.0
	spirit_value = 25
	gold_value = 100
	telegraph_time = 0.8

func _physics_process(delta: float) -> void:
	super(delta)
	if dead or hp > hp_max * 0.5:
		return
	_spark_t -= delta
	if _spark_t <= 0.0:
		_spark_t = 0.4
		get_tree().call_group("combat_vfx", "spawn_wound_sparks", global_position)

func on_strike(_dist: float) -> void:
	slam_impacted.emit(global_position)
	var ring = ShockwaveScene.instantiate()
	get_parent().add_child(ring)
	ring.global_position = global_position
	ring.source_pos = global_position
	stagger = 2.0  # exposed recovery window after the slam

func take_hit(damage: int, attacker_pos: Vector3, opts: Dictionary = {}) -> bool:
	var dmg: int = damage
	if stagger > 0.3:
		dmg = damage * 2
	var was_dead: bool = dead
	var result: bool = super.take_hit(dmg, attacker_pos, opts)
	hp_changed.emit(maxi(hp, 0), hp_max)
	if not was_dead and dead:
		boss_died.emit()
	return result
