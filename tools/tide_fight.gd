extends RefCounted
var move := 0
func walk(dir: int) -> void:
	if move==dir: return
	Input.action_release("move_left")
	Input.action_release("move_right")
	move=dir
	if dir!=0: Input.action_press("move_left" if dir<0 else "move_right")

func form(f,key: Key) -> void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.physical_keycode=key
		e.keycode=key
		e.pressed=down
		f.root.push_input(e,true)

func shoot(f) -> void:
	var p: Player = f.p
	var w = f.w
	var b: BossHusk = w.keeper
	var prev := -1
	var hp := 3
	var cam := Vector3(-6,46,13)
	var end := -1
	var jump := -1
	f.light.visible=false
	f.copy.show()
	for i in 2100:
		await f.physics_frame
		var d:=b.position.x-p.position.x
		var state:=b._state
		if prev!=state or b.hp!=hp or i%90==0:
			print("B ",i," ",state," pos ",snapped(p.position.x,.1)," ",snapped(p.position.y,.1)," boss ",snapped(b.position.x,.1)," hp ",b.hp," player ",p.hp," form ",p.form)
			prev=state
			hp=b.hp
		Input.action_release("attack")
		if state in [b.STALK,b.TELL,b.CHARGE]:
			if state==b.STALK and absf(d)<5.25 and not Input.is_action_pressed("jump"):
				walk(int(-signf(d)))
			elif jump<0:
				if p._stuck and p.form!=Player.Form.ELASTIC: form(f,KEY_2)
				walk(0)
				if p.form==Player.Form.ELASTIC and p._stuck and not Input.is_action_pressed("jump"): Input.action_press("jump")
				if state==b.CHARGE and absf(d)<7.7:
					Input.action_release("jump")
					jump=i
			else:
				if i>jump+6 and p.form!=Player.Form.NORMAL: form(f,KEY_1)
				if i>jump+29: walk(int(b._dir))
		elif state in [b.SLAM,b.STUN]:
			jump=-1
			walk(int(signf(d)) if absf(d)>1.65 else 0)
			if state==b.STUN and b.can_absorb() and i%3==0: Input.action_press("attack")
		elif state==b.HURT:
			walk(int(-b._dir))
		elif state==b.DEAD:
			if not w.unlocked: walk(0)
			elif not w.entered:
				walk(1 if p.position.x<3.2 else 0)
				if p.position.x>=3.2: Input.action_press("tentacle")
			elif end<0:
				Input.action_release("tentacle")
				end=i
				print("DOOR ",i)
		await f.process_frame
		f.controls()
		var focus:=b.position.x if not w.unlocked else 5.0
		var want := Vector3((focus+p.position.x)*.5,46.35+maxf(0,p.position.y-46)*.36,clampf(9+absf(focus-p.position.x)*.91,11,20))
		if i<96:
			want=want.lerp(Vector3(b.position.x,45.65,7),1-smoothstep(22,62,i))
		cam=cam.lerp(want,.12)
		f.shot(cam.x,cam.y,cam.z)
		var message: String = "◆  ".repeat(b.hp).strip_edges()
		if i<65: message="溟  燈  之  母"
		elif state==b.TELL: message="蓄力，越過衝撞"
		elif state==b.STUN: message="核心露出　·　靠近按 J"
		elif w.unlocked: message="拉動金環" if not w.entered else ""
		f.words(message,60,26,1)
		f.keys.text="生命 %d / %d     ·     "%[p.hp,p.max_hp]+f.keys.text
		f.shade.color=Color(1,.92,.68,maxf(0,.78-i*.045))
		if end>=0: f.shade.color=Color(.01,.035,.07,smoothstep(end+5,end+42,i))
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			if i%2==0: f.save_frame(780+i/2)
		if end>=0 and i>=end+43:
			print("NEXT ",781+i/2)
			break
