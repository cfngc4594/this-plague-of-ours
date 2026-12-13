extends Node

## Global Audio Framework (Autoload: AudioManager)
## - Manages 4 independent buses (Master / SFX / Ambience / Music) persisted in user://settings.cfg
## - Plays pre-generated WAV/OGG assets from res://assets/audio/{sfx,ambience,music}/
##   (zero runtime AudioStreamGenerator streaming -> zero stutter on single-threaded WebAssembly;
##   swapping in Freesound/Sonniss recordings of the same basename requires zero code changes)
## - Automatic crossfade for Day / Cold Wave / Night ambience, additive indoor hearth crackle,
##   and restrained minimalist Day / Night / Epilogue music themes
## - Graceful Web browser Autoplay unlock on first pointer or keyboard gesture with smooth fade-in.

signal settings_changed()
signal web_audio_unlocked_changed(unlocked: bool)

const DEFAULT_SETTINGS_PATH: String = "user://settings.cfg"

const BUS_MASTER: StringName = &"Master"
const BUS_SFX: StringName = &"SFX"
const BUS_AMBIENCE: StringName = &"Ambience"
const BUS_MUSIC: StringName = &"Music"

const ALL_BUSES: Array[StringName] = [BUS_MASTER, BUS_SFX, BUS_AMBIENCE, BUS_MUSIC]

const SFX_IDS: Array[StringName] = [
	&"step_walk",
	&"step_run",
	&"step_stair",
	&"step_ladder",
	&"door_open",
	&"door_close",
	&"door_peek",
	&"rubble_hand",
	&"rubble_shovel",
	&"cabinet_search",
	&"lockpick_click",
	&"crowbar_pry",
	&"build_hammer",
	&"cook_sizzle",
	&"front_door_knock",
	&"street_warning",
	&"step_drag",
	&"door_batter",
	&"door_breach",
	&"infected_call",
	&"bite",
	&"bite_pulse",
	&"turn_breath",
	&"blocker_open",
	&"clock_set",
	&"clock_ring",
	&"evade",
	&"radio_static",
	&"barter_deal",
	&"hide_shadow",
	&"npc_alert",
	&"melee_hit",
	&"backstab_hit",
	&"player_hurt",
	&"ui_click",
	&"ui_paper",
	&"water_collect",
	&"fire_ignite",
]

const AMBIENCE_IDS: Array[StringName] = [
	&"amb_day_overcast",
	&"amb_cold_wave",
	&"amb_night_rain",
	&"amb_fire_crackle",
]

const MUSIC_IDS: Array[StringName] = [
	&"bgm_day_shelter",
	&"bgm_night_tension",
	&"bgm_epilogue",
]

const SFX_POOL_SIZE: int = 12
const FOOTSTEP_POOL_SIZE: int = 6
# The first take keeps its original ID. Additional files use _2, _3, etc.
const SFX_TAKES: Dictionary = {
	&"step_drag": 3, &"door_batter": 3, &"infected_call": 2,
	&"step_walk": 4, &"step_run": 4, &"step_stair": 4, &"step_ladder": 4,
	&"build_hammer": 3, &"rubble_hand": 3, &"cabinet_search": 3, &"ui_paper": 3,
}
const AMBIENCE_BASE_DB: float = -4.5
const FIRE_BASE_DB: float = -10.5
const MUSIC_BASE_DB: float = -6.0

var bus_volumes: Dictionary = {
	&"Master": 0.85,
	&"SFX": 0.90,
	&"Ambience": 0.72,
	&"Music": 0.56,
}
## Override before driving UI/shortcuts in tests to keep automatic writes isolated.
var settings_path: String = DEFAULT_SETTINGS_PATH
var is_muted: bool = false

var current_ambience_id: StringName = &""
var current_music_id: StringName = &""
var is_fire_ambience_active: bool = false

