extends Node3D
## The spring's journey, exploration map and persistent world state.

var _save_path := "user://three_springs_v1.cfg"
const HudFlourishScript := preload("res://scripts/hud_flourish.gd")
const PauseFrameScript := preload("res://scripts/pause_frame.gd")

@export var level_rect := Rect2(-124.0, -36.0, 256.0, 136.0)

@onready var player: Player = $Level/Player
@onready var spores: CPUParticles3D = $Level/Spores
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var backdrop: CaveBackdrop = $Backdrop
@onready var fade: ColorRect = $UI/Fade
@onready var hint: Label = $UI/Hint
@onready var area_title: Label = $UI/AreaTitle
@onready var orb_label: Label = $UI/OrbCounter
@onready var map_hint: Label = $UI/MapHint
@onready var map_overlay: WorldMapOverlay = $UI/WorldMap
@onready var pause_overlay: ColorRect = $UI/PauseOverlay
@onready var banner_label: Label = $UI/RelicBanner

const SpringPage := preload("res://scripts/spring_page.gd")
const FIREFLIES := {
	"elastic": ["小浪", "「我在水底喊了好久。你聽見了呀！」", Color("63ebff")],
	"ceiling": ["阿藤", "「我一直倒掛在這裡，怕你抬頭找不到我。」", Color("ca9aff")],
	"assimilate": ["燈芯", "「最後一點火，我留著等你回來。」", Color("ffdb85")],
}
const HARD_COST := 6
const GIFTS := {
	"elastic": "彈性　按 2 切換，按住空白鍵蓄力，鬆開彈射",
	"ceiling": "倒掛　沿牆爬上天花板，黏力不再耗盡",
	"assimilate": "同化　貼近紫色薄膜按 J 吸收",
	"hard": "硬化　按 3 化為石球，貼近晶牆按 J 擊碎",
}
var gauge := Line2D.new()
const TalentPanel := preload("res://scripts/talent_panel.gd")
var talents := preload("res://scripts/talent_tree.gd").new()
var _tree_panel: TalentPanel
var _page: SpringPage
var _friends: Dictionary[String, Node3D] = {}
var _orb_positions: Dictionary = {}
var _reunited := false
var _intro_seen := false
var _base_hp: int
var _flourish: Control

var _collected_orbs: Dictionary = {}  # node_name -> true
var _broken_gates: Dictionary = {}    # gate_id -> true
var _read_lore: Dictionary = {}       # tablet_id -> true
var _springs: Dictionary = {}
const TRAILS := {
	"提燈井": Rect2(-28, 48, 20, 14),
	"月影渡口": Rect2(-76, 30, 18, 18),
	"花傘長廊": Rect2(70, 38, 22, 18),
}
var _charted: Dictionary = {}
var _guide := preload("res://scripts/cave_route.gd").new()
var _passage_hint := Label.new()
var _edges := preload("res://scripts/surface_guide.gd").new()
var _show_edges := false
var _area_counts: Dictionary = {}
var _mapped_zones: Dictionary = {}
var _ending_seen := ""                # "", "normal", or "true"
var _orbs_total := 0
var _current_zone_id := ""
var _target_fog := Color(0.10, 0.175, 0.255)
var _target_ambient := Color(0.20, 0.30, 0.42)
var _banner_tween: Tween
var _form_hud: FormHud
var _hearts: HeartsHud
var _title_tween: Tween


func _ready() -> void:
	get_tree().paused = false
	_base_hp = player.max_hp
	player.level_bounds = level_rect
	map_overlay.world_rect = level_rect
	player.fell.connect(_on_player_fell)
	player.abilities_changed.connect(_update_ability_hud)
	# Form selector (黏性 / 彈性 / 硬化) in the top-left corner.
	_form_hud = FormHud.new()
	_form_hud.name = "FormHud"
	_form_hud.position = Vector2(26.0, 20.0)
	$UI.add_child(_form_hud)
	player.form_changed.connect(func(_f: int) -> void: _refresh_form_hud())
	player.abilities_changed.connect(_refresh_form_hud)
	_hearts = HeartsHud.new()
	_hearts.name = "Hearts"
	_hearts.position = Vector2(30.0, 92.0)
	$UI.add_child(_hearts)
	_hearts.set_hp(player.hp, player.max_hp)
	player.hp_changed.connect(_hearts.set_hp)
	player.hazard_warp.connect(_on_hazard_warp)

	# Defer wiring by 1 frame so the CaveLevel props are fully in the tree.
	_init_world.call_deferred()


