extends Control

signal changed
signal closed
const TreeData := preload("res://scripts/talent_tree.gd")
const COLORS := [Color("68f1cc"), Color("a4c6ff"), Color("ffcd79")]
const PATHS := ["藤 脈", "逐 風", "星 泉"]
const WHITE := Color("edf8ff")
const PALE := Color("a7c3d5")
const GOLD := Color("ffdc9e")
const ROOT := Vector2(112,320)
const BUY := Rect2(935,590,237,53)
const RESET := Rect2(934,661,268,49)
const EXIT := Rect2(1196,27,52,48)
var player: Player
var tree: TreeData
var stat := -1
var focus := 0
var confirming := false
var clock := 0.0
var flash := 0.0
var lights := 0
var elastic := false
var hard := false


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP


func _process(delta: float) -> void:
	clock += delta
	flash = maxf(0, flash - delta)
	queue_redraw()


func spot(i: int) -> Vector2:
	var lane := floori(i / 5.0)
	var col := i % 5
	return Vector2([344,566,566,793,1030][col], 158 + lane * 155 + [0,-39,39,0,0][col])


func activate() -> void:
	var learned := tree.upgrade(stat) if stat >= 0 else tree.learn(focus)
	if learned:
		flash = 0.55
		changed.emit()


func reset_tree() -> void:
	if tree.owned.is_empty():
		return
	if confirming:
		tree.owned.clear()
		changed.emit()
	confirming = not confirming


