extends Node
## Autoload "Game": which stage is being played and the saved stage progress
## (cleared, best time, best light-orb count) in user://stages_v1.cfg.

const SAVE_PATH := "user://stages_v1.cfg"
const STAGE_SCENE := "res://scenes/stage.tscn"
const TITLE_SCENE := "res://scenes/title.tscn"
const EXPLORE_SCENE := "res://scenes/main.tscn"
const TUTORIAL_SCENE := "res://scenes/tutorial.tscn"

var stage_index := 0
## stage id -> {"cleared": bool, "time": float, "orbs": int, "orbs_total": int}
var progress: Dictionary = {}


func _ready() -> void:
	_load()


func start_stage(i: int) -> void:
	stage_index = clampi(i, 0, StageDefs.count() - 1)
	get_tree().paused = false
	get_tree().change_scene_to_file(STAGE_SCENE)


func restart_stage() -> void:
	start_stage(stage_index)


func goto_title() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(TITLE_SCENE)


func goto_explore() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(EXPLORE_SCENE)


func goto_tutorial() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(TUTORIAL_SCENE)


func is_cleared(i: int) -> bool:
	return bool(_rec(i).get("cleared", false))


## A stage can be played once the one before it is cleared (the first always).
func is_unlocked(i: int) -> bool:
	return i == 0 or is_cleared(i - 1)


func first_uncleared() -> int:
	for i in StageDefs.count():
		if not is_cleared(i):
			return i
	return 0


func record(i: int) -> Dictionary:
	return _rec(i)


## Stores a clear; returns true when it set a new best time.
func mark_cleared(i: int, time_s: float, orbs: int, orbs_total: int) -> bool:
	var id := String(StageDefs.get_stage(i).id)
	var r: Dictionary = progress.get(id, {})
	var best := not r.has("time") or time_s < float(r.time)
	r["cleared"] = true
	if best:
		r["time"] = time_s
	r["orbs"] = maxi(int(r.get("orbs", 0)), orbs)
	r["orbs_total"] = orbs_total
	progress[id] = r
	_save()
	return best


func reset_progress() -> void:
	progress.clear()
	_save()


func _rec(i: int) -> Dictionary:
	if i < 0 or i >= StageDefs.count():
		return {}
	return progress.get(String(StageDefs.get_stage(i).id), {})


func _save() -> void:
	var cfg := ConfigFile.new()
	for id: String in progress.keys():
		cfg.set_value("stages", id, progress[id])
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	if not cfg.has_section("stages"):
		return
	for id in cfg.get_section_keys("stages"):
		progress[id] = cfg.get_value("stages", id, {})


static func format_time(t: float) -> String:
	var m := int(t) / 60
	var sec := t - m * 60
	return "%d:%04.1f" % [m, sec]
