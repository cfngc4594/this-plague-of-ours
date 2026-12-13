class_name BiteClock
extends RefCounted

## A fictional countdown in campaign minutes. The night clock already counts
## past midnight up to 1740, so no special rollover or wall time is needed.
enum Stage { LATENT, FEVER, CRITICAL, TURNED }
const DURATION := 360
const FEVER_WINDOW := 120
const CRITICAL_WINDOW := 30
const EXTRA_BITE := 60
var began: float
var due: float
var count := 1


static func at(day: int, minutes: float) -> float:
	return (day - 1) * 1440.0 + minutes


func _init(now: float) -> void:
	began = now
	due = now + DURATION


func bitten_again(now: float) -> void:
	count += 1
	# Never extend an existing deadline. The final half-hour is the
	# player's last chance to make a decision, even after repeated hits.
	due = minf(due, maxf(now + CRITICAL_WINDOW, due - EXTRA_BITE))


func remaining(now: float) -> int:
	return clampi(ceili(due - now), 0, DURATION)


func stage(now: float) -> Stage:
	var left := remaining(now)
	if left <= 0:
		return Stage.TURNED
	if left <= CRITICAL_WINDOW:
		return Stage.CRITICAL
	if left <= FEVER_WINDOW:
		return Stage.FEVER
	return Stage.LATENT


func label(now: float) -> String:
	return ["潜伏", "发热", "临界", "尸变"][stage(now)]


func countdown(now: float) -> String:
	var left := remaining(now)
	return "%d:%02d" % [left / 60, left % 60]


func snapshot() -> Dictionary:
	return {"began": began, "due": due, "count": count}


static func restore(data: Variant) -> BiteClock:
	if not data is Dictionary:
		return null
	for key in ["began", "due", "count"]:
		if not (data.get(key) is float or data.get(key) is int) or not is_finite(float(data[key])):
			return null
	if data.began < 0 or data.due < data.began or data.count < 1:
		return null
	var clock := BiteClock.new(data.began)
	clock.due = minf(clock.due, data.due)
	clock.count = int(data.count)
	return clock
