class_name PlayerDamage
extends RefCounted
## Damage-side resolution for the player (Phase E split of
## player_combat.gd): take_damage (guard/parry/block/hurt), the
## death sequence and the shrine respawn. PlayerCombat keeps
## one-line delegators so existing callers are untouched.

const GoldGraveScene := preload("res://src/world/prefabs/gold_grave.tscn")

## Returns "parried" / "blocked" / "hurt" / "dead" / "immune".
## kind == "shockwave" (ground slam rings) changes only the
## i-frame gate: the ring is answered by jumping, not rolling,
## so dodge-roll i-frames do not protect against it — only
## post-hit i-frames (hurt_invuln_left) do, which keeps a ring
## from double-dipping a player it just hit. Every other kind
## uses the shared invuln_left pool exactly as before.
## kind == "unblockable" (the Captain's crimson lunge-slam)
## skips the guard branch entirely: no parry, no block — the
## answer is spacing or a dodge, never the shield.
static func take_damage(p, tiers: int, from_pos: Vector3, kind: String = "") -> String:
	var immune: bool = p.hurt_invuln_left > 0.0 if kind == "shockwave" else p.invuln_left > 0.0
	if p.armor.is_dead() or immune or tiers <= 0:
		return "immune"
	if kind != "unblockable" and p.fsm.current_name == "guard" and not p.shield_broken and not p.shield_in_flight:
		var to_atk: Vector3 = from_pos - p.global_position
		to_atk.y = 0.0
		if to_atk.length() > 0.01 and PlayerAttacks.facing_dir(p).dot(to_atk.normalized()) > 0.3:
			if p.guard_age <= p.cfg.parry_window_seconds:
				# Perfect Parry: no durability lost, attacker staggered
				# (windup cancelled), shield durability restored,
				# hitstop snap.
				p.hitstop_left = p.cfg.parry_hitstop_seconds
				p.restore_shield(p.cfg.shield_parry_restore)
				for e in p.get_tree().get_nodes_in_group("enemies"):
					if not e.dead and e.global_position.distance_to(from_pos) <= 3.2:
						e.apply_stagger(p.cfg.parry_stagger_seconds)
				p.shield_blocked.emit(p.global_position, false)
				p.parry_landed.emit(p.global_position)
				# Tempest Counter synergy: the perfect parry
				# answers with free chain lightning.
				PlayerRelics.tempest_counter(p, from_pos)
				return "parried"
			var res: Dictionary = CombatMath.shield_after_block(p.shield_durability, p.cfg.block_durability_damage, p.cfg)
			p.shield_durability = float(res["durability"])
			p.shield_time_since_hit = 0.0
			if bool(res["broken"]):
				p.shield_broken = true
			p.shield_changed.emit(p.shield_durability, p.shield_broken)
			p.shield_blocked.emit(p.global_position, p.shield_broken)
			return "blocked"
	for i in tiers:
		p.armor.take_damage()
	p.armor_changed.emit(p.armor.tier, p.armor.hp(p.cfg))
	var away: Vector3 = p.global_position - from_pos
	away.y = 0.0
	if away.length() > 0.01:
		p.velocity = away.normalized() * p.cfg.hurt_knockback_horizontal
	p.velocity.y = p.cfg.hurt_knockback_upward
	if p.armor.is_dead():
		die(p)
		return "dead"
	p.hurt_left = p.cfg.hurt_stun_seconds
	p.invuln_left = p.cfg.post_hit_invuln_seconds
	p.hurt_invuln_left = p.cfg.post_hit_invuln_seconds
	p.fsm.transition("hurt", p)
	return "hurt"

