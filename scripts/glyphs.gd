class_name Glyphs
extends RefCounted
## The game's picture words: small line drawings shared by the signs, the stone tablets,
## the map and the story pages. Every glyph fits a circle of radius `r` around `at`.

const INK := Color("9ff6ff")
const ABILITY := {"elastic": "launch", "ceiling": "ceiling", "assimilate": "absorb", "hard": "stone"}


static func draw(on: CanvasItem, id: String, at: Vector2, r: float, col: Color, t := 0.0) -> void:
	var w := maxf(1.4, r * 0.13)
	var line := func(pts: Array, closed := false) -> void:
		var out := PackedVector2Array()
		for p: Vector2 in pts:
			out.append(at + p * r)
		if closed:
			out.append(out[0])
		on.draw_polyline(out, col, w, true)
	var fill := func(pts: Array, alpha := 1.0) -> void:
		var out := PackedVector2Array()
		for p: Vector2 in pts:
			out.append(at + p * r)
		on.draw_colored_polygon(out, Color(col, col.a * alpha))
	var dot := func(p: Vector2, k: float) -> void:
		on.draw_circle(at + p * r, k * r, col, true, -1.0, true)
	match id:
		"firefly":
			for i in 4:
				on.draw_circle(at, r * (0.95 - i * 0.16), Color(col, col.a * 0.1))
			var flap := 0.1 * sin(t * 9.0)
			for side: float in [-1.0, 1.0]:  # two rounded wings over a glowing drop
				var wing := []
				for k in 13:
					var a := TAU * k / 12.0
					wing.append(Vector2(side * 0.46, -0.42 + flap) + Vector2(cos(a) * 0.42, sin(a) * 0.2).rotated(-side * 0.6))
				fill.call(wing.slice(0, 12), 0.35)
				line.call(wing)
			dot.call(Vector2(0, 0.1), 0.3)
			dot.call(Vector2(0, 0.42), 0.18)
		"orb":
			for i in 3:
				on.draw_circle(at, r * (0.95 - i * 0.18), Color(col, col.a * 0.09))
			OrbPips.lotus(on, at + Vector2(0.0, r * 0.12), 1.0, r * 0.66, col, true)
		"heart":  # the Leyline Heart: a four-pointed star crystal
			fill.call([Vector2(0, -1), Vector2(0.24, -0.24), Vector2(1, 0), Vector2(0.24, 0.24), Vector2(0, 1), Vector2(-0.24, 0.24), Vector2(-1, 0), Vector2(-0.24, -0.24)], 0.85)
			on.draw_arc(at, r * 0.62, 0.0, TAU, 32, Color(col, col.a * 0.5), w * 0.7, true)
		"life", "drop":
			var pts := []
			for k in 21:
				var a := TAU * k / 20.0
				var y := -cos(a)
				var wide := 1.0 if y > -0.1 else lerpf(1.0, 0.16, clampf((-y - 0.1) / 0.9, 0.0, 1.0))
				pts.append(Vector2(sin(a) * 0.66 * wide, y * (0.95 if y < 0.0 else 0.72)))
			if id == "life":
				pts.pop_back()
				fill.call(pts, 0.8)
			else:
				line.call(pts)
				dot.call(Vector2(-0.2, 0.18), 0.09)
				dot.call(Vector2(0.2, 0.18), 0.09)
		"wave":
			for y: float in [-0.35, 0.1, 0.55]:
				var pts := []
				for k in 13:
					var x := lerpf(-0.9, 0.9, k / 12.0)
					pts.append(Vector2(x, y + sin(x * 6.0 + t * 2.0 + y * 4.0) * 0.13))
				line.call(pts)
		"boat":
			line.call([Vector2(-0.95, 0.1), Vector2(-0.6, 0.6), Vector2(0.6, 0.6), Vector2(0.95, 0.1)], true)
			line.call([Vector2(0, 0.1), Vector2(0, -0.9), Vector2(0.62, -0.15), Vector2(0, -0.15)])
		"bell":
			line.call([Vector2(-0.8, 0.5), Vector2(-0.55, 0.25), Vector2(-0.45, -0.45), Vector2(0, -0.8), Vector2(0.45, -0.45), Vector2(0.55, 0.25), Vector2(0.8, 0.5)], true)
			dot.call(Vector2(0.14 * sin(t * 4.0), 0.75), 0.16)
		"drum":  # the giant mushroom that throws you up
			line.call([Vector2(-0.95, 0.05), Vector2(-0.7, -0.55), Vector2(0, -0.8), Vector2(0.7, -0.55), Vector2(0.95, 0.05)], true)
			line.call([Vector2(-0.2, 0.05), Vector2(-0.28, 0.85), Vector2(0.28, 0.85), Vector2(0.2, 0.05)])
		"lamp":
			line.call([Vector2(0, -1), Vector2(0, -0.6)])
			line.call([Vector2(-0.4, -0.6), Vector2(0.4, -0.6), Vector2(0.55, 0.5), Vector2(-0.55, 0.5)], true)
			dot.call(Vector2(0, 0.02), 0.22 + 0.03 * sin(t * 5.0))
		"seed":
			on.draw_arc(at + Vector2(0, 0.45) * r, r * 0.3, 0.0, TAU, 20, col, w, true)
			line.call([Vector2(0, 0.15), Vector2(0, -0.5)])
			line.call([Vector2(0, -0.15), Vector2(0.55, -0.6), Vector2(0.1, -0.7), Vector2(0, -0.3)])
			line.call([Vector2(0, -0.35), Vector2(-0.5, -0.75)])
		"gate":
			line.call([Vector2(-0.8, 0.9), Vector2(-0.8, -0.8), Vector2(0.8, -0.8), Vector2(0.8, 0.9)])
			for x: float in [-0.35, 0.0, 0.35]:
				line.call([Vector2(x, -0.8), Vector2(x, -0.05)])
		"grip":  # the tentacle
			var pts := []
			for k in 11:
				var u := k / 10.0
				pts.append(Vector2(-0.6 + u * 1.1, 0.55 - u * 1.1 + sin(u * 6.0 + t * 2.0) * 0.12))
			line.call(pts)
			on.draw_arc(at + Vector2(-0.66, 0.62) * r, r * 0.27, 0.0, TAU, 20, col, w, true)
			on.draw_arc(at + Vector2(0.66, -0.64) * r, r * 0.22, 0.0, TAU, 20, col, w, true)
		"launch":
			var pts := []
			for k in 11:
				var u := k / 10.0
				pts.append(Vector2(-0.6 + u * 1.3, 0.45 - sin(u * 2.3) * 1.15))
			line.call(pts)
			line.call([Vector2(0.38, -0.62), Vector2(0.74, -0.38), Vector2(0.82, -0.8)])
			fill.call([Vector2(-1.0, 0.8), Vector2(-0.85, 0.42), Vector2(-0.3, 0.42), Vector2(-0.15, 0.8)])
		"ceiling":
			line.call([Vector2(-1, -0.75), Vector2(1, -0.75)])
			fill.call([Vector2(-0.45, -0.68), Vector2(-0.38, -0.05), Vector2(0, 0.12), Vector2(0.38, -0.05), Vector2(0.45, -0.68)])
			line.call([Vector2(-0.6, 0.6), Vector2(0.6, 0.6)])
			line.call([Vector2(0.3, 0.32), Vector2(0.62, 0.6), Vector2(0.3, 0.88)])
		"absorb":
			dot.call(Vector2.ZERO, 0.32)
			for k in 4:
				var a := TAU * k / 4.0 + PI * 0.25
				var d := Vector2.from_angle(a)
				var n := d.orthogonal()
				var pull := 0.08 * sin(t * 4.0)
				line.call([d * (0.98 - pull), d * (0.55 - pull)])
				line.call([d * (0.72 - pull) + n * 0.16, d * (0.52 - pull), d * (0.72 - pull) - n * 0.16])
		"stone":
			line.call([Vector2(-0.4, -0.8), Vector2(0.45, -0.75), Vector2(0.9, -0.05), Vector2(0.5, 0.75), Vector2(-0.45, 0.8), Vector2(-0.9, 0.05)], true)
			line.call([Vector2(-0.4, -0.8), Vector2(-0.1, -0.15), Vector2(0.9, -0.05)])
			line.call([Vector2(-0.1, -0.15), Vector2(-0.45, 0.8)])
		"lock":
			line.call([Vector2(-0.6, -0.05), Vector2(0.6, -0.05), Vector2(0.6, 0.8), Vector2(-0.6, 0.8)], true)
			on.draw_arc(at + Vector2(0, -0.1) * r, r * 0.38, PI, TAU, 16, col, w, true)
			dot.call(Vector2(0, 0.35), 0.12)
		"ring":
			on.draw_arc(at, r * 0.7, 0.0, TAU, 32, col, w * 1.6, true)
		"star":
			var pts := []
			for k in 10:
				pts.append(Vector2.from_angle(-PI * 0.5 + TAU * k / 10.0) * (0.95 if k % 2 == 0 else 0.42))
			fill.call(pts)
		"map":
			line.call([Vector2(-0.9, -0.55), Vector2(-0.3, -0.75), Vector2(0.3, -0.55), Vector2(0.9, -0.75), Vector2(0.9, 0.55), Vector2(0.3, 0.75), Vector2(-0.3, 0.55), Vector2(-0.9, 0.75)], true)
			line.call([Vector2(-0.3, -0.75), Vector2(-0.3, 0.55)])
			line.call([Vector2(0.3, -0.55), Vector2(0.3, 0.75)])