func _init_world() -> void:
	_load_world_save()
	_guide.setup($Level/Terrain)
	player.growing = true
	player.locked_form.connect(func(id: String) -> void: _show_banner(_need(id), 2.0))
	_sync_growth()
	gauge.width = 4
	gauge.antialiased = true
	$UI.add_child(gauge)
	_edges.hide()
	$UI.add_child(_edges)
	$UI.move_child(_edges, 1)
	_edges.setup($Level/Terrain, player.camera)
	map_overlay.guide = _guide
	for id: String in _broken_gates:
		_guide.opened(id)
	_passage_hint.position = Vector2(20, 136)
	_passage_hint.add_theme_font_size_override("font_size", 17)
	_passage_hint.add_theme_color_override("font_color", Color("ffe9ba"))
	_passage_hint.add_theme_color_override("font_outline_color", Color("08162b"))
	_passage_hint.add_theme_constant_override("outline_size", 5)
	_passage_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$UI.add_child(_passage_hint)

	# Wire all collectible orbs (hide already-collected ones from save).
	var orbs := get_tree().get_nodes_in_group("collectible_orb")
	_orbs_total = orbs.size()
	for orb in orbs:
		_orb_positions[String(orb.name)] = Vector2(orb.global_position.x, orb.global_position.y)
		if _collected_orbs.has(String(orb.name)):
			orb.queue_free()
		else:
			orb.collected.connect(_on_orb_collected.bind(orb.name))
	_update_orb_hud()
	_apply_light_bonus()

	# Wire all Rest Benches and register them on the automap.
	var bench_list: Array[Dictionary] = []
	for b in get_tree().get_nodes_in_group("rest_bench"):
		b.rested.connect(_on_bench_rested)
		bench_list.append({"pos": Vector2(b.global_position.x, b.global_position.y), "name": b.bench_name, "id": b.bench_id})
	map_overlay.benches = bench_list
	map_overlay.lit_springs = _springs

	# Each rescued firefly restores one ability.
	for sh in get_tree().get_nodes_in_group("relic_shrine"):
		if _friends.has(sh.ability_id):
			_spawn_friend(sh.ability_id)
			sh.set_claimed_silent()
		else:
			sh.unlocked.connect(_on_relic_unlocked)
	_refresh_map_shrines()

	# Wire Shortcut Gates (remove already-broken gates from save).
	for g in get_tree().get_nodes_in_group("shortcut_gate"):
		if _broken_gates.has(g.gate_id):
			g.set_broken_silent()
		else:
			g.broken.connect(_on_gate_broken)

	# Wire Ancient Lore Tablets (restore read state from save).
	for t in get_tree().get_nodes_in_group("lore_tablet"):
		if _read_lore.has(t.tablet_id):
			t.set_read_silent()
		t.inspected.connect(_on_lore_inspected)
	_refresh_map_tablets()

	# Wire the Leyline Heart ending sanctuary at the deepest vault.
	for h in get_tree().get_nodes_in_group("leyline_heart"):
		h.resonated.connect(_on_heart_resonated)
		if _ending_seen != "":
			h.set_awakened_visual(_ending_seen == "true")
		map_overlay.heart_pos = Vector2(h.global_position.x, h.global_position.y)

	_update_ability_hud()
	_refresh_form_hud()
	player.reset_camera()
	map_overlay.record_position(player.global_position)

	var start_zone := WorldZone.zone_at(player.global_position)
	_current_zone_id = start_zone.id
	_target_fog = start_zone.fog
	_target_ambient = start_zone.ambient
	if backdrop:
		backdrop.set_biome_atmosphere(_target_fog, _target_ambient)
		backdrop.blend_vista(_current_zone_id, 1.0, _ending_seen != "")

	if _flourish == null:
		_flourish = HudFlourishScript.new()
		_flourish.name = "HudFlourish"
		_flourish.area_title = area_title
		_flourish.banner_label = banner_label
		_flourish.orb_label = orb_label
		_flourish.map_hint = map_hint
		_flourish.hint_label = hint
		$UI.add_child(_flourish)
		$UI.move_child(_flourish, 1)

	pause_overlay.visible = false
	if pause_overlay.get_node_or_null("PauseFrame") == null:
		var pf := Control.new()
		pf.set_script(PauseFrameScript)
		pf.name = "PauseFrame"
		pause_overlay.add_child(pf)
		pause_overlay.move_child(pf, 0)
	banner_label.modulate.a = 0.0
	fade.modulate.a = 1.0
	area_title.text = start_zone.name
	area_title.modulate.a = 0.0
	hint.modulate.a = 0.0
	_refresh_quest()
	if not _intro_seen:
		_show_page("泉 眼 的 約 定", [
			"以前，每晚都有三隻泉螢替你照著水面。",
			"地脈斷裂的那一夜，牠們飛出去點燈，再也沒回來。",
			"今晚，泉眼流出了最後一滴水。",
			"那滴水是你。你還記得牠們回家的路。",
		], "西渡水，北攀塔，東越花傘。帶大家回泉眼下方的地脈之心。Tab 地圖，I 成長，T 天賦。")
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	tw.tween_property(fade, "modulate:a", 0.0, 1.3)
	tw.parallel().tween_property(area_title, "modulate:a", 1.0, 1.6).set_delay(0.5)
	tw.tween_interval(1.8)
	tw.tween_property(area_title, "modulate:a", 0.0, 1.3)
	tw.parallel().tween_property(hint, "modulate:a", 1.0, 1.0)
	tw.tween_interval(9.0)
	tw.tween_property(hint, "modulate:a", 0.0, 2.0)


