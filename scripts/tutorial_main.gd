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
@onready var hint: Label = $UI/Hint
@onready var area_title: Label = $UI/AreaTitle
@onready var orb_label: Label = $UI/OrbCounter
@onready var banner_label: Label = $UI/RelicBanner

var _flourish: Control
var _orbs_got := 0
var _orbs_total := 0
var _stage_idx := -1
var _title_tween: Tween
var _banner_tween: Tween

const STAGES := [
	{"x_max": -96.0, "title": "教 學 1  ·  黏 性 爬 行 與 倒 掛", "hint": "方向鍵 沿地面、牆壁與天花板爬行   跨過前方荊棘坑"},
	{"x_max": -70.0, "title": "教 學 2  ·  觸 手 擺 盪 與 垂 落", "hint": "Shift / 右鍵 射出觸手   未命中會無力垂下   按 W 可一路拉到頂黏附"},
	{"x_max": -44.0, "title": "教 學 3  ·  彈 性 彈 弓 破 門", "hint": "按 2 切換彈性形態   左鍵拖曳或空白鍵蓄力彈射，高速衝破水晶門"},
	{"x_max": -20.0, "title": "教 學 4  ·  硬 化 重 擊 破 障", "hint": "按 3 切換硬化形態   化身重石衝碎水晶門，無法黏牆但破壞力最強"},
	{"x_max": 999.0, "title": "教 學 5  ·  同 化 吸 收 與 終 點", "hint": "靠近發光結晶按 J 吸收光源   靠近暗影膜按 J 溶解並抵達癒光靈泉"},
]

const TABLET_TEXTS := [
	"「教學 1 · 黏性形態（按 1）」\n方向鍵可沿牆壁與天花板倒掛爬行。",
	"「教學 2 · 觸手（Shift / 右鍵）」\n沒抓到會無力垂下；抓到後按 W 可一路拉到頂直接黏上。",
	"「教學 3 · 彈性形態（按 2）」\n滑鼠左鍵拖曳或空白鍵蓄力彈射，高速可衝破水晶門！",
	"「教學 4 · 硬化形態（按 3）」\n沉重石球無法攀牆，但能直接撞碎水晶門與碎裂橋。",
	"「教學 5 · 同化（按 J）」\n先吸收左側發光結晶，再按 J 溶解紫色暗影膜即可通關！",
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
	_update_orb_hud()

	for b in get_tree().get_nodes_in_group("rest_bench"):
		b.bench_name = "教學終點靈泉"
		b.rested.connect(_on_tutorial_complete)

	for g in get_tree().get_nodes_in_group("shortcut_gate"):
		g.broken.connect(_on_gate_broken)

	# Assign custom tutorial instructions to each LoreTablet sorted left -> right.
	var tabs := get_tree().get_nodes_in_group("lore_tablet")
	tabs.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.x < b.global_position.x)
	for i in mini(tabs.size(), TABLET_TEXTS.size()):
		tabs[i].lore_text = TABLET_TEXTS[i]
		if tabs[i].get("_label") != null:
			tabs[i]._label.text = TABLET_TEXTS[i]

	player.set_form(Player.Form.NORMAL)
	player.reset_camera()
	if backdrop:
		backdrop.set_biome_atmosphere(Color(0.115, 0.225, 0.325), Color(0.24, 0.39, 0.52))

	if _flourish == null:
		_flourish = HudFlourishScript.new()
		_flourish.name = "HudFlourish"
		_flourish.area_title = area_title
		_flourish.banner_label = banner_label
		_flourish.orb_label = orb_label
		_flourish.hint_label = hint
		$UI.add_child(_flourish)
		$UI.move_child(_flourish, 1)

	banner_label.modulate.a = 0.0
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
		if px <= float(STAGES[i].x_max):
			if i != _stage_idx:
				_stage_idx = i
				_show_stage_title(String(STAGES[i].title))
				hint.text = String(STAGES[i].hint)
				hint.modulate.a = 0.96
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


func _show_banner(text: String, duration := 3.0) -> void:
	if _title_tween and _title_tween.is_running():
		_title_tween.kill()
	area_title.modulate.a = 0.0
	if _banner_tween and _banner_tween.is_running():
		_banner_tween.kill()
	banner_label.text = text
	banner_label.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(banner_label, "modulate:a", 1.0, 0.35)
	_banner_tween.tween_interval(duration)
	_banner_tween.tween_property(banner_label, "modulate:a", 0.0, 0.7)


func _on_orb_collected() -> void:
	_orbs_got += 1
	if has_node("/root/SFX"):
		get_node("/root/SFX").play_orb_chime(_orbs_got - 1)
	if player and player.visual:
		player.visual.celebrate(0.55)
	_update_orb_hud()


func _update_orb_hud() -> void:
	if orb_label:
		orb_label.text = "✦  %d / %d" % [_orbs_got, _orbs_total]


func _on_gate_broken(_gate_id: String) -> void:
	_show_banner("屏障已突破！", 1.4)


func _on_tutorial_complete(_bench: RestBench) -> void:
	_show_banner("—  教 學 關 卡 通 關  —\n\n已掌握黏性、觸手、彈性、硬化與同化全套技巧！", 4.5)


func _on_player_fell() -> void:
	player.set_physics_process(false)
	var tw := create_tween()
	tw.tween_interval(0.5)
	tw.tween_property(fade, "modulate:a", 1.0, 0.25)
	tw.tween_callback(player.respawn)
	tw.tween_interval(0.1)
	tw.tween_property(fade, "modulate:a", 0.0, 0.3)
