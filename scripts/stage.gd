extends Node3D
## Plays one stage of the stage mode (see StageDefs): build its map, find the treasure
## at the far end, which opens the shortcut seal and lights the exit portal, then
## leave through the portal. Every ability is available from the start.
##
## It speaks through pictures: StageDirector films the opening, the treasure, the seal
## and the exit; key caps (KeyPrompts) and trails of light do the explaining.
##
## Runs on the same shell as the big cave, but keeps nothing from it: orbs and gates
## last for one attempt, and only the clear itself is saved (by the "Game" autoload).

const HudFlourishScript := preload("res://scripts/hud_flourish.gd")
const PauseFrameScript := preload("res://scripts/pause_frame.gd")
const GOLD := Color(1.0, 0.78, 0.36)
## The opening plays once per stage and session, not again on every retry.
static var _seen_opening := {}

@onready var player: Player = $Level/Player
@onready var spores: CPUParticles3D = $Level/Spores
@onready var backdrop: CaveBackdrop = $Backdrop
@onready var fade: ColorRect = $UI/Fade
@onready var hint: Label = $UI/Hint
@onready var area_title: Label = $UI/AreaTitle
@onready var orb_label: Label = $UI/OrbCounter
@onready var map_hint: Label = $UI/MapHint
@onready var map_overlay: WorldMapOverlay = $UI/WorldMap
@onready var pause_overlay: ColorRect = $UI/PauseOverlay

var index := 0
var stage: Dictionary
var time := 0.0
var orbs_got := 0
var orbs_total := 0
var objective_done := false
var cleared := false

var _game: Node
var director: StageDirector
var arena: BossArena
var _prompts: KeyPrompts
var _pips: OrbPips
var _title_tween: Tween
var _flourish: Control
var _zone_id := ""
## 0..1: how far the light of the woken Leyline Heart has spread through the last stage.
var dawn := 0.0
## 0..1: how far the cave itself has woken: from the treasure on, plants and seams glow.
var awake := 0.0:
	set(k):
		awake = k
		RenderingServer.global_shader_parameter_set("cave_awake", k)
var _waking: Tween
var _giant_seen := false
var _giant_cell := Vector2i(-1, -1)


## Runs before the terrain builds itself: point it at this stage's map and zones.
func _enter_tree() -> void:
	_game = get_node("/root/Game")
	index = _game.stage_index
	stage = StageDefs.get_stage(index)
	WorldZone.stage_zones = StageDefs.world_zones(index)
	$Level/Terrain.map_path = stage.map
	var bounds := _map_rect(String(stage.map))
	$Backdrop.position = Vector3(bounds.position.x, bounds.position.y, 0.0)
	$Backdrop.level_width = bounds.size.x
	$Backdrop.level_height = bounds.size.y


func _exit_tree() -> void:
	WorldZone.stage_zones = []
	awake = 0.0
	Engine.time_scale = 1.0
	RenderingServer.global_shader_parameter_set("stage_ground", Vector2.ZERO)


static func _map_rect(path: String) -> Rect2:
	var cols := 0
	var rows := 0
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var l := line.strip_edges(false, true)
		if l.length() > 0:
			rows += 1
			cols = maxi(cols, l.length())
	var size := Vector2(cols, rows) * CaveLevel.CELL
	return Rect2(CaveLevel.X0, CaveLevel.Y_TOP - size.y, size.x, size.y)


