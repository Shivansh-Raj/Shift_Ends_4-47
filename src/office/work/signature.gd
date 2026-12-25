class_name Signature
extends RefCounted
## H3: your signature. You draw it ONCE (the signature pad, when you send your timesheet to print); it is kept in
## WorldState.signature as strokes (arrays of [x, y] in 0..1, rounded, capped). The company keeps using it: papers you
## never signed carry it (the overtime form, the closing page of your personnel summary, the Handover Notes in your
## drawer). If you never drew one, a plain default stands in. Pure data + a picture; no Node.

const MAX_POINTS := 600


## Clean strokes for the state: points rounded to 0.005, empty strokes dropped, at most MAX_POINTS points.
static func normalize(strokes: Array) -> Array:
	var out := []
	var n := 0
	for s: Variant in strokes:
		if not (s is Array):
			continue
		var line := []
		for pt: Variant in s:
			if n >= MAX_POINTS:
				break
			if pt is Array and (pt as Array).size() >= 2:
				line.append([snappedf(clampf(float(pt[0]), 0.0, 1.0), 0.005), snappedf(clampf(float(pt[1]), 0.0, 1.0), 0.005)])
			elif pt is Vector2:
				line.append([snappedf(clampf(pt.x, 0.0, 1.0), 0.005), snappedf(clampf(pt.y, 0.0, 1.0), 0.005)])
			n += 1
		if line.size() >= 2:
			out.append(line)
	return out


## A stand-in when nothing was drawn: a looping scrawl (always the same).
static func default_strokes() -> Array:
	var line := []
	for i in 60:
		var t := float(i) / 59.0
		line.append([0.08 + t * 0.8, 0.55 + sin(t * 18.0) * 0.18 * (1.0 - t * 0.5) - t * 0.1])
	return [line, [[0.18, 0.78], [0.86, 0.72]]]


static func current(ws: WorldState) -> Array:
	var s: Array = ws.d.get("signature", [])
	return s if not s.is_empty() else default_strokes()


## The signature as a picture (ink on transparent), w x h pixels.
static func texture(strokes: Array, w := 360, h := 110, ink := Color(0.12, 0.16, 0.42, 1.0)) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for s: Array in strokes:
		for i in range(1, s.size()):
			var a := Vector2(float(s[i - 1][0]) * (w - 1), float(s[i - 1][1]) * (h - 1))
			var b := Vector2(float(s[i][0]) * (w - 1), float(s[i][1]) * (h - 1))
			var steps := maxi(int(a.distance_to(b)), 1)
			for k in steps + 1:
				var pnt := a.lerp(b, float(k) / float(steps))
				for dx: int in [-1, 0, 1]:
					for dy: int in [-1, 0, 1]:
						var x: int = int(pnt.x) + dx
						var y: int = int(pnt.y) + dy
						if x >= 0 and y >= 0 and x < w and y < h:
							img.set_pixel(x, y, ink)
	return ImageTexture.create_from_image(img)
