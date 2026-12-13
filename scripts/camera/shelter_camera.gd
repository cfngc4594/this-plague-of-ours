class_name ShelterCamera
extends Camera3D

## Side-view low-FOV perspective camera modeled 1:1 on This War of Mine.
## Strictly decouples ZOOM from FOLLOW:
## - Zoom uses the mouse wheel, trackpad, =/- keys or the Z overview/closeup toggle.
##   Following or centering on a survivor NEVER forcibly alters or locks zoom distance.
## - Follow tracks the target survivor smoothly while allowing floor/bubble commands to execute
##   without dropping follow.
## - Follow exits ONLY on explicit manual camera control (drag, horizontal swipe or WASD/Arrow keys)
##   or explicit toggle off (F/Space, double-click card, or ESC).
## - In Night Scavenging mode, follow starts ON by default; manual drag scouting pauses follow,
##   and issuing a new move/interact order or pressing F/Space smoothly resumes follow.

signal floor_clicked(screen_pos: Vector2, is_double_click: bool)
signal right_clicked(screen_pos: Vector2)
signal focus_state_changed(focused_node: Node3D)

enum ScrollAxis { UNDECIDED, HORIZONTAL, VERTICAL }

const WHEEL_Z_STEP := 1.85
const SCROLL_IDLE_SECONDS := 0.15
# Godot scales precise macOS scrolling deltas by 0.03.
const PAN_PIXELS_PER_UNIT := 1.0 / 0.03
const SCROLL_START_PIXELS := 3.0

var _last_pinch := 1.0
var _last_scroll := Vector2.ZERO
var _scroll_axis := ScrollAxis.UNDECIDED
var _pending_scroll := Vector2.ZERO
var _scroll_time_left := 0.0
var _day_center: Vector3
var _authored_center: Vector3
var _target_pos := Vector3(0.0, 4.62, ShelterConstants.CAMERA_DEFAULT_Z)
var _is_left_down: bool = false
var _is_left_dragging: bool = false
var _left_down_pos := Vector2.ZERO
var _is_right_down: bool = false
var _is_right_dragging: bool = false
var _right_down_pos := Vector2.ZERO
var _is_mid_dragging: bool = false
var _last_drag_pos := Vector2.ZERO

## Dynamic per-scene world clamp bounds
var _world_min_x: float = ShelterConstants.WORLD_MIN_X
var _world_max_x: float = ShelterConstants.WORLD_MAX_X
var _world_min_y: float = ShelterConstants.WORLD_MIN_Y
var _world_max_y: float = ShelterConstants.WORLD_MAX_Y
var _overview_z: float = ShelterConstants.CAMERA_DEFAULT_Z
var _close_z: float = ShelterConstants.CAMERA_CLOSE_Z

## Double-click tracking (works consistently across mouse & landscape touch taps)
var _last_click_time_sec: float = -10.0
var _last_click_pos := Vector2.ZERO

## Smooth follow target (never modifies _target_pos.z!)
var _focus_target_node: Node3D = null


func _ready() -> void:
	_authored_center = position
	_day_center = _authored_center
	_target_pos = _day_center
	get_viewport().size_changed.connect(_fit_overview, CONNECT_DEFERRED)
	_fit_overview()
	GameState.focus_survivor_requested.connect(_on_focus_survivor_requested)
	GameState.clear_focus_requested.connect(clear_focus)


func _fit_overview() -> void:
	# On phones the portrait row takes up a larger fraction of the view.
	# Keep taps on the ground floor clear, preserving manual pans and zooms.
	var previous := _day_center
	var height := get_viewport().get_visible_rect().size.y
	var reserved := 136.0 if height < 570.0 else 161.0
	_day_center = _authored_center
	_day_center.y -= clampf((reserved / maxf(height, 1.0) - 0.226) * 16.5, 0.0, 0.95)
	if _focus_target_node == null and _target_pos.is_equal_approx(previous):
		_target_pos = _day_center
		position = _day_center


func frame_position(center: Vector3) -> void:
	clear_focus()
	_target_pos = center
	set_zoom_z(center.z)
	position = _target_pos


func frame_shelter() -> void:
	_fit_overview()
	configure_world_bounds(
		ShelterConstants.WORLD_MIN_X, ShelterConstants.WORLD_MAX_X,
		ShelterConstants.WORLD_MIN_Y, ShelterConstants.WORLD_MAX_Y,
		_day_center.z, _day_center, true
	)


## The visitor shortcut uses the full shelter bounds. The tighter overview
## limits for manual panning would push the entrance out of its original frame.
func frame_front_door(door_position: Vector3) -> void:
	clear_focus()
	_target_pos.x = clampf(door_position.x + 1.5, _world_min_x, _world_max_x)
	_target_pos.y = clampf(door_position.y + 1.65, _world_min_y, _world_max_y)