func _ready() -> void:
	get_tree().paused = false
	var bounds := _map_rect(String(stage.map))
	player.level_bounds = bounds
	player.cave = $Level/Terrain
	backdrop.frame(bounds, index in [3, 5, 7], 0.58 if index < 6 else 0.80)
	player.kill_y = bounds.position.y - 20.0
	player.fell.connect(_on_player_fell)
	if stage.has("light_time"):
		player.needs_light = true
		player.glow_time = stage.light_time
	player.hazard_warp.connect(_on_hazard_warp)

	var forms := FormHud.new()
	forms.position = Vector2(26.0, 20.0)
	forms.show_names = false
	$UI.add_child(forms)
	forms.set_state(player.form, true, true)
	player.form_changed.connect(func(f: int) -> void: forms.set_state(f, true, true))
	var hearts := HeartsHud.new()
	hearts.position = Vector2(30.0, 92.0)
	$UI.add_child(hearts)
	hearts.set_hp(player.hp, player.max_hp)
	player.hp_changed.connect(hearts.set_hp)

	map_overlay.world_rect = bounds
	map_overlay.map_title = "%s  ·  %s" % [stage.num, stage.title]
	_flourish = HudFlourishScript.new()
	_flourish.area_title = area_title
	_flourish.orb_label = orb_label
	$UI.add_child(_flourish)
	$UI.move_child(_flourish, 1)
	PauseFrameScript.install(pause_overlay, stage.title, [[["Esc"], "繼續"], [["R"], "重來"], [["Q"], "選關"],
		[["Tab"], "地圖"], [["M"], "靜音"], [["1", "2", "3"], "型態"], [["Space"], "放開"], [["Shift"], "觸手"], [["J"], "吸收"]])
	for label: Label in [hint, map_hint, orb_label, $UI/RelicBanner]:
		label.hide()
	_pips = OrbPips.new()
	$UI.add_child(_pips)
	_prompts = KeyPrompts.new()
	_prompts.prompts = stage.get("prompts", [])
	_prompts.player = player
	$UI.add_child(_prompts)
	$UI.move_child(_prompts, 1)
	director = StageDirector.new()
	add_child(director)
	director.hud = [forms, hearts, _pips]
	CleanPixels.watch($WorldEnvironment)
	director.setup(player, $UI, $WorldEnvironment.camera_attributes)
	director.cut_made.connect(func() -> void: _show_zone(director.cam_look, 1.0))

	for item in director.hud:
		item.modulate.a = 0.0  # nothing over the black before the place itself is seen
	area_title.modulate.a = 0.0
	area_title.text = stage.title
	fade.modulate.a = 1.0
	_wire_props()
	_open()


func _wire_props() -> void:
	for orb in get_tree().get_nodes_in_group("collectible_orb"):
		orbs_total += 1
		orb.collected.connect(_on_orb_collected.bind(orb))
	_pips.total = orbs_total
	var springs: Array[Dictionary] = []
	for b in get_tree().get_nodes_in_group("rest_bench"):
		springs.append({"pos": Vector2(b.global_position.x, b.global_position.y), "name": b.bench_name, "id": b.bench_id})
		b.rested.connect(_on_rested)
	map_overlay.benches = springs
	for chest in get_tree().get_nodes_in_group("treasure_chest"):
		chest.touched.connect(_on_treasure_touched.bind(chest))
		chest.opened.connect(_on_core_absorbed)
	if stage.goal == "boss":
		arena = BossArena.new()
		$Level.add_child(arena)
		arena.setup(self, stage.boss)
		arena.beaten.connect(_on_boss_beaten)
	for heart in get_tree().get_nodes_in_group("leyline_heart"):
		heart.asleep = true
		heart.answers = false
	for portal in get_tree().get_nodes_in_group("exit_portal"):
		portal.reached.connect(_on_exit_reached.bind(portal))
	for cells: Array in stage.get("trails", []):
		_light_trail(cells, Color(0.40, 0.85, 0.82, 0.55), false)

	_show_zone(player.global_position, 1.0)
	player.reset_camera()


func _process(delta: float) -> void:
	var overlay_open := map_overlay.visible or pause_overlay.visible
	for item in director.hud:
		item.visible = not overlay_open
	_prompts.visible = not overlay_open
	_prompts.active = not (director.active or objective_done or cleared) and area_title.modulate.a < 0.35
	_flourish.hide_hud = overlay_open
	if get_tree().paused or cleared:
		return
	if not director.active:
		time += delta
	var p := player.global_position
	spores.global_position = Vector3(p.x, p.y, -1.5)
	map_overlay.record_position(p)

	_show_zone(director.cam_look if director.active else p, 1.0 - exp(-1.8 * delta))
	_await_giant(p)


## The first time the slime rests where the cave stands wide open, the giant comes by.
func _await_giant(p: Vector3) -> void:
	if _giant_seen or objective_done or director.active or time < 12.0 or not (player.is_on_floor() or player._stuck):
		return
	var at := Vector2i((Vector2(p.x, p.y) / CaveLevel.CELL).floor())
	if at == _giant_cell:
		return
	_giant_cell = at
	if arena and p.distance_to(arena.boss.global_position) < 36.0 or not Colossus.room_at($Level/Terrain, p):
		return
	_giant_seen = true
	var gate: Node3D = get_tree().get_first_node_in_group("exit_portal")
	var giant := Colossus.pass_by(self, gate.global_position.x - p.x if gate else 1.0, index / 7.0)
	hush(-0.8, 3.0)
	_sfx("well_bell", -10.0, 0.34)
	giant.eye_passed.connect(func() -> void:
		player.visual.wonder = giant
		LightWave.send(self, player.global_position, 0.7, 34.0, 3.4)
		_sfx("well_bell", -13.0, 0.45)
		if not objective_done:
			hush(0.0, 7.0))


