@tool
extends Control

var _portrait: Texture2D


func set_survivor(display_name: String, portrait_style: int) -> void:
	$SurvivorName.text = display_name
	_portrait = ModelLibrary.get_portrait_by_style(portrait_style)
	queue_redraw()


func _draw() -> void:
	if size.x < 48.0:
		return
	ChalkIcons.draw_ink_strip(self, size, Color(0.09, 0.085, 0.08, 0.96))
	var face := _portrait if _portrait != null else ModelLibrary.get_portrait_by_style(0)
	var edge := size.y - 6.0
	if face:
		var source := Rect2(face.get_size() * Vector2(0.12, 0.035), face.get_size() * 0.76)
		var photo := Rect2(4.0, 3.0, edge, edge)
		draw_rect(photo.grow(1.5), Color("cfc7b7"))
		draw_texture_rect_region(face, photo, source, Color("fbf3e7"))