func frame_exploration(bounds: Dictionary, scavenger: Node3D) -> void:
	configure_world_bounds(
		float(bounds.get("min_x", -12.5)), float(bounds.get("max_x", 12.5)),
		float(bounds.get("min_y", 0.9)), float(bounds.get("max_y", 6.4)),
		float(bounds.get("overview_z", 24.5)),
		Vector3(scavenger.position.x, scavenger.position.y + 1.05, ShelterConstants.CAMERA_NIGHT_DEFAULT_Z),
		true
	)
	focus_on_node(scavenger)


func reset_area_input() -> void:
	clear_focus()
	cancel_gestures()


func cancel_gestures() -> void:
	_last_pinch = 1.0
	_end_scroll()
	_is_left_down = false
	_is_left_dragging = false
	_is_right_down = false
	_is_right_dragging = false
	_is_mid_dragging = false
	_last_click_time_sec = -10.0


## Configures clamping bounds and Z-toggle overview distance when switching Day <-> Night worlds.
func configure_world_bounds(
	min_x: float,
	max_x: float,
	min_y: float,
	max_y: float,
	overview_z: float = ShelterConstants.CAMERA_DEFAULT_Z,
	initial_center: Vector3 = Vector3(0.0, 4.62, ShelterConstants.CAMERA_DEFAULT_Z),
	snap_immediately: bool = false
) -> void:
	_world_min_x = min_x
	_world_max_x = max_x
	_world_min_y = min_y
	_world_max_y = max_y
	_overview_z = clampf(overview_z, ShelterConstants.CAMERA_MIN_Z, ShelterConstants.CAMERA_MAX_Z)
	_close_z = ShelterConstants.CAMERA_CLOSE_Z
	_target_pos = Vector3(
		initial_center.x,
		initial_center.y,
		clampf(initial_center.z, ShelterConstants.CAMERA_MIN_Z, ShelterConstants.CAMERA_MAX_Z)
	)
	_clamp_target()
	if snap_immediately:
		position = _target_pos


func _on_focus_survivor_requested(survivor_id: StringName) -> void:
	var s: Node = GameState.get_survivor(survivor_id)
	if is_instance_valid(s) and s is Node3D:
		toggle_focus_on_node(s as Node3D)


func is_focusing() -> bool:
	return is_instance_valid(_focus_target_node)


func get_focused_node() -> Node3D:
	return _focus_target_node if is_instance_valid(_focus_target_node) else null


func is_focusing_node(node: Node3D) -> bool:
	return is_instance_valid(_focus_target_node) and _focus_target_node == node


func get_target_zoom_z() -> float:
	return _target_pos.z


func set_zoom_z(new_z: float, snap_immediately: bool = false) -> void:
	_target_pos.z = clampf(new_z, ShelterConstants.CAMERA_MIN_Z, ShelterConstants.CAMERA_MAX_Z)
	_clamp_target()
	if snap_immediately:
		position.z = _target_pos.z


## Independent Z-key zoom preset toggle: Building Overview <-> Comfortable Closeup.
## Does NOT affect follow state!
func toggle_zoom_preset() -> void:
	var mid_z: float = (_overview_z + _close_z) * 0.5
	if _target_pos.z > mid_z:
		_target_pos.z = _close_z
	else:
		_target_pos.z = _overview_z
	_clamp_target()


## Toggles smooth follow on `node` WITHOUT ever changing zoom distance.
func toggle_focus_on_node(node: Node3D) -> void:
	if is_focusing_node(node):
		clear_focus()
		return
	focus_on_node(node)


## Starts smooth follow on `node` strictly preserving the current zoom distance.
func focus_on_node(node: Node3D) -> void:
	if not is_instance_valid(node):
		return
	var changed: bool = (_focus_target_node != node)
	_focus_target_node = node
	_target_pos.x = node.global_position.x
	_target_pos.y = node.global_position.y + 1.05
	_clamp_target()
	if changed:
		focus_state_changed.emit(_focus_target_node)


func clear_focus() -> void:
	if _focus_target_node == null:
		return
	_focus_target_node = null
	focus_state_changed.emit(null)


func focus_on_world_point(world_pos: Vector3) -> void:
	clear_focus()
	_target_pos.x = world_pos.x
	_target_pos.y = world_pos.y + 1.0
	_clamp_target()