## Leans fog, light, distant view and rock colours toward the zone around `at`.
func _show_zone(at: Vector3, rate: float) -> void:
	var zone := WorldZone.zone_at(at)
	_zone_id = zone.id
	var env: Environment = $WorldEnvironment.environment
	env.fog_light_color = env.fog_light_color.lerp((zone.fog as Color).lerp(Color(0.24, 0.36, 0.40), dawn), rate)
	env.ambient_light_color = env.ambient_light_color.lerp((zone.ambient as Color).lerp(Color(0.52, 0.62, 0.60), dawn), rate)
	backdrop.set_biome_atmosphere(env.fog_light_color, env.ambient_light_color)
	backdrop.blend_vista(_zone_id, rate, false)


func _light_trail(cells: Array, color: Color, flowing: bool) -> void:
	var path: Array[Vector2i] = []
	path.assign(cells)
	$Level/Terrain._guide_lights(path, color, flowing)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: Key = event.physical_keycode
	if director.active:
		if key in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			director.skip()
		else:
			director.hint_skip()
		return
	if cleared:
		if key == KEY_R:
			_game.restart_stage()
		elif key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
			_leave()
		return
	match key:
		KEY_TAB:
			if not pause_overlay.visible:
				_show_map(not map_overlay.visible)
		KEY_ESCAPE:
			if map_overlay.visible:
				_show_map(false)
			else:
				pause_overlay.visible = not pause_overlay.visible
				get_tree().paused = pause_overlay.visible
		KEY_R:
			if pause_overlay.visible:
				_game.restart_stage()
		KEY_Q:
			if pause_overlay.visible:
				_game.goto_title()
		KEY_M:
			get_node("/root/SFX").toggle_mute()


func _show_map(on: bool) -> void:
	map_overlay.visible = on
	get_tree().paused = on
	map_overlay.queue_redraw()


## The next stage; after the last one the title page, which opens with the ending.
func _leave() -> void:
	if StageDefs.has_map(index + 1):
		_game.start_stage(index + 1)
	else:
		_game.ending = index == StageDefs.count() - 1
		_game.goto_title()


# ------------------------------------------------------------------ scenes

## The way out, asleep and shut; then the slime wakes up beside it.
func _open() -> void:
	var gate: Node3D = get_tree().get_first_node_in_group("exit_portal")
	var seal := _seal()
	for i in 40:  # let the slime settle on the floor behind the black
		await get_tree().physics_frame
		if player._stuck:
			break
	create_tween().tween_property(fade, "modulate:a", 0.0, 1.1)
	if gate == null or seal == null or _seen_opening.has(index):
		_show_title()
		for item in director.hud:
			create_tween().tween_property(item, "modulate:a", 1.0, 0.8).set_delay(0.6)
		return
	_seen_opening[index] = true
	awake = -0.55
	director.start()
	# First the place itself, wide and quiet, with only its name.
	var view := _grand_view()
	_show_zone(view, 1.0)
	director.shot(view + Vector3(-3.4, 0.5, 0.0), 45.0, 0.0, 24.0, 0.0)
	director.then(_show_title)
	director.shot(view + Vector3(3.0, -0.3, 0.0), 41.0, 3.3, 24.0, 0.0)
	# Then where the slime woke up: the way out is held shut, the ring is asleep.
	director.cut(seal.global_position + Vector3(0.6, 0.0, 0.0), 26.0)
	director.then(func() -> void: awake = -1.4)  # only the amber shows
	director.wait(0.3)
	director.shot(gate.center() + Vector3(0.4, 0.0, 0.0), 25.0, 1.4)
	director.shot(player.global_position + Vector3(0.0, 1.0, 0.0), 21.0, 1.4)
	director.then(func() -> void:
		player.visual.celebrate(0.8)
		LightWave.send(player, player.global_position + Vector3(0.0, 0.6, 0.0), 1.0, 24.0, 2.6)
		hush(0.0, 1.3)
		_sfx("drip", 0.0, 1.0))
	director.wait(0.8)
	director.finish()


