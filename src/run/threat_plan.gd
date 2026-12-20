class_name ThreatPlan
extends RefCounted
## Per-chunk threat plan: how dense and how evenly spread a chunk's threats are (feeds the Director in M4 and the
## chaos check). Computed from what the chunk builder actually placed, so it cannot drift from the geometry.

## Returns {count, weight, per100, classes, longest_empty_m, first_m, last_m}
static func of(b: ChunkBuilder) -> Dictionary:
	var zs: Array[float] = []
	var classes := {}
	var weight := 0.0
	var spans: Array = []         # [start, end] metres from the chunk entry
	for t in b.threats:
		var z := -float(t.z)
		zs.append(z)
		classes[t.kind] = true
		weight += float(t.w)
		spans.append([z, z + float(t.get("span", 0.0))])
	zs.sort()
	spans.sort_custom(func(a, c): return a[0] < c[0])
	var longest := 0.0
	var prev := 0.0                # end of the covered area so far
	for s in spans:
		longest = maxf(longest, s[0] - prev)
		prev = maxf(prev, s[1])
	longest = maxf(longest, b.length - prev)
	return {
		"count": zs.size(), "weight": weight, "per100": weight * 100.0 / b.length, "classes": classes.keys(),
		"longest_empty_m": longest, "first_m": zs[0] if zs.size() > 0 else b.length, "last_m": (b.length - zs[-1]) if zs.size() > 0 else b.length,
	}
