extends Button

## Shared by scene buttons and item rows created on demand.
var _motion: Tween


func _init() -> void:
	pressed.connect(ChalkIcons.play_ui_click)


func _ready() -> void:
	if theme_type_variation in [&"AccentButton", &"PaperButton"]:
		mouse_entered.connect(_animate.bind(1.035))
		mouse_exited.connect(_animate.bind(1.0))
		button_down.connect(_animate.bind(0.975))
		button_up.connect(_animate.bind(1.0))
		visibility_changed.connect(_animate.bind(1.0))


func _animate(amount: float) -> void:
	if _motion:
		_motion.kill()
	if disabled or not is_visible_in_tree():
		scale = Vector2.ONE
		return
	pivot_offset = size * 0.5
	_motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motion.tween_property(self, "scale", Vector2.ONE * amount, 0.09)