## The middle of the most open picture in the stage's own country: mostly air, a little ground to
## stand it on.
func _grand_view() -> Vector3:
	var cave: CaveLevel = $Level/Terrain
	var sums: Array[PackedInt32Array] = []  # solid cells above and left of each cell
	for r in cave._h + 1:
		var row := PackedInt32Array()
		row.resize(cave._w + 1)
		if r > 0:
			var run := 0
			for c in cave._w:
				run += int(cave.solid(c, r - 1))
				row[c + 1] = sums[r - 1][c + 1] + run
		sums.append(row)
	var best := player.global_position + Vector3(0.0, 2.0, 0.0)
	var top := -INF
	for r in cave._h - 9:
		for c in cave._w - 17:
			var all := sums[r + 9][c + 17] - sums[r][c + 17] - sums[r + 9][c] + sums[r][c]
			var low := sums[r + 9][c + 17] - sums[r + 6][c + 17] - sums[r + 9][c] + sums[r + 6][c]
			var score := -absf(all / 153.0 - 0.20) + 0.5 * float(low) / maxf(all, 1.0)
			if score > top:
				var at := cave.cell_center(c + 8, r + 4)
				if WorldZone.zone_at(at).id == String(stage.zones[-1][0]) \
						and (arena == null or at.distance_to(arena.boss.global_position) > 36.0):  # keep the boss a surprise
					top = score
					best = at
	return best


## The bud blooms and its light goes into the slime; far away the seal breaks and the
## gate wakes. The story's facts are set by the scene's own steps, so skipping it
## leaves the same world behind.
func _on_treasure_touched(chest: Node3D) -> void:
	if objective_done or director.active:
		return
	director.start()
	hush(-1.4, 1.4)
	director.shot(chest.global_position + Vector3(0.4, 1.7, 0.0), 24.0, 1.0)
	director.wait(1.1)
	director.shot(chest.global_position + Vector3(0.6, 2.0, 0.0), 21.0, 1.6)
	# The light has gone in; now it runs out over the whole cave, and the view opens with it.
	director.then(_light_the_way)
	director.shot(chest.global_position + Vector3(0.0, 2.6, 0.0), 46.0, 1.5, 24.0)
	director.then(func() -> void:
		LightWave.send(self, player.global_position + Vector3(0.0, 0.6, 0.0), 1.3, 30.0, 3.2))
	director.wait(1.6)
	_show_way_out()


## The boss breaks apart and its light goes into the slime.
func _on_boss_beaten() -> void:
	var heart: Node3D = get_tree().get_first_node_in_group("leyline_heart")
	var fallen: Vector3 = arena.boss.global_position + Vector3(0.0, 1.4, 0.0)
	# The last blow hangs in the air for a moment, and the cave goes dark around it.
	_drop_title()
	Engine.time_scale = 0.28
	get_tree().create_timer(0.55, true, false, true).timeout.connect(func() -> void: Engine.time_scale = 1.0)
	director.start()
	hush(-2.2, 0.5)
	director.shot(fallen, 25.0, 0.45)
	director.wait(1.35)
	# What the shadow had swallowed comes free, rises, and finds the slime.
	director.then(_free_light.bind(fallen))
	director.shot(fallen + Vector3(0.0, 0.9, 0.0), 29.0, 0.8)
	director.shot(player.global_position + Vector3(0.0, 1.0, 0.0), 24.0, 1.0)
	director.then(_on_core_absorbed)
	director.then(func() -> void:
		LightWave.send(self, player.global_position + Vector3(0.0, 0.6, 0.0), 1.5, 44.0, 4.0)
		_sfx("well_bell", -3.0, 0.8))
	director.then(_light_the_way)
	director.shot(player.global_position + Vector3(0.0, 2.6, 0.0), 44.0, 1.6, 24.0)
	director.wait(0.7)
	if heart:
		director.shot(heart.global_position + Vector3(0.0, 2.6, 0.0), 30.0, 1.4)
		director.then(func() -> void:
			heart.set_awakened_visual(true)
			_sfx("goal", 0.0, 0.8)
			create_tween().tween_property(self, "dawn", 1.0, 3.0))
		director.wait(0.9)
		# The end of the dark: the view opens while wave after wave runs out from the heart,
		# and everything the mountain had closed over swims free around it.
		director.then(func() -> void:
			var middle := heart.global_position + Vector3(0.0, 3.0, 0.0)
			_giant_seen = true
			var giant := Colossus.pass_by(self, 1.0, 1.0)
			giant._t = 7.0  # already coming in, and everything it has burns
			for spec: Array in [[10.5, 3.4, -6.0, 1.0, 0, 0.75], [9.5, 1.4, -8.5, -1.0, 1, 0.8],
					[-13.0, 0.6, -9.5, 1.0, 1, 0.6], [15.0, 6.4, -9.0, 1.0, 0, 0.5]]:
				Spirit.pass_by(self, middle + Vector3(spec[0], spec[1] - 1.5, spec[2]), spec[3], spec[4], 13.0, spec[5]))
		director.shot(heart.global_position + Vector3(0.0, 3.4, 0.0), 50.0, 2.6, 25.0)
		for beat in 2:
			director.then(func() -> void:
				LightWave.send(heart, heart.global_position + Vector3(0.0, 2.6, 0.0), 1.4, 44.0, 3.6)
				_sfx("well_bell", -5.0, 1.0 + 0.19 * beat))
			director.wait(1.1)
	_show_way_out()


