class_name AttendeeInfo
extends Interactable
## What you can make out about a meeting attendee by looking: the badge (if there is one) and one observation. Looking is
## not an action (nothing is recorded); the meeting's own gameplay (documents, questions) arrives with Phase 8.

var attendee: Attendee


func aim_size() -> Vector3:
	return Vector3(0.62, 0.95, 0.6)


func prompt(_ctx: Dictionary) -> Dictionary:
	if attendee == null or not enabled:
		return {}
	var badge := String(Attendee.BADGES.get(attendee.who, ""))
	return {"info": ("%s — %s" % [badge, Attendee.NOTES.get(attendee.who, "")]) if badge != "" else String(Attendee.NOTES.get(attendee.who, ""))}
