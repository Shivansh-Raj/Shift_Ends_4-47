class_name Conditions
extends RefCounted
## The one condition language of The Shift (docs/office/PLAN.md 2.9): tasks, policies, events, meetings, anomalies and mail
## all use it. Plain JSON, no expressions in strings: deterministic, testable, and EXPLAINABLE (describe() turns a condition
## and the facts it saw into the sentence the audit and the inspector quote).
##   null                        always true
##   {"all": [c...]}  {"any": [c...]}  {"not": c}
##   {"flag": "name"}            the flag is truthy
##   {"fact": "<path>", "<op>": value}     op: eq ne gt gte lt lte in has exists
## Fact paths are resolved by the caller's `facts` Callable (Shift.fact). "$name" in a path or a value is replaced from
## `vars` (e.g. "$room.occupied" with vars {room: "room.conf_204"}). Comparing the fact "time" (or "beat") with "HH:MM"
## converts the text to game seconds on this shift's timeline.

const OPS := ["eq", "ne", "gt", "gte", "lt", "lte", "in", "has", "exists"]


static func eval(c: Variant, facts: Callable, vars := {}) -> bool:
	if c == null:
		return true
	if not (c is Dictionary):
		return false
	var d: Dictionary = c
	if d.has("all"):
		for x in d.all:
			if not eval(x, facts, vars):
				return false
		return true
	if d.has("any"):
		for x in d.any:
			if eval(x, facts, vars):
				return true
		return false
	if d.has("not"):
		return not eval(d["not"], facts, vars)
	if d.has("flag"):
		return _truthy(facts.call("flag." + _sub(String(d.flag), vars)))
	if d.has("fact"):
		var path := _sub(String(d.fact), vars)
		var have: Variant = facts.call(path)
		for op: String in OPS:
			if d.has(op):
				return _compare(op, have, _value(d[op], path, vars))
		return _truthy(have)
	return false


## "room.conf_204.occupied is true (needs eq true)", nested with all/any/not. Used by verdict traces and the inspector.
static func describe(c: Variant, facts: Callable, vars := {}) -> String:
	if c == null:
		return "always"
	var d: Dictionary = c
	if d.has("all"):
		return "all of (%s)" % "; ".join(d.all.map(func(x: Variant) -> String: return describe(x, facts, vars)))
	if d.has("any"):
		return "any of (%s)" % "; ".join(d.any.map(func(x: Variant) -> String: return describe(x, facts, vars)))
	if d.has("not"):
		return "not (%s)" % describe(d["not"], facts, vars)
	if d.has("flag"):
		var f := _sub(String(d.flag), vars)
		return "flag %s is %s" % [f, str(facts.call("flag." + f))]
	if d.has("fact"):
		var path := _sub(String(d.fact), vars)
		for op: String in OPS:
			if d.has(op):
				return "%s is %s (needs %s %s)" % [path, _show(facts.call(path), path), op, _show(_value(d[op], path, vars), path)]
		return "%s is %s" % [path, str(facts.call(path))]
	return "?"


## Static shape check for the content validator: unknown keys or operators, wrong types. Returns problems.
static func check_shape(c: Variant, where: String) -> PackedStringArray:
	var out := PackedStringArray()
	if c == null:
		return out
	if not (c is Dictionary):
		out.append("%s: a condition must be an object or null" % where)
		return out
	var d: Dictionary = c
	if d.has("all") or d.has("any"):
		var list: Variant = d.get("all", d.get("any"))
		if not (list is Array):
			out.append("%s: all/any needs a list" % where)
		else:
			for x in list:
				out.append_array(check_shape(x, where))
		return out
	if d.has("not"):
		return check_shape(d["not"], where)
	if d.has("flag"):
		return out
	if d.has("fact"):
		for k in d:
			if k != "fact" and not (k in OPS):
				out.append("%s: unknown operator '%s'" % [where, k])
		return out
	out.append("%s: a condition needs all/any/not/flag/fact (got %s)" % [where, str(d.keys())])
	return out


static func _sub(s: String, vars: Dictionary) -> String:
	if not s.contains("$"):
		return s
	for k in vars:
		s = s.replace("$" + String(k), str(vars[k]))
	return s


static func _value(v: Variant, path: String, vars: Dictionary) -> Variant:
	if v is String:
		var s := _sub(v, vars)
		if (path == "time" or path == "beat") and s.contains(":"):
			return Content.time(s)
		return s
	return v


static func _show(v: Variant, path: String) -> String:
	if (path == "time" or path == "beat") and (v is int or v is float):
		return ShiftTime.format(int(v))
	return str(v)


static func _truthy(v: Variant) -> bool:
	if v == null:
		return false
	match typeof(v):
		TYPE_BOOL: return v
		TYPE_INT, TYPE_FLOAT: return v != 0
		TYPE_STRING, TYPE_STRING_NAME: return String(v) != ""
		TYPE_ARRAY: return not (v as Array).is_empty()
		TYPE_DICTIONARY: return not (v as Dictionary).is_empty()
	return true


static func _num(v: Variant) -> bool:
	return v is int or v is float


static func _compare(op: String, a: Variant, b: Variant) -> bool:
	match op:
		"exists":
			return (a != null) == bool(b)
		"eq":
			return (float(a) == float(b)) if _num(a) and _num(b) else (str(a) == str(b) and typeof(a) != TYPE_NIL) or (a == null and b == null)
		"ne":
			return not _compare("eq", a, b)
		"gt", "gte", "lt", "lte":
			if not (_num(a) and _num(b)):
				return false
			var x := float(a)
			var y := float(b)
			match op:
				"gt": return x > y
				"gte": return x >= y
				"lt": return x < y
				_: return x <= y
		"in":
			return b is Array and (b as Array).has(a)
		"has":
			return (a is Array and (a as Array).has(b)) or (a is Dictionary and (a as Dictionary).has(b)) or (a is String and String(a).contains(str(b)))
	return false