var _stream_cache: Dictionary = {} # String("cat/id") -> AudioStream
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_next_idx: int = 0
var _sfx_last_played_msec: Dictionary = {} # StringName -> int
var _sfx_last_take: Dictionary = {}
var _audio_rng := RandomNumberGenerator.new()
var _footstep_players: Array[AudioStreamPlayer2D] = []
var _footstep_next_idx: int = 0

var _amb_players: Array[AudioStreamPlayer] = []
var _amb_active_idx: int = 0
var _amb_weights: Array[float] = [0.0, 0.0]
var _amb_target_weights: Array[float] = [0.0, 0.0]
var _amb_fade_rate: float = 0.65
var _wind_trim_db: float = 0.0
var _wind_target_db: float = 0.0

var _fire_player: AudioStreamPlayer
var _fire_weight: float = 0.0
var _fire_target_weight: float = 0.0

var _mus_players: Array[AudioStreamPlayer] = []
var _mus_active_idx: int = 0
var _mus_weights: Array[float] = [0.0, 0.0]
var _mus_target_weights: Array[float] = [0.0, 0.0]
var _mus_fade_rate: float = 0.50

var _web_unlocked: bool = true
var _unlock_fade_envelope: float = 1.0
var _epilogue_music_override: bool = false
var _last_knocked_visitor_key: String = ""
var _stove_cooking_count: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_audio_buses()
	_build_player_pools()

	# On Web browsers, defer playback until the first mouse/touch/keyboard gesture
	# so browser Autoplay policies never block or throw console warnings.
	if OS.has_feature("web"):
		_web_unlocked = false
		_unlock_fade_envelope = 0.0
	else:
		_web_unlocked = true
		_unlock_fade_envelope = 1.0

	load_settings(settings_path)
	_apply_all_bus_states()
	preload_catalog()
	_connect_game_state_signals()
	call_deferred("sync_environment_from_game_state")


func _exit_tree() -> void:
	stop_all_audio()
	_stream_cache.clear()


func stop_all_audio() -> void:
	for step in _footstep_players:
		if is_instance_valid(step):
			step.stop()
			step.stream = null
	for p in _sfx_players:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	for ap in _amb_players:
		if is_instance_valid(ap):
			ap.stop()
			ap.stream = null
	if is_instance_valid(_fire_player):
		_fire_player.stop()
		_fire_player.stream = null
	for mp in _mus_players:
		if is_instance_valid(mp):
			mp.stop()
			mp.stream = null


func _ensure_audio_buses() -> void:
	for bus_name in ALL_BUSES:
		if AudioServer.get_bus_index(bus_name) < 0:
			var idx: int = AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, String(bus_name))
			if bus_name != BUS_MASTER:
				AudioServer.set_bus_send(idx, String(BUS_MASTER))


func _build_player_pools() -> void:
	for i in range(FOOTSTEP_POOL_SIZE):
		var step := AudioStreamPlayer2D.new()
		step.name = "FootstepPlayer_%d" % i
		step.bus = String(BUS_SFX)
		step.attenuation = 2.0
		add_child(step)
		_footstep_players.append(step)

	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SfxPlayer_%d" % i
		p.bus = String(BUS_SFX)
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_sfx_players.append(p)

	for i in range(2):
		var ap := AudioStreamPlayer.new()
		ap.name = "AmbiencePlayer_%d" % i
		ap.bus = String(BUS_AMBIENCE)
		ap.volume_db = -80.0
		ap.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(ap)
		_amb_players.append(ap)

	_fire_player = AudioStreamPlayer.new()
	_fire_player.name = "FireAmbiencePlayer"
	_fire_player.bus = String(BUS_AMBIENCE)
	_fire_player.volume_db = -80.0
	_fire_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_fire_player)

	for i in range(2):
		var mp := AudioStreamPlayer.new()
		mp.name = "MusicPlayer_%d" % i
		mp.bus = String(BUS_MUSIC)
		mp.volume_db = -80.0
		mp.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(mp)
		_mus_players.append(mp)