func _process(delta: float) -> void:
	var overlay_open := _tree_panel != null or _page != null or (map_overlay != null and map_overlay.visible) or (pause_overlay != null and pause_overlay.visible)
	if orb_label:
		orb_label.visible = not overlay_open
	if map_hint:
		map_hint.visible = not overlay_open
	_gauge()
	gauge.visible = gauge.visible and not overlay_open
	_passage_hint.visible = not overlay_open
	_edges.visible = _show_edges and not overlay_open
	if _flourish:
		_flourish.hide_hud = overlay_open

	if player == null or get_tree().paused:
		return
	if spores:
		spores.global_position = Vector3(player.global_position.x, player.global_position.y, -1.5)
	map_overlay.record_position(player.global_position)
	_update_guide()
	_chart_trail()
	var i := 0
	for anchor: Node3D in _friends.values():
		var target := player.global_position + Vector3((i - (_friends.size() - 1) * 0.5) * 1.25, 1.75 + (i % 2) * 0.55, 0.5)
		anchor.global_position = anchor.global_position.lerp(target, 1.0 - exp(-delta * (5.0 - i)))
		i += 1

	# Seamless biome detection + fog/ambient tint interpolation.
	var z := WorldZone.zone_at(player.global_position)
	if z.id != _current_zone_id and _current_zone_id != "":
		_current_zone_id = z.id
		_target_fog = z.fog
		_target_ambient = z.ambient
		_show_region_title(z.name)

	if world_env and world_env.environment:
		var env := world_env.environment
		var rate := 1.0 - exp(-1.8 * delta)
		env.fog_light_color = env.fog_light_color.lerp(_target_fog, rate)
		var warmth := 0.0
		if _ending_seen != "":
			warmth = 0.18 if _ending_seen == "true" else 0.08
		var restored := _target_ambient.lerp(Color(0.82, 0.96, 0.86), warmth)
		env.ambient_light_color = env.ambient_light_color.lerp(restored, rate)
		if backdrop:
			backdrop.set_biome_atmosphere(env.fog_light_color, env.ambient_light_color)
			backdrop.blend_vista(_current_zone_id, rate, _ending_seen != "")


func _chart_trail() -> void:
	if _charted.size() == TRAILS.size():
		return
	var point := Vector2(player.global_position.x, player.global_position.y)
	for trail: String in TRAILS:
		var bounds: Rect2 = TRAILS[trail]
		if _charted.has(trail) or not bounds.has_point(point):
			continue
		_charted[trail] = true
		map_overlay.reveal_passage(bounds.get_center())
		_save_world_state()
		_play_call()
		_show_banner("發現「%s」  ·  %d / 3\n附近地形已顯示在 Tab 地圖上" % [trail, _charted.size()], 2.6)
		return


func _input(event: InputEvent) -> void:
	if _tree_panel:
		get_viewport().set_input_as_handled()
		_tree_panel.handle(event)


func _open_talents() -> void:
	_tree_panel = TalentPanel.new()
	_tree_panel.tree = talents
	_tree_panel.player = player
	_tree_panel.lights = _collected_orbs.size()
	_tree_panel.elastic = player.has_elastic
	_tree_panel.hard = player.has_hard
	_tree_panel.changed.connect(func() -> void:
		talents.apply(player, _friends.size())
		_apply_light_bonus(false, true)
		_refresh_quest()
		_save_world_state()
		_play_call()
	)
	_tree_panel.closed.connect(func() -> void:
		_tree_panel.queue_free()
		_tree_panel = null
		get_tree().paused = false
	)
	$UI.add_child(_tree_panel)
	get_tree().paused = true


