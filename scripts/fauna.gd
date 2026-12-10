class_name Fauna
extends Node3D
## Places the cave's small animals (see Critter) from the map, region by region, so
## they follow the map when it is edited. Deterministic: the same map always gets
## the same animals.

## Region -> animals living there, each [kind, colour].
const RESIDENTS := {
	"crossroads": [[Critter.Kind.SNAIL, Color(0.4, 1.25, 1.1)], [Critter.Kind.MOTHS, Color(0.55, 0.9, 1.4)]],
	"grotto": [[Critter.Kind.FISH, Color(0.35, 1.3, 1.3)], [Critter.Kind.SNAIL, Color(0.35, 1.1, 1.3)]],
	"ruins": [[Critter.Kind.FISH, Color(0.45, 1.2, 1.0)], [Critter.Kind.MOTHS, Color(0.7, 1.2, 1.0)]],
	"amber_wells": [[Critter.Kind.MOTHS, Color(1.5, 0.95, 0.4)], [Critter.Kind.BEETLE, Color(1.4, 0.85, 0.3)]],
	"prism": [[Critter.Kind.BEETLE, Color(0.55, 1.2, 1.5)]],
	"spire": [[Critter.Kind.BEETLE, Color(0.6, 1.3, 1.5)], [Critter.Kind.MOTHS, Color(0.85, 1.2, 1.5)]],
	"frost_tower": [[Critter.Kind.BEETLE, Color(0.75, 1.3, 1.5)], [Critter.Kind.MOTHS, Color(0.9, 1.25, 1.5)]],
	"star_dome": [[Critter.Kind.DRIFTER, Color(0.6, 0.95, 1.6)], [Critter.Kind.MOTHS, Color(0.8, 1.0, 1.6)]],
	"conduit": [[Critter.Kind.BEETLE, Color(0.35, 1.3, 1.4)], [Critter.Kind.DRIFTER, Color(0.35, 1.2, 1.5)]],
	"rail_depths": [[Critter.Kind.BEETLE, Color(0.35, 1.3, 1.4)], [Critter.Kind.DRIFTER, Color(0.4, 1.2, 1.5)]],
	"fungal": [[Critter.Kind.SNAIL, Color(0.9, 0.5, 1.4)], [Critter.Kind.DRIFTER, Color(1.2, 0.55, 1.3)]],
	"spore_shaft": [[Critter.Kind.DRIFTER, Color(1.2, 0.55, 1.3)], [Critter.Kind.SNAIL, Color(0.9, 0.5, 1.4)]],
	"abyss": [[Critter.Kind.DRIFTER, Color(0.75, 0.4, 1.5)], [Critter.Kind.MOTHS, Color(0.6, 0.45, 1.3)]],
	"void_sanctum": [[Critter.Kind.DRIFTER, Color(1.0, 0.6, 1.6)]],
}
const CAP := {Critter.Kind.SNAIL: 26, Critter.Kind.BEETLE: 22, Critter.Kind.MOTHS: 18, Critter.Kind.FISH: 14, Critter.Kind.DRIFTER: 16}

var _lv: CaveLevel
var _rng := RandomNumberGenerator.new()
var _count := {}


func build(level: CaveLevel) -> void:
	_lv = level
	_rng.seed = 9090
	_floor_runs()
	_pools()
	_air_dwellers()


func _residents(p: Vector3, kind: int) -> Array:
	var out := []
	for res in RESIDENTS.get(String(WorldZone.zone_at(p).id), []):
		if res[0] == kind:
			out.append(res)
	return out


func _spawn(kind: int, col: Color, pos: Vector3, extent := Rect2()) -> void:
	if int(_count.get(kind, 0)) >= int(CAP[kind]):
		return
	_count[kind] = int(_count.get(kind, 0)) + 1
	var cr := Critter.new()
	cr.kind = kind
	cr.color = col
	cr.x_min = extent.position.x
	cr.x_max = extent.end.x
	cr.y_min = extent.position.y
	cr.y_max = extent.end.y
	cr.position = pos
	add_child(cr)


## Snails and beetles each keep to one stretch of floor three or more cells long.
func _floor_runs() -> void:
	for r in _lv._h:
		var c := 0
		while c < _lv._w:
			if not (_lv.is_air(c, r) and _lv.solid(c, r + 1)):
				c += 1
				continue
			var c0 := c
			while c < _lv._w and _lv.is_air(c, r) and _lv.solid(c, r + 1):
				c += 1
			if c - c0 < 3:
				continue
			var x0 := CaveLevel.X0 + c0 * CaveLevel.CELL
			var x1 := CaveLevel.X0 + c * CaveLevel.CELL
			var fy := CaveLevel.Y_TOP - (r + 1) * CaveLevel.CELL
			var mid := Vector3((x0 + x1) * 0.5, fy + 1.0, 0.0)
			for kind in [Critter.Kind.SNAIL, Critter.Kind.BEETLE]:
				for res in _residents(mid, kind):
					if _rng.randf() < (0.6 if kind == Critter.Kind.SNAIL else 0.4):
						var x := _rng.randf_range(x0 + 0.5, x1 - 0.5)
						_spawn(kind, res[1], Vector3(x, fy, -0.45), Rect2(x0, fy, x1 - x0, 0.0))


## Fish in every pool (tinted for the region where it has its own), more in wider pools.
func _pools() -> void:
	for r in _lv._h:
		for c in _lv._w:
			if _lv.ch(c, r) != "~" or _lv.ch(c - 1, r) == "~" or _lv.ch(c, r - 1) == "~":
				continue  # only the top-left cell of each pool
			var c1 := c
			while _lv.ch(c1 + 1, r) == "~":
				c1 += 1
			var r1 := r
			while _lv.ch(c, r1 + 1) == "~":
				r1 += 1
			var x0 := CaveLevel.X0 + c * CaveLevel.CELL
			var x1 := CaveLevel.X0 + (c1 + 1) * CaveLevel.CELL
			var y_top := CaveLevel.Y_TOP - r * CaveLevel.CELL - 0.3
			var y_bot := CaveLevel.Y_TOP - (r1 + 1) * CaveLevel.CELL
			var mid := Vector3((x0 + x1) * 0.5, (y_top + y_bot) * 0.5, 0.0)
			var fish := _residents(mid, Critter.Kind.FISH)
			var col: Color = fish[0][1] if not fish.is_empty() else Color(0.4, 1.2, 1.3)
			_spawn(Critter.Kind.FISH, col, mid, Rect2(x0, y_bot, x1 - x0, y_top - y_bot))


## Moth swarms and drifters hang in open air with room around them.
func _air_dwellers() -> void:
	for r in _lv._h:
		for c in _lv._w:
			if not (_lv.is_air(c, r) and _lv.is_air(c, r - 1) and _lv.is_air(c - 1, r) and _lv.is_air(c + 1, r)):
				continue
			var p := _lv.cell_center(c, r)
			for res in _residents(p, Critter.Kind.MOTHS):
				if _rng.randf() < 0.012:
					_spawn(Critter.Kind.MOTHS, res[1], p + Vector3(0.0, 0.0, -0.6))
			for res in _residents(p, Critter.Kind.DRIFTER):
				if _rng.randf() < 0.01 and _lv.is_air(c, r - 2):
					_spawn(Critter.Kind.DRIFTER, res[1], p + Vector3(0.0, 0.5, -1.4))
