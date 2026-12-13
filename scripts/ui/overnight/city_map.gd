extends BoxContainer

signal location_picked(location_id: StringName)

const CARD: PackedScene = preload("res://scenes/ui/overnight/location_card.tscn")


func _ready() -> void:
	$MapCanvas.location_picked.connect(location_picked.emit)


func clear_rows() -> void:
	DynamicControls.clear(%Locations)
	$Scroll.scroll_vertical = 0


func refresh(selected_id: StringName) -> void:
	$MapCanvas.select(selected_id)
	# The card for the chosen pin expands at the top of the list. This
	# also works for taps on the last row of a short phone viewport.
	for location in ScavengeLocationDatabase.get_all_locations():
		var id: StringName = location["id"]
		var summary := GameState.run_state.get_location_summary(id) if GameState.run_state != null else {}
		if summary.has("infected"):
			location.danger_label = summary.infected.label
			location.danger_tier = summary.infected.tier
			$MapCanvas.set_risk(id, location.danger_tier)
		var card := CARD.instantiate()
		%Locations.add_child(card)
		if id == selected_id:
			%Locations.move_child(card, 0)
		card.configure(location, summary, id == selected_id)
		card.chosen.connect(location_picked.emit)