func _unhandled_input(event: InputEvent) -> void:
	if map_overlay.visible and map_overlay.select_spring(event):
		_travel()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if _page:
			if (_page.growth and event.physical_keycode == KEY_I) or event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
				_page.queue_free()
				_page = null
				get_tree().paused = false
				if not _intro_seen:
					_intro_seen = true
					_save_world_state()
			return
		match event.physical_keycode:
			KEY_T:
				if not get_tree().paused and not player._dead and not player._warping:
					_open_talents()
			KEY_I:
				if not get_tree().paused:
					_show_growth()
			KEY_F2:
				get_tree().paused = false
				get_tree().set_meta("replay_village", true)
				get_tree().change_scene_to_file("res://scenes/village.tscn")
			KEY_V:
				if not get_tree().paused:
					_show_edges = not _show_edges
					_update_guide()
			KEY_G:
				if map_overlay.visible:
					_guide.cycle()
					_update_guide()
					map_overlay.queue_redraw()
			KEY_TAB:
				if not pause_overlay.visible:
					map_overlay.visible = not map_overlay.visible
					get_tree().paused = map_overlay.visible
					if map_overlay.visible:
						_update_guide()
						map_overlay.prepare_travel(player.global_position, player.is_physics_processing())
						_refresh_map_shrines()
						_refresh_map_tablets()
						map_overlay.queue_redraw()
			KEY_ESCAPE:
				if map_overlay.visible:
					map_overlay.visible = false
					get_tree().paused = false
				else:
					_toggle_pause()
			KEY_Q:
				if pause_overlay.visible:
					get_tree().quit()
			KEY_F1:
				hint.modulate.a = 1.0 if hint.modulate.a < 0.5 else 0.0
			KEY_M:
				if has_node("/root/SFX"):
					get_node("/root/SFX").toggle_mute()
			KEY_R:
				if pause_overlay.visible and Input.is_key_pressed(KEY_SHIFT):
					# Shift+R while paused: reset entire Metroidvania save for a fresh run.
					DirAccess.remove_absolute(ProjectSettings.globalize_path(_save_path))
				get_tree().paused = false
				get_tree().reload_current_scene()


func _toggle_pause() -> void:
	var paused := not get_tree().paused
	get_tree().paused = paused
	pause_overlay.visible = paused


func _show_region_title(region_name: String) -> void:
	if banner_label and banner_label.modulate.a > 0.05:
		return
	if _title_tween and _title_tween.is_running():
		_title_tween.kill()
	area_title.text = region_name
	area_title.modulate.a = 0.0
	_title_tween = create_tween()
	_title_tween.tween_property(area_title, "modulate:a", 1.0, 0.9)
	_title_tween.tween_interval(1.8)
	_title_tween.tween_property(area_title, "modulate:a", 0.0, 1.1)


func _show_banner(text: String, duration := 3.6) -> void:
	if _title_tween and _title_tween.is_running():
		_title_tween.kill()
	if area_title:
		area_title.modulate.a = 0.0
	if _banner_tween and _banner_tween.is_running():
		_banner_tween.kill()
	banner_label.text = text
	banner_label.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(banner_label, "modulate:a", 1.0, 0.45)
	_banner_tween.tween_interval(duration)
	_banner_tween.tween_property(banner_label, "modulate:a", 0.0, 0.9)


const ABILITIES := ["elastic", "ceiling", "assimilate", "hard"]
const ABILITY_NAMES := {"elastic": "彈性", "ceiling": "倒掛", "assimilate": "同化", "hard": "硬化"}


func _show_page(heading: String, lines: Array[String], prompt: String) -> void:
	_play_call()
	_page = SpringPage.new()
	_page.heading = heading
	_page.lines = lines
	_page.prompt = prompt
	for id: String in _friends:
		_page.lights.append(FIREFLIES[id][2])
	$UI.add_child(_page)
	get_tree().paused = true


func _play_call() -> void:
	var audio := get_node_or_null("/root/SFX")
	if not audio:
		return
	var sequence := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	sequence.tween_interval(0.45)
	for pitch in [0.84, 1.0, 1.26]:
		sequence.tween_callback(audio.play.bind("drip", -3.0, pitch))
		sequence.tween_interval(0.22 if pitch == 0.84 else 0.55)
	if _reunited:
		for pitch in [0.84, 1.0, 1.26]:
			sequence.tween_callback(audio.play.bind("orb", -8.0, pitch))
			sequence.tween_interval(0.22 if pitch == 0.84 else 0.55)


func _spawn_friend(id: String) -> void:
	$Level/Terrain.light_return(id, FIREFLIES[id][2])
	var anchor := Node3D.new()
	$Level.add_child(anchor)
	anchor.global_position = player.global_position
	var light := Wisp.new()
	light.color = FIREFLIES[id][2]
	light.flee_radius = 0.0
	light.wander = Vector3(0.38, 0.4, 0.2)
	light.light_energy = 0.65
	light.scale = Vector3.ONE * 1.55
	anchor.add_child(light)
	_friends[id] = anchor


