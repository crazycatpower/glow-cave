class_name WorldMapOverlay
extends Control
## The map (Tab): a slab of dark rock in which every hall the slime has seen is a window onto
## the painting of that part of the cave (shaders/map_rock.gdshader). Over it lie the signs:
## springs, spirits, tablets, the heart, the way to the goal and the slime itself.

const CELL_SIZE := 8.0
var world_rect := Rect2(-124.0, -56.0, 368.0, 156.0)
var map_title := "幽 光 洞 窟"
const CaveRoute := preload("res://scripts/cave_route.gd")
var guide: CaveRoute

var visited: Dictionary = {}  # Vector2i -> true
var player_pos := Vector3.ZERO
var benches: Array[Dictionary] = []   # {pos: Vector2, name: String}
var lit_springs: Dictionary = {}
var _destinations: Array[Dictionary] = []
var _selected := 0
var _map_box := Rect2()
var shrines: Array[Dictionary] = []   # {pos: Vector2, claimed: bool}
var tablets: Array[Dictionary] = []   # {pos: Vector2, read: bool}
## Shown under the map: {"fireflies": [[colour, found]...], "orbs": n, "total": n}
var progress := {}
## Picture of the goal the golden line leads to, as a KeyPrompts token.
var goal_token := ""
var light_points: Array[Vector2] = []
var heart_pos := Vector2.INF
var _t := 0.0
var _slab: ColorRect
var _mat: ShaderMaterial
var _drawn_from: CaveLevel       # the cave the sheets were made from
var _bridges: Array[Array] = []  # [cell, kind] of crusts and ferries
var _middles := {}               # zone id -> [names stand here: sum of cells, count]
var _fog := Rect2i()
var _fog_count := -1


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/map_rock.gdshader")
	_mat.set_shader_parameter("vistas", preload("res://materials/spring_vistas.png"))
	_slab = ColorRect.new()
	_slab.material = _mat
	_slab.show_behind_parent = true
	_slab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_slab)
	_slab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## The shape of the cave and the painting that belongs to every cell, as small sheets.
func _survey(cave: CaveLevel) -> void:
	_drawn_from = cave
	_bridges.clear()
	var size_ := Vector2i(cave._w, cave._h)
	var shape := Image.create(size_.x, size_.y, false, Image.FORMAT_RGBA8)
	var view := Image.create(size_.x, size_.y, false, Image.FORMAT_RGBA8)
	var mood := Image.create(size_.x, size_.y, false, Image.FORMAT_RGBA8)
	for r in size_.y:
		for c in size_.x:
			var at := cave.cell_center(c, r)
			var kind := cave.ch(c, r)
			var open := 0.0 if cave.solid(c, r) else (0.5 if cave.cut_corner(c, r) >= 0 else 1.0)
			var slides := 0.0
			for d: Vector2i in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if cave.ch(c + d.x, r + d.y) == "=":
					slides = 1.0
			shape.set_pixel(c, r, Color(open, 1.0 if kind == "~" else 0.0, slides))
			if kind in ["_", "-", "|"]:
				_bridges.append([Vector2i(c, r), kind])
			var seen_through := CaveBackdrop.vista_of(WorldZone.zone_at(Vector3(at.x, at.y, 0.0)).id)
			var v: Vector4 = seen_through[0]
			view.set_pixel(c, r, Color(v.x, v.y, v.z, v.w))
			mood.set_pixel(c, r, Color(seen_through[1].x, seen_through[1].y, 0.0))
	_mat.set_shader_parameter("grid", Vector2(size_))
	_mat.set_shader_parameter("shape", ImageTexture.create_from_image(shape))
	_mat.set_shader_parameter("view", ImageTexture.create_from_image(view))
	_mat.set_shader_parameter("mood", ImageTexture.create_from_image(mood))
	_fog_count = -1


