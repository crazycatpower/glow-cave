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
##
## Optional, all in map cells:
## "prompts"  key caps shown where they are needed (see KeyPrompts)
## "trails"   faint motes of light leading on where the way isn't obvious
## "light_time" membranes need a slime carrying light, and light lasts this many seconds
## "way_home" the stream of light from the treasure back to the exit portal

const STAGES := [
	{
		"id": "s1", "num": "第 一 關", "title": "苔 光 小 徑",
		"sub": "爬行、觸手、三種形態：洞窟的第一課",
		"map": "res://levels/stage_1.txt", "goal": "chest",
		"zones": [["grotto", Rect2i(0, 30, 200, 60)], ["crossroads", Rect2i(0, 0, 200, 200)]],
		"prompts": [
			[Rect2i(8, 19, 12, 5), Vector2(16.8, 22.2), ["right"]],
			[Rect2i(22, 16, 6, 8), Vector2(25.6, 18.6), ["up"]],
			[Rect2i(22, 11, 6, 5), Vector2(24.0, 13.3), ["left"]],
			[Rect2i(23, 5, 9, 4), Vector2(33.6, 9.6), ["*Shift", "up"]],
			[Rect2i(45, 15, 13, 6), Vector2(54.0, 17.0), ["J"]],
			[Rect2i(60, 15, 11, 5), Vector2(64.2, 16.2), ["2", ">", "*Space", "up", "right", ">", "1"]],
			[Rect2i(66, 22, 11, 7), Vector2(72.6, 23.6), ["3", ">", "left"]],
			[Rect2i(43, 37, 5, 6), Vector2(45.6, 38.4), ["*Shift", "up"]],
			[Rect2i(33, 37, 5, 4), Vector2(34.9, 38.9), ["J"]],
		],
		"trails": [
			[Vector2i(10, 14), Vector2i(10, 10), Vector2i(12, 7), Vector2i(18, 6)],
			[Vector2i(44, 8), Vector2i(46, 10), Vector2i(47, 15), Vector2i(49, 18)],
			[Vector2i(74, 15), Vector2i(75, 18), Vector2i(75, 24)],
			[Vector2i(53, 28), Vector2i(51, 33), Vector2i(48, 39), Vector2i(45, 40)],
		],
		"way_home": [Vector2i(12, 38), Vector2i(8, 38), Vector2i(5, 37), Vector2i(5, 30), Vector2i(5, 23),
			Vector2i(7, 22), Vector2i(10, 22)],
	},
	{
		"id": "s2", "num": "第 二 關", "title": "沉 沒 水 廊",
		"sub": "滑溜的晶柱之間，只能彈跳前進",
		"map": "res://levels/stage_2.txt", "goal": "chest",
		"zones": [["ruins", Rect2i(46, 0, 200, 200)], ["grotto", Rect2i(0, 0, 200, 200)]],
		"prompts": [
			[Rect2i(18, 9, 6, 5), Vector2(21.5, 10.6), ["2", ">", "*Space", "up", "right"]],
		],
		"trails": [
			[Vector2i(49, 10), Vector2i(53, 12), Vector2i(53, 16), Vector2i(52, 19)],
			[Vector2i(75, 22), Vector2i(78, 25), Vector2i(78, 30), Vector2i(78, 33)],
		],
		"way_home": [Vector2i(11, 35), Vector2i(8, 35), Vector2i(5, 34), Vector2i(5, 27), Vector2i(5, 20), Vector2i(5, 13), Vector2i(8, 12), Vector2i(10, 12)],
	},
	{
		"id": "s3", "num": "第 三 關", "title": "琉 璃 迷 宮",
		"sub": "易碎的晶橋，堅硬的晶門",
		"map": "res://levels/stage_3.txt", "goal": "chest",
		"zones": [["amber_wells", Rect2i(0, 26, 200, 200)], ["prism", Rect2i(0, 0, 200, 200)]],
		"prompts": [
			[Rect2i(18, 8, 6, 5), Vector2(21.0, 10.4), ["2", ">", "right"]],
			[Rect2i(47, 10, 7, 3), Vector2(50.5, 10.2), ["3", ">", "right"]],
		],
		"trails": [
			[Vector2i(58, 14), Vector2i(58, 18), Vector2i(58, 22), Vector2i(60, 25)],
			[Vector2i(14, 34), Vector2i(14, 37), Vector2i(16, 39)],
		],
		"way_home": [Vector2i(8, 42), Vector2i(6, 42), Vector2i(5, 40), Vector2i(5, 32), Vector2i(5, 24), Vector2i(5, 16), Vector2i(5, 12), Vector2i(8, 11), Vector2i(10, 11)],
	},
	{
		"id": "s4", "num": "第 四 關", "title": "折 返 冰 晶 塔",
		"sub": "登上塔頂，晶殼巨蟲守著火種",
		"map": "res://levels/stage_4.txt", "goal": "boss", "boss": "husk",
		"zones": [["star_dome", Rect2i(0, 0, 200, 14)], ["frost_tower", Rect2i(0, 0, 200, 200)]],
		"prompts": [
			[Rect2i(39, 69, 10, 5), Vector2(42.6, 71.0), ["2", ">", "*Space", "up"]],
			[Rect2i(36, 54, 6, 5), Vector2(38.8, 56.6), ["*Shift", "up", "left"]],
		],
		"trails": [
			[Vector2i(12, 57), Vector2i(10, 52), Vector2i(10, 46), Vector2i(14, 42)],
			[Vector2i(47, 36), Vector2i(47, 30), Vector2i(47, 22), Vector2i(47, 16)],
		],
		"way_home": [Vector2i(18, 13), Vector2i(10, 13), Vector2i(5, 15), Vector2i(5, 30), Vector2i(5, 45), Vector2i(5, 60), Vector2i(5, 71), Vector2i(8, 72), Vector2i(10, 72)],
	},
	{
		"id": "s5", "num": "第 五 關", "title": "孢 子 長 廊",
		"sub": "巨菇托起旅人，紅棘守著舊傷",
		"map": "res://levels/stage_5.txt", "goal": "chest",
		"zones": [["fungal", Rect2i(0, 0, 200, 200)]],
		"prompts": [
			[Rect2i(16, 14, 6, 5), Vector2(19.5, 15.8), ["@drum", "right"]],
			[Rect2i(73, 34, 11, 5), Vector2(76.5, 36.0), ["*Shift", "up"]],
			[Rect2i(34, 34, 4, 5), Vector2(35.6, 35.6), ["J"]],
		],
		"trails": [
			[Vector2i(58, 12), Vector2i(67, 15), Vector2i(75, 22), Vector2i(81, 30), Vector2i(80, 36)],
		],
		"way_home": [Vector2i(11, 36), Vector2i(8, 36), Vector2i(5, 35), Vector2i(5, 28), Vector2i(5, 20), Vector2i(5, 17), Vector2i(8, 17), Vector2i(10, 17)],
	},
	{
		"id": "s6", "num": "第 六 關", "title": "巨 菇 豎 井",
		"sub": "沉入地底暗河，再乘晶軌歸來",
		"map": "res://levels/stage_6.txt", "goal": "chest",
		"zones": [["rail_depths", Rect2i(0, 34, 200, 200)], ["spore_shaft", Rect2i(0, 0, 200, 200)]],
		"prompts": [
			[Rect2i(18, 6, 6, 5), Vector2(21.5, 7.8), ["2", ">", "*Space", "right"]],
			[Rect2i(49, 51, 8, 6), Vector2(51.8, 53.0), ["3", ">", "left"]],
		],
		"trails": [
			[Vector2i(24, 36), Vector2i(34, 39), Vector2i(46, 39), Vector2i(55, 39)],
			[Vector2i(59, 44), Vector2i(59, 48), Vector2i(57, 53)],
			[Vector2i(20, 54), Vector2i(14, 55), Vector2i(10, 53), Vector2i(10, 45), Vector2i(10, 36)],
		],
		"way_home": [Vector2i(15, 31), Vector2i(9, 30), Vector2i(5, 30), Vector2i(5, 22), Vector2i(5, 14), Vector2i(5, 10), Vector2i(8, 9), Vector2i(10, 9)],
	},
	{
		"id": "s7", "num": "第 七 關", "title": "幽 暗 深 淵",
		"sub": "懷抱微光，溶開吞沒前路的濁影",
		"map": "res://levels/stage_7.txt", "goal": "chest", "light_time": 18.0,
		"zones": [["conduit", Rect2i(0, 0, 34, 200)], ["abyss", Rect2i(0, 0, 200, 200)]],
		"prompts": [
			[Rect2i(16, 11, 5, 5), Vector2(19.5, 13.0), ["J"]],
			[Rect2i(21, 11, 4, 5), Vector2(22.8, 12.6), ["@orb", ">", "J"]],
			[Rect2i(29, 13, 5, 5), Vector2(31.4, 14.8), ["*Shift", "up", "right"]],
		],
		"trails": [
			[Vector2i(69, 12), Vector2i(72, 12), Vector2i(73, 18), Vector2i(73, 28), Vector2i(72, 35)],
		],
		"way_home": [Vector2i(10, 40), Vector2i(8, 40), Vector2i(5, 39), Vector2i(5, 30), Vector2i(5, 22), Vector2i(5, 15), Vector2i(8, 14), Vector2i(10, 14)],
	},
	{
		"id": "s8", "num": "第 八 關", "title": "虛 空 聖 堂",
		"sub": "影母盤踞在地脈之心前",
		"map": "res://levels/stage_8.txt", "goal": "boss", "boss": "mother",
		"zones": [["void_sanctum", Rect2i(0, 0, 200, 200)]],
		"prompts": [
			[Rect2i(16, 11, 7, 5), Vector2(20.6, 12.6), ["2", ">", "*Space", "up", "right"]],
		],
		"trails": [
			[Vector2i(78, 8), Vector2i(80, 14), Vector2i(80, 24), Vector2i(79, 30)],
			[Vector2i(60, 32), Vector2i(56, 34), Vector2i(54, 38)],
		],
		"way_home": [Vector2i(23, 40), Vector2i(14, 40), Vector2i(8, 40), Vector2i(5, 38), Vector2i(5, 28), Vector2i(5, 18), Vector2i(5, 14), Vector2i(8, 14), Vector2i(10, 14)],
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


## False for a stage that is still only planned: its map file isn't there yet.
static func has_map(i: int) -> bool:
	return i >= 0 and i < STAGES.size() and FileAccess.file_exists(String(STAGES[i].map))

