class_name DeadState
extends RefCounted
## The dramatic death beat: the corpse stays where it fell while
## the toll, fade and EMBER EXTINGUISHED banner play (~1.85 s —
## long enough for the banner to sit at full opacity ~0.85 s),
## then the shrine respawn completes and control returns. On
## game over it never completes — the FALLEN overlay owns the
## screen until RETRY reloads the stage. Headless/test runs never
## enter this state (PlayerCombat.die takes the instant path).

var timer: float = 0.0

func enter(p) -> void:
	timer = 0.0
	p.attack_buffered = false
	p.heavy_buffered = false
	p.plunge_requested = false
	p.dodge_buffered = false

func physics_update(p, delta: float) -> String:
	p.apply_horizontal(delta, 0.0)
	if p.game_over_active:
		return ""
	timer += delta
	if timer >= 1.85:
		p.complete_respawn()
		return "locomotion"
	return ""