## The sheet of what has been seen, a little larger than the map so it can fade out; and the
## middle of the known part of every zone, for its name.
func _update_fog(cave: CaveLevel) -> void:
	_fog_count = visited.size()
	var first := Vector2i((world_rect.position / CELL_SIZE).floor()) - Vector2i.ONE * 2
	var last := Vector2i((world_rect.end / CELL_SIZE).ceil()) + Vector2i.ONE * 2
	_fog = Rect2i(first, last - first)
	var sheet := Image.create(_fog.size.x, _fog.size.y, false, Image.FORMAT_R8)
	for key: Vector2i in visited:
		if _fog.has_point(key):
			sheet.set_pixel(key.x - first.x, _fog.size.y - 1 - (key.y - first.y), Color.WHITE)
	_mat.set_shader_parameter("seen", ImageTexture.create_from_image(sheet))
	var per := CELL_SIZE / CaveLevel.CELL
	_mat.set_shader_parameter("seen_at", Vector4((first.x * CELL_SIZE - CaveLevel.X0) / CaveLevel.CELL,
		(CaveLevel.Y_TOP - last.y * CELL_SIZE) / CaveLevel.CELL, _fog.size.x * per, _fog.size.y * per))
	_middles.clear()
	for r in cave._h:
		for c in cave._w:
			if cave.solid(c, r):
				continue
			var at := cave.cell_center(c, r)
			if _is_world_visited(at.x, at.y):
				var id: String = WorldZone.zone_at(Vector3(at.x, at.y, 0.0)).id
				var sum: Array = _middles.get_or_add(id, [Vector2.ZERO, 0])
				sum[0] += Vector2(at.x, at.y)
				sum[1] += 1


func prepare_travel(pos: Vector3, active: bool) -> void:
	_destinations.clear()
	_selected = 0
	if not active:
		return
	var at_spring := false
	for b in benches:
		if not lit_springs.has(b.id):
			continue
		if Vector2(pos.x, pos.y).distance_to(b.pos) < 2.4:
			at_spring = true
		else:
			_destinations.append(b)
	if not at_spring:
		_destinations.clear()
	_destinations.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.x < b.pos.x)


func destination() -> Dictionary:
	return {} if _destinations.is_empty() else _destinations[_selected]


func select_spring(event: InputEvent) -> bool:
	if _destinations.is_empty():
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_LEFT, KEY_A: _selected = posmod(_selected - 1, _destinations.size())
			KEY_RIGHT, KEY_D: _selected = (_selected + 1) % _destinations.size()
			KEY_ENTER, KEY_KP_ENTER: return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in _destinations.size():
			var p: Vector2 = _destinations[i].pos
			if event.position.distance_to(_world_to_map(p.x, p.y, _map_box)) < 13.0:
				_selected = i
				return true
	return false


func record_position(pos: Vector3) -> void:
	player_pos = pos
	var cx := int(floor(pos.x / CELL_SIZE))
	var cy := int(floor(pos.y / CELL_SIZE))
	# Reveal a 3x3 neighborhood around the player (matching camera viewport).
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			visited[Vector2i(cx + dx, cy + dy)] = true
	if visible:
		queue_redraw()


func reveal_passage(point: Vector2) -> void:
	var center := Vector2i((point / CELL_SIZE).floor())
	for x in range(-5, 6):
		for y in range(-5, 6):
			if x*x + y*y <= 25:
				visited[center + Vector2i(x, y)] = true


func reveal_zone(id: String) -> void:
	var region := Rect2()
	for zone in WorldZone.get_zones():
		if zone.id == id:
			region = zone.rect
			break
	var first := Vector2i((region.position / CELL_SIZE).floor())
	var end := Vector2i((region.end / CELL_SIZE).ceil())
	for x in range(first.x,end.x):
		for y in range(first.y,end.y):
			var cell := Vector2i(x,y)
			var pos := region.get_center().clamp(Vector2(cell)*CELL_SIZE,Vector2(cell+Vector2i.ONE)*CELL_SIZE-Vector2.ONE*0.01)
			if WorldZone.zone_at(Vector3(pos.x,pos.y,0)).id == id:
				visited[cell] = true


func serialize_visited() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for k in visited.keys():
		out.append(k)
	return out


func load_visited(arr: Array) -> void:
	visited.clear()
	for k in arr:
		if k is Vector2i:
			visited[k] = true


func _process(delta: float) -> void:
	if visible:
		_t += delta
		queue_redraw()


func _world_to_map(wx: float, wy: float, map_box: Rect2) -> Vector2:
	var u := (wx - world_rect.position.x) / world_rect.size.x
	var v := 1.0 - (wy - world_rect.position.y) / world_rect.size.y
	return Vector2(map_box.position.x + u * map_box.size.x, map_box.position.y + v * map_box.size.y)


func _is_world_visited(wx: float, wy: float) -> bool:
	return visited.has(Vector2i(int(floor(wx / CELL_SIZE)), int(floor(wy / CELL_SIZE))))