## A small sun and a swarm of sparks lift out of the fallen shell and stream into the slime.
func _free_light(from: Vector3) -> void:
	_sfx("goal", -4.0, 1.35)
	for i in 22:
		var core := i == 0
		var angle := i * 2.4
		var mote := Sculpt.halo(self, from + Vector3(cos(angle), sin(angle) * 0.5, 0.4) * (0.0 if core else 0.9),
			1.5 if core else 0.22 + 0.16 * absf(sin(i * 1.7)), Color(1.0, 0.72, 0.34, 0.75) if i % 3 != 1 else Color(0.5, 0.95, 1.0, 0.7))
		(mote.material_override as ShaderMaterial).set_shader_parameter("lean", 0.0)
		(mote.material_override as ShaderMaterial).set_shader_parameter("steady", true)
		mote.scale = Vector3.ONE * 0.05
		var late := 0.0 if core else 0.02 * i
		var up := mote.position + Vector3(cos(angle) * 1.1, 1.5 + 0.7 * sin(i * 1.3), 0.6) * (Vector3(0, 1, 1) if core else Vector3.ONE)
		var fly := create_tween()
		fly.tween_interval(late)
		fly.tween_property(mote, "position", up, 0.75).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		fly.parallel().tween_property(mote, "scale", Vector3.ONE, 0.5)
		fly.tween_method(func(k: float) -> void:
			var to := player.global_position + Vector3(0.0, 0.5, 0.7)
			mote.position = up.lerp(to, k) + Vector3(0.0, 1.4 * sin(k * PI), 0.0)
			mote.scale = Vector3.ONE * (1.0 - 0.75 * k), 0.0, 1.0, 1.0 - late * 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
		fly.tween_callback(mote.queue_free)


## Far away the seal breaks and the gate wakes, then back to the slime.
func _show_way_out() -> void:
	var gate: Node3D = get_tree().get_first_node_in_group("exit_portal")
	var seal := _seal()
	var home := player.global_position
	if seal:
		director.cut(seal.global_position + Vector3(0.8, 0.0, 0.0), 27.0)
	director.then(func() -> void:
		if seal:
			seal.open())
	director.wait(2.5)
	if gate:
		director.shot(gate.center() + Vector3(0.0, 0.1, 0.0), 24.0, 1.0)
	director.then(func() -> void:
		if gate:
			gate.activate())
	director.wait(2.1)
	director.cut(home + Vector3(-1.0, 1.2, 0.0), 42.0, 23.5, 0.6)
	director.finish()


## Below zero the cave holds its breath: plants go out and the picture sinks. Above, it glows.
func hush(to: float, seconds: float) -> void:
	if _waking:
		_waking.kill()
	_waking = create_tween()
	_waking.tween_property(self, "awake", to, seconds).set_trans(Tween.TRANS_SINE)


## The objective is complete: a stream of light runs home from the treasure.
func _light_the_way() -> void:
	if objective_done:
		return
	objective_done = true
	hush(1.0, 1.8)
	_call_spirits()
	if stage.has("way_home"):
		_light_trail(stage.way_home, Color(1.0, 0.76, 0.34, 0.9), true)


## What lies in the rock wakes with the light: one after another the old swimmers cross
## the distance behind the slime, always toward the way out.
func _call_spirits() -> void:
	var gate: Node3D = get_tree().get_first_node_in_group("exit_portal")
	if gate == null:
		return
	var turn := index
	await get_tree().create_timer(0.7, false).timeout
	while is_inside_tree() and objective_done and not is_queued_for_deletion():
		var here := player.global_position
		var way := signf(gate.global_position.x - here.x)
		if way == 0.0:
			way = 1.0
		# The first is already close by; the later ones come in from outside the picture.
		var start := -5.0 if turn == index else -17.0
		Spirit.pass_by(self, Vector3(here.x + way * start, here.y + 4.6 + 0.8 * (turn % 3), -6.0 - 1.2 * (turn % 2)),
			way, turn % 2, 15.0, 1.0 if turn == index else 0.8 + 0.14 * (turn % 3))
		if turn == index:
			_sfx("well_bell", -9.0, 0.63)
		turn += 1
		await get_tree().create_timer(17.0, false).timeout


func _on_core_absorbed() -> void:
	player.visual.celebrate(1.0)
	create_tween().tween_method(func(k: float) -> void: player.visual.set_absorbed_glow(k, GOLD), 1.0, 0.0, 3.5) \
		.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


## The slime is drawn into the light, the light fills the screen, then the result.
func _on_exit_reached(gate: Node3D) -> void:
	if cleared:
		return
	cleared = true
	var result := StageResult.new()
	result.best = _game.mark_cleared(index, time, orbs_got, orbs_total)
	result.got = orbs_got
	result.total = orbs_total
	result.zone = _zone_id
	result.time_text = _game.format_time(time)
	_drop_title()
	player.visual.celebrate(1.0)
	_sfx("goal", 0.0, 1.0)
	gate.flare(2.0)
	var from := player.global_position
	var into: Vector3 = gate.center() - Vector3(0.0, 0.3, 0.0)
	var tw := director.start()
	director.shot(gate.center(), 21.0, 1.0)
	tw.parallel().tween_method(func(k: float) -> void:
		var a := k * TAU * 1.25
		player.global_position = from.lerp(into, k) + Vector3(sin(a), 1.0 - cos(a), 0.0) * 0.55 * (1.0 - k)
		player.visual.scale = Vector3.ONE * lerpf(1.0, 0.12, k * k)
		, 0.0, 1.0, 1.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	var way := Passage.open($UI, _zone_id, Vector2(0.5, 0.5))
	director.then(player.visual.hide)
	way.ride(tw, 0.65, 2.1)
	director.then(func() -> void:
		director.dip.color = Color("04141f")
		director.dip.modulate.a = 1.0
		$UI.add_child(result)  # its picture comes up at the end of the way
		director.active = false
		get_tree().create_timer(1.4).timeout.connect(way.queue_free))


func _seal() -> StageBarrier:
	for bar in get_tree().get_nodes_in_group("stage_barrier"):
		if bar.mode == "seal":
			return bar
	return null


# ------------------------------------------------------------------ events

func _on_orb_collected(orb: Node3D = null) -> void:
	orbs_got += 1
	var eye := get_viewport().get_camera_3d()
	if orb and eye:
		_pips.launch(eye.unproject_position(orb.global_position))
	_pips.got = orbs_got
	get_node("/root/SFX").play_orb_chime(orbs_got - 1)
	player.visual.celebrate(0.55)


func _on_rested(bench: RestBench) -> void:
	map_overlay.lit_springs[bench.bench_id] = true


func _drop_title() -> void:
	if _title_tween:
		_title_tween.kill()
	area_title.modulate.a = 0.0


func show_title(text: String) -> void:
	area_title.text = text
	_show_title()


func _show_title() -> void:
	if _title_tween:
		_title_tween.kill()
	_title_tween = create_tween()
	_title_tween.tween_property(area_title, "modulate:a", 1.0, 0.8)
	_title_tween.tween_interval(1.4)
	_title_tween.tween_property(area_title, "modulate:a", 0.0, 1.0)


func _sfx(id: String, volume: float, pitch: float) -> void:
	get_node("/root/SFX").play(id, volume, pitch)


func _on_player_fell() -> void:
	player.set_physics_process(false)
	Passage.carry_home($UI, player, _zone_id, player.respawn)


## Thorns: a quick fade back to the last safe ground.
func _on_hazard_warp() -> void:
	var tw := create_tween()
	tw.tween_interval(0.35)
	tw.tween_property(fade, "modulate:a", 1.0, 0.2)
	tw.tween_callback(player.warp_to_safe)
	tw.tween_interval(0.1)
	tw.tween_property(fade, "modulate:a", 0.0, 0.3)
