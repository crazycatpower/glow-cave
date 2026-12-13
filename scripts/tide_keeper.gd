extends BossHusk
## A pulsating bell and luminous oral arms over the existing charge/stun AI.
var veil := ShaderMaterial.new()
var ribbons := ImmediateMesh.new()
var gold := StandardMaterial3D.new()
var crest:MeshInstance3D
var halo: MeshInstance3D
var strands:Array[PackedVector2Array]=[]
var link:=ImmediateMesh.new()
var siphon:=0.0
var rng := RandomNumberGenerator.new()

func _build() -> void:
	boss_name = "溟 燈 之 母"
	rng.seed = 168
	_body = Node3D.new()
	add_child(_body)
	_shell_mat = FX.crystal_material(Color("cbaaff"),0.6)
	_core_mat = StandardMaterial3D.new()
	_core_mat.emission_enabled = true
	_core_mat.emission = Color("ff9346")
	_core_mat.albedo_color = Color("a04618")
	_core_mat.metallic = .32
	_core_mat.roughness = .47
	_core = MeshInstance3D.new()
	_core.mesh = ShadeEnemy._sphere(0.31)
	_core.material_override = _core_mat
	_body.add_child(_core)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float phase;
uniform float warning;
uniform float open;
void vertex(){
 float a=atan(VERTEX.z,VERTEX.x+.0001);
 float k=1.0-UV.y;
 VERTEX.xz*=1.+0.047*cos(a*16.)+0.05*sin(phase*4.);
 VERTEX.y+=0.12*cos(a*16.)*pow(UV.y,3.)+0.07*sin(phase*4.+k*5.);
}
void fragment(){
 float x=UV.x*6.2831853;
 float y=UV.y;
 float veins=pow(abs(cos(x*8.+0.26*sin(y*12.+phase))),32.);
 float lace=pow(abs(cos(x*32.+sin(y*36.)*0.48)),16.);
 float rim=pow(1.-abs(dot(NORMAL,VIEW)),2.);
 float wave=0.5+0.5*cos(19.*y-phase*4.);
 vec3 base=mix(vec3(.045,.009,.23),vec3(.12,.58,.88),wave*.48+rim*.5);
 vec3 fire=mix(vec3(.15,1.3,1.7),vec3(2.,.18,.06),warning);
 vec3 col=base*.78+fire*(rim*.52+veins*.39+lace*.2+pow(y,18.)*.48);
 col+=vec3(1.9,.94,.39)*smoothstep(.963,.998,y);
 ALBEDO=col;
 ALPHA=clamp(.64+rim*.3+veins*.19-open*.36,0.,1.);
}"""
	veil.shader = shader
	_shell = MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius=1.68
	dome.height=1.24
	dome.is_hemisphere=true
	dome.radial_segments=128
	dome.rings=32
	_shell.mesh=dome
	_shell.material_override=veil
	_body.add_child(_shell)
	gold.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.cull_mode=BaseMaterial3D.CULL_DISABLED
	gold.vertex_color_use_as_albedo=true
	var arms := MeshInstance3D.new()
	arms.mesh=ribbons
	_body.add_child(arms)
	var beam:=MeshInstance3D.new()
	beam.mesh=link
	add_child(beam)
	halo=MeshInstance3D.new()
	var ring:=TorusMesh.new()
	ring.inner_radius=.54
	ring.outer_radius=.565
	halo.mesh=ring
	halo.rotation.x=PI/2
	halo.material_override=_core_mat
	_body.add_child(halo)
	crest=MeshInstance3D.new()
	crest.mesh=FX.crystal_prism(.175,.48,6,.48)
	crest.material_override=_core_mat
	_shell.add_child(crest)
	crest.position=Vector3(0,1.15,.14)

func _pose(delta: float) -> void:
	var open := _state==STUN
	var tell := _state==TELL
	var pulse := sin(_t*4)
	var y := 1.46+pulse*.13+(.45 if tell else 0.)
	_shell.position.y=lerpf(_shell.position.y,y+(.52 if open else 0.0),minf(delta*11,1))
	_shell.rotation.z=lerpf(_shell.rotation.z,0.22*_dir if tell else -_vx*.018,0.12)
	veil.set_shader_parameter("phase",_t)
	veil.set_shader_parameter("warning",.4 if tell else (1.0 if _state==CHARGE else 0.0))
	veil.set_shader_parameter("open",1.0 if open else 0.0)
	_core.position=Vector3(0,1.0+pulse*.09,0.62)
	_core.scale=Vector3.ONE*(1.32 if open else .76)
	_core_mat.emission_energy_multiplier=1.15 if open else .32
	halo.position=_core.position
	halo.visible=open
	halo.scale=Vector3.ONE*(1.22+.2*sin(_t*7))
	_draw_link(delta)
	strands.clear()
	ribbons.clear_surfaces()
	for i in 19:
		var curve:=PackedVector2Array()
		var a:=i*2.4
		var x:=cos(a)*(1.46 if i%3 else 1.0)
		ribbons.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,gold)
		for j in 21:
			var u:=j/20.0
			var xx:=x+u*(.32*sin(u*6+a+_t*3)-_vx*.09)
			var yy:=_shell.position.y+0.1-u*(1.24+.23*sin(a+_t*2))+x*_shell.rotation.z
			curve.append(Vector2(xx,yy))
			var width:=.032*(1-u)+.008+.043*pow(u,24)
			var c:=Color("84fffe").lerp(Color("a16bfd"),u) if i%3 else Color("ffd489")
			if tell: c=Color("ffbb65")
			if _state==CHARGE: c=Color("ff4937")
			for sign_x in [-1,1]:
				ribbons.surface_set_color(c*(1.55 if j==20 else .85))
				ribbons.surface_add_vertex(Vector3(xx+sign_x*width,yy,sin(a)*.48))
		ribbons.surface_end()
		strands.append(curve)

func _recover() -> void:
	super._recover()
	_timer=1.5

func _spawn_shard(_x: float,delay: float) -> void:
	var x:=rng.randf_range(x_min+1,x_max-1)
	super._spawn_shard(x,delay)
	var mark:=MeshInstance3D.new()
	var strip:=BoxMesh.new()
	strip.size=Vector3(1.08,.065,.08)
	mark.mesh=strip
	mark.position=Vector3(x,_home.y+.12,.83)
	mark.material_override=_core_mat
	get_parent().add_child(mark)
	_shards.back().node.tree_exiting.connect(mark.queue_free)

func _contact() -> void:
	if _player._dead or _state in [HURT,SLAM,DEAD,DORMANT]:
		return
	var center:=_player._center()-global_position
	if _state==STUN:
		var speed:=_player.velocity.length()
		if _core_distance() < _player._body_r()+.41 and ((_player.is_hard() and speed>2.5) or (_player.form==Player.Form.ELASTIC and speed>6.5)):
			_damage(_player.velocity)
		return
	if _state==CHARGE and _touches(Vector2(center.x,center.y),_player._body_r()*.9):
		_player.take_hit(global_position+Vector3.UP)


func _touches(point:Vector2,radius:float) -> bool:
	# The player circle meets the upper half of the tilting bell or a drawn arm.
	var local:=(point-Vector2(0,_shell.position.y)).rotated(-_shell.rotation.z)
	if local.y>=-radius and (Vector2(local.x,maxf(local.y,0))/(Vector2(1.68*(1+.05*sin(_t*4)),1.24)+Vector2.ONE*radius)).length_squared()<=1:
		return true
	for line in strands:
		for j in range(0,20,2):
			if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,line[j],line[j+2]))<pow(radius+.024,2):
				return true
	return false


func _core_distance() -> float:
	var v:=_player._center()-_core.global_position
	return Vector2(v.x,v.y).length()


func can_absorb() -> bool:
	return _state==STUN and _hit_cd<=0 and _player!=null and _core_distance()<=2.25


func absorb() -> void:
	if can_absorb():
		siphon=.36
		super.absorb()


func _draw_link(delta:float) -> void:
	link.clear_surfaces()
	if siphon<=0 or not is_instance_valid(_player): return
	siphon=maxf(0,siphon-delta)
	var tail:=_player._center()-global_position
	link.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,gold)
	for j in 24:
		var u:=j/23.0
		var v:=_core.position.lerp(tail,u)
		v.y+=.25*sin(PI*u)
		v.z=1.1
		for side in [-1,1]:
			link.surface_set_color(Color("ffdc69")*1.8)
			link.surface_add_vertex(v+Vector3.UP*side*(.025+.135*exp(-80.*pow(u-1+siphon/.36,2))))
	link.surface_end()