func _connect_game_state_signals() -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		return
	if gs.has_signal("game_mode_changed"):
		gs.game_mode_changed.connect(_on_game_mode_changed)
	if gs.has_signal("temperature_changed"):
		gs.temperature_changed.connect(_on_temperature_changed)
	if gs.has_signal("facility_runtime_changed"):
		gs.facility_runtime_changed.connect(_on_facility_runtime_changed)
	if gs.has_signal("facility_built"):
		gs.facility_built.connect(_on_facility_built)
	if gs.has_signal("breach_patched"):
		gs.breach_patched.connect(_on_breach_patched)
	if gs.has_signal("door_state_changed"):
		gs.door_state_changed.connect(_on_door_state_changed)
	if gs.has_signal("peek_state_changed"):
		gs.peek_state_changed.connect(_on_peek_state_changed)
	if gs.has_signal("visitor_state_changed"):
		gs.visitor_state_changed.connect(_on_visitor_state_changed)
	if gs.has_signal("campaign_ended"):
		gs.campaign_ended.connect(_on_campaign_ended)
	if gs.has_signal("day_started"):
		gs.day_started.connect(_on_day_started)


# ---- Web Autoplay Gesture Unlock ----

func is_web_audio_unlocked() -> bool:
	return _web_unlocked


func _can_output_audio() -> bool:
	# Movie Maker pulls the offline mix through Dummy, even with no hardware.
	return _web_unlocked and (OS.has_feature("movie") or AudioServer.get_driver_name() != "Dummy")


func _input(event: InputEvent) -> void:
	if _web_unlocked:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		unlock_web_audio()
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		unlock_web_audio()
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		unlock_web_audio()


func unlock_web_audio() -> void:
	if _web_unlocked:
		return
	_web_unlocked = true
	_unlock_fade_envelope = 0.0
	_start_pending_loops_after_unlock()
	web_audio_unlocked_changed.emit(true)


func _start_pending_loops_after_unlock() -> void:
	if not _can_output_audio():
		return
	if current_ambience_id != &"":
		var ap: AudioStreamPlayer = _amb_players[_amb_active_idx]
		if ap.stream != null and not ap.playing:
			ap.play()
	if is_fire_ambience_active and _fire_player != null:
		if _fire_player.stream == null:
			_fire_player.stream = _load_looping_stream("ambience", &"amb_fire_crackle")
		if _fire_player.stream != null and not _fire_player.playing:
			_fire_player.play()
	if current_music_id != &"":
		var mp: AudioStreamPlayer = _mus_players[_mus_active_idx]
		if mp.stream != null and not mp.playing:
			mp.play()


# ---- Asset Resolution & Preloading (Supports WAV / OGG / MP3 Drop-In Replacement) ----

func _resolve_audio_path(category: String, track_id: StringName) -> String:
	var stem: String = "res://assets/audio/%s/%s" % [category, String(track_id)]
	for ext in ["ogg", "wav", "mp3"]:
		var candidate: String = "%s.%s" % [stem, ext]
		if ResourceLoader.exists(candidate):
			return candidate
	return ""


func _load_stream(category: String, track_id: StringName) -> AudioStream:
	var key: String = "%s/%s" % [category, String(track_id)]
	if _stream_cache.has(key):
		return _stream_cache[key] as AudioStream
	var path: String = _resolve_audio_path(category, track_id)
	if path.is_empty():
		return null
	var res: Resource = ResourceLoader.load(path)
	if res is AudioStream:
		_stream_cache[key] = res
		return res as AudioStream
	return null


func _load_looping_stream(category: String, track_id: StringName) -> AudioStream:
	var stream: AudioStream = _load_stream(category, track_id)
	if stream == null:
		return null
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		if wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			var est_frames: int = int(round(wav.get_length() * float(wav.mix_rate)))
			if est_frames > 0:
				wav.loop_end = est_frames
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	return stream


