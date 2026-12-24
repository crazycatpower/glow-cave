@tool
extends Node3D
## Static geometry is batched by depth. Only the camera-edge canopy moves vertically.
const PLANTS := preload("res://materials/woodland.png")
const WOOD := preload("res://shaders/woodland.gdshader")
const LIGHT := preload("res://shaders/forest_light.gdshader")
var _rng := RandomNumberGenerator.new()
var _front: Array[ShaderMaterial] = []
var _veils: Array[ShaderMaterial] = []
var _player: Node3D
var _canopy: MultiMeshInstance3D
var _cave: CaveLevel
var _sink := 0.0


func plant(cave: CaveLevel, seed_value: int) -> void:
	_rng.seed = seed_value
	_cave = cave
	_player = cave.get_node_or_null(cave.player_path)
	# Keep both root planes inside the rock volume. Share ceiling space across layers.
	var occupied := {}
	for depth in [-1.65, 1.15, 9.8]:
		var transforms: Array[Transform3D] = []
		var data: Array[Color] = []
		if depth > 5:
			for top in [true, false]:
				var x := CaveLevel.X0 - 18.0
				while x < CaveLevel.X0 + cave._w * CaveLevel.CELL + 18:
					var width := _rng.randf_range(8.0, 15.0)
					var height := width * _rng.randf_range(0.48, 0.67)
					var edge := _rng.randf_range(2.8, 4.4)
					var y := (edge + height * 0.5) * (1.0 if top else -1.0)
					_append(transforms, data, Vector3(x,y,depth), width, height, top, _rng.randf() < 0.33)
					x += width * _rng.randf_range(0.54, 0.91)
		else:
			for r in range(1,cave._h-1):
				var next := 0
				for c in range(1,cave._w-1):
					if c < next or cave.ch(c,r) != "#":
						continue
					var top := cave.ch(c,r+1) == "."
					if not top and cave.ch(c,r-1) != ".":
						continue
					if _rng.randf() > (0.41 if depth < 0 else 0.23):
						continue
					var pos := cave.cell_center(c,r)
					var fungal: bool = WorldZone.zone_at(pos).id in ["fungal","spore_shaft","rail_depths"]
					var width := _rng.randf_range(4.5, 10.5) if depth < 0 else _rng.randf_range(2.3, 5.7)
					if top:
						width = _rng.randf_range(3.8, 9.8)
						var span := floori(width / (2.0 * CaveLevel.CELL))
						if not _can_root(cave, occupied, c, r, span):
							continue
						for dx in range(-span-1, span+2):
							occupied[Vector2i(c+dx,r)] = true
					else:
						width = minf(width, 3.6 if cave.ch(c-1,r) != "#" or cave.ch(c+1,r) != "#" else 7.5)
					var height := width * _rng.randf_range(0.46, 0.68)
					var bury := _rng.randf_range(0.39,0.54) if top else 0.23
					if top and cave.ch(c,r-1) != "#":
						height = minf(height, 1.85 / bury)
					pos.y += (1.0 + height * (0.5 - bury)) * (-1 if top else 1)
					pos.z = depth
					_append(transforms, data, pos, width, height, top, _rng.randf() < (0.78 if fungal else 0.13))
					# Keep the sign face readable without reseeding the rest of the biome.
					if not top and depth > 0 and cave.map_path == "res://levels/cave_map.txt":
						for sign_cell: Vector2i in CaveLevel.WAYPOSTS:
							if sign_cell.y == r-1 and absf(sign_cell.x-c)*CaveLevel.CELL < width*0.5+2.6:
								transforms.pop_back()
								data.pop_back()
								break
					next = c + maxi(2, roundi(width / 2.8))
		_batch(transforms, data, depth)
	for depth in [-6.2, 1.85]:
		var veil := MeshInstance3D.new()
		var sheet := QuadMesh.new()
		sheet.size = Vector2(cave._w,cave._h) * CaveLevel.CELL + Vector2(80,80)
		veil.mesh = sheet
		veil.position = cave.cell_center(cave._w >> 1, cave._h >> 1)
		veil.position.z = depth
		var mat := ShaderMaterial.new()
		mat.shader = LIGHT
		mat.render_priority = -6 if depth < 0 else 1
		mat.set_shader_parameter("strength", 0.87 if depth < 0 else 0.23)
		_veils.append(mat)
		veil.material_override = mat
		veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(veil)


func _can_root(cave: CaveLevel, occupied: Dictionary, c: int, r: int, span: int) -> bool:
	for dx in range(-span, span+1):
		if occupied.has(Vector2i(c+dx,r)) or cave.ch(c+dx,r) != "#" or cave.ch(c+dx,r+1) != ".":
			return false
	return true


func _append(transforms: Array[Transform3D], data: Array[Color], pos: Vector3, w: float, h: float, top: bool, purple: bool) -> void:
	transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(w,h,1)),pos))
	data.append(Color(float(purple),float(not top),_rng.randf(),_rng.randf_range(0.7,1.18)))


func _batch(transforms: Array[Transform3D], data: Array[Color], depth: float) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	var mesh := QuadMesh.new()
	mesh.subdivide_depth = 6
	mesh.subdivide_width = 3
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i,transforms[i])
		batch.set_instance_custom_data(i,data[i])
	var material := ShaderMaterial.new()
	material.shader = WOOD
	material.set_shader_parameter("plants", PLANTS)
	material.set_shader_parameter("plane", depth)
	material.render_priority = roundi(depth)
	if depth > 0:
		_front.append(material)
	var layer := MultiMeshInstance3D.new()
	layer.multimesh = batch
	layer.material_override = material
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if depth > 5:
		_canopy = layer
	add_child(layer)


## How much of the lower edge of the view is open cave, 0 to 1: there the slime lands on
## things, so the plants close to the eye must not stand in front of them.
func _open_below(at: Vector3) -> float:
	var c := floori((at.x - CaveLevel.X0) / CaveLevel.CELL)
	var r := floori((CaveLevel.Y_TOP - at.y) / CaveLevel.CELL)
	var air := 0
	for dx in range(-5, 6):
		for dy in range(2, 5):
			air += int(not _cave.solid(c + dx, r + dy))
	return smoothstep(0.12, 0.55, air / 33.0)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or not _player or not _canopy:
		return
	var focus := camera.unproject_position(_player.global_position + Vector3.UP * 0.54) / get_viewport().get_visible_rect().size
	_canopy.position.y = camera.global_position.y + sin(camera.global_position.y * 0.31) * 0.68
	_sink = lerpf(_sink, _open_below(camera.global_position), 1.0 - exp(-2.2 * delta))
	for mat in _front:
		mat.set_shader_parameter("focus", focus)
		mat.set_shader_parameter("sink", _sink)


func light_color(tint: Color) -> void:
	for mat in _veils:
		mat.set_shader_parameter("glow", tint)
