class_name DocRegistry
extends RefCounted
## Documents and their versions (docs/office/PLAN.md 3.2, design_refinement A4). A document is content: a title, a
## classification and versions, each with FIELDS (footer, date, distribution...) that the paper will carry once printed.
## A version is AVAILABLE when it has no `available_at`, when the clock has reached it, or when a publish_version effect
## released it (WorldState.published). "latest" = the highest available version AT THE MOMENT IT IS ASKED: a v4
## published at 00:41 makes every v3 checked after 00:41 the wrong version.
## Engine rule: no Node here.

var ws: WorldState
var defs: Dictionary = {}


func _init(state: WorldState, doc_defs: Dictionary) -> void:
	ws = state
	defs = doc_defs


func exists(doc: String, version := "") -> bool:
	if not defs.has(doc):
		return false
	return version == "" or _version_def(doc, version) != {}


func title(doc: String) -> String:
	return String(defs.get(doc, {}).get("title", doc))


func classification(doc: String) -> String:
	return String(defs.get(doc, {}).get("classification", "internal"))


## All versions, oldest first (numeric order when the names are numbers).
func versions(doc: String) -> Array[String]:
	var out: Array[String] = []
	for v: Dictionary in defs.get(doc, {}).get("versions", []):
		out.append(String(v.v))
	out.sort_custom(func(a: String, b: String) -> bool: return int(a) < int(b) if a.is_valid_int() and b.is_valid_int() else a < b)
	return out


func available(doc: String, version: String, t: int) -> bool:
	var vd := _version_def(doc, version)
	if vd.is_empty():
		return false
	if (ws.d.published.get(doc, []) as Array).has(version):
		return true
	if vd.get("available_at", null) == null:
		return true
	return Content.time(String(vd.available_at)) <= t


func latest(doc: String, t: int) -> String:
	var best := ""
	for v in versions(doc):
		if available(doc, v, t):
			best = v
	return best


## "latest" -> the latest available now; anything else is returned as it is.
func resolve(doc: String, spec: String, t: int) -> String:
	return latest(doc, t) if spec == "latest" else spec


func publish(doc: String, version: String) -> void:
	if not ws.d.published.has(doc):
		ws.d.published[doc] = []
	if not (ws.d.published[doc] as Array).has(version):
		(ws.d.published[doc] as Array).append(version)


## What a printed copy carries, FROZEN at print time: the version's fields plus title, classification and the moment.
func content_of(doc: String, version: String, extra := {}) -> Dictionary:
	var vd := _version_def(doc, version)
	var c := {"title": title(doc), "classification": classification(doc), "version": version,
		"file": String(vd.get("file", "")), "fields": (vd.get("fields", {}) as Dictionary).duplicate(true)}
	if vd.has("text"):                                   # H3: the pages' words, frozen on the paper like the fields
		c["text"] = (vd.text as Array).duplicate(true)
	var dd: Dictionary = defs.get(doc, {})
	if bool(dd.get("presigned", false)) or (bool(dd.get("signature", false)) and (ws.d.get("signed", {}) as Dictionary).has(doc)):
		c["signed"] = true                               # H3: your signature is on it (drawn by you, or not)
	c.merge(extra, true)
	return c


func _version_def(doc: String, version: String) -> Dictionary:
	for v: Dictionary in defs.get(doc, {}).get("versions", []):
		if String(v.v) == version:
			return v
	return {}
