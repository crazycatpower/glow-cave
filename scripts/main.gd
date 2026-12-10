extends Node3D
## 3D Metroidvania World Controller (Hollow Knight / Silksong style):
## - Interconnected 4-biome world with seamless biome fog/ambient transitions & region banners
## - Relic Unlock banners, Rest Bench world save (user://world_save_v2.cfg)
## - Live Fog-of-War Exploration Automap toggled with Tab

const SAVE_PATH := "user://world_save_v2.cfg"  # v2: crawl layout
const HudFlourishScript := preload("res://scripts/hud_flourish.gd")
const PauseFrameScript := preload("res://scripts/pause_frame.gd")

@export var level_rect := Rect2(-124.0, -56.0, 368.0, 156.0)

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

var _flourish: Control

var _collected_orbs: Dictionary = {}  # node_name -> true
var _broken_gates: Dictionary = {}    # gate_id -> true
var _read_lore: Dictionary = {}       # tablet_id -> true
var _ending_seen := ""                # "", "normal", or "true"
var _orbs_total := 0
var _current_zone_id := ""
var _target_fog := Color(0.10, 0.175, 0.255)
var _target_ambient := Color(0.20, 0.30, 0.42)
var _banner_tween: Tween
var _form_hud: FormHud
var _title_tween: Tween


func _ready() -> void:
	get_tree().paused = false
	player.level_bounds = level_rect
	player.fell.connect(_on_player_fell)
	player.abilities_changed.connect(_update_ability_hud)
	# Form selector (黏性 / 彈性 / 硬化) in the top-left corner.
	_form_hud = FormHud.new()
	_form_hud.name = "FormHud"
	_form_hud.position = Vector2(26.0, 20.0)
	$UI.add_child(_form_hud)
	player.form_changed.connect(func(_f: int) -> void: _refresh_form_hud())
	player.abilities_changed.connect(_refresh_form_hud)

	# Defer wiring by 1 frame so the CaveLevel props are fully in the tree.
	_init_world.call_deferred()


func _init_world() -> void:
	_load_world_save()

	# Wire all collectible orbs (hide already-collected ones from save).
	var orbs := get_tree().get_nodes_in_group("collectible_orb")
	_orbs_total = orbs.size()
	for orb in orbs:
		if _collected_orbs.has(orb.name):
			orb.queue_free()
		else:
			orb.collected.connect(_on_orb_collected.bind(orb.name))
	_update_orb_hud()

	# Wire all Rest Benches and register them on the automap.
	var bench_list: Array[Dictionary] = []
	for b in get_tree().get_nodes_in_group("rest_bench"):
		b.rested.connect(_on_bench_rested)
		bench_list.append({"pos": Vector2(b.global_position.x, b.global_position.y), "name": b.bench_name})
	map_overlay.benches = bench_list

	# Wire all Relic Shrines (apply already-unlocked abilities from save).
	for sh in get_tree().get_nodes_in_group("relic_shrine"):
		if _has_ability(sh.ability_id):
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
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 0.0, 1.3)
	tw.parallel().tween_property(area_title, "modulate:a", 1.0, 1.6).set_delay(0.5)
	tw.tween_interval(1.8)
	tw.tween_property(area_title, "modulate:a", 0.0, 1.3)
	tw.parallel().tween_property(hint, "modulate:a", 1.0, 1.0)
	tw.tween_interval(9.0)
	tw.tween_property(hint, "modulate:a", 0.0, 2.0)


func _process(delta: float) -> void:
	var overlay_open := (map_overlay != null and map_overlay.visible) or (pause_overlay != null and pause_overlay.visible)
	if orb_label:
		orb_label.visible = not overlay_open
	if map_hint:
		map_hint.visible = not overlay_open
	if _flourish:
		_flourish.hide_hud = overlay_open

	if player == null or get_tree().paused:
		return
	if spores:
		spores.global_position = Vector3(player.global_position.x, player.global_position.y, -1.5)
	map_overlay.record_position(player.global_position)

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
		env.ambient_light_color = env.ambient_light_color.lerp(_target_ambient, rate)
		if backdrop:
			backdrop.set_biome_atmosphere(env.fog_light_color, env.ambient_light_color)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_TAB:
				if not pause_overlay.visible:
					map_overlay.visible = not map_overlay.visible
					if map_overlay.visible:
						_refresh_map_shrines()
						_refresh_map_tablets()
						map_overlay.queue_redraw()
			KEY_ESCAPE:
				if map_overlay.visible:
					map_overlay.visible = false
				else:
					_toggle_pause()
			KEY_Q:
				if get_tree().paused:
					get_tree().quit()
			KEY_F1:
				hint.modulate.a = 1.0 if hint.modulate.a < 0.5 else 0.0
			KEY_M:
				if has_node("/root/SFX"):
					get_node("/root/SFX").toggle_mute()
			KEY_R:
				if get_tree().paused and Input.is_key_pressed(KEY_SHIFT):
					# Shift+R while paused: reset entire Metroidvania save for a fresh run.
					DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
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