func _gauge() -> void:
	gauge.visible = player.wall_grip < 0.998
	if not gauge.visible:
		return
	gauge.position = player.camera.unproject_position(player._center()) + Vector2(0,-43)
	var arc := PackedVector2Array()
	for i in 32:
		var angle := lerpf(-2.6,-0.54,i/31.0*maxf(0.06,player.wall_grip))
		arc.append(Vector2.from_angle(angle)*30)
	gauge.points = arc
	gauge.default_color = Color("ff9356").lerp(Color("81ffe3"),smoothstep(0.05,0.48,player.wall_grip))

func _need(id: String) -> String:
	match id:
		"elastic": return "西邊老碼頭下潛，找回小浪"
		"ceiling": return "東邊花傘　找回阿藤"
		"assimilate": return "北方鐘台　找回燈芯"
	return "收集靈光  %d / %d" % [_collected_orbs.size(), HARD_COST]


func _sync_growth() -> void:
	# Old saves wrote every ability as true. Only milestones prove ownership.
	player.has_elastic = _friends.has("elastic")
	player.has_ceiling = _friends.has("ceiling")
	player.has_assimilate = _friends.has("assimilate")
	player.has_hard = _collected_orbs.size() >= HARD_COST
	talents.apply(player, _friends.size())
	if player.has_ceiling:
		player.wall_grip = 1.0
	_guide.update_locks(player.has_elastic or player.has_hard, player.has_assimilate)
	player.abilities_changed.emit()


func _show_growth() -> void:
	var rows: Array[String] = []
	for id: String in ABILITIES:
		rows.append(GIFTS[id] if player.has_ability(id) else ABILITY_NAMES[id] + "　" + _need(id))
	var count := _collected_orbs.size()
	var life := "靈光已集滿" if count >= _orbs_total else "再集 %d 道靈光，生命上限 +1" % (12 - count % 12)
	var grip := "永久黏附" if player.has_ceiling else "黏力耗盡前停下可恢復"
	_show_page("泉螢同行  %d / 3" % _friends.size(), rows,
		"生命上限 %d　·　%s　·　黏性觸手 %.1f 米　·　%s" % [player.max_hp, life, player.tentacle_range, grip])
	_page.growth = true
	for id: String in ABILITIES:
		_page.learned.append(player.has_ability(id))


func _apply_light_bonus(announce := false, respec := false) -> void:
	var limit := _base_hp + floori(_collected_orbs.size() / 12.0) + talents.rank(2)
	if player.max_hp != limit:
		player.max_hp = limit
		# Changing builds must never provide an unlimited source of healing.
		player.hp = mini(player.hp, limit) if respec else limit
		player.hp_changed.emit(player.hp, limit)
		if announce:
			_show_banner("泉水湧回體內  ·  生命上限 +1，生命已補滿\n天賦點 +1　按 T 選擇天賦", 2.8)


func _refresh_quest() -> void:
	var task := "靠近菱形祭壇，找回泉螢  %d / 3" % _friends.size()
	var short_task := "尋找泉螢 %d/3" % _friends.size()
	if _friends.size() == FIREFLIES.size():
		task = "帶泉螢到金色星標，在地脈之心前按 W / ↑ 共鳴"
		short_task = "前往地脈之心"
	if _reunited and _collected_orbs.size() < _orbs_total:
		task = "已團聚  ·  尋回金色光點，再回地脈之心共鳴"
		short_task = "尋回靈光"
	elif _reunited and _ending_seen == "true":
		task = "群星重燃  ·  三隻泉螢都回家了"
		short_task = "群星重燃"
	map_hint.text = "Tab  ·  " + short_task
	map_overlay.map_title = task
	map_overlay.story_note = "靈光 %d / %d　·　每 12 道增加一顆心　·　讀石碑可標出附近的靈光" % [_collected_orbs.size(), _orbs_total]
	map_overlay.light_points.clear()
	_area_counts.clear()
	for key: String in _orb_positions:
		var point: Vector2 = _orb_positions[key]
		var zone_id: String = WorldZone.zone_at(Vector3(point.x, point.y, 0)).id
		var count: Vector2i = _area_counts.get(zone_id,Vector2i.ZERO)
		_area_counts[zone_id] = count + Vector2i(int(_collected_orbs.has(key)), 1)
		if _collected_orbs.has(key):
			continue
		var revealed := _reunited or talents.owned.has("stars")
		for tablet in map_overlay.tablets:
			if tablet.read and point.distance_to(tablet.pos) <= (72.0 if talents.owned.has("sense") else 44.0):
				revealed = true
				break
		if revealed:
			map_overlay.light_points.append(point)
	for id: String in _area_counts:
		var tally: Vector2i = _area_counts[id]
		if tally.x == tally.y and not _mapped_zones.has(id):
			_mapped_zones[id] = true
			map_overlay.reveal_zone(id)
	var goals: Array[Dictionary] = []
	for sh in map_overlay.shrines:
		if not sh.claimed:
			goals.append({"id": sh.name, "title": "尋找" + String(sh.name), "pos": sh.pos})
	var heart := {"id": "heart", "title": "地脈之心", "pos": map_overlay.heart_pos + Vector2(0, 0.6)}
	if not _reunited:
		goals.append(heart)
	for point in map_overlay.light_points:
		goals.append({"id":"orbs", "title":"尋回靈光", "pos":point})
	if _reunited and _ending_seen != "true":
		goals.append(heart)
	_guide.set_goals(goals)
	_update_guide()


