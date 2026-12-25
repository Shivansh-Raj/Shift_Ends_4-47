class_name Paperwork
extends RefCounted
## H3: The Paperwork (docs/office/horror_direction.md). The night's documents have WORDS: a version may carry `text`, a list
## of pages {n, title, body}. They are frozen on the paper at print (DocRegistry.content_of), read by holding E on paper you
## carry (the reader turns the pages) or in Files (Details). Read closely, the routine documents are your own offboarding;
## nothing in them is ever needed to finish an assignment (tests check that every assignment completes without reading).
## Also the Handover Notes in your drawer (doc.handover_notes: on paper only, signed with your signature).


static func page_text(pg: Dictionary) -> String:
	var head := "PAGE %d" % int(pg.get("n", 1))
	if String(pg.get("title", "")) != "":
		head += " · " + String(pg.title).to_upper()
	return head + "\n\n" + String(pg.get("body", ""))


## Content checks for a version's pages: numbered, in order, within the document's page count, with words.
static func check_pages(doc_id: String, v: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if not v.has("text"):
		return out
	if not (v.text is Array) or (v.text as Array).is_empty():
		out.append("doc %s v%s: text must be a list of pages" % [doc_id, v.get("v", "?")])
		return out
	var last := 0
	var count := int((v.get("fields", {}) as Dictionary).get("pages", 0))
	for pg: Variant in v.text:
		if not (pg is Dictionary) or String((pg as Dictionary).get("body", "")) == "":
			out.append("doc %s v%s: every page needs a body" % [doc_id, v.get("v", "?")])
			continue
		var n := int((pg as Dictionary).get("n", 0))
		if n <= last:
			out.append("doc %s v%s: pages must be numbered in order (page %d after %d)" % [doc_id, v.get("v", "?"), n, last])
		if count > 0 and n > count:
			out.append("doc %s v%s: page %d is past the document's %d pages" % [doc_id, v.get("v", "?"), n, count])
		last = n
	return out


## The Handover Notes, read from your drawer (the document's latest version, straight from content).
class NotesReader:
	extends RefCounted
	func _ver() -> Dictionary:
		var vs: Array = (Content.docs.get("doc.handover_notes", {}) as Dictionary).get("versions", [])
		return vs.back() if not vs.is_empty() else {}
	func pages() -> Array:
		return (_ver().get("text", []) as Array).map(func(pg: Dictionary) -> String: return Paperwork.page_text(pg))
	func reader_text() -> String:
		return "\n\n".join(pages())
	func signature() -> bool:
		return true
	func doc_id() -> String:
		return "doc.handover_notes"
