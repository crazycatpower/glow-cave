extends RefCounted
## Plan in the cave's own two-metre grid. The line suggests corridors, not jumps.
var grid := AStarGrid2D.new()
var cave: CaveLevel
var route := PackedVector2Array()
var goals: Array[Dictionary] = []
var selected := ""
var last := Vector2i(-1, -1)
var caption := ""
var target := Vector2.INF
var gates: Dictionary = {}


func setup(level: CaveLevel) -> void:
	cave = level
	grid.region = Rect2i(0, 0, cave._w, cave._h)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for y in cave._h:
		for x in cave._w:
			var cell := Vector2i(x,y)
			var tile := cave.ch(x,y)
			if cave.cut_corner(x,y) != -2 or tile in ["^","_","~"]:
				grid.set_point_solid(cell)
			elif tile in ["e","v","m","-","|"]:
				grid.set_point_weight_scale(cell, 2.8)
			elif tile in ["g","d","R"]:
				var top := y
				while cave.ch(x,top-1) == tile:
					top -= 1
				var id := "gate_%d_%d" % [x,top]
				if not gates.has(id):
					gates[id] = []
				gates[id].append(cell)
				if tile == "R":
					grid.set_point_solid(cell)
				else:
					grid.set_point_weight_scale(cell, 4.0)


func update_locks(impact: bool, absorb: bool) -> void:
	for cells in gates.values():
		for cell: Vector2i in cells:
			match cave.ch(cell.x, cell.y):
				"g": grid.set_point_solid(cell, not impact)
				"d": grid.set_point_solid(cell, not absorb)
	last = Vector2i(-1,-1)


func opened(id: String) -> void:
	for cell in gates.get(id, []):
		grid.set_point_solid(cell, false)
		grid.set_point_weight_scale(cell, 1.0)
	gates.erase(id)
	last = Vector2i(-1,-1)


func cell_at(point: Vector2) -> Vector2i:
	return Vector2i(floori((point.x - cave.X0) / cave.CELL), floori((cave.Y_TOP - point.y) / cave.CELL))


func set_goals(options: Array[Dictionary]) -> void:
	goals = options
	last = Vector2i(-1,-1)
	if not goals.any(func(item: Dictionary) -> bool: return item.id == selected):
		selected = ""
	if selected == "" and not goals.is_empty():
		selected = goals[0].id


func cycle() -> void:
	if goals.is_empty():
		return
	var ids: Array[String] = []
	for item in goals:
		if not ids.has(item.id):
			ids.append(item.id)
	selected = ids[(ids.find(selected) + 1) % ids.size()]
	last = Vector2i(-1,-1)


func update(point: Vector2) -> void:
	var start := cell_at(point)
	if last == start:
		return
	last = start
	route.clear()
	caption = ""
	target = Vector2.INF
	if goals.is_empty() or not grid.is_in_boundsv(start):
		return
	# A slime standing on a bridge or hugging a diagonal may occupy a
	# partially filled cell. Only allow it to leave that particular cell.
	var blocked := grid.is_point_solid(start)
	if blocked:
		grid.set_point_solid(start, false)
	var best: Array[Vector2i] = []
	for goal in goals:
		if goal.id != selected:
			continue
		caption = goal.title
		var end := cell_at(goal.pos)
		var distance := (start-end).abs()
		if not best.is_empty() and distance.x + distance.y >= best.size()-1:
			continue
		var path := grid.get_id_path(start, end)
		if not path.is_empty() and (best.is_empty() or path.size() < best.size()):
			best = path
			target = goal.pos
	if blocked:
		grid.set_point_solid(start)
	for cell in best:
		var p := cave.cell_center(cell.x,cell.y)
		route.append(Vector2(p.x,p.y))


## Which way the route leaves `point`; zero at the goal or without a route.
func heading(point: Vector2) -> Vector2:
	if route.is_empty():
		return Vector2.ZERO
	var delta := route[mini(3,route.size()-1)] - point
	return Vector2.ZERO if delta.length_squared() < 2 else Vector2(delta.x, -delta.y).normalized()
