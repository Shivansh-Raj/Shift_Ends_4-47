class_name ShiftTime
extends RefCounted
## Game time for The Shift (docs/office/conventions.md "Time"). One integer: game seconds since 00:00 of the shift's
## FIRST day, so the night is monotonic across midnight without date maths: 23:00 = 82800, 01:00 the next morning = 90000.
## Content writes "HH:MM" (a time earlier than the shift start is read as the next day) or "+HH:MM" (relative to `now`).

const DAY := 86400


## "23:00" -> 82800. Bad input returns -1 (the content validator reports it; engines never see it).
static func parse(text: String, shift_start_s: int, now := 0) -> int:
	var s := text.strip_edges()
	var relative := s.begins_with("+")
	if relative:
		s = s.substr(1)
	var parts := s.split(":")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return -1
	var h := int(parts[0])
	var m := int(parts[1])
	if h < 0 or m < 0 or m > 59 or (not relative and h > 23):
		return -1
	var secs := h * 3600 + m * 60
	if relative:
		return now + secs
	if secs < shift_start_s:
		secs += DAY          # earlier than the shift start = after midnight
	return secs


## Seconds of the day for a clock string without the next-day rule ("23:00" -> 82800). -1 on bad input.
static func clock_seconds(text: String) -> int:
	return parse(text, 0)


## 90000 -> "01:00" (24-hour, as the office clocks and the mail timestamps show it).
static func format(t: int) -> String:
	var d := posmod(t, DAY)
	return "%02d:%02d" % [d / 3600, (d / 60) % 60]


## 90000 -> "1:00 AM" (for the phone and the concept's mail headers).
static func format_12h(t: int) -> String:
	var d := posmod(t, DAY)
	var h := d / 3600
	var suffix := "AM" if h < 12 else "PM"
	var h12 := h % 12
	if h12 == 0:
		h12 = 12
	return "%d:%02d %s" % [h12, (d / 60) % 60, suffix]
