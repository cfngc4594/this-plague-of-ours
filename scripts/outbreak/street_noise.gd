class_name StreetNoise
extends RefCounted

## Cumulative disturbance changes when a street patrol arrives. It carries
## no coordinates. Once outside, an actual listener must hear the next sound.
const NOTICE := 58.0
const ALARM := 85.0
var level := 0.0
var decay_delay := 0.0
var peak := 0.0


func add(radius: float, intensity: float) -> void:
	if radius < 2.8 or intensity < 0.26:
		return
	var amount := radius * intensity
	level = minf(100.0, level + amount)
	peak = maxf(peak, level)
	if amount >= 3.0:
		decay_delay = 2.5


func tick(seconds: float) -> void:
	var elapsed := maxf(0, seconds - decay_delay)
	decay_delay = maxf(0, decay_delay - seconds)
	level = maxf(0, level - elapsed * 2.65)


func patrol_due(day: int, minutes: float) -> bool:
	# A quiet building still gets checked. Keep the first morning long
	# enough to explore the apartment and reach a hiding place.
	var earliest := 495.0 if day == 1 else 438.0
	var scheduled := 650.0 if day == 1 else 565.0 + float((day * 137) % 260)
	return minutes >= earliest and (minutes >= scheduled or level >= NOTICE)


func snapshot() -> Dictionary:
	return {"level": level, "peak": peak, "delay": decay_delay}


func restore(data: Dictionary) -> void:
	level = clampf(float(data.get("level", 0)), 0, 100)
	peak = clampf(float(data.get("peak", level)), level, 100)
	decay_delay = clampf(float(data.get("delay", 0)), 0, 2.5)
