extends HBoxContainer

signal location_picked(location_id: StringName)

const CARD: PackedScene = preload("res://scenes/ui/overnight/location_card.tscn")


func _ready() -> void:
	$MapCanvas.location_picked.connect(location_picked.emit)


func clear_rows() -> void:
	DynamicControls.clear(%Locations)
	$Scroll.scroll_vertical = 0


func refresh(selected_id: StringName) -> void:
	$MapCanvas.select(selected_id)
	for location in ScavengeLocationDatabase.get_all_locations():
		var id: StringName = location["id"]
		var summary := GameState.run_state.get_location_summary(id) if GameState.run_state != null else {}
		var card := CARD.instantiate()
		%Locations.add_child(card)
		card.configure(location, summary, id == selected_id)
		card.chosen.connect(location_picked.emit)