func handle(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.physical_keycode
		if key == KEY_R:
			reset_tree()
			return
		if confirming:
			confirming = false
			return
		if key in [KEY_1, KEY_2, KEY_3]:
			stat = key - KEY_1
			return
		if stat >= 0:
			if key in [KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D]:
				stat = posmod(stat + (-1 if key in [KEY_LEFT, KEY_A] else 1), 3)
				return
			if key in [KEY_UP, KEY_W, KEY_DOWN, KEY_S]:
				focus = stat * 5
				stat = -1
				return
		var lane := focus - focus % 5
		var slot := focus % 5
		match key:
			KEY_ESCAPE, KEY_T: closed.emit()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: activate()
			KEY_LEFT, KEY_A: focus = lane + [0,0,0,1,3][slot]
			KEY_RIGHT, KEY_D: focus = lane + [1,3,3,4,4][slot]
			KEY_UP, KEY_W:
				focus = focus - 1 if slot == 2 else posmod(focus - 5 + int(slot == 1), 15)
			KEY_DOWN, KEY_S:
				focus = focus + 1 if slot == 1 else posmod(focus + 5 - int(slot == 2), 15)
	if event is InputEventMouseMotion:
		for i in TreeData.IDS.size():
			if spot(i).distance_to(event.position) < 26:
				stat = -1
				focus = i
				return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p: Vector2 = event.position
		for slot in 3:
			if stat_rect(slot).has_point(p):
				confirming = false
				stat = slot
				return
		if EXIT.has_point(p):
			closed.emit()
			return
		if RESET.has_point(p):
			reset_tree()
			return
		confirming = false
		if BUY.has_point(p):
			activate()
			return
		for i in TreeData.IDS.size():
			if Rect2(spot(i) - Vector2(35,28),Vector2(70,78)).has_point(p):
				stat = -1
				focus = i
				return


func label(pos: Vector2, width: float, value: String, px: int, tint: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	draw_string(ThemeDB.fallback_font, pos, value, align, width, px, tint)


func glow(p: Vector2, r: float, c: Color, strength: float) -> void:
	for j in 12:
		draw_circle(p, r * (1.0 - j * 0.07), Color(c, strength * (1.0 + j) / 65.0))


func branch(a: Vector2, b: Vector2, c: Color, lit: bool) -> void:
	var pts := PackedVector2Array()
	var dx := Vector2((b.x - a.x) * 0.46,0)
	for j in 41:
		var t := j / 40.0
		var p := a.bezier_interpolate(a + dx, b - dx, b, t)
		p.y += sin(t * TAU) * 5.0
		pts.append(p)
	draw_polyline(pts, Color(c, 0.08), 9.0, true)
	draw_polyline(pts, Color(c, 0.95 if lit else 0.31), 2.0, true)
	if lit:
		var tip := pts[int(fmod(clock * 18 + b.y, 41))]
		glow(tip, 14, c, 0.65)
		draw_circle(tip, 2, WHITE)


func rune(p: Vector2, i: int, tint: Color) -> void:
	# Each family has a different silhouette, with a multi-point star at the tip.
	if i % 5 != 4:
		var marks := [
			[[0,12,0,0,-10,-3,-12,-10,-3,-8,0,0,3,-8,12,-11,10,-3,0,0]],
			[[0,12,-9,7,-11,-3,-5,-11,5,-11,11,-3,8,5,0,7,-5,2,-3,-4,3,-4,4,0]],
			[[-11,-11,-4,6,5,10,12,6],[5,0,12,6,8,12]],
			[[-10,10,10,-10],[-10,2,-10,10,-2,10],[2,-10,10,-10,10,-2]],
			[],
			[[-10,11,6,-5],[-6,6,-6,-2,0,-9,11,-11,9,0,3,6,-6,6],[0,0,8,0]],
			[[-12,-6,0,-6,5,0,0,6,-12,6],[-2,-11,10,0,-2,11]],
			[[3,-13,-9,2,0,2,-3,13,10,-3,2,-3,3,-13]],
			[[-12,3,0,-9,12,3],[-12,10,0,-2,12,10]],
			[],
			[[0,-12,11,-8,9,4,0,12,-9,4,-11,-8,0,-12],[0,-7,0,7]],
			[[-11,-4,-4,-4,-4,-11,4,-11,4,-4,11,-4,11,4,4,4,4,11,-4,11,-4,4,-11,4,-11,-4]],
			[[-13,0,-6,-7,4,-7,13,0,6,7,-4,7,-13,0],[0,-3,3,0,0,3,-3,0,0,-3]],
			[[-12,6,-4,-5,0,1,5,-8,12,6],[-9,10,9,10]],
		]
		for path: Array in marks[i]:
			var line := PackedVector2Array()
			for n in range(0,path.size(),2):
				line.append(p + Vector2(path[n],path[n+1]))
			draw_polyline(line,tint,2.0,true)
		return
	var sides := 7
	var points := PackedVector2Array()
	for k in sides * 2 + 1:
		var angle := -PI * 0.5 + k * PI / sides
		points.append(p + Vector2.from_angle(angle) * (13 if k % 2 == 0 else 6))
	draw_polyline(points,tint,1.6,true)
	draw_circle(p,2.5,tint)


func stat_rect(slot: int) -> Rect2:
	return Rect2(277 + slot * 225, 15, 212, 58)


func value(slot: int, extra := 0) -> String:
	var current: float = [player.tentacle_range, player.crawl_speed, player.max_hp][slot]
	var amount: float = current + extra * TreeData.STEP[slot]
	return ["%.1f 米", "%.2f 米/秒", "%.0f 點"][slot] % amount


func draw_stats() -> void:
	for slot in 3:
		var box := stat_rect(slot)
		var color: Color = COLORS[slot]
		draw_rect(box, Color(color,0.18 if stat == slot else 0.065))
		if stat == slot:
			draw_rect(box,color,false,1.5)
		label(box.position + Vector2(12,23),185,"%d   %s" % [slot + 1,TreeData.STAT_NAMES[slot]],16,color,HORIZONTAL_ALIGNMENT_LEFT)
		label(box.position + Vector2(12,47),185,value(slot),19,WHITE,HORIZONTAL_ALIGNMENT_LEFT)
		for i in TreeData.MAX_RANK:
			draw_circle(box.position + Vector2(173 + i * 16,20),4.5,color,i < tree.rank(slot),-1 if i < tree.rank(slot) else 1.2,true)


func draw_upgrade() -> void:
	var accent: Color = COLORS[stat]
	var level := tree.rank(stat)
	var full := level == TreeData.MAX_RANK
	var text := value(stat) if full else value(stat) + "   →   " + value(stat,1)
	var notes := ["每級增加 0.5 米基礎長度，與泉螢和藤脈天賦疊加。","每級增加 0.4 米/秒，在乘風加成後計算。","每級增加 1 點生命上限。新生命格可在靈泉補滿，重配不會回血。"]
	draw_rect(Rect2(82,566,1116,95), Color("102339"))
	draw_rect(Rect2(82,566,4,95),accent)
	label(Vector2(111,602),790,"%s    %d / %d        %s" % [TreeData.STAT_NAMES[stat],level,TreeData.MAX_RANK,text],21,accent,HORIZONTAL_ALIGNMENT_LEFT)
	label(Vector2(111,636),800,notes[stat],18,WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	var enabled := not full and tree.points() > 0
	draw_rect(BUY,accent if enabled else Color("1b334a"))
	label(BUY.position + Vector2(0,34),BUY.size.x,"已滿級" if full else ("提升   ·   1 點" if enabled else "需要 1 點"),19,Color("071421") if enabled else PALE)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size), Color("041120f9"))
	for i in 125:
		var p := Vector2(fmod(i * 541.1,1280),fmod(i * i * 13.4,720))
		draw_circle(p, 0.8 + i % 2, Color(PALE,0.16 + sin(clock + i) * 0.1))
	label(Vector2(87,61),380,"泉 脈 天 賦",32,WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	var next := "靈光已集滿" if lights >= 36 else "再集 %d 道靈光獲得 1 點" % (3 - lights % 3)
	draw_stats()
	label(Vector2(949,65),247,next,15,PALE)
	label(Vector2(976,39),196,"可用點數  %d" % tree.points(),23,GOLD)
	label(Vector2(1196,60),52,"×",30,PALE)
	draw_line(Vector2(84,82),Vector2(1196,82),Color(PALE,0.28))
	for lane in 3:
		var c: Color = COLORS[lane]
		var first := spot(lane * 5)
		glow(first + Vector2(360,0),290,c,0.06)
		branch(ROOT,first,c,true)
		label(first + Vector2(-155,-30),110,PATHS[lane],21,c)
		for i in range(lane * 5, lane * 5 + 5):
			for parent in tree.parents(i):
				branch(spot(parent),spot(i),c,tree.owned.has(TreeData.IDS[parent]))
	glow(ROOT,98,Color("6aebde"),0.9)
	draw_arc(ROOT,38,0,TAU,64,Color(WHITE,0.5),1.3,true)
	draw_circle(ROOT,23,Color("a5ffeb"))
	for side in [-1,1]:
		draw_circle(ROOT + Vector2(side * 8,-2),3.8,Color("0b2234"))
	for i in TreeData.IDS.size():
		var p := spot(i)
		var c: Color = COLORS[floori(i / 5.0)]
		var learned := tree.owned.has(TreeData.IDS[i])
		var tint := c if tree.ready_for(i) else c.darkened(0.45)
		var r := 26 if i % 5 == 4 else 21
		if learned or (stat < 0 and i == focus):
			glow(p,62 + sin(clock * 3) * 4,c,0.66)
		draw_circle(p,r,c if learned else Color("0a2031"))
		draw_arc(p,r,0,TAU,48,tint,2.2,true)
		rune(p,i,Color("0a2031") if learned else tint)
		if stat < 0 and i == focus:
			draw_arc(p,r + 7 + flash * 12,0,TAU,64,WHITE,1.8,true)
		label(p + Vector2(-48,49 if r == 26 else 45),96,TreeData.NAMES[i],18,WHITE if (stat < 0 and i == focus) or learned else PALE)
	if stat >= 0:
		draw_upgrade()
	else:
		draw_talent()
	label(Vector2(86,692),850,"1 / 2 / 3 提升屬性    ·    方向鍵或滑鼠選擇    ·    Enter 確認    ·    T / Esc 返回",16,PALE,HORIZONTAL_ALIGNMENT_LEFT)
	label(Vector2(938,692),257,"再按 R 確認退還全部點數" if confirming else "R   免費重配",17,GOLD,HORIZONTAL_ALIGNMENT_RIGHT)


func draw_talent() -> void:
	var accent: Color = COLORS[floori(focus / 5.0)]
	draw_rect(Rect2(82,566,1116,95), Color("102339"))
	draw_rect(Rect2(82,566,4,95),accent)
	var title: String = TreeData.NAMES[focus]
	if focus == 6 and not hard:
		title += "     ·     收集 6 道靈光，解鎖硬化後生效"
	if focus in [7,9] and not elastic:
		title += "     ·     找回小浪，解鎖彈性後生效"
	label(Vector2(111,602),770,title,21,accent,HORIZONTAL_ALIGNMENT_LEFT)
	label(Vector2(111,636),795,TreeData.DETAILS[focus],18,WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	var action := "習得   ·   %d 點" % tree.cost(focus)
	var enabled := false
	if tree.owned.has(TreeData.IDS[focus]):
		action = "已習得"
	elif not tree.ready_for(focus):
		var needs := PackedStringArray()
		for k in tree.parents(focus):
			needs.append(TreeData.NAMES[k])
		action = "先學 " + " 或 ".join(needs)
	elif tree.points() < tree.cost(focus):
		action = "需要 %d 點" % tree.cost(focus)
	else:
		enabled = true
	draw_rect(BUY,accent if enabled else Color("1b334a"))
	label(BUY.position + Vector2(0,34),BUY.size.x,action,19,Color("071421") if enabled else PALE)

