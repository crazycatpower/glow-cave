extends Node3D
## Prologue. Crawl, run out of adhesion, find the low sluice, follow the bell.
const MAIN := "res://scenes/main.tscn"
var done_path := "user://village_crossed.cfg"
const GOLD := Color("ffcd70")
@onready var player: Player = $Level/Player
@onready var title: Label = $UI/AreaTitle
@onready var fade: ColorRect = $UI/Fade
var gate: StaticBody3D
var gauge: Line2D
var stranger: SlimeVisual
const BELL := Vector3(-6,47.3,-1.1)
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
var director := StageDirector.new()
var _prompts := KeyPrompts.new()
var _ring_light: OmniLight3D


func _enter_tree() -> void:
	var zone := WorldZone.base("ruins")
	zone.rect = Rect2(-124,34,152,66)
	WorldZone.stage_zones = [zone]


func _exit_tree() -> void:
	WorldZone.stage_zones.clear()
	for spare: Node in [director, _prompts]:  # never came into the scene when it was left at once
		if is_instance_valid(spare) and spare.get_parent() == null:
			spare.queue_free()


func _ready() -> void:
	get_tree().paused = false
	done_path = get_node("/root/Game").test_path(done_path)
	var replay := get_tree().has_meta("replay_village")
	if replay:
		get_tree().remove_meta("replay_village")
	if not preview and not replay and FileAccess.file_exists(done_path):
		leaving = true
		get_tree().change_scene_to_file.call_deferred(MAIN)
		return
	player.level_bounds = Rect2(-124,34,152,66)
	player.cave = $Level/Terrain
	player.reset_camera()
	gate = StaticBody3D.new()
	gauge = Line2D.new()
	stranger = SlimeVisual.new()
	bell = Node3D.new()
	player.latch_pulled.connect(open_gate)
	for label: String in ["OrbCounter", "MapHint", "Hint", "RelicBanner"]:
		get_node("UI/" + label).hide()
	preload("res://scripts/pause_frame.gd").install($UI/PauseOverlay, "潮 痕", [
		[["Esc"], "繼續"], [["R"], "回到岸邊"], [["M"], "靜音"], [["Shift"], "觸手"], [["J"], "吸收"], [["1", "2", "3"], "型態"]])
	_prompts.player = player
	$UI.add_child(_prompts)
	$UI.move_child(_prompts, 0)
	director.process_mode = PROCESS_MODE_PAUSABLE
	add_child(director)
	director.hud = [gauge]
	CleanPixels.watch($WorldEnvironment)
	director.setup(player, $UI, $WorldEnvironment.camera_attributes)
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
	if preview:
		_caption("序 章　·　潮 痕")
	else:
		_play_opening()


## Far away a bell swings; on the shore a slime hears it.
func _play_opening() -> void:
	director.start()
	director.shot(bell.position + Vector3(0.0, 0.6, 1.1), 25.0, 0.0)
	director.shot(bell.position + Vector3(0.0, 1.6, 1.1), 34.0, 2.9)
	director.cut(player.global_position + Vector3(0.4, 0.7, 0.0), 20.0)
	director.then(func() -> void:
		player.visual.squash(1.35)
		_caption("序 章　·　潮 痕"))
	director.wait(1.0)
	_home_shot(1.5)
	director.finish()
	_ring_bell(0.5, -9.0)


## Back to the camera's resting view of the slime.
func _home_shot(duration: float, cut := false) -> void:
	var home := player.global_position + Vector3(0.0, 1.2, 0.0)
	if cut:
		director.cut(home, player.camera.fov, player._cam_world.z, 0.6)
	else:
		director.shot(home, player.camera.fov, duration, player._cam_world.z, 0.6)


func _ring_bell(delay: float, volume: float) -> void:
	var call := create_tween()
	call.tween_interval(delay)
	for pitch in [1.0,1.12,0.84]:
		call.tween_callback($"/root/SFX".play.bind("well_bell",volume,pitch))
		call.tween_callback(func() -> void: LightWave.send(self,bell.global_position,0.55,46.0,2.6))
		call.tween_interval(0.33 if pitch == 1.0 else 0.65)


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
	# Roots have grown across the way; a vine curls out of them and glows where a tentacle
	# can take hold.
	Sculpt.root_wall(gate,Vector3(1.9,6.1,2.4),41)
	Sculpt.part(gate,Sculpt.curl(0.42,0.085),_lit_vine(),Vector3(-0.82,-1.25,1.55))
	Sculpt.halo(gate,Vector3(-0.82,-1.25,1.5),2.0,Color(GOLD,0.35))
	_shine(gate,Vector3(-1.35,-1.25,1.85),GOLD,4.0)
	_ring_light = gate.get_child(-1)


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
	director.start()
	director.shot(Vector3(-72.4,66.4,0),30.0,0.8)
	director.wait(0.5)
	_home_shot(0.8)
	director.finish()


