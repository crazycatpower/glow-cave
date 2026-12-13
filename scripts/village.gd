extends Node3D
## Prologue. Crawl, run out of adhesion, find the low sluice, follow the bell.
const MAIN := "res://scenes/main.tscn"
var done_path := "user://village_crossed.cfg"
const BRASS := Color("ba8750")
const WOOD := Color("503d3b")
const IRON := Color("122735")
const GOLD := Color("ffcd70")
@onready var player: Player = $Level/Player
@onready var hint: Label = $UI/Hint
@onready var title: Label = $UI/AreaTitle
@onready var fade: ColorRect = $UI/Fade
var gate: StaticBody3D
var gauge: Line2D
var stranger: SlimeVisual
var bell: Node3D
var opened := false
var slipped := false
var leaving := false
var spotted := false
var arrived := false
var time := 0.0
var next_call := 0.0
var preview := false
var _materials := {}


func _enter_tree() -> void:
	var zone := WorldZone.base("ruins")
	zone.rect = Rect2(-124,34,152,66)
	WorldZone.stage_zones = [zone]


func _exit_tree() -> void:
	WorldZone.stage_zones.clear()


func _ready() -> void:
	get_tree().paused = false
	var replay := get_tree().has_meta("replay_village")
	if replay:
		get_tree().remove_meta("replay_village")
	if not preview and not replay and FileAccess.file_exists(done_path):
		leaving = true
		get_tree().change_scene_to_file.call_deferred(MAIN)
		return
	player.level_bounds = Rect2(-124,34,152,66)
	player.reset_camera()
	gate = StaticBody3D.new()
	gauge = Line2D.new()
	stranger = SlimeVisual.new()
	bell = Node3D.new()
	player.latch_pulled.connect(open_gate)
	$UI/OrbCounter.hide()
	$UI/MapHint.hide()
	$UI/PauseOverlay.get_child(0).text = "被吞沒的村莊\n\nEsc 繼續    R 回到岸邊    M 聲音"
	hint.add_theme_constant_override("outline_size",6)
	hint.add_theme_color_override("font_outline_color",Color("051426"))
	hint.text = ""
	$UI.add_child(gauge)
	gauge.width = 4
	gauge.antialiased = true
	gauge.begin_cap_mode = Line2D.LINE_CAP_ROUND
	gauge.end_cap_mode = Line2D.LINE_CAP_ROUND
	$Backdrop.blend_vista("ruins",1.0,false)
	$WorldEnvironment.environment.ambient_light_color = Color("789499")
	$WorldEnvironment.environment.fog_light_color = Color("174353")
	_pool(-110,60.14,15)
	_pool(-8,44.18,17)
	_sluice()
	_village()
	_set_ring(Vector3(-74.05,65.75,0))
	fade.modulate.a = 1.0
	create_tween().tween_property(fade,"modulate:a",0.0,1.25)
	_caption("序 章　·　潮 痕")
	get_node("/root/SFX").play("drip",-3.0,0.68)


func _caption(words: String) -> void:
	title.text = words
	title.modulate.a = 0
	var tween := create_tween()
	tween.tween_property(title,"modulate:a",1.0,0.7)
	tween.tween_interval(1.6)
	tween.tween_property(title,"modulate:a",0.0,0.8)


func _pool(x: float, y: float, width: float) -> void:
	var pool := WaterPool.new()
	pool.size = Vector3(width,0.55,3.8)
	pool.position = Vector3(x,y-0.275,0)
	add_child(pool)