static func die(p) -> void:
	# The void net and hazard basins call die() every frame while
	# the player is out of bounds — the sequence guard makes the
	# death fire exactly once.
	if p.death_seq >= 0.0:
		return
	p.died.emit()
	var kept: int = CombatMath.gold_kept_on_death(p.unbanked_gold, p.cfg)
	var dropped: int = p.unbanked_gold - kept
	if dropped > 0:
		var grave = GoldGraveScene.instantiate()
		grave.amount = dropped
		p.get_parent().add_child(grave)
		# Fair stakes (CONTROL_DOC #7): the grave must be reclaimable.
		# A death in acid or the void drops it on the last safe ground.
		var grave_pos: Vector3 = p.global_position
		if p.global_position.y < -2.6 or not p.is_on_floor():
			grave_pos = p.last_safe_ground_pos
		grave.global_position = grave_pos
	p.unbanked_gold = kept
	p.gold_changed.emit(p.unbanked_gold)
	p.lives -= 1
	p.lives_changed.emit(p.lives, p.cfg.max_lives)
	p.death_begun.emit(dropped)
	# Headless suites and test-locked players keep the original
	# instant respawn (and still hear game_over at 0 lives) so the
	# death tests stay fast and deterministic.
	var fast: bool = (p.input_locked_for_test or DisplayServer.get_name() == "headless") \
			and not p.dramatic_death_for_test
	if fast:
		if p.lives == 0:
			p.game_over.emit()
		respawn(p)
		p.fsm.transition("locomotion", p)
		return
	# Dramatic path: the corpse stays where it fell (Death_A via
	# the died signal, toll + fade via HUD/audio hooks) and
	# DeadState completes the shrine respawn at ~1.4 s.
	p.death_seq = 0.0
	p.invuln_left = 999.0
	p.hurt_invuln_left = 999.0
	# Full stop, vertical included: a corpse that keeps its
	# fall speed crosses void_kill_y mid-beat (the soft-lock
	# this pairs with in player_controller), and the camera
	# plunges into empty sky behind it. A death that STARTS
	# under the line (void/hazard) is lifted back above it so
	# the EMBER EXTINGUISHED beat plays framed on the world.
	p.velocity = Vector3.ZERO
	if p.global_position.y < p.cfg.void_kill_y + 1.0:
		var gp: Vector3 = p.global_position
		gp.y = p.cfg.void_kill_y + 1.0
		p.global_position = gp
	if p.lives <= 0:
		p.game_over_active = true
		p.game_over.emit()
	p.fsm.transition("dead", p)

## The shrine respawn itself: Silver armor, checkpoint, i-frames.
## Split from die() so the dramatic sequence can defer it; the
## caller owns the FSM transition back to locomotion.
static func respawn(p) -> void:
	p.death_seq = -1.0
	# The lethal-fall peak belongs to the life that fell; a
	# respawn starts a fresh stretch at the checkpoint's height
	# (a stale peak once killed a knight on his first landing
	# after respawning - the fall tests caught it).
	p.fall_peak_y = p.checkpoint_position.y
	# A shield thrown by the previous life never comes home to
	# this one. The generation bump retires the old discs'
	# return callbacks first, then the discs themselves are
	# freed, so a stale tree_exited landing after the new life
	# throws cannot clear its bookkeeping.
	p.life_generation += 1
	if p.get_parent() != null:
		for c in p.get_parent().get_children():
			if c is ShieldBoomerang and c.belongs_to(p):
				c.queue_free()
	p.shield_discs_out = 0
	p.shield_in_flight = false
	# The mesh mirrors the shield's real state: a shield that
	# died broken stays off the arm (repair is shrine-only) -
	# forcing visible=true here once re-armed a broken shield.
	var sm: Node3D = p.get_node_or_null("BodyPivot/Visual/ShieldMesh") as Node3D
	if sm != null:
		sm.visible = not p.shield_broken
	# The soul stance never survives death: the blade is back
	# on the knight's back at the checkpoint (charges are kept).
	p.soul_weapon_active = false
	p.armor.respawn()
	p.armor_changed.emit(p.armor.tier, p.armor.hp(p.cfg))
	p.invuln_left = p.cfg.post_hit_invuln_seconds
	p.hurt_invuln_left = p.cfg.post_hit_invuln_seconds
	p.global_position = p.checkpoint_position
	p.velocity = Vector3.ZERO
	p.respawned.emit()