func _lit_vine() -> ShaderMaterial:
	return Sculpt.lit(Color(0.80,0.42,0.12),0.75,0.05,0.5)


## The village grew: every home is a hollow mushroom, and the flood has tilted them. All
## parts share one origin at the foot, so a house keeps its shape as the view shifts.
func _house(x: float,y: float,z: float,k: float,lean: float) -> void:
	var hut := Node3D.new()
	hut.position = Vector3(x,y-0.4,z)
	hut.scale = Vector3.ONE*k
	hut.rotation.z = lean*0.7
	add_child(hut)
	var stalk := ShaderMaterial.new()
	stalk.shader = preload("res://shaders/fungus_stalk.gdshader")
	stalk.set_shader_parameter("height",5.4)
	stalk.set_shader_parameter("grand",1.0)
	stalk.set_shader_parameter("tint",Vector3(0.42,0.36,0.62))
	var trunk: Array[Vector2] = [Vector2(2.75,-1.6),Vector2(2.35,-0.4),Vector2(2.0,0.6),Vector2(1.82,1.8),Vector2(1.62,3.2),
		Vector2(1.36,4.4),Vector2(1.28,5.6)]
	Sculpt.part(hut,Sculpt.lathe(trunk,36,[],0.045,9),stalk)
	var velvet := ShaderMaterial.new()
	velvet.shader = preload("res://shaders/fungus_cap.gdshader")
	velvet.set_shader_parameter("tint",Vector3(0.20,0.24,0.62))
	velvet.set_shader_parameter("radius",3.9)
	velvet.set_shader_parameter("spots",0.0)
	velvet.set_shader_parameter("grand",1.0)
	# The cap droops in soft folds, thick at the brim, gills running back to the stalk.
	var cap := Sculpt.sheet(22,64,func(u: float,v: float) -> Vector3:
		var a := -v*TAU
		var over := minf(u/0.62,1.0)
		var r := 3.9*sin(over*PI*0.5) if u < 0.62 else lerpf(3.9,1.2,(u-0.62)/0.38)
		var top := 7.5-2.7*pow(over,2.2) if u < 0.62 else lerpf(4.8,5.35,smoothstep(0.0,0.7,(u-0.62)/0.38))
		var fold := (sin(a*5.0+x)*0.6+sin(a*8.0+x*2.0)*0.4)*smoothstep(0.35,1.0,r/3.9)
		return Vector3(cos(a)*r*(1.0+fold*0.05),top-fold*0.34*smoothstep(0.5,1.0,over),sin(a)*r*(1.0+fold*0.05)),
		func(_u: float,_v: float) -> Color: return Color.BLACK,true)
	Sculpt.part(hut,cap,velvet)
	for i in 5:  # shelves of younger fungus up the side
		var turn := -1.35+i*0.13
		var shelf := Sculpt.sheet(8,20,func(u: float,v: float) -> Vector3:
			var a := -v*TAU
			var r := (0.52-i*0.05)*sin(minf(u/0.6,1.0)*PI*0.5) if u < 0.6 else (0.52-i*0.05)*(1.0-(u-0.6)*2.0)
			return Vector3(sin(turn)*1.95+cos(a)*r,1.1+i*0.52+0.16*(1.0-u*1.7)-0.05*cos(a*3.0),cos(turn)*1.95+sin(a)*r),
			func(_u: float,_v: float) -> Color: return Color.BLACK,true)
		Sculpt.part(hut,shelf,CaveLevel.flora_mat(Color(0.20,0.18,0.42),0.35,0.35,0.35))
	# Round hollows for windows: one still lit, the others long dark, each in a lip of bark.
	for i: int in [-1,0,1]:
		var turn := i*0.62
		var at := Vector3(sin(turn)*1.74,2.75-absf(i)*0.55,cos(turn)*1.74)
		var size := Vector2(0.46,0.66) if i == 0 else Vector2(0.30,0.40)
		var frame := Basis(Vector3.UP,turn)
		var pane := Sculpt.sheet(5,24,func(u: float,v: float) -> Vector3:
			return at+frame*Vector3(cos(-v*TAU)*u*size.x,sin(-v*TAU)*u*size.y,0.07*(1.0-u*u)),
			func(_u: float,_v: float) -> Color: return Color.WHITE,true)
		var glass := ShaderMaterial.new()
		glass.shader = preload("res://shaders/lit_hollow.gdshader")
		glass.set_shader_parameter("centre",at)
		glass.set_shader_parameter("size",size)
		Sculpt.part(hut,pane,glass if i == 0 else CaveLevel.flora_mat(Color(0.012,0.02,0.035),0.0))
		var rim: Array[Vector3] = []
		for n in 15:
			var a := n*TAU/14.0
			rim.append(at+frame*Vector3(cos(a)*size.x*1.06,sin(a)*size.y*1.06,0.03))
		var lip: Array[float] = [0.09,0.07,0.10,0.08,0.09]
		Sculpt.part(hut,Sculpt.tube(rim,lip,i+7,7,0.09),CaveLevel.flora_mat(Color(0.10,0.09,0.12),0.15,0.5,0.35))
	for part: Node in hut.get_children():
		(part as MeshInstance3D).extra_cull_margin = 12.0