func _input(event: InputEvent) -> void:
	# Always release drag cleanly even if cursor moved over a HUD element
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT and _is_left_down:
				var was_dragging: bool = _is_left_dragging
				_is_left_down = false
				_is_left_dragging = false
				if not was_dragging:
					_handle_left_click_release(mb.position)
			elif mb.button_index == MOUSE_BUTTON_RIGHT and _is_right_down:
				var was_rdrag: bool = _is_right_dragging
				_is_right_down = false
				_is_right_dragging = false
				if not was_rdrag:
					right_clicked.emit(mb.position)
			elif mb.button_index == MOUSE_BUTTON_MIDDLE:
				_is_mid_dragging = false

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _is_left_down:
			if not _is_left_dragging:
				if mm.position.distance_to(_left_down_pos) >= ShelterConstants.DRAG_THRESHOLD_PX:
					_is_left_dragging = true
					_last_drag_pos = mm.position
					clear_focus()
			if _is_left_dragging:
				var delta_px: Vector2 = mm.position - _last_drag_pos
				_last_drag_pos = mm.position
				_apply_screen_pan(delta_px)
		elif _is_right_down:
			if not _is_right_dragging:
				if mm.position.distance_to(_right_down_pos) >= ShelterConstants.DRAG_THRESHOLD_PX * 0.6:
					_is_right_dragging = true
					_last_drag_pos = mm.position
					clear_focus()
			if _is_right_dragging:
				var delta_px: Vector2 = mm.position - _last_drag_pos
				_last_drag_pos = mm.position
				_apply_screen_pan(delta_px)
		elif _is_mid_dragging:
			var delta_px: Vector2 = mm.position - _last_drag_pos
			_last_drag_pos = mm.position
			clear_focus()
			_apply_screen_pan(delta_px)


func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_modal_open():
		_end_scroll()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			match mb.button_index:
				MOUSE_BUTTON_LEFT:
					_is_left_down = true
					_is_left_dragging = false
					_left_down_pos = mb.position
					_last_drag_pos = mb.position
				MOUSE_BUTTON_RIGHT:
					_is_right_down = true
					_is_right_dragging = false
					_right_down_pos = mb.position
					_last_drag_pos = mb.position
				MOUSE_BUTTON_MIDDLE:
					_is_mid_dragging = true
					_last_drag_pos = mb.position
					clear_focus()
				MOUSE_BUTTON_WHEEL_UP:
					_zoom_by(-WHEEL_Z_STEP)
				MOUSE_BUTTON_WHEEL_DOWN:
					_zoom_by(WHEEL_Z_STEP)
	elif event is InputEventMagnifyGesture:
		_end_scroll()
		# Perspective scale on the play plane is inversely proportional to Z.
		if event.factor > 0.0 and event.factor != _last_pinch:
			_last_pinch = event.factor
			set_zoom_z(_target_pos.z / event.factor)
	elif event is InputEventPanGesture:
		_handle_scroll(event.delta)


func _end_scroll() -> void:
	_last_scroll = Vector2.ZERO
	_scroll_axis = ScrollAxis.UNDECIDED
	_pending_scroll = Vector2.ZERO
	_scroll_time_left = 0.0


func _handle_scroll(motion: Vector2) -> void:
	if motion.is_zero_approx():
		_end_scroll()
		return
	if motion == _last_scroll:
		return
	_last_scroll = motion
	_scroll_time_left = SCROLL_IDLE_SECONDS
	# Choose once per swipe. Slow beginnings accumulate without breaking follow.
	if _scroll_axis == ScrollAxis.UNDECIDED:
		_pending_scroll += motion
		if _pending_scroll.length() * PAN_PIXELS_PER_UNIT < SCROLL_START_PIXELS:
			return
		motion = _pending_scroll
		if absf(motion.x) > absf(motion.y):
			_scroll_axis = ScrollAxis.HORIZONTAL
			clear_focus()
		else:
			_scroll_axis = ScrollAxis.VERTICAL

	if _scroll_axis == ScrollAxis.HORIZONTAL:
		# Scroll deltas describe viewport movement, opposite to dragging the scene.
		_apply_screen_pan(Vector2(-motion.x * PAN_PIXELS_PER_UNIT, 0.0))
	elif motion.y != 0.0:
		_zoom_by(motion.y * WHEEL_Z_STEP)


func _handle_left_click_release(screen_pos: Vector2) -> void:
	# Clicking the floor issues a move command WITHOUT cancelling active follow (1:1 TWoM feel!)
	var now_sec: float = float(Time.get_ticks_msec()) * 0.001
	var is_double: bool = (
		(now_sec - _last_click_time_sec) <= ShelterConstants.DOUBLE_CLICK_MAX_DELAY
		and screen_pos.distance_to(_last_click_pos) <= ShelterConstants.DOUBLE_CLICK_MAX_DIST_PX
	)
	_last_click_time_sec = now_sec
	_last_click_pos = screen_pos
	floor_clicked.emit(screen_pos, is_double)