func _update_guide() -> void:
	var center := player._center()
	var pos := Vector2(center.x, center.y)
	_guide.update(pos)
	if _guide.caption != "":
		map_hint.text = "Tab  ·  %s  %s     I  成長" % [_guide.caption, _guide.direction(pos)]
	else:
		map_hint.text = "Tab  地圖     I  成長"
	map_hint.text += "     T  天賦  %d" % talents.points()
	_passage_hint.text = ""
	for gate in get_tree().get_nodes_in_group("shortcut_gate"):
		if gate.closest_point(center).distance_to(center) > 4.5:
			continue
		if gate.kind == "absorb":
			_passage_hint.text = GIFTS.assimilate if player.has_assimilate else "薄膜需要同化　" + _need("assimilate")
			return
		if gate.kind == "impact":
			_passage_hint.text = "晶牆　彈射撞碎，或硬化後按 J"
			if not player.has_hard and not player.has_elastic:
				_passage_hint.text = "晶牆　找回小浪，或" + _need("hard")
			return
		if gate.kind == "return":
			_passage_hint.text = "回流閘　找到%s後會自動開啟" % FIREFLIES[gate.keeper][0]
			return
	if _show_edges:
		_passage_hint.text = "綠線可黏附　藍線為滑面或平台　金線為門　V 隱藏"
		return
	match _current_zone_id:
		"crossroads":
			_passage_hint.text = "西渡口找小浪　西北乘升台找燈芯　東邊找阿藤" if center.y > 17 else "兩側回流閘通往支流，中央井底是地脈之心"
		"grotto": _passage_hint.text = "乘渡船往西，從老碼頭下潛找小浪" if not _friends.has("elastic") else "小浪已同行　沿下層水道往東回泉眼"
		"ruins": _passage_hint.text = "往西到小浪的祭壇" if not _friends.has("elastic") else "沿水道往東回泉眼，途中可下探沉船"
		"spire": _passage_hint.text = "乘升台向上，半途向西可探訪藏燈室" if not _friends.has("assimilate") else "東井底往左通回泉眼"
		"star_dome": _passage_hint.text = "鐘台東側藏著燈芯" if not _friends.has("assimilate") else "沿鐘台東井落下，往左回泉眼"
		"fungal": _passage_hint.text = "踏巨菇往東越過紅棘，阿藤在花傘下" if not _friends.has("ceiling") else "從祭壇右側下井，往西回泉眼"
		"spore_shaft": _passage_hint.text = "向東攀上阿藤的祭壇" if not _friends.has("ceiling") else "沿河床往西回泉眼，井下藏有靈光"
		"void_sanctum": _passage_hint.text = "循井下行，到地脈之心按 W / ↑ 共鳴"
	var count: Vector2i = _area_counts.get(_current_zone_id,Vector2i.ZERO)
	if count.y > 0:
		var reward := "已揭開本區地圖" if count.x == count.y else "集滿揭開本區地圖"
		_passage_hint.text += "\n本區靈光  %d / %d　%s" % [count.x, count.y, reward]


func _refresh_form_hud() -> void:
	if _form_hud:
		_form_hud.set_state(player.form, player.has_elastic, player.has_hard)


func _update_ability_hud() -> void:
	var names: Array[String] = ["黏性"]
	for id: String in ABILITIES:
		if player.has_ability(id):
			names.append(ABILITY_NAMES[id])
	map_overlay.abilities_text = " · ".join(names)


func _refresh_map_shrines() -> void:
	var list: Array[Dictionary] = []
	for sh in get_tree().get_nodes_in_group("relic_shrine"):
		list.append({
			"pos": Vector2(sh.global_position.x, sh.global_position.y + 0.6),
			"name": FIREFLIES[sh.ability_id][0],
			"color": FIREFLIES[sh.ability_id][2],
			"claimed": _friends.has(sh.ability_id),
		})
	map_overlay.shrines = list