func _village() -> void:
	# The far bank projects left as the camera climbs. Leave enough bedrock
	# under each footprint for the full approach, including the screen edge.
	for house in [[-27.8,71,-10,1.56,0.16],[-21.5,71,-12,1.92,-0.09],[5,70,-11,1.96,-0.22],
			[-32.3,71.5,-5,0.9,-0.12],[-22,71,-6,1.06,0.07],[10,71,-5,0.98,0.15]]:
		_house(house[0],house[1],house[2],house[3],house[4])
		# No far vault may cut through a home.
		var room := AABB(Vector3(house[0]-3.2*house[3],house[1],house[2]-3.0*house[3]),Vector3(6.4,9.0,6.4)*house[3])
		for vault in $Backdrop.get_children():
			if vault is MeshInstance3D:
				var span: AABB = vault.global_transform*vault.get_aabb()
				if span.size.y < 14.0 and span.intersects(room):
					vault.hide()
	# Where a root once bridged the gap, two broken ends still reach for each other.
	var bark := Sculpt.bark({"moss": 0.9})
	for side: float in [-1.0,1.0]:
		var x := -8.0+side*4.6
		for i in 3:
			var out: Array[Vector3] = [Vector3(x+side*(3.4+i*0.5),71.2,-1.0-i*0.25),Vector3(x+side*1.9,72.1+i*0.35,-1.1-i*0.2),
				Vector3(x+side*0.4,72.5+i*0.22,-1.0),Vector3(x-side*(0.9+i*0.45),71.9-i*0.35,-0.9),Vector3(x-side*(1.3+i*0.8),70.9-i*0.75,-0.9)]
			var radii: Array[float] = [0.42-i*0.09,0.34-i*0.07,0.27-i*0.06,0.16-i*0.04,0.03]
			Sculpt.part(self,Sculpt.tube(out,radii,i+int(side)*5+31,9,0.18),bark)
	stranger.position = Vector3(-1.6,72.12,1.85)
	stranger.scale = Vector3.ONE*1.06
	add_child(stranger)
	stranger.set_absorbed_glow(1.0,Color("ffb24e"))
	_shine(stranger,Vector3(0,0.6,1),GOLD,4)
	bell.position = BELL
	add_child(bell)
	# The bell is a flower: a great bellflower on a bowed stem, dusky blue, a light inside it,
	# its pistil curled into a ring. The stem bows out of the rock and swings most at its tip.
	var stem: Array[Vector3] = [Vector3(16.5,9.6,0),Vector3(13.2,11.3,0),Vector3(9.4,11.5,0),Vector3(5.4,9.9,0),Vector3(2.3,6.8,0),
		Vector3(0.35,3.6,0),Vector3(0.0,1.7,0),Vector3(0,0.72,0)]
	var girth: Array[float] = [0.34,0.27,0.22,0.18,0.14,0.10,0.09,0.17]
	Sculpt.part(self,Sculpt.tube(stem,girth,9,9,0.14),Sculpt.bark({"moss": 0.5}),bell.position)
	for i in 5:
		var a := i*TAU/5.0+0.3
		var leaf := Sculpt.part(bell,Sculpt.petal(0.95,0.42,0.12,0.03,i),CaveLevel.flora_mat(Color(0.06,0.16,0.10),0.15),Vector3(0,0.86,0))
		leaf.basis = Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,2.25)
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://shaders/lit_skin.gdshader")
	skin.set_shader_parameter("light_y",-0.95)
	skin.set_shader_parameter("reach",1.15)
	skin.set_shader_parameter("glow",0.82)
	var cup := Sculpt.sheet(26,60,func(u: float,v: float) -> Vector3:
		var a := -v*TAU
		var r := 0.14+0.62*pow(sin(minf(u*1.55,PI*0.5)),0.75)+0.62*pow(maxf(0.0,u-0.62)/0.38,2.0)
		var lobe := cos(a*5.0)*smoothstep(0.62,1.0,u)
		return Vector3(cos(a)*r*(1.0+lobe*0.10),0.84-u*1.72+lobe*-0.17,sin(a)*r*(1.0+lobe*0.10)),
		func(u: float,v: float) -> Color:
			var vein := pow(absf(cos(v*TAU*2.5)),26.0)*(0.25+0.5*u)+pow(absf(cos(v*TAU*7.5)),40.0)*0.18*u
			return Color(minf(1.0,vein+smoothstep(0.93,1.0,u)*0.8),0.3*u,0.0),true)
	Sculpt.part(bell,cup,skin)
	Sculpt.halo(bell,Vector3(0,-0.55,0.2),2.6,Color(GOLD,0.40))
	Sculpt.part(bell,Sculpt.curl(0.30,0.055),_lit_vine(),Vector3(0,-1.16,0))
	_shine(bell,Vector3(0,-1,1),GOLD,6.0)


