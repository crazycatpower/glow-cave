extends Node3D
## Dedicated 5-Stage Interactive Tutorial Stage (教學關卡) for 幽光洞窟.
## Teaches Sticky Crawl/Ceiling -> Tentacle Winch & Droop -> Elastic Slingshot ->
## Hardened Smash -> Assimilate & Sanctuary without touching the main campaign save.

const HudFlourishScript := preload("res://scripts/hud_flourish.gd")

@export var level_rect := Rect2(-124.0, 64.0, 128.0, 36.0)

@onready var player: Player = $Level/Player
@onready var spores: CPUParticles3D = $Level/Spores
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var backdrop: CaveBackdrop = $Backdrop
@onready var fade: ColorRect = $UI/Fade
@onready var area_title: Label = $UI/AreaTitle

var _flourish: Control
var _orbs_got := 0
var _orbs_total := 0
var _stage_idx := -1
var _title_tween: Tween
var _pips := OrbPips.new()

const STAGES := [[-96.0, "黏 性"], [-70.0, "觸 手"], [-44.0, "彈 性"], [-20.0, "硬 化"], [999.0, "同 化"]]
## What the five stone tablets show, left to right.
const LESSONS := [
	["left", "right", "up", ">", "@ceiling"],
	["Shift", ">", "@grip", ">", "up"],
	["2", ">", "*Space", ">", "@launch"],
	["3", ">", "J", ">", "@stone"],
	["J", ">", "@absorb"],
]


func _ready() -> void:
	get_tree().paused = false
	player.level_bounds = level_rect
	player.has_ceiling = true
	player.has_elastic = true
	player.has_assimilate = true
	player.fell.connect(_on_player_fell)
	_init_tutorial.call_deferred()


func _init_tutorial() -> void:
	var orbs := get_tree().get_nodes_in_group("collectible_orb")
	_orbs_total = orbs.size()
	for orb in orbs:
		orb.collected.connect(_on_orb_collected)
	$UI.add_child(_pips)
	_pips.total = _orbs_total
	for label: String in ["Hint", "OrbCounter", "RelicBanner"]:
		get_node("UI/" + label).hide()

	for b in get_tree().get_nodes_in_group("rest_bench"):
		b.rested.connect(_on_tutorial_complete)

	# Assign custom tutorial instructions to each LoreTablet sorted left -> right.
	var tabs := get_tree().get_nodes_in_group("lore_tablet")
	tabs.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.x < b.global_position.x)
	for i in mini(tabs.size(), LESSONS.size()):
		tabs[i]._sign.tokens = LESSONS[i]

	player.set_form(Player.Form.NORMAL)
	player.reset_camera()
	if backdrop:
		backdrop.set_biome_atmosphere(Color(0.115, 0.225, 0.325), Color(0.24, 0.39, 0.52))

	if _flourish == null:
		_flourish = HudFlourishScript.new()
		_flourish.name = "HudFlourish"
		_flourish.area_title = area_title
		$UI.add_child(_flourish)
		$UI.move_child(_flourish, 1)

	fade.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 0.0, 0.8)
	_check_stage()


func _process(_delta: float) -> void:
	if player == null:
		return
	if spores:
		spores.global_position = Vector3(player.global_position.x, player.global_position.y, -1.5)
	_check_stage()


func _check_stage() -> void:
	var px := player.global_position.x
	for i in STAGES.size():
		if px <= float(STAGES[i][0]):
			if i != _stage_idx:
				_stage_idx = i
				_show_stage_title(String(STAGES[i][1]))
			break


func _show_stage_title(text: String) -> void:
	if _title_tween and _title_tween.is_running():
		_title_tween.kill()
	area_title.text = text
	area_title.modulate.a = 0.0
	_title_tween = create_tween()
	_title_tween.tween_property(area_title, "modulate:a", 1.0, 0.45)
	_title_tween.tween_interval(1.6)
	_title_tween.tween_property(area_title, "modulate:a", 0.0, 0.7)


func _on_orb_collected() -> void:
	_orbs_got += 1
	if has_node("/root/SFX"):
		get_node("/root/SFX").play_orb_chime(_orbs_got - 1)
	if player and player.visual:
		player.visual.celebrate(0.55)
	_pips.got = _orbs_got


func _on_tutorial_complete(_bench: RestBench) -> void:
	player.visual.celebrate(2.0)
	_show_stage_title("完 成")


func _on_player_fell() -> void:
	player.set_physics_process(false)
	var tw := create_tween()
	tw.tween_interval(0.5)
	tw.tween_property(fade, "modulate:a", 1.0, 0.25)
	tw.tween_callback(player.respawn)
	tw.tween_interval(0.1)
	tw.tween_property(fade, "modulate:a", 0.0, 0.3)
