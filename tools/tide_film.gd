extends SceneTree
const AMBER := Color(1.6,0.75,0.16)
var w
var p: Player
var cam: Camera3D
var light: Node3D
var keys:=Label.new()
var copy: Label
var shade: ColorRect
var path := "res://.godot/tide/"
var sample := false

func _init() -> void:
	run.call_deferred()

func run() -> void:
	seed(177)
	var args := OS.get_cmdline_user_args()
	sample = args.has("test")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	w = preload("res://scenes/tide_challenge.tscn").instantiate()
	w.filming = true
	root.add_child(w)
	current_scene = w
	w.get_node("UI").hide()
	await physics_frame
	await physics_frame
	p = w.player
	cam = p.camera
	var mesh := SphereMesh.new()
	mesh.radius = 0.105
	mesh.height = 0.21
	light = w._part(w,mesh,Vector3.ZERO,AMBER,true)
	w._shine(light,Vector3.ZERO,AMBER,2.5)
	var ui := CanvasLayer.new()
	root.add_child(ui)
	copy = Label.new()
	ui.add_child(copy)
	ui.add_child(keys)
	keys.position=Vector2(42,642)
	keys.add_theme_font_size_override("font_size",20)
	keys.add_theme_color_override("font_color",Color("cdfffa"))
	keys.add_theme_color_override("font_outline_color",Color("031522"))
	keys.add_theme_constant_override("outline_size",7)
	copy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	copy.size = Vector2(1280,80)
	copy.add_theme_color_override("font_color",Color("fff0cc"))
	copy.add_theme_color_override("font_shadow_color",Color.BLACK)
	copy.add_theme_constant_override("shadow_outline_size",6)
	shade = ColorRect.new()
	shade.size = Vector2(1280,720)
	ui.add_child(shade)
	for i in 12:
		await process_frame
	if args.has("sky"):
		await load("res://tools/tide_sky.gd").new().shoot(self)
	else:
		await explore()
		await load("res://tools/tide_fight.gd").new().shoot(self)
	quit()

func words(s:String,y:float,px:int,a:float) -> void:
	copy.position.y = y
	copy.text = s
	copy.add_theme_font_size_override("font_size",px)
	copy.modulate.a = clampf(a,0,1)

func shot(x:float,y:float,z:float) -> void:
	cam.position = Vector3(x,y,z)
	cam.rotation = Vector3.ZERO
	cam.fov = 42

var held:Dictionary={}
func controls() -> void:
	var labels:=PackedStringArray()
	for action:String in ["move_left","move_right","jump","attack","tentacle"]:
		held[action]=14 if Input.is_action_pressed(action) else maxi(0,held.get(action,0)-1)
		if held[action]>0:
			labels.append({"move_left":"A","move_right":"D","jump":"SPACE","attack":"J","tentacle":"SHIFT"}[action])
	if not p.fledgling:
		labels.insert(0,"2  彈性" if p.form==1 else "1  黏性")
	keys.text="   ".join(labels)

func save_frame(k:int) -> void:
	if sample and k%30 != 0:
		return
	var img := root.get_texture().get_image()
	if sample:
		img.resize(480,270)
	assert(img.save_jpg(path + ("s" if sample else "f") + "%04d.jpg"%k,0.974) == OK)
	if k%150==0:
		print("frame ",k," ",p.position)

func explore() -> void:
	var tug := -1
	var dropped := -1
	var target := p.position
	var guide := p.position + Vector3(-2,3,0)
	for i in 2340:
		await physics_frame
		var t := i/90.0
		if i==270:
			Input.action_press("move_right")
		if w.slipped and p.position.y<64.5 and tug<0:
			Input.action_release("move_right")
			tug=i
			print("tug ",t)
		if tug>0:
			if i==tug+25: Input.action_press("tentacle")
			if i==tug+42: Input.action_release("tentacle")
			if i==tug+105: Input.action_press("move_right")
		if p.position.x > -9 and p.position.y < 46 and dropped<0:
			Input.action_release("move_right")
			dropped=i
			print("bell ",t)
		if dropped>0:
			if i==dropped+30: Input.action_press("tentacle")
			if i==dropped+42: Input.action_release("tentacle")
		await process_frame
		controls()
		var pos := p.position
		var aim := pos + Vector3(2.7,1.65,0)
		if not w.opened and pos.x > -81: aim.x = -74.5
		if pos.x > -23: aim.x = lerpf(aim.x,-7.4,smoothstep(-23,-12,pos.x))
		if pos.x > -14 and pos.y>49: aim.y -= 2.7
		target = target.lerp(aim,0.105)
		var z := 9.0 + 6.8*smoothstep(1.8,5.6,t)+8*smoothstep(-43,-19,pos.x)-12*smoothstep(72,46,pos.y)*smoothstep(-18,-10,pos.x)
		shot(target.x,target.y+1.1*(1-smoothstep(1,3,t)),z)
		var goal := pos + Vector3(4.7+sin(t*3),2.4+sin(t*4)*0.55,0.5)
		if t<3: goal = pos + Vector3(1.0+sin(t*2),1.8+cos(t*2),0.5)
		if pos.x > -83 and not w.opened: goal=Vector3(-74.2,66.15+0.3*sin(t*6),0.4)
		if pos.x > -19: goal = Vector3(-6.3,46.4,0.4) if pos.x > -14 else Vector3(-8,73.3,0.4)
		if w.leaving: goal = pos + Vector3(0,0.7,0.3)
		guide=guide.lerp(goal,0.055)
		light.position=guide
		copy.hide()
		if t < 3.6:
			copy.show()
			words("潮   痕",118,54,minf(t*1.6,(3.6-t)*2))
		if t>5 and t<8.5:
			copy.show()
			words("村子沉沒以後，只有一盞燈還認得路。",609,26,minf(t-5,8.5-t)*3)
		if pos.x > -32 and pos.y>68:
			copy.show()
			words("斷橋下，傳來了鐘聲。",609,26,smoothstep(-32,-28,pos.x)*smoothstep(68,71,pos.y))
		shade.color=Color(0.008,0.02,0.04,1-smoothstep(0,1.25,t))
		if t>25: shade.color=Color(1,0.92,0.68,0.78*smoothstep(25.45,26,t))
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			if i%3==0: save_frame(i/3)
	print("explored ",w.opened," ",w.leaving)