func _process(delta: float) -> void:
	if leaving or get_tree().paused:
		return
	time += delta
	var p := player.global_position
	$Level/Spores.global_position = p + Vector3.BACK*-1.5
	_gauge()
	_prompts.active = not director.active
	_signs()
	if p.x > -40 and not arrived:
		arrived = true
		_caption("被 吞 沒 的 村 莊")
	if p.x > -16 and not spotted:
		spotted = true
		_play_stranger()
	if p.x > -33 and time >= next_call and not director.active:
		next_call = time+4.3
		_ring_bell(0.0,clampf(-5.0-absf(p.y-46)*0.38,-20,-5))
	_swing(sin(time*4.0)*0.09)


## The flower turns about the tip of its stem.
func _swing(turn: float) -> void:
	var neck := Vector3(0.0,0.80,0.0)
	bell.rotation.z = turn
	bell.position = BELL+neck-neck.rotated(Vector3.BACK,turn)


## Key caps where they are needed; the ring glows harder once the slime has slipped.
func _signs() -> void:
	var p := player.global_position
	if p.x < -99:
		_prompts.offer("walk",Vector3(-107.5,63.6,0),["right"])
	elif p.x < -92:
		_prompts.offer("climb",Vector3(p.x-0.6,p.y+3.0,0),["right","up"])
	elif not opened and p.x > -84:
		if player.wall_grip <= 0.0:
			slipped = true
		_ring_light.light_energy = 1.7 + (1.6+1.6*sin(time*4.5) if slipped else 0.0)
		if p.y < 66.0 and (slipped or _ring_near()):
			_prompts.offer("ring",player.pull_latch.global_position+Vector3(-0.4,2.4,0),["Shift",">","@ring#ffcd70"])
	elif opened and p.y < 50 and _ring_near(1.5):
		_prompts.offer("bell",player.pull_latch.global_position+Vector3(0,3.4,0),["Shift",">","@bell#ffcd70"])


func _ring_near(more := 0.0) -> bool:
	return player._center().distance_to(player.pull_latch.global_position) <= player._form_tentacle_range()+more


