extends Control
## Project the actual physics contours at the slime's depth, including the
## moving slabs. Nearby chunks only; never infer solidity from artwork.
const TILE := 16.0
var _chunks: Dictionary = {}
var _boxes: Array[CollisionShape3D] = []
var _camera: Camera3D


func setup(terrain: CaveLevel, camera: Camera3D) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_camera = camera
	for body in terrain.get_children():
		if not body is StaticBody3D:
			continue
		var slick := body.is_in_group("slick")
		for shape in body.get_children():
			if shape is CollisionShape3D and shape.shape is ConcavePolygonShape3D:
				_index(shape, slick)
	for prop in terrain.get_parent().get_node("Props").get_children():
		if prop is MovingPlatform or prop is CrumblePlatform or prop is ShortcutGate:
			for node in prop.get_children():
				if node is CollisionShape3D:
					_boxes.append(node)
		elif prop is RestBench:
			for body in prop.get_children():
				if body is StaticBody3D:
					for node in body.get_children():
						if node is CollisionShape3D:
							_index(node, false)


func _index(shape: CollisionShape3D, slick: bool) -> void:
	var faces := (shape.shape as ConcavePolygonShape3D).get_faces()
	for i in range(0,faces.size(),6):
		var a := shape.to_global(faces[i])
		var b := shape.to_global(faces[i+1])
		a.z = 0
		b.z = 0
		var key := Vector2i((Vector2(a.x,a.y) / TILE).floor())
		if not _chunks.has(key):
			_chunks[key] = [PackedVector3Array(), PackedVector3Array()]
		_chunks[key][int(slick)].append_array([a,b])


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if not _camera:
		return
	var p := _camera.global_position
	var center := Vector2i((Vector2(p.x,p.y) / TILE).floor())
	for x in range(-2,3):
		for y in range(-1,2):
			var key := center + Vector2i(x,y)
			if not _chunks.has(key):
				continue
			for kind in 2:
				var points := PackedVector2Array()
				for v in _chunks[key][kind]:
					points.append(_camera.unproject_position(v))
				if not points.is_empty():
					draw_multiline(points, Color("062335"), 4.0)
					draw_multiline(points, Color("83fdd1") if kind == 0 else Color("61c9ff"), 1.8)
	for shape in _boxes:
		if not is_instance_valid(shape) or shape.disabled:
			continue
		var half := (shape.shape as BoxShape3D).size * 0.5
		var a := shape.global_position - Vector3(half.x,half.y,0)
		var b := shape.global_position + Vector3(half.x,half.y,0)
		var rect := Rect2(_camera.unproject_position(a),Vector2.ZERO).expand(_camera.unproject_position(b))
		draw_rect(rect,Color("ffce72") if shape.get_parent() is ShortcutGate else Color("abedff"),false,2.0)