const ABILITIES := ["elastic", "ceiling", "assimilate"]
const ABILITY_NAMES := {"elastic": "彈性", "ceiling": "倒掛", "assimilate": "同化"}


func _has_ability(id: String) -> bool:
	return player.has_ability(id)


func _refresh_form_hud() -> void:
	if _form_hud:
		_form_hud.set_state(player.form, player.has_elastic)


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
			"pos": Vector2(sh.global_position.x, sh.global_position.y),
			"claimed": _has_ability(sh.ability_id),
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
	_collected_orbs[orb_name] = true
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
	_save_world_state()
	_show_banner("已於「%s」癒光靈泉浸泡並儲存進度" % bench.bench_name, 2.0)


func _on_relic_unlocked(_id: String, title: String, subtitle: String) -> void:
	_refresh_map_shrines()
	_save_world_state()
	_show_banner("—  獲 得 能 力 ： %s  —\n\n%s" % [title, subtitle], 4.2)


func _on_gate_broken(gate_id: String) -> void:
	_broken_gates[gate_id] = true
	_save_world_state()
	_show_banner("通道已打開", 1.8)


func _on_lore_inspected(tablet_id: String) -> void:
	_read_lore[tablet_id] = true
	_refresh_map_tablets()
	_save_world_state()


func _on_heart_resonated() -> void:
	var is_true := _orbs_total > 0 and _collected_orbs.size() >= _orbs_total
	if is_true:
		_ending_seen = "true"
	elif _ending_seen != "true":
		_ending_seen = "normal"
	for h in get_tree().get_nodes_in_group("leyline_heart"):
		h.set_awakened_visual(is_true)
	_save_world_state()
	if is_true:
		_show_banner("—  終 幕 · 群 星 重 燃  —\n\n失落的 %d 道靈光迴響盡數歸還地脈之心，\n沉寂的幽光洞窟再度綻放如星穹般的生機。" % _orbs_total, 7.0)
	else:
		_show_banner("—  終 幕 · 微 光 長 存  —\n\n地脈之心因你的微光而甦醒（已尋回 %d / %d 道迴響）。\n洞窟深處仍有散落的星芒，靜待你繼續探索。" % [_collected_orbs.size(), _orbs_total], 6.5)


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


func _save_world_state() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "bench_pos", player._bench_pos)
	for id: String in ABILITIES:
		cfg.set_value("abilities", id, player.has_ability(id))
	cfg.set_value("world", "orbs", _collected_orbs.keys())
	cfg.set_value("world", "gates", _broken_gates.keys())
	cfg.set_value("world", "lore", _read_lore.keys())
	cfg.set_value("world", "ending", _ending_seen)
	cfg.set_value("world", "visited", map_overlay.serialize_visited())
	cfg.save(SAVE_PATH)


func _load_world_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	var bpos: Vector3 = cfg.get_value("player", "bench_pos", player.global_position)
	player.global_position = bpos
	player._bench_pos = bpos
	player._safe_pos = bpos
	for id: String in ABILITIES:
		if bool(cfg.get_value("abilities", id, false)):
			player.unlock_ability(id)
	_collected_orbs.clear()
	for n in cfg.get_value("world", "orbs", []):
		_collected_orbs[String(n)] = true
	_broken_gates.clear()
	for g in cfg.get_value("world", "gates", []):
		_broken_gates[String(g)] = true
	_read_lore.clear()
	for tid in cfg.get_value("world", "lore", []):
		_read_lore[String(tid)] = true
	_ending_seen = String(cfg.get_value("world", "ending", ""))
	map_overlay.load_visited(cfg.get_value("world", "visited", []))