func _part(parent: Node3D, mesh: Mesh, p: Vector3, color: Color, lit := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var key := color.to_html() + str(lit)
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.73
		if lit:
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 2.0
		_materials[key] = mat
	node.material_override = _materials[key]
	node.position = p
	parent.add_child(node)
	return node


func _box(parent: Node3D, p: Vector3, size: Vector3, color: Color, angle := 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_part(parent,mesh,p,color).rotation.z = angle


func _round(parent: Node3D, p: Vector3, a: float, b: float, height: float, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = a
	mesh.top_radius = b
	mesh.height = height
	mesh.radial_segments = 16
	_part(parent,mesh,p,color)


func _shine(parent: Node3D, p: Vector3, color: Color, radius: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = radius
	light.light_energy = 1.7
	light.position = p
	parent.add_child(light)


func _sluice() -> void:
	gate.position = Vector3(-73,67,0)
	add_child(gate)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	# A continuous face across the arch prevents the probe finding a ledge at the seam.
	shape.size = Vector3(2,14,3)
	collision.position.y = 4.0
	collision.shape = shape
	gate.add_child(collision)
	for i in 5:
		_box(gate,Vector3(i*0.4-0.8,0,0),Vector3(0.38,6.0,2.6),WOOD.lightened(i*0.023))
	for y in [-2.8,-1.25,0.5,2.8]:
		_box(gate,Vector3(0,y,0),Vector3(2.03,0.2,2.85),BRASS)
	_box(gate,Vector3(0,1.65,1.33),Vector3(0.19,2.65,0.12),IRON,0.69)
	var ring := TorusMesh.new()
	ring.outer_radius = 0.51
	ring.inner_radius = 0.35
	_part(gate,ring,Vector3(-0.82,-1.25,1.55),GOLD,true).rotation.x = PI*0.5
	_shine(gate,Vector3(-1.35,-1.25,1.85),GOLD,4.0)


func _set_ring(point: Vector3) -> void:
	var ring := Marker3D.new()
	add_child(ring)
	ring.global_position = point
	player.pull_latch = ring


func open_gate() -> void:
	if opened:
		if not leaving:
			_finish()
		return
	opened = true
	player.pull_latch.queue_free()
	_set_ring(Vector3(-6,46.3,0))
	$"/root/SFX".play("crumble_warn",-3,0.6)
	var move := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	move.tween_property(gate,"position:y",73.2,1.15)
	move.tween_callback(gate.queue_free)


func _house(x: float,y: float,z: float,k: float,lean: float) -> void:
	var hut := Node3D.new()
	hut.position = Vector3(x,y,z)
	hut.scale = Vector3.ONE*k
	hut.rotation.z = lean
	add_child(hut)
	# Keep the stone foot level even when the timber shell has tilted.
	_round(self,Vector3(x,y-0.45*k,z),2.48*k,2.26*k,2.35*k,Color("1a303e"))
	_round(self,Vector3(x,y+0.69*k,z),2.33*k,2.28*k,0.22*k,WOOD)
	_round(hut,Vector3(0,1.5,0),2.2,1.85,5.0,Color("354955"))
	for i in 3:
		_round(hut,Vector3(0,3.8+i*0.86,0),2.9-i*0.85,1.62-i*0.8,1.21,Color("24404a"))
		_round(hut,Vector3(0,3.22+i*0.86,0),2.92-i*0.85,2.86-i*0.85,0.12,BRASS)
	_round(hut,Vector3(0,6.5,0),0.21,0.0,1.7,BRASS)
	for i in [-1,0,1]:
		var window := SphereMesh.new()
		window.radius = 0.31
		window.height = 1.17
		var p := Vector3(i*1.03,2.04,1.99-absf(i)*0.27)
		_part(hut,window,p,GOLD if i == 0 else IRON,i == 0).scale.z = 0.35
		_box(hut,p+Vector3(0,0,0.12),Vector3(0.07,1.2,0.09),WOOD)
		_box(hut,p+Vector3(0,0,0.12),Vector3(0.65,0.07,0.1),WOOD)
	_shine(hut,Vector3(0,2,2.5),GOLD,3.1)


func _village() -> void:
	# The far bank projects left as the camera climbs. Leave enough bedrock
	# under each footprint for the full approach, including the screen edge.
	for house in [[-27.8,71,-10,1.56,0.16],[-21.5,71,-12,1.92,-0.09],[5,70,-11,1.96,-0.22],
			[-32.3,71.5,-5,0.9,-0.12],[-22,71,-6,1.06,0.07],[10,71,-5,0.98,0.15]]:
		_house(house[0],house[1],house[2],house[3],house[4])
	for side in [-1,1]:
		var x: float = -8.0+side*4.55
		_box(self,Vector3(x,73,-1),Vector3(0.44,3.0,0.52),WOOD)
		_box(self,Vector3(x,74.45,-1),Vector3(0.6,0.2,0.65),BRASS)
		_box(self,Vector3(x+side*1.8,73.7,-1.1),Vector3(4.1,0.13,0.18),WOOD,side*0.07)
		_box(self,Vector3(x-side*0.74,71.45,-0.9),Vector3(1.85,0.24,0.63),WOOD,side*0.78)
	stranger.position = Vector3(-1.6,72.12,1.85)
	stranger.scale = Vector3.ONE*1.06
	add_child(stranger)
	stranger.set_absorbed_glow(1.0,Color("ffb24e"))
	_shine(stranger,Vector3(0,0.6,1),GOLD,4)
	bell.position = Vector3(-6,47.3,-1.1)
	add_child(bell)
	_box(bell,Vector3(0,4.2,0),Vector3(0.12,7.4,0.13),WOOD)
	_round(bell,Vector3.ZERO,0.95,0.42,1.6,BRASS)
	_round(bell,Vector3(0,-0.81,0),1.14,0.94,0.22,GOLD)
	var handle := TorusMesh.new()
	handle.inner_radius = 0.22
	handle.outer_radius = 0.37
	_part(bell,handle,Vector3(0,-1.16,0),GOLD,true).rotation.x = PI*0.5
	_shine(bell,Vector3(0,-1,1),GOLD,6.0)


func _process(delta: float) -> void:
	if leaving or get_tree().paused:
		return
	time += delta
	var p := player.global_position
	$Level/Spores.global_position = p + Vector3.BACK*-1.5
	_gauge()
	var note := ""
	if p.x < -99:
		note = "A / D　或　← / →　沿著岸邊爬行" if time > 1.2 else ""
	elif p.x < -92:
		note = "繼續向右，貼住石壁往上爬"
	elif not opened and p.x > -84:
		if player.wall_grip <= 0.0:
			slipped = true
		if p.y > 66.0:
			note = "黏液快乾了……" if player.wall_grip < 0.38 else ""
		elif player._center().distance_to(player.pull_latch.global_position) <= player._form_tentacle_range():
			note = "靠近銅環，按 Shift 或滑鼠右鍵伸出觸手"
		elif slipped:
			note = "牆腳有一枚銅環，在地面稍歇就能恢復黏力"
	elif opened and p.x < -64:
		note = "水閘升起了，穿過下方的水道"
	elif p.x > -57 and p.x < -39:
		note = "在平地稍歇，黏力就會恢復" if player.wall_grip < 0.8 else ""
	if p.x > -40 and not arrived:
		arrived = true
		_caption("被 吞 沒 的 村 莊")
	if p.x > -16 and not spotted:
		spotted = true
		stranger.squash(1.38)
		var flee := create_tween()
		flee.tween_interval(1.9)
		flee.tween_property(stranger,"position:x",13.8,2.35)
		flee.tween_property(stranger,"scale",Vector3.ZERO,0.32)
	if p.x > -33 and time >= next_call:
		next_call = time+4.3
		var call := create_tween()
		for pitch in [1.0,1.12,0.84]:
			call.tween_callback($"/root/SFX".play.bind("well_bell",clampf(-5.0-absf(p.y-46)*0.38,-20,-5),pitch))
			call.tween_interval(0.33 if pitch == 1.0 else 0.65)
	bell.rotation.z = sin(time*4.0)*0.09
	if p.x > -20 and p.y > 62 and spotted:
		note = "斷橋下傳來鐘聲……"
	if p.y < 50:
		var near := p.y < 45 and absf(p.x+6.0)<3.6
		note = "Shift / 右鍵　拉響銅鐘" if near else "靠近銅鐘"
	hint.text = note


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


func _finish() -> void:
	leaving = true
	hint.text = ""
	$"/root/SFX".play("well_bell",-1.0,0.67)
	bell.rotation.z = 0.55
	create_tween().tween_property(bell,"rotation:z",0.0,1.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(0.22).timeout
	player.set_physics_process(false)
	player.visual.set_absorbed_glow(1.0,GOLD)
	player.visual.celebrate()
	hint.text = "鐘聲喚醒了身體裡沉睡的力量。"
	var tween := create_tween()
	tween.tween_interval(1.1)
	tween.tween_property(fade,"modulate:a",1.0,1.25)
	await tween.finished
	if preview:
		return
	var save := ConfigFile.new()
	save.set_value("village","crossed",true)
	save.save(done_path)
	get_tree().change_scene_to_file(MAIN)


func _unhandled_input(event: InputEvent) -> void:
	if leaving or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			get_tree().paused = not get_tree().paused
			$UI/PauseOverlay.visible = get_tree().paused
		KEY_R:
			get_tree().paused = false
			$UI/PauseOverlay.hide()
			player.respawn()
			player.wall_grip = 1.0
		KEY_M:
			$"/root/SFX".toggle_mute()
