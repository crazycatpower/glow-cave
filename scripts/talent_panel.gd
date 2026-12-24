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
	PageBack.put_behind(self, "crossroads", 0.26)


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
	PageBack.glow(self,p,r * 0.30,c,strength * 0.5)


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
				line.append(p + Vector2(path[n],path[n+1]) * 0.82)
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


## A pane of still water: a dark, faintly tinted sheet with round corners.
func plate(box: Rect2, tint: Color, fill: float, edge: float, corner := 16) -> void:
	var pane := StyleBoxFlat.new()
	pane.bg_color = Color("071826").lerp(tint,fill)
	pane.bg_color.a = 0.86
	pane.border_color = Color(tint,edge)
	pane.set_border_width_all(1)
	pane.set_corner_radius_all(corner)
	pane.anti_aliasing_size = 1.2
	draw_style_box(pane,box)


## Where the chosen talent is written: a dark pool under a thread of light.
func bed(tint: Color) -> void:
	PageBack.ink(self,Vector2(640,616),Vector2(760,84),0.80)
	for side: float in [-1.0,1.0]:
		draw_polyline_colors(PackedVector2Array([Vector2(640 + side * 14,568),Vector2(640 + side * 540,568)]),PackedColorArray([Color(tint,0.75),Color(tint,0.0)]),1.5,true)
	OrbPips.petal(self,Vector2(640,574),Vector2.UP,12,3.6,Color(tint,0.35),tint,1.2)


func draw_stats() -> void:
	for slot in 3:
		var box := stat_rect(slot)
		var color: Color = COLORS[slot]
		PageBack.ink(self,box.get_center(),Vector2(box.size.x * 0.68,52),0.55)
		if stat == slot:
			glow(box.get_center(),120,color,0.16)
		draw_line(box.position + Vector2(12,58),box.position + Vector2(200,58),Color(color,0.95 if stat == slot else 0.22),2.0 if stat == slot else 1.0,true)
		label(box.position + Vector2(12,23),185,"%d   %s" % [slot + 1,TreeData.STAT_NAMES[slot]],16,color,HORIZONTAL_ALIGNMENT_LEFT)
		label(box.position + Vector2(12,47),185,value(slot),19,WHITE,HORIZONTAL_ALIGNMENT_LEFT)
		for i in TreeData.MAX_RANK:
			draw_circle(box.position + Vector2(173 + i * 16,20),4.5,color,i < tree.rank(slot),-1 if i < tree.rank(slot) else 1.2,true)


func draw_upgrade() -> void:
	var accent: Color = COLORS[stat]
	var level := tree.rank(stat)
	var full := level == TreeData.MAX_RANK
	var text := value(stat) if full else value(stat) + "   →   " + value(stat,1)
	bed(accent)
	label(Vector2(111,621),790,"%s    %d / %d        %s" % [TreeData.STAT_NAMES[stat],level,TreeData.MAX_RANK,text],21,accent,HORIZONTAL_ALIGNMENT_LEFT)
	var enabled := not full and tree.points() > 0
	plate(BUY,accent,0.78 if enabled else 0.06,0.9 if enabled else 0.22,12)
	label(BUY.position + Vector2(0,34),BUY.size.x,"✓" if full else "★ 1",19,Color("071421") if enabled else PALE)


