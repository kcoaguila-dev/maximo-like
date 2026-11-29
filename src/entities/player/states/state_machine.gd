class_name StateMachine
extends RefCounted
## Tiny FSM: states are RefCounted objects with
## physics_update(player, delta) -> String (next state name, "" = stay).

var states: Dictionary = {}
var current_name: String = ""
var current: RefCounted = null

func add(name: String, state: RefCounted) -> void:
	states[name] = state

func start(name: String, player: Node) -> void:
	current_name = name
	current = states.get(name, null)
	if current and current.has_method("enter"):
		current.enter(player)

func transition(name: String, player: Node) -> void:
	if name == "" or name == current_name or not states.has(name):
		return
	if current and current.has_method("exit"):
		current.exit(player)
	start(name, player)

func update(player: Node, delta: float) -> void:
	if current == null:
		return
	var next: String = current.physics_update(player, delta)
	if next != "":
		transition(next, player)
