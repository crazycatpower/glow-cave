extends RefCounted

func shoot(f) -> void:
	f.p.set_physics_process(false)
	var sky:=preload("res://scripts/tide_sky.gd").new()
	f.w.add_child(sky)
	sky.build(f.w)
	for i in 510:
		await f.physics_frame
		var t:=i/30.0
		sky.animate(t)
		f.shade.color=Color(.01,.035,.07,maxf(1-smoothstep(0,1,t),smoothstep(15.4,16.95,t)))
		if t>=3.2 and t<7:
			f.shade.color=Color(1,.94,.7,.65*smoothstep(3.2,4.6,t)*(1-smoothstep(4.6,6.7,t)))
		f.words("天  穹  之  海",548,42,smoothstep(11,12.5,t)*(1-smoothstep(14.5,15.5,t)))
		await RenderingServer.frame_post_draw
		f.save_frame(3000+i)
