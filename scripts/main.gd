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
@onready var area_title: Label = $UI/AreaTitle
@onready var map_overlay: WorldMapOverlay = $UI/WorldMap
@onready var pause_overlay: ColorRect = $UI/PauseOverlay

const SpringPage := preload("res://scripts/spring_page.gd")
## What the lost lights are called, their colours, and what each one gives back.
const FIREFLIES := {
	"elastic": ["小浪", Color("63ebff")],
	"assimilate": ["燈芯", Color("ffdb85")],
	"ceiling": ["阿藤", Color("ca9aff")],
}
const HARD_COST := 6
const HEART := "@heart#ffb454"
const GIFTS := {
	"elastic": ["2", ">", "*Space"],
	"ceiling": ["up", ">", "@ceiling"],
	"assimilate": ["J"],
	"hard": ["3", ">", "J"],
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
var director := StageDirector.new()
var _giant_friends := -1  # how many fireflies were home when the giant last came
var _giant_wait := 14.0
var _prompts := KeyPrompts.new()
var _quest := QuestHud.new()
var _stream := GuideStream.new()
## Where the fireflies gather in a scene instead of around the slime.
var _gather := Vector3.INF
var _locked := ""          # a form just asked for that is still missing
var _locked_left := 0.0
var _edges := preload("res://scripts/surface_guide.gd").new()
var _show_edges := false
var _area_counts: Dictionary = {}
var _mapped_zones: Dictionary = {}
var _ending_seen := ""                # "", "normal", or "true"
var _orbs_total := 0
var _current_zone_id := ""
var _target_fog := Color(0.10, 0.175, 0.255)
var _target_ambient := Color(0.20, 0.30, 0.42)
var _form_hud: FormHud
var _hearts: HeartsHud
var _title_tween: Tween


func _ready() -> void:
	get_tree().paused = false
	_save_path = get_node("/root/Game").test_path(_save_path)
	_base_hp = player.max_hp
	player.level_bounds = level_rect
	map_overlay.world_rect = level_rect
	player.fell.connect(_on_player_fell)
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
	for label: String in ["Hint", "OrbCounter", "MapHint", "RelicBanner"]:
		get_node("UI/" + label).hide()
	_quest.name = "Quest"
	$UI.add_child(_quest)
	$UI.move_child(_quest, 1)
	_prompts.name = "Prompts"
	_prompts.player = player
	_prompts.prompts = [
		[Rect2i(61, 34, 6, 5), Vector2(64.5, 36.3), ["left", "right", "=  ", "up"]],
		[Rect2i(70, 32, 8, 7), Vector2(74.5, 36.0), ["Shift", ">", "@grip"]],
	]
	$UI.add_child(_prompts)
	$UI.move_child(_prompts, 1)
	$Level.add_child(_stream)
	director.name = "Director"
	director.process_mode = PROCESS_MODE_PAUSABLE
	add_child(director)
	director.hud = [_form_hud, _hearts, _quest]
	CleanPixels.watch($WorldEnvironment)
	director.setup(player, $UI, $WorldEnvironment.camera_attributes)
	director.cut_made.connect(func() -> void: _enter_zone(WorldZone.zone_at(director.cam_look), true))

	# Defer wiring by 1 frame so the CaveLevel props are fully in the tree.
	_init_world.call_deferred()


func _init_world() -> void:
	_load_world_save()
	_guide.setup($Level/Terrain)
	player.growing = true
	player.locked_form.connect(func(id: String) -> void:
		_locked = id
		_locked_left = 2.0)
	_sync_growth()
	gauge.width = 4
	gauge.antialiased = true
	$UI.add_child(gauge)
	_edges.hide()
	$UI.add_child(_edges)
	$UI.move_child(_edges, 1)
	_edges.setup($Level/Terrain, player.camera)
	player.cave = $Level/Terrain
	map_overlay.guide = _guide
	for id: String in _broken_gates:
		_guide.opened(id)

	# Wire all collectible orbs (hide already-collected ones from save).
	var orbs := get_tree().get_nodes_in_group("collectible_orb")
	_orbs_total = orbs.size()
	for orb in orbs:
		_orb_positions[String(orb.name)] = Vector2(orb.global_position.x, orb.global_position.y)
		if _collected_orbs.has(String(orb.name)):
			orb.queue_free()
		else:
			orb.collected.connect(_on_orb_collected.bind(orb.name))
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
	_refresh_spring_signs()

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
		$UI.add_child(_flourish)
		$UI.move_child(_flourish, 1)

	pause_overlay.visible = false
	PauseFrameScript.install(pause_overlay, "幽 光 洞 窟", [
		[["Esc"], "繼續"], [["Tab"], "地圖"], [["Q"], "離開"],
		[["I"], "成長"], [["T"], "天賦"], [["M"], "靜音"],
		[["1", "2", "3"], "型態"], [["Shift"], "觸手"], [["J"], "吸收"],
		[["Space"], "放開"], [["V"], "可攀面"], [["R"], "讀取進度"], [["F3"], "選關"],
		[["F2"], "序章"], [["Shift", "R"], "清除進度"],
	])
	fade.modulate.a = 1.0
	area_title.text = start_zone.name
	area_title.modulate.a = 0.0
	_refresh_quest()
	if not _intro_seen:
		_show_page("泉 眼 的 約 定", "promise")
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	tw.tween_property(fade, "modulate:a", 0.0, 1.3)
	tw.parallel().tween_property(area_title, "modulate:a", 1.0, 1.6).set_delay(0.5)
	tw.tween_interval(1.8)
	tw.tween_property(area_title, "modulate:a", 0.0, 1.3)


func _process(delta: float) -> void:
	var overlay_open := _tree_panel != null or _page != null or (map_overlay != null and map_overlay.visible) or (pause_overlay != null and pause_overlay.visible)
	_quest.visible = not overlay_open
	_form_hud.visible = not overlay_open
	_hearts.visible = not overlay_open
	_prompts.visible = not overlay_open
	_prompts.active = not director.active and area_title.modulate.a < 0.35
	_gauge()
	gauge.visible = gauge.visible and not overlay_open and not director.active
	_edges.visible = _show_edges and not overlay_open
	if _flourish:
		_flourish.hide_hud = overlay_open

	if player == null or get_tree().paused:
		return
	if spores:
		spores.global_position = Vector3(player.global_position.x, player.global_position.y, -1.5)
	map_overlay.record_position(player.global_position)
	_update_guide()
	_offer_signs(delta)
	if not director.active:
		_chart_trail()
	var i := 0
	for anchor: Node3D in _friends.values():
		var target := player.global_position + Vector3((i - (_friends.size() - 1) * 0.5) * 1.25, 1.75 + (i % 2) * 0.55, 0.5)
		if _gather != Vector3.INF:  # circling something in a scene
			var turn := Time.get_ticks_msec() * 0.0022 + i * TAU / _friends.size()
			target = _gather + Vector3(cos(turn) * 1.7, sin(turn * 0.7) * 0.5, sin(turn) * 0.9 + 0.6)
		anchor.global_position = anchor.global_position.lerp(target, 1.0 - exp(-delta * (5.0 - i)))
		i += 1

	_await_giant(delta)

	# Seamless biome detection + fog/ambient tint interpolation.
	var z := WorldZone.zone_at(director.cam_look if director.active else player.global_position)
	if z.id != _current_zone_id and _current_zone_id != "":
		_enter_zone(z)
		if not director.active:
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


## The giant comes by once more for every firefly brought home, a further stretch of its
## lamps burning each time.
func _await_giant(delta: float) -> void:
	_giant_wait -= delta
	if _giant_wait > 0.0 or director.active:
		return
	_giant_wait = 0.5
	if _friends.size() == _giant_friends or not (player.is_on_floor() or player._stuck) \
			or not Colossus.room_at($Level/Terrain, player.global_position):
		return
	_giant_friends = _friends.size()
	_giant_wait = 40.0
	var giant := Colossus.pass_by(self, 1.0 if _giant_friends % 2 == 0 else -1.0, _giant_friends / 3.0)
	$"/root/SFX".play("well_bell", -10.0, 0.34)
	giant.eye_passed.connect(func() -> void:
		player.visual.wonder = giant
		LightWave.send(self, player.global_position, 0.7, 34.0, 3.4))


## Tints the air for a region; at once when a scene cuts to another place.
func _enter_zone(zone: Dictionary, at_once := false) -> void:
	_current_zone_id = zone.id
	_target_fog = zone.fog
	_target_ambient = zone.ambient
	if at_once:
		world_env.environment.fog_light_color = _target_fog
		world_env.environment.ambient_light_color = _target_ambient
		backdrop.blend_vista(_current_zone_id, 1.0, _ending_seen != "")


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
		_show_region_title(trail)
		_quest.nudge_map()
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
	if director.active and _page == null:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
				director.skip()
			else:
				director.hint_skip()
		return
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
					_play_opening()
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
			KEY_F3:
				get_node("/root/Game").goto_title()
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
	if _title_tween and _title_tween.is_running():
		_title_tween.kill()
	area_title.text = region_name
	area_title.modulate.a = 0.0
	_title_tween = create_tween()
	_title_tween.tween_property(area_title, "modulate:a", 1.0, 0.9)
	_title_tween.tween_interval(1.8)
	_title_tween.tween_property(area_title, "modulate:a", 0.0, 1.1)


const ABILITIES := ["elastic", "ceiling", "assimilate", "hard"]
const ABILITY_NAMES := {"elastic": "彈性", "ceiling": "倒掛", "assimilate": "同化", "hard": "硬化"}


## Opens a story page: "promise", "glimmer", "home", "stars" or "growth" (see SpringPage).
func _show_page(heading: String, story: String) -> void:
	_play_call()
	_page = SpringPage.new()
	_page.heading = heading
	_page.story = story
	for id: String in FIREFLIES:
		_page.fireflies.append(FIREFLIES[id][1])
		_page.found.append(_friends.has(id))
		if _friends.has(id):
			_page.lights.append(FIREFLIES[id][1])
	_page.orbs = _collected_orbs.size()
	_page.orbs_total = _orbs_total
	$UI.add_child(_page)
	get_tree().paused = true


# ---- scenes ----

func _scene() -> Tween:
	if director.active:
		director.skip()
	return director.start()


## The camera's resting view of the slime, as a place to look at.
func _home_shot(cut := true) -> void:
	var home := player.global_position + Vector3(0.0, 1.2, 0.0)
	if cut:
		director.cut(home, player.camera.fov, player.camera.global_position.z, 0.6)
	else:
		director.shot(home, player.camera.fov, 1.1, player.camera.global_position.z, 0.6)


## Down in the dark the heart waits; then up at the spring, one drop of water.
func _play_opening() -> void:
	var hearts := get_tree().get_nodes_in_group("leyline_heart")
	if hearts.is_empty():
		return
	var heart: Vector3 = hearts[0].global_position + Vector3(0.0, 2.2, 0.0)
	_scene()
	director.shot(heart, 24.0, 0.0)
	_enter_zone(WorldZone.zone_at(heart), true)
	director.shot(heart + Vector3(0.0, 1.4, 0.0), 33.0, 2.6)
	director.cut(player.global_position + Vector3(0.0, 0.7, 0.0), 19.0)
	director.wait(0.5)
	_home_shot(false)
	director.finish()


## A firefly is free: it circles the slime, its gift is shown, and far away the gate that
## leads home grinds open.
func _play_rescue(id: String, shrine: Node3D) -> void:
	var tint: Color = FIREFLIES[id][1]
	var at := player.global_position
	_scene()
	_friends[id].global_position = shrine.global_position + Vector3(0.0, 2.6, 0.4)
	_gather = shrine.global_position + Vector3(0.0, 3.0, 0.0)
	director.shot(shrine.global_position + Vector3(0.0, 1.9, 0.0), 25.0, 1.1)
	director.wait(0.9)
	director.then(func() -> void:
		_gather = at + Vector3(0.0, 1.5, 0.0)
		player.visual.celebrate(1.2)
		_show_region_title(FIREFLIES[id][0]))
	director.shot(at + Vector3(0.0, 0.9, 0.0), 21.0, 1.3)
	director.wait(1.0)
	for gate in get_tree().get_nodes_in_group("shortcut_gate"):
		if gate.keeper == id:
			director.cut(gate.global_position, 28.0)
			director.wait(0.25)
			director.then(gate.raise)
			director.wait(1.6)
	director.then(func() -> void: _gather = Vector3.INF)
	_home_shot()
	director.then(func() -> void:
		_prompts.show_card(["@%s#%s" % [Glyphs.ABILITY[id], tint.to_html(false)], "=  "] + GIFTS[id], 4.5))
	director.finish()


## The fireflies go to the heart, it wakes, and the light spreads.
func _play_resonance(heart: Node3D, heading: String, story: String) -> void:
	var core := heart.global_position + Vector3(0.0, 2.4, 0.0)
	var tw := _scene()
	director.shot(core, 25.0, 1.0)
	director.then(func() -> void: _gather = core)
	director.wait(1.3)
	director.shot(core + Vector3(0.0, 1.0, 0.0), 40.0, 1.5, 21.0)
	var way := Passage.open($UI, _current_zone_id, Vector2(0.5, 0.5), Color(1, 1, 1, 0), false)
	way.ride(tw, 0.7, 1.1)
	director.then(func() -> void:
		_gather = Vector3.INF
		director.dip.modulate.a = 1.0
		get_tree().create_timer(1.4).timeout.connect(way.queue_free)
		_show_page(heading, story))
	tw.tween_interval(0.1)  # the page holds the scene here until it is closed
	tw.tween_property(director.dip, "modulate:a", 0.0, 0.6)
	_home_shot(false)
	director.finish()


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
	$Level/Terrain.light_return(id, FIREFLIES[id][1])
	var anchor := Node3D.new()
	$Level.add_child(anchor)
	anchor.global_position = player.global_position
	var light := Wisp.new()
	light.color = FIREFLIES[id][1]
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

## What is still missing for an ability, as KeyPrompts tokens.
func _need(id: String) -> Array:
	if id == "hard":
		return ["@lock", "@orb", "=%d/%d" % [_collected_orbs.size(), HARD_COST]]
	return ["@lock", "@firefly#" + (FIREFLIES[id][1] as Color).to_html(false)]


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
	_show_page("", "growth")
	_page.growth = true
	_page.hearts = player.max_hp
	_page.reach = player.tentacle_range
	for id: String in ABILITIES:
		_page.learned.append(player.has_ability(id))
		_page.names.append(ABILITY_NAMES[id])
		_page.cards.append(GIFTS[id])
		_page.needs.append(_need(id))


func _apply_light_bonus(announce := false, respec := false) -> void:
	var limit := _base_hp + floori(_collected_orbs.size() / 12.0) + talents.rank(2)
	if player.max_hp != limit:
		player.max_hp = limit
		# Changing builds must never provide an unlimited source of healing.
		player.hp = mini(player.hp, limit) if respec else limit
		player.hp_changed.emit(player.hp, limit)
		if announce:
			_prompts.show_card(["@life#73ffe0", "=+1"], 2.4)


func _refresh_quest() -> void:
	map_overlay.map_title = "群星重燃" if _reunited and _ending_seen == "true" else "幽 光 洞 窟"
	var row: Array = []
	for id: String in FIREFLIES:
		row.append([FIREFLIES[id][1], _friends.has(id)])
	map_overlay.progress = {"fireflies": row, "orbs": _collected_orbs.size(), "total": _orbs_total}
	_quest.orbs = _collected_orbs.size()
	_quest.orbs_total = _orbs_total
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
			goals.append({"id": sh.name, "title": "@firefly#" + (sh.color as Color).to_html(false), "pos": sh.pos})
	var heart := {"id": "heart", "title": HEART, "pos": map_overlay.heart_pos + Vector2(0, 0.6)}
	if not _reunited:
		goals.append(heart)
	for point in map_overlay.light_points:
		goals.append({"id":"orbs", "title":"@orb#ffdb84", "pos":point})
	if _reunited and _ending_seen != "true":
		goals.append(heart)
	_guide.set_goals(goals)
	_update_guide()


func _update_guide() -> void:
	var center := player._center()
	var pos := Vector2(center.x, center.y)
	_guide.update(pos)
	var goal := _guide.caption.trim_prefix("@").split("#")
	map_overlay.goal_token = _guide.caption
	_quest.points = talents.points()
	_quest.goal = goal[0]
	_quest.goal_color = Color(goal[1]) if goal.size() > 1 else Color.WHITE
	_quest.heading = _guide.heading(pos)


## Signs that hang at gates and over the slime for as long as they are of use, and the
## thread of light toward the goal.
func _offer_signs(delta: float) -> void:
	var center := player._center()
	var still := player.velocity.length() < 0.4 and not director.active
	var way: Array = [] if director.active else Array(_guide.route)
	_stream.follow(way, _quest.goal_color, still, delta)
	_locked_left = maxf(0.0, _locked_left - delta)
	if _locked_left > 0.0:
		_prompts.offer("locked", center + Vector3(0.0, 2.1, 0.0), _need(_locked))
	for gate in get_tree().get_nodes_in_group("shortcut_gate"):
		if gate.closest_point(center).distance_to(center) > 4.5 or gate._broken:
			continue
		var tokens: Array = []
		match gate.kind:
			"absorb": tokens = GIFTS.assimilate if player.has_assimilate else _need("assimilate")
			"return": tokens = _need(gate.keeper)
			"impact":
				if player.has_elastic:
					tokens = GIFTS.elastic
				else:
					tokens = GIFTS.hard if player.has_hard else _need("elastic")
		_prompts.offer(gate.gate_id, Vector3(gate.global_position.x, center.y + 2.3, 0.0), tokens)


## A lit spring saves the journey; two of them make a road, opened with the map.
func _refresh_spring_signs() -> void:
	for bench in get_tree().get_nodes_in_group("rest_bench"):
		bench._prompt.tokens = ["up", "=  ", "Tab"] if _springs.size() > 1 and _springs.has(bench.bench_id) else ["up"]


func _refresh_form_hud() -> void:
	if _form_hud:
		_form_hud.set_state(player.form, player.has_elastic, player.has_hard)


func _refresh_map_shrines() -> void:
	var list: Array[Dictionary] = []
	for sh in get_tree().get_nodes_in_group("relic_shrine"):
		list.append({
			"pos": Vector2(sh.global_position.x, sh.global_position.y + 0.6),
			"name": FIREFLIES[sh.ability_id][0],
			"color": FIREFLIES[sh.ability_id][1],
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
	if not player.has_hard and _collected_orbs.size() >= HARD_COST:
		_sync_growth()
		_prompts.show_card(["@stone", "=  "] + GIFTS.hard, 4.0)
	_apply_light_bonus(true)
	_refresh_quest()
	if has_node("/root/SFX"):
		get_node("/root/SFX").play_orb_chime(_collected_orbs.size() - 1)
	if player and player.visual:
		player.visual.celebrate(0.55)
	_save_world_state()


func _on_bench_rested(bench: RestBench) -> void:
	_springs[bench.bench_id] = true
	_save_world_state()
	_refresh_spring_signs()
	if _springs.size() > 1:
		_quest.nudge_map()
	_show_region_title(bench.bench_name)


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
	_show_region_title(dest.name)
	_play_call()


func _on_relic_unlocked(id: String) -> void:
	_spawn_friend(id)
	_sync_growth()
	for gate in get_tree().get_nodes_in_group("shortcut_gate"):
		if gate.keeper == id:
			_broken_gates[gate.gate_id] = true
			_guide.opened(gate.gate_id)
	_play_call()
	_refresh_map_shrines()
	_refresh_quest()
	_save_world_state()
	for shrine in get_tree().get_nodes_in_group("relic_shrine"):
		if shrine.ability_id == id:
			_play_rescue(id, shrine)


func _on_gate_broken(gate_id: String) -> void:
	_broken_gates[gate_id] = true
	_guide.opened(gate_id)
	_save_world_state()
	_quest.nudge_map()


func _on_lore_inspected(tablet_id: String) -> void:
	if not _read_lore.has(tablet_id):
		_quest.nudge_map()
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
	var heart: Node3D = get_tree().get_nodes_in_group("leyline_heart")[0]
	if _reunited and is_true:
		_play_resonance(heart, "群 星 重 燃", "stars")
	elif _reunited:
		_play_resonance(heart, "一 起 回 家", "home")
	else:
		_play_resonance(heart, "燈 火 仍 在 等" if is_true else "微 光 長 存", "glimmer")


func _on_player_fell() -> void:
	player.set_physics_process(false)
	for water in get_tree().get_nodes_in_group("water_pool"):
		if water.has_method("contains_x") and water.contains_x(player.global_position.x) 				and absf(water.global_position.y - player.global_position.y) < 6.0:
			water.splash(player.global_position.x)
	Passage.carry_home($UI, player, _current_zone_id, player.respawn)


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