## Preloads every registered SFX, Ambience, and Music asset and returns missing keys (empty = 100% ok).
func preload_catalog() -> Array[String]:
	var missing: Array[String] = []
	for sid in SFX_IDS:
		if _load_stream("sfx", sid) == null:
			missing.append("sfx/" + String(sid))
		for take in range(2, int(SFX_TAKES.get(sid, 1)) + 1):
			var variant_id := StringName("%s_%d" % [sid, take])
			if _load_stream("sfx", variant_id) == null:
				missing.append("sfx/" + String(variant_id))
	for aid in AMBIENCE_IDS:
		if _load_looping_stream("ambience", aid) == null:
			missing.append("ambience/" + String(aid))
	for mid in MUSIC_IDS:
		if _load_looping_stream("music", mid) == null:
			missing.append("music/" + String(mid))
	if not missing.is_empty():
		push_warning("AudioManager: missing audio assets: %s" % ", ".join(missing))
	return missing


func get_loaded_asset_count() -> int:
	return _stream_cache.size()


# ---- Bus Volume, Mute & Settings Persistence ----

func get_bus_volume(bus_name: StringName) -> float:
	return float(bus_volumes.get(bus_name, 1.0))


func set_bus_volume(bus_name: StringName, linear_val: float, auto_save: bool = true) -> void:
	if not ALL_BUSES.has(bus_name):
		return
	var clamped: float = clampf(linear_val, 0.0, 1.0)
	bus_volumes[bus_name] = clamped
	_apply_bus_volume(bus_name)
	if auto_save:
		save_settings(settings_path)
	settings_changed.emit()


func set_muted(muted: bool, auto_save: bool = true) -> void:
	is_muted = muted
	var master_idx: int = AudioServer.get_bus_index(BUS_MASTER)
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, is_muted)
	if auto_save:
		save_settings(settings_path)
	settings_changed.emit()


func toggle_mute(auto_save: bool = true) -> bool:
	set_muted(not is_muted, auto_save)
	return is_muted


func _apply_bus_volume(bus_name: StringName) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var lin: float = clampf(float(bus_volumes.get(bus_name, 1.0)), 0.0, 1.0)
	AudioServer.set_bus_volume_db(idx, -80.0 if lin <= 0.001 else linear_to_db(lin))


func _apply_all_bus_states() -> void:
	for bus_name in ALL_BUSES:
		_apply_bus_volume(bus_name)
	var master_idx: int = AudioServer.get_bus_index(BUS_MASTER)
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, is_muted)


func save_settings(path: String = DEFAULT_SETTINGS_PATH) -> bool:
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(path):
		cfg.load(path)
	for bus_name in ALL_BUSES:
		cfg.set_value("audio", String(bus_name).to_lower(), float(bus_volumes.get(bus_name, 1.0)))
	cfg.set_value("audio", "muted", is_muted)
	var err: int = cfg.save(path)
	if err != OK:
		push_warning("AudioManager: failed to save settings to '%s' (err=%d)" % [path, err])
		return false
	return true


func load_settings(path: String = DEFAULT_SETTINGS_PATH) -> bool:
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(path):
		_apply_all_bus_states()
		return false
	var err: int = cfg.load(path)
	if err != OK:
		return false
	for bus_name in ALL_BUSES:
		var key: String = String(bus_name).to_lower()
		if cfg.has_section_key("audio", key):
			bus_volumes[bus_name] = clampf(float(cfg.get_value("audio", key, bus_volumes[bus_name])), 0.0, 1.0)
	if cfg.has_section_key("audio", "muted"):
		is_muted = bool(cfg.get_value("audio", "muted", false))
	_apply_all_bus_states()
	settings_changed.emit()
	return true


static func delete_settings(path: String = DEFAULT_SETTINGS_PATH) -> void:
	if FileAccess.file_exists(path):
		var err: Error = DirAccess.remove_absolute(path)
		if err != OK:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# ---- SFX Playback ----