func _draw() -> void:
	label(Vector2(87,61),380,"泉 脈 天 賦",32,WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	draw_stats()
	Glyphs.draw(self,"star",Vector2(1010,38),13,GOLD,clock)
	label(Vector2(1030,46),60,str(tree.points()),24,GOLD,HORIZONTAL_ALIGNMENT_LEFT)
	if lights < 36:  # lights gathered toward the next point
		for i in 3:
			draw_circle(Vector2(1090 + i * 22,38),6,GOLD if i < lights % 3 else Color(GOLD,0.4),i < lights % 3,-1 if i < lights % 3 else 1.4,true)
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
	PageBack.slime(self,ROOT + Vector2(0,sin(clock * 2.0) * 2.0),27.0,0.0 if fmod(clock,4.1) < 0.12 else 1.0,0.3)
	for i in TreeData.IDS.size():
		var p := spot(i)
		var c: Color = COLORS[floori(i / 5.0)]
		var learned := tree.owned.has(TreeData.IDS[i])
		var tint := c if tree.ready_for(i) else c.darkened(0.45)
		var r := 24.0 if i % 5 == 4 else 17.0
		if learned or (stat < 0 and i == focus):
			glow(p,62 + sin(clock * 3) * 4,c,0.66)
		var bloom := 1.0 if learned else 0.0
		for ring in 2:  # a bud until it is learned, then a flower
			for k in 8:
				var dir := Vector2.from_angle(TAU * (k + 0.5 * ring) / 8.0 + 0.04 * sin(clock + i))
				OrbPips.petal(self,p + dir * r * 0.72,dir,r * lerpf(0.42,1.0 - 0.2 * ring,bloom),r * 0.30,Color(tint,lerpf(0.10,0.40,bloom)),Color(tint,lerpf(0.55,0.95,bloom) * (1.0 - 0.4 * ring)),1.2)
		draw_circle(p,r * 0.86,c if learned else Color("06151f"),true,-1.0,true)
		draw_arc(p,r * 0.86,0,TAU,48,tint,1.6,true)
		rune(p,i,Color("0a2031") if learned else tint)
		if stat < 0 and i == focus:
			draw_arc(p,r * 1.5 + 2 + sin(clock * 3.0) + flash * 12,0,TAU,64,Color(WHITE,0.85),1.6,true)
		label(p + Vector2(-48,60 if i % 5 == 4 else 46),96,TreeData.NAMES[i],18,WHITE if (stat < 0 and i == focus) or learned else PALE)
	if stat >= 0:
		draw_upgrade()
	else:
		draw_talent()
	KeyPrompts.draw_keys(self,Vector2(330,686),["1","2","3","=  ","left","up","down","right",">","Enter"],0.85,2.0)
	KeyPrompts.draw_keys(self,Vector2(1080,686),["R","R"] if confirming else ["R"],0.5 + 0.5 * sin(clock * 6.0) if confirming else 0.85,2.0)
	var again := Vector2(1130,686)
	draw_arc(again,9,-0.4,4.6,24,GOLD,2.0,true)
	draw_colored_polygon(PackedVector2Array([again + Vector2(4,-10),again + Vector2(14,-8),again + Vector2(8,1)]),GOLD)


func draw_talent() -> void:
	var accent: Color = COLORS[floori(focus / 5.0)]
	bed(accent)
	var title: String = TreeData.NAMES[focus]
	if focus == 6 and not hard:
		KeyPrompts.draw_keys(self,Vector2(850,614),["@lock","@orb","=6"],1.0,clock)
	if focus in [7,9] and not elastic:
		KeyPrompts.draw_keys(self,Vector2(850,614),["@lock","@firefly#63ebff"],1.0,clock)
	label(Vector2(111,602),770,title,21,accent,HORIZONTAL_ALIGNMENT_LEFT)
	label(Vector2(111,636),795,TreeData.DETAILS[focus],18,WHITE,HORIZONTAL_ALIGNMENT_LEFT)
	var action := "★ %d" % tree.cost(focus)
	var enabled := false
	if tree.owned.has(TreeData.IDS[focus]):
		action = "✓"
	elif not tree.ready_for(focus):
		var needs := PackedStringArray()
		for k in tree.parents(focus):
			needs.append(TreeData.NAMES[k])
		action = "← " + " / ".join(needs)
	elif tree.points() < tree.cost(focus):
		action = "★ %d" % tree.cost(focus)
	else:
		enabled = true
	plate(BUY,accent,0.78 if enabled else 0.06,0.9 if enabled else 0.22,12)
	label(BUY.position + Vector2(0,34),BUY.size.x,action,19,Color("071421") if enabled else PALE)