func _refresh_map_tablets() -> void:
	var list: Array[Dictionary] = []
	for t in get_tree().get_nodes_in_group("lore_tablet"):
		list.append({
			"pos": Vector2(t.global_position.x, t.global_position.y),
			"read": _read_lore.has(t.tablet_id),
		})
	map_overlay.tablets = list


func _on_orb_collected(orb_name: String) -> void:
	if _collected_orbs.has(orb_name):
		return
	_collected_orbs[orb_name] = true
	if talents.owned.has("mend"):
		player.heal(1)
	if _collected_orbs.size() % 3 == 0:
		talents.earned += 1
		_show_banner("天賦點 +1　按 T 選擇天賦", 2.5)
	if not player.has_hard and _collected_orbs.size() >= HARD_COST:
		_sync_growth()
		_show_banner(GIFTS.hard + "\n天賦點 +1　按 T 選擇天賦", 4.0)
	_apply_light_bonus(true)
	_refresh_quest()
	if has_node("/root/SFX"):
		get_node("/root/SFX").play_orb_chime(_collected_orbs.size() - 1)
	if player and player.visual:
		player.visual.celebrate(0.55)
	_update_orb_hud()
	_save_world_state()
	var tw := create_tween()
	tw.tween_property(orb_label, "scale", Vector2(1.22, 1.22), 0.08)
	tw.tween_property(orb_label, "scale", Vector2.ONE, 0.18)


func _update_orb_hud() -> void:
	if orb_label:
		orb_label.text = "✦  %d / %d" % [_collected_orbs.size(), _orbs_total]


func _on_bench_rested(bench: RestBench) -> void:
	_springs[bench.bench_id] = true
	_save_world_state()
	var tip := "再點亮一座靈泉，就能在兩地間往返" if _springs.size() == 1 else "在泉邊按 Tab，選擇已點亮的靈泉傳送"
	_show_banner("已於「%s」儲存進度\n%s" % [bench.bench_name, tip], 2.8)


func _travel() -> void:
	var dest := map_overlay.destination()
	if dest.is_empty() or not _springs.has(dest.id):
		return
	map_overlay.visible = false
	get_tree().paused = false
	var point: Vector2 = dest.pos
	player.rest_at_bench(Vector3(point.x, point.y + 0.16, 0))
	player.respawn()
	for anchor: Node3D in _friends.values():
		anchor.global_position = player.global_position
	map_overlay.record_position(player.global_position)
	_save_world_state()
	fade.modulate.a = 1.0
	create_tween().tween_property(fade, "modulate:a", 0.0, 0.65)
	_show_banner("泉脈之旅  ·  " + String(dest.name), 1.8)
	_play_call()


func _on_relic_unlocked(id: String, _title: String, _subtitle: String) -> void:
	_spawn_friend(id)
	_sync_growth()
	for gate in get_tree().get_nodes_in_group("shortcut_gate"):
		if gate.keeper == id:
			_broken_gates[gate.gate_id] = true
			_guide.opened(gate.gate_id)
			gate.set_broken_silent()
	_play_call()
	_refresh_map_shrines()
	_refresh_quest()
	_save_world_state()
	var next := FIREFLIES[id][1] as String
	_show_banner("%s  ·  %s\n%s" % [FIREFLIES[id][0], next, GIFTS[id] + "　·　觸手 +1.5 米\n" + RETURN_NOTES[id]], 5.0)


func _on_gate_broken(gate_id: String) -> void:
	_broken_gates[gate_id] = true
	_guide.opened(gate_id)
	_save_world_state()
	_show_banner("通道已打開", 1.8)


const RETURN_NOTES := {
	"elastic":"西閘已開　沿下層水道向右回泉眼",
	"ceiling":"東閘已開　從右側下井，沿河床向左回泉眼",
	"assimilate":"北閘已開　從右側落井，到井底向左回泉眼",
}


func _on_lore_inspected(tablet_id: String) -> void:
	_read_lore[tablet_id] = true
	_refresh_map_tablets()
	_refresh_quest()
	_save_world_state()