func play_sfx(
	sfx_id: StringName,
	volume_db: float = 0.0,
	pitch_jitter: float = 0.06,
	min_interval_sec: float = 0.0,
	world_position: Vector3 = Vector3.INF
) -> bool:
	var stream: AudioStream = _load_stream("sfx", sfx_id)
	if stream == null:
		return false

	if min_interval_sec > 0.0:
		var now_ms: int = Time.get_ticks_msec()
		var prev_ms: int = int(_sfx_last_played_msec.get(sfx_id, -999999))
		if float(now_ms - prev_ms) * 0.001 < min_interval_sec:
			return false
		_sfx_last_played_msec[sfx_id] = now_ms

	# Draw from every take except the previous one without touching gameplay RNG.
	var count: int = int(SFX_TAKES.get(sfx_id, 1))
	if count > 1:
		var last: int = int(_sfx_last_take.get(sfx_id, 0))
		var take: int = _audio_rng.randi_range(1, count if last == 0 else count - 1)
		if last > 0 and take >= last:
			take += 1
		_sfx_last_take[sfx_id] = take
		if take > 1:
			var variant := _load_stream("sfx", StringName("%s_%d" % [sfx_id, take]))
			if variant != null:
				stream = variant

	var pitch: float = 1.0
	if pitch_jitter > 0.001:
		pitch = clampf(1.0 + _audio_rng.randf_range(-pitch_jitter, pitch_jitter), 0.65, 1.45)
	if world_position.is_finite() and get_viewport().get_camera_3d() != null:
		_play_footstep(stream, volume_db, pitch, world_position)
		return true

	var player: AudioStreamPlayer = _acquire_sfx_player()
	if player == null:
		return false
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	if _can_output_audio():
		player.play()
	return true


func _play_footstep(stream: AudioStream, volume_db: float, pitch: float, at: Vector3) -> void:
	# Project onto the screen so zoom never attenuates the whole house. The NPC
	# already supplies its own distance falloff, so only apply gentle stereo pan.
	var size := get_viewport().get_visible_rect().size
	var x := get_viewport().get_camera_3d().unproject_position(at).x
	var step := _footstep_players[_footstep_next_idx]
	_footstep_next_idx = (_footstep_next_idx + 1) % _footstep_players.size()
	step.position = Vector2(clampf(x, size.x * 0.15, size.x * 0.85), size.y * 0.5)
	step.max_distance = maxf(size.x * 3.0, 1.0)
	step.volume_db = volume_db
	step.pitch_scale = pitch
	step.stream = stream
	if _can_output_audio():
		step.play()


func _acquire_sfx_player() -> AudioStreamPlayer:
	for p in _sfx_players:
		if not p.playing:
			return p
	if _sfx_players.is_empty():
		return null
	var chosen: AudioStreamPlayer = _sfx_players[_sfx_next_idx % _sfx_players.size()]
	_sfx_next_idx = (_sfx_next_idx + 1) % _sfx_players.size()
	return chosen


# ---- Crossfading Ambience & Music ----

func set_ambience(amb_id: StringName, fade_sec: float = 1.6) -> bool:
	if amb_id == current_ambience_id:
		return true
	current_ambience_id = amb_id
	_amb_fade_rate = 1.0 / maxf(fade_sec, 0.08)

	var next_idx: int = 1 - _amb_active_idx
	if amb_id == &"":
		_amb_target_weights[0] = 0.0
		_amb_target_weights[1] = 0.0
		return true

	var stream: AudioStream = _load_looping_stream("ambience", amb_id)
	if stream == null:
		return false

	var next_p: AudioStreamPlayer = _amb_players[next_idx]
	next_p.stop()
	next_p.stream = stream
	next_p.volume_db = -80.0
	_amb_weights[next_idx] = 0.0
	_amb_target_weights[next_idx] = 1.0
	_amb_target_weights[_amb_active_idx] = 0.0
	_amb_active_idx = next_idx

	if _can_output_audio():
		next_p.play()
	return true


