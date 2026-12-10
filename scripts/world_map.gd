class_name WorldMapOverlay
extends Control
## Hollow Knight-style fog-of-war cartographic automap toggled with Tab.
## Reveals 8x8m world regions as the slime explores, rendering actual carved
## cavern rooms, rock wall outlines, sunken water lakes, biome tints,
## discovered Healing Springs, Relic Shrines, and the live pulsing slime marker.

const CELL_SIZE := 8.0
const WORLD_RECT := Rect2(-124.0, -56.0, 368.0, 156.0)

var visited: Dictionary = {}  # Vector2i -> true
var player_pos := Vector3.ZERO
var benches: Array[Dictionary] = []   # {pos: Vector2, name: String}
var shrines: Array[Dictionary] = []   # {pos: Vector2, claimed: bool}
var tablets: Array[Dictionary] = []   # {pos: Vector2, read: bool}
var heart_pos := Vector2.INF
var abilities_text := ""
var _t := 0.0


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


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
	var u := (wx - WORLD_RECT.position.x) / WORLD_RECT.size.x
	var v := 1.0 - (wy - WORLD_RECT.position.y) / WORLD_RECT.size.y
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


func _draw() -> void:
	var vp := get_viewport_rect().size
	# Deep atmospheric twilight-slate backdrop.
	draw_rect(Rect2(Vector2.ZERO, vp), Color(0.008, 0.016, 0.030, 0.90))

	var box_w := minf(vp.x * 0.84, 1040.0)
	var box_h := box_w * (WORLD_RECT.size.y / WORLD_RECT.size.x)
	var map_box := Rect2((vp.x - box_w) * 0.5, (vp.y - box_h) * 0.5 - 8.0, box_w, box_h)

	# Ornate double-bordered slate tablet frame with corner diamonds.
	var outer := map_box.grow(18.0)
	var inner := map_box.grow(12.0)
	draw_rect(outer, Color(0.018, 0.034, 0.056, 0.96), true)
	draw_rect(map_box, Color(0.012, 0.024, 0.042, 0.98), true)
	draw_rect(outer, Color(0.32, 0.68, 0.82, 0.42), false, 1.5)
	draw_rect(inner, Color(0.45, 0.85, 0.96, 0.62), false, 1.5)
	for corner in [
		outer.position,
		Vector2(outer.end.x, outer.position.y),
		outer.end,
		Vector2(outer.position.x, outer.end.y),
	]:
		_draw_diamond(corner, 5.0, 5.0, Color(0.58, 0.94, 1.0, 0.85), true)

	# Subtle cartographic grid lines across the map slate.
	for gx in range(-112, 244, 16):
		var x_px := _world_to_map(float(gx), 0.0, map_box).x
		draw_line(Vector2(x_px, map_box.position.y), Vector2(x_px, map_box.end.y), Color(0.20, 0.42, 0.55, 0.07), 1.0)
	for gy in range(-48, 100, 16):
		var y_px := _world_to_map(0.0, float(gy), map_box).y
		draw_line(Vector2(map_box.position.x, y_px), Vector2(map_box.end.x, y_px), Color(0.20, 0.42, 0.55, 0.07), 1.0)

	var font := ThemeDB.fallback_font
	var cx_mid := map_box.position.x + map_box.size.x * 0.5
	draw_string(font, Vector2(map_box.position.x, map_box.position.y - 34.0),
		"幽 光 洞 窟  ·  探 索 地 圖", HORIZONTAL_ALIGNMENT_CENTER, map_box.size.x, 25, Color(0.86, 0.96, 1.0))
	_draw_filigree(cx_mid, map_box.position.y - 24.0, 165.0, Color(0.48, 0.88, 0.98, 0.80))

	# 1. Soft stone wash over visited 8x8m fog-of-war cells so explored rock mass subtly contrasts unvisited void.
	var fog_px := Vector2(
		(CELL_SIZE / WORLD_RECT.size.x) * map_box.size.x,
		(CELL_SIZE / WORLD_RECT.size.y) * map_box.size.y
	)
	for key: Vector2i in visited.keys():
		var wx := float(key.x) * CELL_SIZE
		var wy := float(key.y) * CELL_SIZE
		var tl := _world_to_map(wx, wy + CELL_SIZE, map_box)
		var r := Rect2(tl, fog_px + Vector2(0.8, 0.8)).intersection(map_box)
		if r.size.x > 0.0 and r.size.y > 0.0:
			var z := WorldZone.zone_at(Vector3(wx + 4.0, wy + 4.0, 0.0))
			var mc: Color = z.map_color
			draw_rect(r, Color(mc.r * 0.22, mc.g * 0.24, mc.b * 0.28, 0.45), true)

	# 2. Carve actual explored cave rooms, corridors, water pools, and crisp cavern wall outlines!
	var cave := get_tree().get_first_node_in_group("cave_level") as CaveLevel
	var biome_centers := {}  # zone_id -> Vector2 sum
	var biome_counts := {}   # zone_id -> int
	if cave and cave._w > 0 and cave._h > 0:
		var tcell := CaveLevel.CELL
		var cell_sz := Vector2(
			(tcell / WORLD_RECT.size.x) * map_box.size.x,
			(tcell / WORLD_RECT.size.y) * map_box.size.y
		)
		for r_idx in cave._h:
			var wy_top := CaveLevel.Y_TOP - float(r_idx) * tcell
			var wy_c := wy_top - tcell * 0.5
			for c_idx in cave._w:
				var wx_left := CaveLevel.X0 + float(c_idx) * tcell
				var wx_c := wx_left + tcell * 0.5
				if not _is_world_visited(wx_c, wy_c):
					continue
				if cave.solid(c_idx, r_idx):
					continue
				var tile := cave.ch(c_idx, r_idx)
				var zone := WorldZone.zone_at(Vector3(wx_c, wy_c, 0.0))
				var zid: String = zone.id
				biome_centers[zid] = biome_centers.get(zid, Vector2.ZERO) + Vector2(wx_c, wy_c)
				biome_counts[zid] = int(biome_counts.get(zid, 0)) + 1

				var tl := _world_to_map(wx_left, wy_top, map_box)
				var rect := Rect2(tl, cell_sz + Vector2(0.75, 0.75))
				var cut := cave.cut_corner(c_idx, r_idx)
				if cut >= 0:
					# Slope: paint the open half and stroke the diagonal.
					var sc: Color = zone.map_color
					var pts := [tl, tl + Vector2(cell_sz.x, 0.0), tl + cell_sz, tl + Vector2(0.0, cell_sz.y)]
					draw_colored_polygon(PackedVector2Array([pts[cut], pts[(cut + 1) % 4], pts[(cut + 3) % 4]]),
						Color(sc.r * 0.88, sc.g * 0.90, sc.b * 0.95, 0.88))
					draw_line(pts[(cut + 1) % 4], pts[(cut + 3) % 4], Color(0.68, 0.94, 1.0, 0.86), 1.7)
					continue
				if tile == "~":
					# Bioluminescent sunken lake cell.
					draw_rect(rect, Color(0.18, 0.80, 0.92, 0.92), true)
					if cave.ch(c_idx, r_idx - 1) != "~":
						draw_line(tl, tl + Vector2(cell_sz.x, 0.0), Color(0.62, 1.0, 1.0, 0.95), 1.6)
				else:
					var zcol: Color = zone.map_color
					draw_rect(rect, Color(zcol.r * 0.88, zcol.g * 0.90, zcol.b * 0.95, 0.88), true)
					if tile == "_":
						draw_line(tl + Vector2(0.4, 0.8), tl + Vector2(cell_sz.x - 0.4, 0.8), Color(0.75, 0.98, 1.0, 0.95), 1.8)
					elif tile == "-" or tile == "|":
						draw_rect(Rect2(tl + Vector2(-cell_sz.x * 0.4, cell_sz.y * 0.25), Vector2(cell_sz.x * 1.8, maxf(cell_sz.y * 0.5, 2.0))), Color(0.45, 1.0, 0.95, 0.95), true)

				# Crisp cartographic wall strokes wherever open cavern air meets solid stone!
				var wall_col := Color(0.68, 0.94, 1.0, 0.86)
				var slick_col := Color(0.45, 1.0, 1.0, 0.98)
				if cave.solid(c_idx, r_idx - 1):
					var c_up := slick_col if cave.ch(c_idx, r_idx - 1) == "=" else wall_col
					draw_line(tl, tl + Vector2(cell_sz.x + 0.6, 0.0), c_up, 1.7)
				if cave.solid(c_idx, r_idx + 1):
					var c_dn := slick_col if cave.ch(c_idx, r_idx + 1) == "=" else wall_col
					draw_line(tl + Vector2(0.0, cell_sz.y), tl + Vector2(cell_sz.x + 0.6, cell_sz.y), c_dn, 1.7)
				if cave.solid(c_idx - 1, r_idx):
					var c_lt := slick_col if cave.ch(c_idx - 1, r_idx) == "=" else wall_col
					draw_line(tl, tl + Vector2(0.0, cell_sz.y + 0.6), c_lt, 1.7)
				if cave.solid(c_idx + 1, r_idx):
					var c_rt := slick_col if cave.ch(c_idx + 1, r_idx) == "=" else wall_col
					draw_line(tl + Vector2(cell_sz.x, 0.0), tl + Vector2(cell_sz.x, cell_sz.y + 0.6), c_rt, 1.7)

	# 3. Biome labels placed cleanly at the centroid of discovered chambers in each biome.
	for z in WorldZone.get_zones():
		var zid: String = z.id
		var cnt: int = int(biome_counts.get(zid, 0))
		if cnt > 0:
			var avg_w: Vector2 = biome_centers[zid] / float(cnt)
			var center := _world_to_map(avg_w.x, avg_w.y, map_box)
			var label_pos := center + Vector2(-70.0, 5.0)
			draw_string_outline(font, label_pos, z.name, HORIZONTAL_ALIGNMENT_CENTER, 140.0, 13, 4, Color(0.01, 0.03, 0.06, 0.92))
			draw_string(font, label_pos, z.name, HORIZONTAL_ALIGNMENT_CENTER, 140.0, 13, Color(0.94, 0.98, 1.0, 0.95))

	# 4. Discovered Healing Springs (warm golden-jade sanctuary icons with soft aura).
	for b in benches:
		var bp: Vector2 = b.pos
		if _is_world_visited(bp.x, bp.y):
			var mp := _world_to_map(bp.x, bp.y, map_box)
			draw_circle(mp, 9.5, Color(0.95, 0.85, 0.42, 0.24))
			draw_rect(Rect2(mp - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), Color(1.0, 0.84, 0.40), true)
			draw_rect(Rect2(mp - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), Color(0.08, 0.06, 0.02), false, 1.6)

	# 5. Discovered Relic Shrines (radiant cyan diamonds with outer ring).
	for sh in shrines:
		var sp: Vector2 = sh.pos
		if _is_world_visited(sp.x, sp.y):
			var mp := _world_to_map(sp.x, sp.y, map_box)
			if not sh.claimed:
				draw_circle(mp, 11.0, Color(0.40, 0.95, 1.0, 0.25))
			var col := Color(0.45, 0.62, 0.68) if sh.claimed else Color(0.52, 1.0, 1.0)
			_draw_diamond(mp, 7.5, 7.5, col, true)
			_draw_diamond(mp, 7.5, 7.5, Color(0.04, 0.10, 0.14), false, 1.4)

	# 5b. Discovered Ancient Lore Tablets (upright glowing rune steles).
	for tb in tablets:
		var tp: Vector2 = tb.pos
		if _is_world_visited(tp.x, tp.y):
			var mp := _world_to_map(tp.x, tp.y, map_box)
			var is_rd: bool = bool(tb.read)
			if not is_rd:
				draw_circle(mp, 7.5, Color(0.76, 0.88, 1.0, 0.22))
			var col := Color(0.58, 0.74, 0.86, 0.92) if is_rd else Color(0.86, 0.95, 1.0, 1.0)
			draw_rect(Rect2(mp - Vector2(3.0, 5.2), Vector2(6.0, 10.4)), col, true)
			draw_rect(Rect2(mp - Vector2(3.0, 5.2), Vector2(6.0, 10.4)), Color(0.05, 0.10, 0.16), false, 1.2)

	# 5c. Discovered Leyline Heart (radiant four-pointed star-prism at the deepest sanctum).
	if heart_pos != Vector2.INF and _is_world_visited(heart_pos.x, heart_pos.y):
		var hp := _world_to_map(heart_pos.x, heart_pos.y, map_box)
		var hpulse := 12.0 + sin(_t * 3.6) * 2.5
		draw_circle(hp, hpulse, Color(0.98, 0.86, 0.48, 0.28))
		_draw_diamond(hp, 9.5, 4.5, Color(1.0, 0.88, 0.48, 0.96), true)
		_draw_diamond(hp, 4.5, 9.5, Color(0.56, 0.98, 1.0, 0.98), true)
		_draw_diamond(hp, 3.8, 3.8, Color(1.0, 0.99, 0.92, 1.0), true)

	# 6. Live pulsing emerald slime player marker!
	var pp := _world_to_map(player_pos.x, player_pos.y, map_box)
	var pulse := 6.5 + sin(_t * 5.5) * 2.2
	draw_circle(pp, pulse + 4.0, Color(0.28, 1.0, 0.65, 0.28))
	draw_circle(pp, 5.5, Color(0.42, 1.0, 0.72, 1.0))
	draw_circle(pp, 2.2, Color(0.92, 1.0, 0.96, 1.0))

	# 7. Ornate footer legend + unlocked abilities.
	_draw_filigree(cx_mid, outer.end.y + 14.0, 210.0, Color(0.42, 0.78, 0.90, 0.55))
	var foot_y := outer.end.y + 36.0
	draw_string(font, Vector2(map_box.position.x, foot_y),
		"● 史萊姆   ■ 癒光靈泉   ◆ 能力祭壇   ▮ 古石碑   ✦ 地脈之心   ≈ 水域     |     已獲能力：%s     (Tab 關閉)" % [
			abilities_text if abilities_text != "" else "無"
		], HORIZONTAL_ALIGNMENT_CENTER, map_box.size.x, 14, Color(0.78, 0.90, 0.96, 0.92))