func _on_heart_resonated() -> void:
	var is_true := _orbs_total > 0 and _collected_orbs.size() >= _orbs_total
	if is_true:
		_ending_seen = "true"
	elif _ending_seen != "true":
		_ending_seen = "normal"
	for h in get_tree().get_nodes_in_group("leyline_heart"):
		h.set_awakened_visual(is_true)
	if _friends.size() == FIREFLIES.size():
		_reunited = true
		_guide.selected = ""
	_refresh_quest()
	_save_world_state()
	if _reunited and is_true:
		_show_page("群 星 重 燃", [
			"小浪先跳進水裡，阿藤和燈芯跟著跳了下去。",
			"三十六盞燈沿著水道，一盞接一盞亮回故鄉。",
			"你以為自己會融進泉裡，從此沒人認得你。",
			"水面剛泛起一圈漣漪，三個聲音就喊出了你的名字。",
		], "泉螢全員到齊  ·  靈光盡數歸還  ·  你們回家了")
	elif _reunited:
		_show_page("一 起 回 家", [
			"三隻泉螢落在你身旁。你們等了好久，石頭還是冷的。",
			"小浪輕輕敲了三下。岩壁深處，也傳回了三下。",
			"第一股泉水湧了出來。今晚，誰也不用獨自守夜。",
		], "地圖已顯示剩餘的 %d 道靈光。帶回全部靈光，再次共鳴。" % (_orbs_total - _collected_orbs.size()))
	else:
		_show_page("燈 火 仍 在 等" if is_true else "微 光 長 存", [
			"你貼上冰冷的岩石，把自己的心跳借給了它。",
			"水開始流了。你照著從前的暗號，在水面敲了三下。",
			"遠處還有 %d 個微弱的聲音，隔著岩層回應你。" % (3 - _friends.size()),
		], "泉水已醒。找齊三隻泉螢，再回來敲一次。")


func _on_player_fell() -> void:
	player.set_physics_process(false)
	for water in get_tree().get_nodes_in_group("water_pool"):
		if water.has_method("contains_x") and water.contains_x(player.global_position.x) 				and absf(water.global_position.y - player.global_position.y) < 6.0:
			water.splash(player.global_position.x)
	var tw := create_tween()
	tw.tween_interval(0.78)
	tw.tween_property(fade, "modulate:a", 1.0, 0.32)
	tw.tween_callback(player.respawn)
	tw.tween_interval(0.15)
	tw.tween_property(fade, "modulate:a", 0.0, 0.4)


## Thorns or a pit: a quick fade back to the last safe ground.
func _on_hazard_warp() -> void:
	var tw := create_tween()
	tw.tween_interval(0.35)
	tw.tween_property(fade, "modulate:a", 1.0, 0.2)
	tw.tween_callback(player.warp_to_safe)
	tw.tween_interval(0.1)
	tw.tween_property(fade, "modulate:a", 0.0, 0.3)


func _save_world_state() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "bench_pos", player._bench_pos)
	cfg.set_value("world", "talents", talents.owned)
	cfg.set_value("world", "orbs", _collected_orbs.keys())
	cfg.set_value("world", "gates", _broken_gates.keys())
	cfg.set_value("world", "lore", _read_lore.keys())
	cfg.set_value("world", "springs", _springs.keys())
	cfg.set_value("world", "charted", _charted.keys())
	cfg.set_value("world", "tracking", _guide.selected)
	cfg.set_value("world", "ending", _ending_seen)
	cfg.set_value("world", "intro", _intro_seen)
	cfg.set_value("world", "friends", _friends.keys())
	cfg.set_value("world", "reunited", _reunited)
	cfg.set_value("world", "visited", map_overlay.serialize_visited())
	cfg.save(_save_path)


func _load_world_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_save_path) != OK:
		return
	var bpos: Vector3 = cfg.get_value("player", "bench_pos", player.global_position)
	_guide.selected = cfg.get_value("world", "tracking", "")
	player.global_position = bpos
	player._bench_pos = bpos
	player._safe_pos = bpos
	_collected_orbs.clear()
	for n in cfg.get_value("world", "orbs", []):
		_collected_orbs[String(n)] = true
	talents.restore(_collected_orbs.size(), cfg.get_value("world", "talents", []))
	_broken_gates.clear()
	for g in cfg.get_value("world", "gates", []):
		_broken_gates[String(g)] = true
	_read_lore.clear()
	for tid in cfg.get_value("world", "lore", []):
		_read_lore[String(tid)] = true
	for id in cfg.get_value("world", "springs", []):
		_springs[String(id)] = true
	for trail in cfg.get_value("world", "charted", []):
		_charted[String(trail)] = true
	_ending_seen = String(cfg.get_value("world", "ending", ""))
	_intro_seen = bool(cfg.get_value("world", "intro", false))
	_reunited = bool(cfg.get_value("world", "reunited", false))
	for id in cfg.get_value("world", "friends", []):
		if FIREFLIES.has(id):
			_friends[id] = null
	map_overlay.load_visited(cfg.get_value("world", "visited", []))
