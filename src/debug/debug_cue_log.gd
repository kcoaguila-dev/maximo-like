class_name DebugCueLog
extends RefCounted
## Debug Mode's scrolling event log (docs/AI_DEBUG.md): the last
## few audio cues the game tried to play plus major player signals
## (hits, parries, blocks, death, the Belfry key). Pure bookkeeping
## — the panel feeds it; nothing here touches gameplay state.

const MAX_SHOWN := 8
const MAX_KEPT := 32

var entries: Array[String] = []
var _cue_snapshot: Array = []

## Entries that appeared in `cur` since `prev` was taken, where
## both are snapshots of AudioManager.cue_log (a capped array:
## new cues append, old ones pop off the front). Pure + tested.
static func new_entries(prev: Array, cur: Array) -> Array:
	var overlap := 0
	var maxk := mini(prev.size(), cur.size())
	for cand in range(maxk, -1, -1):
		var ok := true
		for i in cand:
			if str(prev[prev.size() - cand + i]) != str(cur[i]):
				ok = false
				break
		if ok:
			overlap = cand
			break
	var out: Array = []
	for i in range(overlap, cur.size()):
		out.append(str(cur[i]))
	return out

func push(line: String) -> void:
	entries.append(line)
	while entries.size() > MAX_KEPT:
		entries.pop_front()

## Mirror any new AudioManager cues into the log. `tree` is only
## used to find the manager (group "audio_manager"); a stage or
## gym without one is a silent no-op.
func poll_audio(tree: SceneTree) -> void:
	if tree == null:
		return
	var am := tree.get_first_node_in_group("audio_manager")
	if am == null:
		return
	var cur: Variant = am.get("cue_log")
	if cur == null:
		return
	for cue in new_entries(_cue_snapshot, cur):
		push("cue " + cue)
	_cue_snapshot = (cur as Array).duplicate()

func text() -> String:
	var lines: Array[String] = []
	var from := maxi(0, entries.size() - MAX_SHOWN)
	for i in range(from, entries.size()):
		lines.append(entries[i])
	return "\n".join(lines)
