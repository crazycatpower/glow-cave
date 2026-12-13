extends RefCounted
## Order is also the purchase order used to validate saved builds.
const IDS := ["shoot","reel","swing","reach","vine","glide","roll","charge","leap","wind","ward","mend","sense","shelter","stars"]
const STATS := ["length_up", "pace_up", "life_up"]
const STAT_NAMES := ["觸手長度", "爬行速度", "生命上限"]
const STEP := [0.5, 0.4, 1.0]
const MAX_RANK := 2
const NAMES := ["抽芽","捲鬚","盪枝","長蔓","千絲","輕羽","奔流","凝勢","乘風","流星","水衣","甘露","聽泉","霧隱","星圖"]
const DETAILS := [
	"觸手伸出與收回的速度提高 35%。",
	"抓住岩面後，觸手收放繩長的速度提高 40%。",
	"懸盪時左右施力，加速效果提高 50%。",
	"各形態的基礎觸手長度增加 1.5 米。",
	"基礎觸手再延長 2 米，鬆手牽引力提高 30%。",
	"空中轉向加速度提高 50%，更容易修正落點。",
	"硬化後滾動速度提高 35%，反向煞車力加倍。",
	"彈性形態的空白鍵蓄力時間縮短 35%。",
	"爬行與空中移速提高 20%。非硬化且未掛繩時，按住 W 或 ↑ 緩降。",
	"彈射最高初速提高 20%，彈性滾動速度提高 30%。",
	"受傷後的無敵時間延長 0.5 秒，包含落入陷阱後。",
	"每拾取一道靈光，恢復 1 點生命。",
	"讀過的石碑能標出 72 米內的靈光，原為 44 米。",
	"受傷後的無敵時間再延長 0.5 秒。只剩 1 點生命時再加 1 秒。",
	"在地圖標出全部剩餘靈光，按 G 可切換追蹤目標。",
]
var owned: Array[String] = []
var earned := 1
var base: Dictionary = {}


func points() -> int:
	var balance := earned
	for id in owned:
		balance -= 1 if id in STATS else cost(IDS.find(id))
	return balance


func rank(slot: int) -> int:
	return owned.count(STATS[slot])


func upgrade(slot: int) -> bool:
	if slot < 0 or slot >= STATS.size() or rank(slot) >= MAX_RANK or points() < 1:
		return false
	owned.append(STATS[slot])
	return true


func cost(i: int) -> int:
	return 2 if i % 5 == 4 else 1


func parents(i: int) -> Array[int]:
	match i % 5:
		0: return []
		2: return [i - 2]
		3: return [i - 2, i - 1]
	return [i - 1]


func ready_for(i: int) -> bool:
	if i % 5 == 0:
		return true
	for p in parents(i):
		if owned.has(IDS[p]):
			return true
	return false


func learn(i: int) -> bool:
	if i < 0 or i >= IDS.size() or owned.has(IDS[i]) or not ready_for(i) or points() < cost(i):
		return false
	owned.append(IDS[i])
	return true


func restore(lights: int, saved: Variant) -> void:
	earned = 1 + floori(lights / 3.0)
	owned.clear()
	if saved is Array or saved is PackedStringArray:
		for id in saved:
			if id is String:
				if id in STATS:
					upgrade(STATS.find(id))
				else:
					learn(IDS.find(id))


func apply(player: Player, friends: int) -> void:
	var bonuses := {
		"shoot": {"tentacle_speed":1.35}, "reel":{"reel_speed":1.4},
		"swing":{"swing_accel":1.5}, "vine":{"tug_speed":1.3},
		"glide":{"air_accel":1.5}, "roll":{"hard_roll_speed":1.35,"hard_brake":2.0},
		"charge":{"charge_time":0.65}, "leap":{"crawl_speed":1.2,"air_speed":1.2},
		"wind":{"launch_max":1.2,"elastic_roll_speed":1.3},
	}
	for id: String in bonuses:
		for stat: String in bonuses[id]:
			if not base.has(stat):
				base[stat] = player.get(stat)
			player.set(stat, base[stat] * (bonuses[id][stat] if owned.has(id) else 1.0))
	player.tentacle_range = 6.0 + 1.5 * friends + (1.5 if owned.has("reach") else 0.0) + (2.0 if owned.has("vine") else 0.0)
	player.tentacle_range += STEP[0] * rank(0)
	player.crawl_speed += STEP[1] * rank(1)
	player.can_float = owned.has("leap")
	player.water_ward = owned.has("ward")
	player.mist_guard = owned.has("shelter")