func set_fire_ambience_active(active: bool) -> void:
	is_fire_ambience_active = active
	_fire_target_weight = 1.0 if active else 0.0
	if active and _fire_player != null:
		if _fire_player.stream == null:
			_fire_player.stream = _load_looping_stream("ambience", &"amb_fire_crackle")
		if _can_output_audio() and _fire_player.stream != null and not _fire_player.playing:
			_fire_player.play()


func set_stove_cooking_active(active: bool) -> void:
	_stove_cooking_count = maxi(_stove_cooking_count + (1 if active else -1), 0)
	_refresh_fire_layer_from_state()


func set_music(music_id: StringName, fade_sec: float = 2.0) -> bool:
	if music_id == current_music_id:
		return true
	current_music_id = music_id
	_mus_fade_rate = 1.0 / maxf(fade_sec, 0.10)

	var next_idx: int = 1 - _mus_active_idx
	if music_id == &"":
		_mus_target_weights[0] = 0.0
		_mus_target_weights[1] = 0.0
		return true

	var stream: AudioStream = _load_looping_stream("music", music_id)
	if stream == null:
		return false

	var next_p: AudioStreamPlayer = _mus_players[next_idx]
	next_p.stop()
	next_p.stream = stream
	next_p.volume_db = -80.0
	_mus_weights[next_idx] = 0.0
	_mus_target_weights[next_idx] = 1.0
	_mus_target_weights[_mus_active_idx] = 0.0
	_mus_active_idx = next_idx

	if _can_output_audio():
		next_p.play()
	return true


func set_epilogue_theme_active(active: bool) -> void:
	_epilogue_music_override = active
	sync_environment_from_game_state()


func _process(delta: float) -> void:
	if _web_unlocked and _unlock_fade_envelope < 1.0:
		_unlock_fade_envelope = minf(_unlock_fade_envelope + delta / 1.25, 1.0)

	var env: float = _unlock_fade_envelope if _web_unlocked else 0.0
	var can_play: bool = _can_output_audio()

	# 1. Crossfade primary ambience players
	_wind_trim_db = move_toward(_wind_trim_db, _wind_target_db, delta * 2.5)
	for i in range(_amb_players.size()):
		var cur: float = _amb_weights[i]
		var tgt: float = _amb_target_weights[i]
		if not is_equal_approx(cur, tgt):
			cur = move_toward(cur, tgt, delta * _amb_fade_rate)
			_amb_weights[i] = cur
		var p: AudioStreamPlayer = _amb_players[i]
		var eff: float = cur * env
		if eff <= 0.001:
			p.volume_db = -80.0
			if tgt <= 0.001 and p.playing:
				p.stop()
		else:
			p.volume_db = AMBIENCE_BASE_DB + _wind_trim_db + linear_to_db(eff)
			if can_play and p.stream != null and not p.playing:
				p.play()

	# 2. Fade additive hearth fire crackle layer
	if _fire_player != null:
		if not is_equal_approx(_fire_weight, _fire_target_weight):
			_fire_weight = move_toward(_fire_weight, _fire_target_weight, delta * 0.85)
		var feff: float = _fire_weight * env
		if feff <= 0.001:
			_fire_player.volume_db = -80.0
			if _fire_target_weight <= 0.001 and _fire_player.playing:
				_fire_player.stop()
		else:
			_fire_player.volume_db = FIRE_BASE_DB + linear_to_db(feff)
			if can_play and _fire_player.stream != null and not _fire_player.playing:
				_fire_player.play()

	# 3. Crossfade music players
	for i in range(_mus_players.size()):
		var cur: float = _mus_weights[i]
		var tgt: float = _mus_target_weights[i]
		if not is_equal_approx(cur, tgt):
			cur = move_toward(cur, tgt, delta * _mus_fade_rate)
			_mus_weights[i] = cur
		var mp: AudioStreamPlayer = _mus_players[i]
		var meff: float = cur * env
		if meff <= 0.001:
			mp.volume_db = -80.0
			if tgt <= 0.001 and mp.playing:
				mp.stop()
		else:
			mp.volume_db = MUSIC_BASE_DB + linear_to_db(meff)
			if can_play and mp.stream != null and not mp.playing:
				mp.play()


