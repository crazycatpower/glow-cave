class_name StageDefs
extends RefCounted
## The eight stages of the stage mode, in order.
##
## Each stage is its own ASCII map (levels/stage_N.txt, same legend as the big cave
## plus T chest, Z boss, G arena gate, S shortcut seal, X exit portal). Its far end
## holds a treasure chest or a boss; taking it opens the seal S, a shortcut back to
## the exit portal X next to the start.
##
## "zones" theme parts of the map with the big cave's biomes (fog, plants, animals):
## [zone id, Rect2i(col, row, cols, rows)], first match wins, the last one covers
## everything else.

const STAGES := [
	{
		"id": "s1", "num": "第 一 關", "title": "苔 光 小 徑",
		"sub": "爬行、觸手、三種形態：洞窟的第一課",
		"map": "res://levels/stage_1.txt", "goal": "chest",
		"zones": [["grotto", Rect2i(0, 30, 200, 60)], ["crossroads", Rect2i(0, 0, 200, 200)]],
	},
	{
		"id": "s2", "num": "第 二 關", "title": "沉 沒 水 廊",
		"sub": "滑溜的晶柱之間，只能彈跳前進",
		"map": "res://levels/stage_2.txt", "goal": "chest",
		"zones": [["ruins", Rect2i(46, 0, 200, 200)], ["grotto", Rect2i(0, 0, 200, 200)]],
	},
	{
		"id": "s3", "num": "第 三 關", "title": "琉 璃 迷 宮",
		"sub": "易碎的晶橋，堅硬的晶門",
		"map": "res://levels/stage_3.txt", "goal": "chest",
		"zones": [["amber_wells", Rect2i(0, 26, 200, 200)], ["prism", Rect2i(0, 0, 200, 200)]],
	},
	{
		"id": "s4", "num": "第 四 關", "title": "折 返 冰 晶 塔",
		"sub": "登上塔頂，晶殼巨蟲守著火種",
		"map": "res://levels/stage_4.txt", "goal": "boss", "boss": "husk",
		"zones": [["star_dome", Rect2i(0, 0, 200, 14)], ["frost_tower", Rect2i(0, 0, 200, 200)]],
	},
	{
		"id": "s5", "num": "第 五 關", "title": "孢 子 長 廊",
		"sub": "巨菇托起旅人，紅棘守著舊傷",
		"map": "res://levels/stage_5.txt", "goal": "chest",
		"zones": [["fungal", Rect2i(0, 0, 200, 200)]],
	},
	{
		"id": "s6", "num": "第 六 關", "title": "巨 菇 豎 井",
		"sub": "沉入地底暗河，再乘晶軌歸來",
		"map": "res://levels/stage_6.txt", "goal": "chest",
		"zones": [["rail_depths", Rect2i(0, 34, 200, 200)], ["spore_shaft", Rect2i(0, 0, 200, 200)]],
	},
	{
		"id": "s7", "num": "第 七 關", "title": "幽 暗 深 淵",
		"sub": "懷抱微光，溶開吞沒前路的濁影",
		"map": "res://levels/stage_7.txt", "goal": "chest",
		"zones": [["conduit", Rect2i(0, 0, 34, 200)], ["abyss", Rect2i(0, 0, 200, 200)]],
	},
	{
		"id": "s8", "num": "第 八 關", "title": "虛 空 聖 堂",
		"sub": "影母盤踞在地脈之心前",
		"map": "res://levels/stage_8.txt", "goal": "boss", "boss": "mother",
		"zones": [["void_sanctum", Rect2i(0, 0, 200, 200)]],
	},
]


static func count() -> int:
	return STAGES.size()


static func get_stage(i: int) -> Dictionary:
	return STAGES[clampi(i, 0, STAGES.size() - 1)]


## The stage's zones as WorldZone dictionaries with world-space rects.
static func world_zones(i: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for z in get_stage(i).zones:
		var base: Dictionary = WorldZone.base(String(z[0])).duplicate()
		var rc: Rect2i = z[1]
		# Map cells to world: x = X0 + col * 2, y = Y_TOP - row * 2 (rows grow downward).
		var x0 := CaveLevel.X0 + rc.position.x * CaveLevel.CELL
		var y1 := CaveLevel.Y_TOP - rc.position.y * CaveLevel.CELL
		base["rect"] = Rect2(x0, y1 - rc.size.y * CaveLevel.CELL, rc.size.x * CaveLevel.CELL, rc.size.y * CaveLevel.CELL)
		out.append(base)
	return out
