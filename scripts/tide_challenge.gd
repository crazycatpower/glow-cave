extends "res://scripts/village.gd"
var keeper: BossHusk
var unlocked := false
var entered := false
var seal := Node3D.new()
var filming := false

func _ready() -> void:
	preview=true
	super._ready()

func _finish() -> void:
	leaving=true
	player.pull_latch.queue_free()
	bell.rotation.z=.62
	create_tween().tween_property(bell,"rotation:z",0.,1.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	player.fledgling=false
	player.has_elastic=true
	player.has_assimilate=true
	player._bench_pos=Vector3(-6,44.01,0)
	player._safe_pos=player._bench_pos
	keeper=preload("res://scripts/tide_keeper.gd").new()
	keeper.position=Vector3(5.4,44,0)
	add_child(keeper)
	keeper.set_arena(-20,8,52)
	keeper.defeated.connect(_release_seal)
	keeper.start_fight()
	_caption("溟 燈 之 母")
	$"/root/SFX".play("well_bell",-1,0.67)
	seal.position=Vector3(5,44,-1.8)
	add_child(seal)
	_box(seal,Vector3(0,2.4,0),Vector3(3.4,4.8,.4),IRON)
	for side in [-1,1]:
		_box(seal,Vector3(side*1.65,2.5,.27),Vector3(.16,5,.24),BRASS)
	_box(seal,Vector3(0,5,.27),Vector3(3.6,.2,.24),BRASS)
	_box(seal,Vector3(0,2.5,.27),Vector3(.05,5,.12),BRASS)
	for radius in [1.14,1.3]:
		var trim:=TorusMesh.new()
		trim.inner_radius=radius-.035
		trim.outer_radius=radius
		_part(seal,trim,Vector3(0,2,.34),BRASS).rotation.x=PI/2
	for i in 12:
		var angle:=i*TAU/12
		_box(seal,Vector3(cos(angle),2+sin(angle),.38),Vector3(.19,.045,.08),BRASS,angle)

func _release_seal() -> void:
	unlocked=true
	_set_ring(Vector3(5,46,0))
	var ring:=TorusMesh.new()
	ring.inner_radius=.65
	ring.outer_radius=.8
	_part(seal,ring,Vector3(0,2,1.8),GOLD,true).rotation.x=PI/2
	_shine(seal,Vector3(0,2,2),GOLD,5)
	player.latch_pulled.connect(_enter_seal,CONNECT_ONE_SHOT)

func _enter_seal() -> void:
	entered=true
	player.set_physics_process(false)
	_shine(seal,Vector3(0,2,2),GOLD,8)
	if not filming:
		await get_tree().create_timer(.7).timeout
		var sky:=preload("res://scripts/tide_sky.gd").new()
		add_child(sky)
		sky.build(self)
		var tour:=create_tween()
		tour.tween_method(sky.animate,0.,16.,16.)
		await tour.finished
		get_tree().change_scene_to_file(MAIN)

func _process(delta: float) -> void:
	super._process(delta)
	if keeper:
		hint.text="生命 %d　守門者 %d　　按 2 切換彈性　按住空白鍵蓄力，鬆開跳過衝撞" % [player.hp,keeper.hp]
		if keeper.can_absorb():
			hint.text="按 J 吸收核心"
		elif keeper._state==keeper.STUN:
			hint.text="守門者暈眩了，靠近金色核心"
		if unlocked: hint.text="靠近金環按 Shift 開門"
		if entered: hint.text=""