func _zoom_by(delta_z: float) -> void:
	set_zoom_z(_target_pos.z + delta_z)


func _apply_screen_pan(delta_px: Vector2) -> void:
	var vp_h: float = maxf(get_viewport().get_visible_rect().size.y, 1.0)
	# Match drag 1:1 with world units at the Z = 0 gameplay plane
	var visible_world_h: float = 2.0 * _target_pos.z * tan(deg_to_rad(fov * 0.5))
	var world_per_px: float = visible_world_h / vp_h
	var start := _target_pos
	var requested := start + Vector3(-delta_px.x, delta_px.y, 0.0) * world_per_px
	_target_pos = requested
	_clamp_target()
	# Visitor framing can start outside the normal pan limits. Clamping may
	# shorten the requested motion, but must never reverse it or add a jump.
	_target_pos = _target_pos.clamp(start.min(requested), start.max(requested))


func _process(delta: float) -> void:
	# Godot 4.7 can dispatch identical gestures twice (four times embedded).
	# Coalesce repeats only within this frame, never across continuous scrolling.
	_last_pinch = 1.0
	_last_scroll = Vector2.ZERO
	# InputEventPanGesture has no end phase. Some devices simply stop sending deltas.
	if _scroll_time_left > 0.0:
		_scroll_time_left -= delta
		if _scroll_time_left <= 0.0 or GameState.is_modal_open():
			_end_scroll()
	if not GameState.is_modal_open():
		# WASD & Arrow keys smooth panning (exits follow naturally)
		var pan_dir := Vector2.ZERO
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			pan_dir.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			pan_dir.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			pan_dir.y += 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			pan_dir.y -= 1.0

		if pan_dir != Vector2.ZERO:
			clear_focus()
			var zoom_scale: float = _target_pos.z / ShelterConstants.CAMERA_DEFAULT_Z
			_target_pos.x += pan_dir.normalized().x * ShelterConstants.CAMERA_KEY_PAN_SPEED * zoom_scale * delta
			_target_pos.y += pan_dir.normalized().y * ShelterConstants.CAMERA_KEY_PAN_SPEED * zoom_scale * delta
			_clamp_target()

		# Keyboard zoom (= / -) — completely independent of follow!
		if Input.is_key_pressed(KEY_EQUAL) or Input.is_key_pressed(KEY_KP_ADD):
			_zoom_by(-10.0 * delta)
		elif Input.is_key_pressed(KEY_MINUS) or Input.is_key_pressed(KEY_KP_SUBTRACT):
			_zoom_by(10.0 * delta)

	# Smoothly track followed survivor in X/Y only (never touches _target_pos.z!)
	if is_instance_valid(_focus_target_node):
		_target_pos.x = _focus_target_node.global_position.x
		_target_pos.y = _focus_target_node.global_position.y + 1.05
		_clamp_target()

	var t: float = 1.0 - exp(-ShelterConstants.CAMERA_DAMPING * delta)
	position = position.lerp(_target_pos, t)


func _clamp_target() -> void:
	# Allow wider panning when zoomed in close; gently tighten at overview zoom
	var zoom_ratio: float = clampf(
		(_target_pos.z - ShelterConstants.CAMERA_MIN_Z) / maxf(ShelterConstants.CAMERA_MAX_Z - ShelterConstants.CAMERA_MIN_Z, 0.01),
		0.0,
		1.0
	)
	var mid_x: float = (_world_min_x + _world_max_x) * 0.5
	var half_w: float = (_world_max_x - _world_min_x) * 0.5
	var eff_half_w: float = lerpf(half_w, maxf(half_w * 0.52, 4.5), zoom_ratio)

	var mid_y: float = (_world_min_y + _world_max_y) * 0.5
	var half_h: float = (_world_max_y - _world_min_y) * 0.5
	var eff_half_h: float = lerpf(half_h, maxf(half_h * 0.55, 1.1), zoom_ratio)

	_target_pos.x = clampf(_target_pos.x, mid_x - eff_half_w, mid_x + eff_half_w)
	_target_pos.y = clampf(_target_pos.y, mid_y - eff_half_h, mid_y + eff_half_h)


## Intersects a viewport click coordinate with the Z = 0 cross-section gameplay plane.
func screen_to_play_plane(screen_pos: Vector2) -> Dictionary:
	var origin: Vector3 = project_ray_origin(screen_pos)
	var dir: Vector3 = project_ray_normal(screen_pos)
	var plane := Plane(Vector3.BACK, ShelterConstants.PLAY_Z)
	var hit: Variant = plane.intersects_ray(origin, dir)
	if hit == null:
		return {"hit": false, "pos": Vector3.ZERO}
	return {"hit": true, "pos": hit as Vector3}