## Another slime at the broken bridge: it looks up, and is gone. Below, the bell rings on.
func _play_stranger() -> void:
	director.start()
	director.shot(stranger.position+Vector3(0.0,0.6,0.0),24.0,1.2)
	director.then(stranger.squash.bind(1.38))
	director.wait(0.8)
	director.then(func() -> void:
		var flee := create_tween()
		flee.tween_property(stranger,"position:x",13.8,2.1).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
		flee.tween_property(stranger,"scale",Vector3.ZERO,0.32))
	director.shot(stranger.position+Vector3(5.5,0.2,0.0),30.0,1.7)
	director.then(_ring_bell.bind(0.1,-7.0))
	director.shot(Vector3(-6.0,57.0,0.0),36.0,1.6)
	director.shot(bell.position+Vector3(0.0,0.4,1.1),28.0,1.3)
	director.wait(0.7)
	_home_shot(0.0,true)
	director.finish()


func _gauge() -> void:
	gauge.visible = player.wall_grip < 0.998 and not director.active
	if not gauge.visible:
		return
	gauge.position = player.camera.unproject_position(player._center()) + Vector2(0,-43)
	var arc := PackedVector2Array()
	for i in 32:
		var angle := lerpf(-2.6,-0.54,i/31.0*maxf(0.06,player.wall_grip))
		arc.append(Vector2.from_angle(angle)*30)
	gauge.points = arc
	gauge.default_color = Color("ff9356").lerp(Color("81ffe3"),smoothstep(0.05,0.48,player.wall_grip))


## The bell wakes what slept in the slime: light wells up out of the bronze, runs into
## the small body, and fills the picture.
func _finish() -> void:
	leaving = true
	$"/root/SFX".play("well_bell",-1.0,0.67)
	create_tween().tween_method(_swing,0.55,0.0,2.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var tween := director.start()
	director.shot(bell.position+Vector3(0.0,-0.9,1.1),25.0,1.0)
	director.then(_bell_light)
	director.wait(0.9)
	director.then(func() -> void:
		player.visual.set_absorbed_glow(1.0,GOLD)
		player.visual.celebrate(1.4)
		$"/root/SFX".play("well_bell",-4.0,1.0))
	director.shot(player.global_position+Vector3(0.0,0.9,0.0),18.0,1.3)
	director.wait(0.5)
	# The sound has gone further than the shore: behind the ruins something opens an eye.
	director.then(func() -> void:
		var giant := Colossus.wake_up(self,1.0)
		get_tree().create_timer(1.6,false).timeout.connect(func() -> void:
			player.visual.wonder = giant
			$"/root/SFX".play("well_bell",-9.0,0.34)))
	director.shot(player.global_position+Vector3(-1.5,3.6,0.0),42.0,2.0,23.0)
	director.wait(3.2)
	# And the light of the bell carries the slime off to it.
	var way := Passage.open($UI,"ruins",Vector2(0.5,0.5),Color(GOLD,1.0))
	director.then(func() -> void: way.aim(player.camera.unproject_position(bell.position+Vector3(0.0,-0.9,1.1))/get_viewport().get_visible_rect().size))
	way.ride(tween,0.9,1.5,0.5)
	way.close(tween,0.6)
	director.then(_leave)


## Waves and motes of light from the bell down to the slime.
func _bell_light() -> void:
	var from := bell.position+Vector3(0.0,-0.8,1.4)
	_shine(self,from,GOLD,12.0)
	# The sound goes out as light: three waves over the plants, each fainter than the last.
	for i in 3:
		var strike := create_tween()
		strike.tween_interval(0.05+i*0.55)
		strike.tween_callback(func() -> void: LightWave.send(self,from,1.3-i*0.3,30.0,2.4))
	for i in 16:
		var mote := Sculpt.halo(self,from+Vector3(sin(i*2.4)*1.1,cos(i*1.7)*0.7,0.2),0.24,Color(GOLD,0.55))
		var fly := create_tween()
		fly.tween_interval(i*0.06)
		fly.tween_property(mote,"position",player.global_position+Vector3(0.0,0.6,0.6),0.8).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
		fly.tween_property(mote,"scale",Vector3.ZERO,0.15)


func _leave() -> void:
	director.active = false
	if preview:
		return
	var save := ConfigFile.new()
	save.set_value("village","crossed",true)
	save.save(done_path)
	get_tree().change_scene_to_file.call_deferred(MAIN)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if director.active:
		if event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			director.skip()
		else:
			director.hint_skip()
		return
	if leaving:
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