# ---- Automatic Reactive GameState Synchronization ----

func sync_environment_from_game_state() -> void:
	_wind_target_db = 0.0
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or gs.run_state == null:
		set_ambience(&"amb_day_overcast", 1.2)
		set_music(&"bgm_day_shelter", 1.8)
		set_fire_ambience_active(false)
		return

	var rs: RunState = gs.run_state
	var is_epilogue: bool = _epilogue_music_override or not rs.campaign_outcome.is_empty() or not rs.has_any_alive_survivor() or rs.is_victory_reached()
	if is_epilogue:
		set_ambience(&"amb_day_overcast", 2.0)
		set_music(&"bgm_epilogue", 2.2)
		set_fire_ambience_active(false)
		return

	if gs.is_night_scavenge_active():
		_stove_cooking_count = 0
		set_ambience(&"amb_night_rain", 1.6)
		set_music(&"bgm_night_tension", 2.0)
		set_fire_ambience_active(false)
		return

	_wind_target_db = -2.5 * rs.get_patched_breach_count()
	var target_amb: StringName = &"amb_cold_wave" if rs.is_cold_wave_day() else &"amb_day_overcast"
	set_ambience(target_amb, 1.8)
	set_music(&"bgm_day_shelter", 2.2)
	_refresh_fire_layer_from_state()


func _refresh_fire_layer_from_state() -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or gs.run_state == null or gs.is_night_scavenge_active():
		set_fire_ambience_active(false)
		return
	var has_lit_heater: bool = not gs.run_state.get_lit_heater_fuels().is_empty()
	set_fire_ambience_active(has_lit_heater or _stove_cooking_count > 0)


func _on_game_mode_changed(_mode: int, _location_id: StringName) -> void:
	_epilogue_music_override = false
	sync_environment_from_game_state()


func _on_temperature_changed(_indoor_c: float, _outside_c: float, _is_cold_wave: bool) -> void:
	sync_environment_from_game_state()


func _on_facility_runtime_changed(_slot_id: StringName) -> void:
	_refresh_fire_layer_from_state()


func _on_facility_built(_slot_id: StringName, _facility_type: StringName) -> void:
	play_sfx(&"build_hammer", -1.5, 0.05, 0.15)
	_refresh_fire_layer_from_state()


func _on_breach_patched(_breach_id: StringName) -> void:
	play_sfx(&"build_hammer", -1.0, 0.05, 0.15)
	sync_environment_from_game_state()


func _on_door_state_changed(_door_id: StringName, is_open: bool) -> void:
	play_sfx(&"door_open" if is_open else &"door_close", -2.5, 0.07, 0.08)


func _on_peek_state_changed(_door_id: StringName, _room_id: String, active: bool) -> void:
	if active:
		play_sfx(&"door_peek", -3.0, 0.06, 0.12)


func _on_visitor_state_changed(vs: Dictionary) -> void:
	if vs.is_empty():
		return
	var status: String = String(vs.get("status", "none"))
	var eid: String = String(vs.get("event_id", ""))
	var day_n: int = int(vs.get("day", 0))
	if status == "waiting" and not eid.is_empty():
		var knock_key: String = "%d:%s" % [day_n, eid]
		if knock_key != _last_knocked_visitor_key:
			_last_knocked_visitor_key = knock_key
			play_sfx(&"front_door_knock", 0.5, 0.03, 0.4)


func _on_campaign_ended(_outcome: String) -> void:
	_epilogue_music_override = true
	sync_environment_from_game_state()


func _on_day_started(_day: int, _report: Array[String]) -> void:
	_last_knocked_visitor_key = ""
	sync_environment_from_game_state()
