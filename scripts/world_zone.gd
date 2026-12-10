class_name WorldZone
extends RefCounted
## Defines the 14 interconnected biomes & wings of 幽光洞窟 (bounds, display name, fog & ambient tint).

static func get_zones() -> Array[Dictionary]:
	return [
		{
			"id": "star_dome",
			"name": "星 穹 觀 測 台",
			"rect": Rect2(14.0, 72.0, 49.0, 28.0),
			"fog": Color(0.145, 0.255, 0.405),
			"ambient": Color(0.28, 0.42, 0.60),
			"map_color": Color(0.46, 0.72, 0.98, 0.88),
		},
		{
			"id": "frost_tower",
			"name": "折 返 冰 晶 塔",
			"rect": Rect2(62.0, 58.0, 118.0, 42.0),
			"fog": Color(0.145, 0.295, 0.415),
			"ambient": Color(0.28, 0.46, 0.62),
			"map_color": Color(0.42, 0.86, 0.96, 0.88),
		},
		{
			"id": "amber_wells",
			"name": "琥 珀 砂 井",
			"rect": Rect2(-124.0, 28.0, 52.0, 68.0),
			"fog": Color(0.205, 0.155, 0.095),
			"ambient": Color(0.36, 0.28, 0.18),
			"map_color": Color(0.82, 0.58, 0.26, 0.86),
		},
		{
			"id": "prism",
			"name": "琉 璃 迷 宮",
			"rect": Rect2(-72.0, 30.0, 86.0, 70.0),
			"fog": Color(0.135, 0.235, 0.375),
			"ambient": Color(0.26, 0.39, 0.56),
			"map_color": Color(0.36, 0.66, 0.92, 0.86),
		},
		{
			"id": "spire",
			"name": "水 晶 尖 塔",
			"rect": Rect2(14.0, 34.0, 130.0, 38.0),
			"fog": Color(0.135, 0.265, 0.365),
			"ambient": Color(0.26, 0.42, 0.56),
			"map_color": Color(0.32, 0.78, 0.85, 0.85),
		},
		{
			"id": "rail_depths",
			"name": "浮 空 晶 軌 井",
			"rect": Rect2(140.0, -56.0, 66.0, 44.0),
			"fog": Color(0.085, 0.235, 0.335),
			"ambient": Color(0.20, 0.38, 0.50),
			"map_color": Color(0.20, 0.62, 0.78, 0.86),
		},
		{
			"id": "spore_shaft",
			"name": "巨 菇 豎 井",
			"rect": Rect2(156.0, -44.0, 88.0, 72.0),
			"fog": Color(0.195, 0.135, 0.325),
			"ambient": Color(0.32, 0.24, 0.48),
			"map_color": Color(0.68, 0.34, 0.78, 0.86),
		},
		{
			"id": "conduit",
			"name": "古 脈 樞 紐",
			"rect": Rect2(62.0, -10.0, 80.0, 14.0),
			"fog": Color(0.095, 0.205, 0.285),
			"ambient": Color(0.21, 0.35, 0.45),
			"map_color": Color(0.26, 0.64, 0.68, 0.86),
		},
		{
			"id": "fungal",
			"name": "菌 絲 深 谷",
			"rect": Rect2(60.0, 2.0, 96.0, 34.0),
			"fog": Color(0.175, 0.145, 0.305),
			"ambient": Color(0.30, 0.26, 0.46),
			"map_color": Color(0.55, 0.32, 0.72, 0.85),
		},
		{
			"id": "void_sanctum",
			"name": "虛 空 聖 堂",
			"rect": Rect2(58.0, -56.0, 82.0, 46.0),
			"fog": Color(0.048, 0.042, 0.115),
			"ambient": Color(0.105, 0.095, 0.215),
			"map_color": Color(0.30, 0.18, 0.52, 0.86),
		},
		{
			"id": "abyss",
			"name": "幽 暗 深 淵",
			"rect": Rect2(18.0, -28.0, 40.0, 22.0),
			"fog": Color(0.038, 0.055, 0.105),
			"ambient": Color(0.085, 0.115, 0.195),
			"map_color": Color(0.20, 0.18, 0.40, 0.85),
		},
		{
			"id": "ruins",
			"name": "斷 柱 水 廊",
			"rect": Rect2(-124.0, -26.0, 74.0, 54.0),
			"fog": Color(0.068, 0.215, 0.295),
			"ambient": Color(0.18, 0.35, 0.45),
			"map_color": Color(0.18, 0.52, 0.66, 0.86),
		},
		{
			"id": "grotto",
			"name": "沉 沒 水 窟",
			"rect": Rect2(-50.0, -26.0, 68.0, 32.0),
			"fog": Color(0.075, 0.225, 0.325),
			"ambient": Color(0.19, 0.36, 0.48),
			"map_color": Color(0.16, 0.45, 0.72, 0.85),
		},
		{
			"id": "crossroads",
			"name": "幽 光 入 口",
			"rect": Rect2(-50.0, 6.0, 110.0, 28.0),
			"fog": Color(0.115, 0.215, 0.305),
			"ambient": Color(0.24, 0.38, 0.50),
			"map_color": Color(0.24, 0.55, 0.65, 0.85),
		},
	]


static func zone_at(pos: Vector3) -> Dictionary:
	var p := Vector2(pos.x, pos.y)
	var zones := get_zones()
	for z in zones:
		if (z.rect as Rect2).has_point(p):
			return z
	return zones[zones.size() - 1]