func _draw_diamond(center: Vector2, rx: float, ry: float, col: Color, filled := true, width := 1.5) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0, -ry),
		center + Vector2(rx, 0),
		center + Vector2(0, ry),
		center + Vector2(-rx, 0),
		center + Vector2(0, -ry),
	])
	if filled:
		draw_colored_polygon(pts.slice(0, 4), col)
	else:
		draw_polyline(pts, col, width, true)


func _draw_filigree(cx: float, y: float, half_w: float, col: Color) -> void:
	draw_line(Vector2(cx - half_w, y), Vector2(cx - 14.0, y), Color(col.r, col.g, col.b, col.a * 0.65), 1.4, true)
	draw_line(Vector2(cx + 14.0, y), Vector2(cx + half_w, y), Color(col.r, col.g, col.b, col.a * 0.65), 1.4, true)
	_draw_diamond(Vector2(cx, y), 6.0, 4.0, col, false, 1.5)
	_draw_diamond(Vector2(cx - 16.0, y), 2.5, 2.5, col, true)
	_draw_diamond(Vector2(cx + 16.0, y), 2.5, 2.5, col, true)


## The way to the goal: not a line but a stream of lights, running there round soft corners.
func _draw_way(way: PackedVector2Array) -> void:
	if way.size() < 2:
		return
	for turn in 3:  # cut the corners, three times over
		var soft := PackedVector2Array([way[0]])
		for i in way.size() - 1:
			soft.append(way[i].lerp(way[i + 1], 0.25))
			soft.append(way[i].lerp(way[i + 1], 0.75))
		soft.append(way[-1])
		way = soft
	draw_polyline(way, Color(0.02, 0.05, 0.08, 0.55), 7.0, true)
	draw_polyline(way, Color(1.0, 0.80, 0.42, 0.30), 2.0, true)
	var gone := -fposmod(_t * 26.0, 13.0)
	for i in way.size() - 1:
		var long := way[i].distance_to(way[i + 1])
		while gone + 13.0 <= long:
			gone += 13.0
			var p := way[i].lerp(way[i + 1], gone / maxf(long, 0.001))
			draw_circle(p, 2.3, Color("ffdf9c"), true, -1.0, true)
		gone -= long
	PageBack.glow(self, way[-1], 5.0, Color("ffd682"), 0.45 + 0.2 * sin(_t * 3.0))
	draw_arc(way[-1], 14.0 + sin(_t * 3.0), 0, TAU, 36, Color("ffd682"), 1.8, true)


