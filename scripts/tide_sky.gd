extends Node3D
const SUN := Color(1.6,.86,.28)
const JADE := Color("16344b")
const INK := Color("091628")
const METAL := Color("ae7b42")
var leaves:Array[Node3D]=[]
var sparks:Array[Node3D]=[]
var wing:=ImmediateMesh.new()
var feathers:=StandardMaterial3D.new()
var key:MeshInstance3D
class Witness extends SlimeVisual:
	func _mouse_look_vector() -> Vector2:
		return Vector2(0,1)

var w
var lens:Camera3D
var light:OmniLight3D

func vista(name:String,depth:float,width:float,y:float) -> void:
	var img:=Image.load_from_file("res://materials/spring_layers/"+name+".png")
	var half:=img.get_size()/2
	var layer:=Sprite3D.new()
	layer.texture=ImageTexture.create_from_image(img.get_region(Rect2i(half,half)))
	layer.pixel_size=width/half.x
	layer.position=Vector3(0,y,depth)
	layer.shaded=false
	layer.no_depth_test=false
	layer.render_priority=int(depth)
	add_child(layer)

func build(world) -> void:
	w=world
	w.get_node("Backdrop").process_mode=Node.PROCESS_MODE_DISABLED
	w.get_node("Backdrop").hide()
	w.get_node("WorldEnvironment").environment.fog_enabled=false
	w.get_node("WorldEnvironment").environment.glow_intensity=.67
	position=Vector3(0,300,0)
	lens=Camera3D.new()
	add_child(lens)
	lens.position=Vector3(0,3,14)
	lens.make_current()
	vista("far",-110,193,8)
	vista("mid_clean",-72,128,6)
	vista("near_clean",-38,78,6)
	var blue:=Color("1c4960")
	for side in [-1,1]:
		var half:=Node3D.new()
		add_child(half)
		leaves.append(half)
		w._box(half,Vector3(9*side,5,-.6),Vector3(18,26,1),INK)
		for x in 6:
			w._box(half,Vector3(side*(.8+1.55*x),5,-.08),Vector3(1.42,20,.25),JADE if x%2==0 else blue)
		for x in [.08,.3,4.9,5.15,6.35,7.05]:
			w._box(half,Vector3(side*x,5,.2),Vector3(.08 if x<5.5 else .45,19,.32),METAL)
		w._box(half,Vector3(.024*side,5,.41),Vector3(.036,18,.03),SUN)
		for radius in [.95,1.24,2.55,3.7,3.86,4.38]:
			for j in 50:
				var a:float=PI*((j+.5)/50.-.5)
				var axis:=Vector3(side*cos(a),sin(a),0)
				var pos:Vector3=Vector3(0,4.1,.4)+axis*radius
				var width:=.03 if radius in [1.24,3.86] else .085
				var color:Color=SUN if width<.04 else METAL
				w._box(half,pos,Vector3(width,PI*radius/50+.012,.07),color,a*side)
				if radius==3.7 and j%2:
					w._box(half,pos-axis*.36,Vector3(.38 if j%4==1 else .16,.046,.09),METAL,a*side)
				if radius==2.55 and j%5==2:
					w._box(half,pos,Vector3(.22,.22,.12),SUN,a*side+.785)
		for n in 4:
			var x:float=side*(7.3+n*1.6)
			w._round(self,Vector3(x,5,2),.72,.48,19,INK)
			for h in [0,1,8,9]: w._round(self,Vector3(x,h,2),.78,.78,.21,METAL)
		w._shine(self,Vector3(4*side,5,3),Color("52adff"),7)
		for j in 11:
			var x:float=side*(6+j*2.65)
			var h:=randf_range(1.4,6.0)
			w._round(self,Vector3(x,-4,-21),.79,.52,10,JADE)
			w._round(self,Vector3(x,1,-21),.81,.81,.3,METAL)
			w._round(self,Vector3(x,1+h/2,-21),.69,.01,h,blue)
			w._round(self,Vector3(x,1+h,-21),.095,.01,1.1,SUN)
			w._shine(self,Vector3(x,1.4,-20),Color("69f5ff"),3)
	for j in 14:
		w._box(self,Vector3(0,-.28,9-j*1.25),Vector3(14,.55,1.23),JADE if j%2 else INK)
	for side in [-1,1]:
		for x in [1.85,2.1,5.4]:
			w._box(self,Vector3(side*x,.01,2),Vector3(.06,.035,18),METAL)
	var slime:=Witness.new()
	slime.position=Vector3(0,.04,3.7)
	add_child(slime)
	slime.on_floor=true
	slime.scale=Vector3.ONE*1.1
	slime.set_absorbed_glow(.6,Color("71fac2"))
	w._shine(self,Vector3(0,1,4),Color("75ffc7"),4)
	key=w._part(self,ShadeEnemy._sphere(.25),Vector3(0,1.2,3.7),SUN,true)
	light=OmniLight3D.new()
	add_child(light)
	light.light_color=Color("ffcf75")
	light.omni_range=9
	light.position=Vector3(0,4,2)
	for i in 205:
		var bead:MeshInstance3D=w._part(self,ShadeEnemy._sphere(randf_range(.009,.045)),Vector3(randf_range(-19,19),randf_range(-6,23),randf_range(-52,6)),SUN,true)
		sparks.append(bead)
	var flock:=MeshInstance3D.new()
	flock.mesh=wing
	add_child(flock)
	feathers.cull_mode=BaseMaterial3D.CULL_DISABLED
	feathers.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	feathers.albedo_color=Color("153240")

func animate(t:float) -> void:
	var lift:=smoothstep(.6,3.15,t)
	var gap:=smoothstep(3.5,7.65,t)
	var flight:=smoothstep(5.2,15.8,t)
	for i in 2:
		leaves[i].position.x=(2*i-1)*gap*8.4
	key.position=Vector3(.37*sin(lift*TAU),1.22+lift*2.88,3.7-lift*3.0)
	key.scale=Vector3.ONE*(.42+lift*1.66+.14*sin(6*t))
	key.scale *= maxf(.001,1-smoothstep(3.55,4.6,t))
	light.light_energy=lift*4+sin(t*5)*.24+3*gap
	for i in sparks.size():
		var star:=sparks[i]
		star.position.y+=get_process_delta_time()*(.72+sin(i*4.5)*.42)
		star.scale=Vector3.ONE*(.7+.45*sin(t*2.1+i))
	wing.clear_surfaces()
	wing.surface_begin(Mesh.PRIMITIVE_TRIANGLES,feathers)
	for i in 36:
		var origin:=Vector3((t-10)*5-absf(sin(i*4.1))*10,10+4*sin(i*4.1)+sin(t+i),-36+i%11)
		for side in [-1,1]:
			var tip:=Vector3(-.38,sin(6*t+i)*.28,side*.59)
			for v in [Vector3(.21,0,0),tip,Vector3(-.13,.02,0)]:
				wing.surface_add_vertex(origin+v)
	wing.surface_end()
	lens.position=Vector3(1.9*sin(flight*PI),3.15+lift*.63+flight*7.6,14.4+gap*1.7-flight*41)
	lens.rotation=Vector3(-.015-.056*flight,0,0)
	lens.fov=41+gap*12+5*flight