func _draw() -> void:
	var vp := get_viewport_rect().size
	var box_w := minf(minf(vp.x * 0.84, 1040.0), maxf(120.0,vp.y - 206.0) * world_rect.size.x / world_rect.size.y)
	var box_h := box_w * (world_rect.size.y / world_rect.size.x)
	var map_box := Rect2((vp.x - box_w) * 0.5, (vp.y - box_h) * 0.5, box_w, box_h)
	_map_box = map_box

	var outer := map_box.grow(18.0)
	var cave := get_tree().get_first_node_in_group("cave_level") as CaveLevel
	if cave and cave._w > 0:
		if cave != _drawn_from:
			_survey(cave)
		if visited.size() != _fog_count:
			_update_fog(cave)
		var corner := Vector2((world_rect.position.x - CaveLevel.X0) / CaveLevel.CELL, (CaveLevel.Y_TOP - world_rect.end.y) / CaveLevel.CELL)
		var across := world_rect.size / CaveLevel.CELL
		_mat.set_shader_parameter("page", vp)
		_mat.set_shader_parameter("box", Vector4(map_box.position.x, map_box.position.y, map_box.size.x, map_box.size.y))
		_mat.set_shader_parameter("cells", Vector4(corner.x, corner.y, across.x, across.y))
		_mat.set_shader_parameter("slime", _world_to_map(player_pos.x, player_pos.y, map_box))

	var font := ThemeDB.fallback_font
	var cx_mid := map_box.position.x + map_box.size.x * 0.5
	draw_string(font, Vector2(map_box.position.x, map_box.position.y - 34.0),
		map_title, HORIZONTAL_ALIGNMENT_CENTER, map_box.size.x, 25, Color(0.86, 0.96, 1.0))
	_draw_filigree(cx_mid, map_box.position.y - 24.0, 165.0, Color(0.48, 0.88, 0.98, 0.80))

	# Crusts that break and ferries: too thin for the rock's own outline.
	var cell_sz := CaveLevel.CELL / world_rect.size.x * map_box.size.x
	if cave:
		for b: Array in _bridges:
			var mid := cave.cell_center(b[0].x, b[0].y)
			if _is_world_visited(mid.x, mid.y):
				var on := _world_to_map(mid.x, mid.y, map_box)
				if b[1] == "_":
					draw_line(on + Vector2(-0.5, -0.4) * cell_sz, on + Vector2(0.5, -0.4) * cell_sz, Color(0.80, 0.98, 1.0, 0.9), 1.8, true)
				elif b[1] == "|":
					draw_circle(on, 1.4, Color(0.70, 1.0, 0.97, 0.8), true, -1.0, true)
				else:
					draw_line(on + Vector2(-0.8, 0.0) * cell_sz, on + Vector2(0.8, 0.0) * cell_sz, Color(0.55, 1.0, 0.95, 0.9), 3.0, true)

	if guide and not guide.route.is_empty():
		var line := PackedVector2Array()
		for point in guide.route:
			line.append(_world_to_map(point.x, point.y, map_box))
		_draw_way(line)
		KeyPrompts.draw_keys(self, Vector2(map_box.end.x - 90.0, map_box.position.y - 44.0), [goal_token, "G"], 1.0, _t)
		for cells in guide.gates.values():
			for cell in cells:
				var world := cave.cell_center(cell.x,cell.y)
				if _is_world_visited(world.x,world.y) or guide.route.has(Vector2(world.x,world.y)):
					var color: Color = {31:Color("ca9aff"),105:Color("63ebff"),53:Color("63ebff"),71:Color("ffdb85"),75:Color("ca9aff")}.get(cell.x, Color("ffe7a4"))
					draw_rect(Rect2(_world_to_map(world.x,world.y,map_box)-Vector2(2,3),Vector2(4,6)),color)

	# 3. Biome labels placed cleanly at the centroid of discovered chambers in each biome.
	for z in WorldZone.get_zones():
		var zid: String = z.id
		if _middles.has(zid):
			var avg_w: Vector2 = _middles[zid][0] / float(_middles[zid][1])
			var center := _world_to_map(avg_w.x, avg_w.y, map_box)
			if zid == "crossroads":
				center.y -= 22.0
			elif zid == "star_dome":
				center.y -= 12.0
			var label_pos := center + Vector2(-70.0, 5.0)
			draw_string_outline(font, label_pos, z.name, HORIZONTAL_ALIGNMENT_CENTER, 140.0, 14, 7, Color(0.01, 0.04, 0.07, 0.62))
			draw_string(font, label_pos, z.name, HORIZONTAL_ALIGNMENT_CENTER, 140.0, 14, Color(0.94, 0.98, 1.0, 0.95))

	# 4. Springs: a drop over its ring of water.
	for b in benches:
		var bp: Vector2 = b.pos
		if _is_world_visited(bp.x, bp.y) or lit_springs.has(b.id):
			var mp := _world_to_map(bp.x, bp.y, map_box)
			var lit: bool = lit_springs.has(b.id)
			var ink := Color("ffe2a0") if lit else Color(0.62, 0.86, 0.92)
			if lit:
				PageBack.glow(self, mp, 5.0, Color("ffcf7a"), 0.55 + 0.12 * sin(_t * 2.0 + bp.x))
			draw_set_transform(mp + Vector2(0.0, 5.0), 0.0, Vector2(1.0, 0.36))
			draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 32, Color(ink, 0.9), 1.6, true)
			draw_set_transform(Vector2.ZERO)
			OrbPips.petal(self, mp + Vector2(0.0, 4.0), Vector2.UP, 14.0, 4.2, Color(ink, 0.95 if lit else 0.35), ink, 1.2)

	for point in light_points:
		var spot := _world_to_map(point.x, point.y, map_box)
		PageBack.glow(self, spot, 2.4, Color("ffc864"), 0.5)
		OrbPips.lotus(self, spot, 0.9, 4.6, Color("ffdb84"), true)

	# Unvisited shrines remain visible through the fog.
	for sh in shrines:
		var sp: Vector2 = sh.pos
		if not sh.claimed or _is_world_visited(sp.x, sp.y):
			var mp := _world_to_map(sp.x, sp.y, map_box)
			if not sh.claimed:
				PageBack.glow(self, mp, 4.5, sh.color, 0.55)
			var col: Color = Color(0.45, 0.62, 0.68) if sh.claimed else sh.color
			if not sh.claimed:
				var label_pos := mp + Vector2(-36, -16)
				draw_string_outline(font, label_pos, sh.name, HORIZONTAL_ALIGNMENT_CENTER, 72, 15, 5, Color("081323"))
				draw_string(font, label_pos, sh.name, HORIZONTAL_ALIGNMENT_CENTER, 72, 15, col)
			Glyphs.draw(self, "firefly", mp, 9.0, col, _t)

	# 5b. Discovered Ancient Lore Tablets (upright glowing rune steles).
	for tb in tablets:
		var tp: Vector2 = tb.pos
		if _is_world_visited(tp.x, tp.y):
			var mp := _world_to_map(tp.x, tp.y, map_box)
			var is_rd: bool = bool(tb.read)
			if not is_rd:
				PageBack.glow(self, mp, 3.0, Color(0.76, 0.88, 1.0), 0.4)
			var col := Color(0.58, 0.74, 0.86, 0.85) if is_rd else Color(0.86, 0.95, 1.0, 1.0)
			# A leaning stone with its spiral.
			draw_colored_polygon(PackedVector2Array([mp + Vector2(-3.8, 5.0), mp + Vector2(-3.2, -4.0), mp + Vector2(0.4, -6.4), mp + Vector2(3.4, -4.4), mp + Vector2(3.8, 5.0)]), Color(col, 0.75))
			draw_arc(mp + Vector2(0.0, -0.8), 1.9, 0.0, TAU * 0.8, 14, Color(0.04, 0.12, 0.18), 1.1, true)

	# 5c. Discovered Leyline Heart (radiant four-pointed star-prism at the deepest sanctum).
	if heart_pos != Vector2.INF:
		var hp := _world_to_map(heart_pos.x, heart_pos.y, map_box)
		PageBack.glow(self, hp, 6.0 + sin(_t * 2.2), Color(1.0, 0.84, 0.46), 0.6)
		for i in 8:
			var dir := Vector2.from_angle(TAU * i / 8.0 - PI * 0.5 + _t * 0.1)
			OrbPips.petal(self, hp + dir * 1.5, dir, 11.0, 2.8, Color(1.0, 0.90, 0.60, 0.45), Color(1.0, 0.94, 0.76, 0.95), 1.1)
		draw_circle(hp, 2.2, Color(1.0, 0.98, 0.90), true, -1.0, true)

	# 6. Live pulsing emerald slime player marker!
	var pp := _world_to_map(player_pos.x, player_pos.y, map_box)
	var ring := fmod(_t * 0.55, 1.0)
	draw_arc(pp, 8.0 + 20.0 * ring, 0.0, TAU, 40, Color(0.42, 1.0, 0.72, 0.65 * (1.0 - ring)), 1.6, true)
	PageBack.slime(self, pp + Vector2(0.0, -1.0 - absf(sin(_t * 2.6)) * 2.0), 10.5, 1.0, 0.6)

	# 7. Footer: the journey so far, or the springs one can travel to.
	_draw_filigree(cx_mid, outer.end.y + 14.0, 210.0, Color(0.42, 0.78, 0.90, 0.55))
	var foot := Vector2(cx_mid, outer.end.y + 46.0)
	if not _destinations.is_empty():
		var point: Vector2 = destination().pos
		var spot := _world_to_map(point.x, point.y, map_box)
		draw_arc(spot, 16 + sin(_t * 4), 0, TAU, 40, Color.WHITE, 2.0, true)
		draw_dashed_line(pp, spot, Color(1, 0.88, 0.45, 0.65), 1.5, 6)
		KeyPrompts.draw_keys(self, foot, ["left", "=  %s  " % destination().name, "right", ">", "Enter"], 1.0, _t)
	elif not progress.is_empty():
		var row: Array = []
		for f: Array in progress.fireflies:
			row.append("@firefly#" + ((f[0] as Color) if f[1] else Color("3c5568")).to_html(false))
		KeyPrompts.draw_keys(self, foot, row + ["=    ", "@orb#ffdb84", "=%d / %d" % [progress.orbs, progress.total]], 1.0, _t)
