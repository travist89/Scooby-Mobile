class_name VehicleAudioController
extends Node3D

const _AudioProfile := preload("res://src/audio/vehicle_audio_profile.gd")

const BUS_ENGINE: StringName = &"Engine"
const BUS_SURFACE: StringName = &"TireSurface"
const BUS_SFX: StringName = &"SFX"
const BUS_UI: StringName = &"UI"

const MIX_RATE: float = 22050.0
const BUFFER_LENGTH: float = 0.08
const SURFACE_POOL_SIZE: int = 4
const SFX_POOL_SIZE: int = 4

const SNOW_STEP_PATHS: Array[String] = [
	"res://assets/audio/surface/snow_step_01.ogg",
	"res://assets/audio/surface/snow_step_02.ogg",
	"res://assets/audio/surface/snow_step_03.ogg",
	"res://assets/audio/surface/snow_step_04.ogg",
]
const STONE_SCRAPE_PATHS: Array[String] = [
	"res://assets/audio/surface/stone_scrape_01.ogg",
	"res://assets/audio/surface/stone_scrape_02.ogg",
]
const STONE_STEP_PATHS: Array[String] = [
	"res://assets/audio/surface/stone_step_01.ogg",
	"res://assets/audio/surface/stone_step_02.ogg",
	"res://assets/audio/surface/stone_step_03.ogg",
	"res://assets/audio/surface/stone_step_04.ogg",
]
const METAL_STEP_PATHS: Array[String] = [
	"res://assets/audio/surface/metal_step_01.ogg",
	"res://assets/audio/surface/metal_step_02.ogg",
	"res://assets/audio/surface/metal_step_03.ogg",
]
const CRUMBLE_PATHS: Array[String] = [
	"res://assets/audio/sfx/crumble_01.ogg",
	"res://assets/audio/sfx/crumble_02.ogg",
]
const SLIP_SLIDE_PATHS: Array[String] = [
	"res://assets/audio/sfx/slip_slide.ogg",
]
const WATER_SPLASH_PATHS: Array[String] = [
	"res://assets/audio/sfx/water_splash_01.ogg",
	"res://assets/audio/sfx/water_splash_02.ogg",
]
const WATER_RIP_PATHS: Array[String] = [
	"res://assets/audio/sfx/water_rip.ogg",
]
const SPLAT_PATHS: Array[String] = [
	"res://assets/audio/sfx/splat_01.ogg",
	"res://assets/audio/sfx/splat_02.ogg",
]
const GEYSER_BLAST_PATHS: Array[String] = [
	"res://assets/audio/sfx/geyser_blast_01.ogg",
	"res://assets/audio/sfx/geyser_blast_02.ogg",
]
const THUD_HEAVY_PATHS: Array[String] = [
	"res://assets/audio/sfx/thud_heavy_01.ogg",
	"res://assets/audio/sfx/thud_heavy_02.ogg",
	"res://assets/audio/sfx/thud_heavy_03.ogg",
]
const CREAK_PATHS: Array[String] = [
	"res://assets/audio/sfx/creak_01.ogg",
	"res://assets/audio/sfx/creak_02.ogg",
	"res://assets/audio/sfx/creak_03.ogg",
]
const HANDBRAKE_RATCHET_PATH: String = "res://assets/audio/ui/switch.ogg"

var _vehicle: RallyVehicle
var _profile: Dictionary = _AudioProfile.get_profile_for_prototype(&"awd_viscous_rally")

var _engine_player: AudioStreamPlayer
var _surface_players: Array[AudioStreamPlayer] = []
var _sfx_players: Array[AudioStreamPlayer] = []
var _surface_pool_idx: int = 0
var _sfx_pool_idx: int = 0

# Loaded audio banks
var _snow_steps: Array[AudioStream] = []
var _stone_scrapes: Array[AudioStream] = []
var _stone_steps: Array[AudioStream] = []
var _metal_steps: Array[AudioStream] = []
var _crumbles: Array[AudioStream] = []
var _slip_slides: Array[AudioStream] = []
var _water_splashes: Array[AudioStream] = []
var _water_rips: Array[AudioStream] = []
var _splats: Array[AudioStream] = []
var _geyser_blasts: Array[AudioStream] = []
var _thuds: Array[AudioStream] = []
var _creaks: Array[AudioStream] = []
var _handbrake_ratchet: AudioStream

# Engine synthesizer state (pure harmonic waves, zero white-noise/static loops)
var _phase: float = 0.0
var _lope_phase: float = 0.0
var _turbo_phase: float = 0.0
var _gear_phase: float = 0.0
var _lp_state: float = 0.0
var _smooth_rpm: float = 850.0
var _smooth_throttle: float = 0.0
var _smooth_boost: float = 0.0
var _smooth_speed: float = 0.0
var _smooth_gain: float = 0.0
var _smooth_gear_whine: float = 0.0

# Foley & mechanical edge-tracking / pacing state
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _surface_timer: float = 0.0
var _slide_timer: float = 0.0
var _last_gear: int = 1
var _last_handbrake: bool = false
var _last_boost: float = 0.0
var _last_throttle: float = 0.0
var _last_grounded_count: int = 4
var _prev_max_load: float = 0.0
var _bov_cooldown: float = 0.0
var _thud_cooldown: float = 0.0
var _creak_cooldown: float = 0.0
var _flutter_remaining: int = 0
var _flutter_timer: float = 0.0
var _flutter_pitch: float = 1.6
var _flutter_vol_db: float = -6.0
var _initialized: bool = false


func _ready() -> void:
	_rng.randomize()
	_ensure_buses()
	_load_audio_banks()
	_build_players()
	_initialized = true
	if _vehicle != null:
		_apply_vehicle_profile()


func _ensure_buses() -> void:
	_ensure_single_bus(BUS_ENGINE, -6.0)
	_ensure_single_bus(BUS_SURFACE, -4.0)
	_ensure_single_bus(BUS_SFX, -3.0)
	_ensure_single_bus(BUS_UI, -5.0)


func _ensure_single_bus(bus_name: StringName, volume_db: float) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	var idx: int = AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_volume_db(idx, volume_db)
	AudioServer.set_bus_send(idx, &"Master")


func _load_stream_bank(paths: Array[String]) -> Array[AudioStream]:
	var bank: Array[AudioStream] = []
	for p in paths:
		var s := load(p) as AudioStream
		if s != null:
			bank.append(s)
	return bank


func _load_audio_banks() -> void:
	_snow_steps = _load_stream_bank(SNOW_STEP_PATHS)
	_stone_scrapes = _load_stream_bank(STONE_SCRAPE_PATHS)
	_stone_steps = _load_stream_bank(STONE_STEP_PATHS)
	_metal_steps = _load_stream_bank(METAL_STEP_PATHS)
	_crumbles = _load_stream_bank(CRUMBLE_PATHS)
	_slip_slides = _load_stream_bank(SLIP_SLIDE_PATHS)
	_water_splashes = _load_stream_bank(WATER_SPLASH_PATHS)
	_water_rips = _load_stream_bank(WATER_RIP_PATHS)
	_splats = _load_stream_bank(SPLAT_PATHS)
	_geyser_blasts = _load_stream_bank(GEYSER_BLAST_PATHS)
	_thuds = _load_stream_bank(THUD_HEAVY_PATHS)
	_creaks = _load_stream_bank(CREAK_PATHS)
	_handbrake_ratchet = load(HANDBRAKE_RATCHET_PATH) as AudioStream


func _build_players() -> void:
	_engine_player = AudioStreamPlayer.new()
	_engine_player.name = "EngineSynthPlayer"
	_engine_player.bus = BUS_ENGINE
	_engine_player.volume_db = 0.0
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = BUFFER_LENGTH
	_engine_player.stream = gen
	add_child(_engine_player)
	if _engine_player.is_inside_tree():
		_engine_player.play()

	_surface_players.clear()
	for i in range(SURFACE_POOL_SIZE):
		var sp := AudioStreamPlayer.new()
		sp.name = "SurfacePlayer_%d" % i
		sp.bus = BUS_SURFACE
		add_child(sp)
		_surface_players.append(sp)

	_sfx_players.clear()
	for i in range(SFX_POOL_SIZE):
		var xp := AudioStreamPlayer.new()
		xp.name = "MechSfxPlayer_%d" % i
		xp.bus = BUS_SFX
		add_child(xp)
		_sfx_players.append(xp)


func set_vehicle(v: RallyVehicle) -> void:
	if _vehicle != null and is_instance_valid(_vehicle):
		if _vehicle.prototype_changed.is_connected(_on_prototype_changed):
			_vehicle.prototype_changed.disconnect(_on_prototype_changed)

	_vehicle = v
	if _vehicle != null and is_instance_valid(_vehicle):
		if not _vehicle.prototype_changed.is_connected(_on_prototype_changed):
			_vehicle.prototype_changed.connect(_on_prototype_changed)
		_apply_vehicle_profile()
		_sync_edge_state()


func _on_prototype_changed(_proto_idx: int, proto: VehiclePrototypeResource) -> void:
	if proto != null:
		_profile = _AudioProfile.get_profile_for_prototype(proto.id, proto.engine_spec)
	else:
		_apply_vehicle_profile()
	_flutter_remaining = 0
	_bov_cooldown = 0.25


func _apply_vehicle_profile() -> void:
	if _vehicle != null and _vehicle.active_prototype != null:
		var proto: VehiclePrototypeResource = _vehicle.active_prototype
		_profile = _AudioProfile.get_profile_for_prototype(proto.id, proto.engine_spec)
	else:
		_profile = _AudioProfile.get_profile_for_prototype(&"awd_viscous_rally")


func _sync_edge_state() -> void:
	if _vehicle == null:
		return
	if _vehicle.engine_sim != null:
		_last_gear = _vehicle.engine_sim.current_gear
		_last_boost = _vehicle.engine_sim.boost_factor
		_smooth_rpm = _vehicle.engine_sim.rpm
	_last_handbrake = _vehicle.handbrake_input
	_last_throttle = _vehicle.throttle_input
	_flutter_remaining = 0
	_prev_max_load = 0.0
	_last_grounded_count = 0
	for w in _vehicle.wheels:
		if w != null and w.is_grounded:
			_last_grounded_count += 1
			_prev_max_load = maxf(_prev_max_load, w.normal_load)


func _process(dt: float) -> void:
	if not _initialized or _vehicle == null or not is_instance_valid(_vehicle):
		return

	var clamped_dt: float = clampf(dt, 0.0, 0.1)
	_bov_cooldown = maxf(0.0, _bov_cooldown - clamped_dt)
	_thud_cooldown = maxf(0.0, _thud_cooldown - clamped_dt)
	_creak_cooldown = maxf(0.0, _creak_cooldown - clamped_dt)

	var speed_mps: float = _vehicle.get_speed_mps()
	var is_driving: bool = _vehicle.is_player_driving
	var rpm: float = 850.0
	var boost: float = 0.0
	var gear: int = 1
	var throttle: float = _vehicle.throttle_input if is_driving else 0.0

	if _vehicle.engine_sim != null:
		rpm = _vehicle.engine_sim.rpm
		boost = _vehicle.engine_sim.boost_factor
		gear = _vehicle.engine_sim.current_gear

	_fill_engine_buffer(rpm, throttle, boost, speed_mps, is_driving, clamped_dt)
	_update_surface_foley(speed_mps, clamped_dt)
	_update_mechanical_sfx(gear, boost, throttle, _vehicle.handbrake_input, clamped_dt)

	_last_gear = gear
	_last_boost = boost
	_last_throttle = throttle
	_last_handbrake = _vehicle.handbrake_input


func _fill_engine_buffer(
	rpm: float,
	throttle: float,
	boost: float,
	speed_mps: float,
	is_driving: bool,
	dt: float
) -> void:
	if _engine_player == null or not _engine_player.is_inside_tree():
		return
	if not _engine_player.playing:
		_engine_player.play()
		if not _engine_player.playing:
			return
	var pb := _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var frames: int = pb.get_frames_available()
	if frames <= 0:
		return

	var smooth_t: float = minf(1.0, dt * 16.0)
	var prev_rpm: float = _smooth_rpm
	var prev_throttle: float = _smooth_throttle
	var prev_boost: float = _smooth_boost
	var prev_gain: float = _smooth_gain
	var prev_gear_whine: float = _smooth_gear_whine

	var idle_vol: float = float(_profile["idle_vol"])
	var drive_vol: float = float(_profile["drive_vol"])
	var target_gain: float = lerpf(idle_vol, drive_vol, clampf(throttle * 0.8 + (rpm - 850.0) / 8000.0 * 0.35, 0.0, 1.0))
	if not is_driving:
		# Quiet idle murmur when player steps out of the vehicle
		target_gain = idle_vol * 0.32

	var gear_whine_coeff: float = float(_profile["gear_whine"])
	var target_gear_whine: float = 0.0
	if is_driving and speed_mps > 1.0 and gear_whine_coeff > 0.001:
		target_gear_whine = clampf((speed_mps - 1.0) / 30.0, 0.0, 1.0) * gear_whine_coeff * (0.45 + 0.55 * throttle)

	_smooth_rpm = lerpf(_smooth_rpm, rpm, smooth_t)
	_smooth_throttle = lerpf(_smooth_throttle, throttle, smooth_t)
	_smooth_boost = lerpf(_smooth_boost, boost, smooth_t)
	_smooth_speed = lerpf(_smooth_speed, speed_mps, smooth_t)
	_smooth_gain = lerpf(_smooth_gain, target_gain, minf(1.0, dt * 10.0))
	_smooth_gear_whine = lerpf(_smooth_gear_whine, target_gear_whine, minf(1.0, dt * 10.0))

	var firing_order: float = float(_profile["firing_order"])
	var uneven_pulse: float = float(_profile["uneven_pulse"])
	var sub_gain: float = float(_profile["sub_gain"])
	var mid_gain: float = float(_profile["mid_gain"])
	var top_gain: float = float(_profile["top_gain"])
	var turbo_whine_gain: float = float(_profile["turbo_whine"])
	var pitch_scale: float = float(_profile["pitch_scale"])
	var rasp_drive: float = float(_profile.get("rasp_drive", 1.75))
	var crossplane_burble: float = float(_profile.get("crossplane_burble", 0.0))

	var inv_mix: float = 1.0 / MIX_RATE
	var inv_frames: float = 1.0 / float(frames)

	for i in range(frames):
		var frac: float = float(i) * inv_frames
		var cur_rpm: float = lerpf(prev_rpm, _smooth_rpm, frac)
		var cur_thr: float = lerpf(prev_throttle, _smooth_throttle, frac)
		var cur_boost: float = lerpf(prev_boost, _smooth_boost, frac)
		var cur_gain: float = lerpf(prev_gain, _smooth_gain, frac)
		var cur_gw: float = lerpf(prev_gear_whine, _smooth_gear_whine, frac)

		var fund_hz: float = maxf(18.0, (cur_rpm / 60.0) * firing_order * pitch_scale)
		_phase = wrapf(_phase + fund_hz * TAU * inv_mix, 0.0, TAU * 2.0)
		_lope_phase = wrapf(_lope_phase + (fund_hz * 0.5) * TAU * inv_mix, 0.0, TAU * 2.0)

		# Unequal-length exhaust pulse modulation (boxer chug, V8 lope, 5-cyl warble)
		var lope: float = 1.0 + uneven_pulse * (0.48 * sin(_lope_phase) + 0.18 * sin(_lope_phase * 2.0 + 0.7))
		var pm_phase: float = _phase + uneven_pulse * 0.36 * sin(_lope_phase)

		var sub_w: float = sin(pm_phase * 0.5) * sub_gain
		var fund_w: float = sin(pm_phase) * mid_gain
		var h2_w: float = sin(pm_phase * 2.0 + 0.35) * (mid_gain * 0.52)
		var h3_w: float = sin(pm_phase * 3.0 + 0.90) * (top_gain * 0.42 * (0.4 + 0.6 * cur_thr))
		var h4_w: float = sin(pm_phase * 4.0) * (top_gain * 0.24 * cur_thr)

		# Cross-plane V8 4th-order rumble accent
		var burble: float = 1.0
		if crossplane_burble > 0.001:
			burble = 1.0 + crossplane_burble * 0.30 * sin(_lope_phase * 0.5)

		var raw: float = (sub_w + fund_w + h2_w + h3_w + h4_w) * lope * burble
		var drive: float = lerpf(1.15, rasp_drive, clampf(cur_thr * 0.7 + cur_rpm / 7500.0 * 0.3, 0.0, 1.0))
		var shaped: float = tanh(raw * drive)

		# Gentle throttle-responsive low-pass smoothing (warm idle, opens up on power)
		var lp_alpha: float = clampf(0.18 + 0.34 * cur_thr + (cur_rpm / 9000.0) * 0.24, 0.14, 0.78)
		_lp_state += (shaped - _lp_state) * lp_alpha
		var sample: float = _lp_state * cur_gain

		# Pure tonal turbo spool whistle (zero hiss/static)
		if turbo_whine_gain > 0.001 and cur_boost > 0.02:
			var turbo_hz: float = lerpf(920.0, 3100.0, clampf(cur_boost * 0.78 + cur_rpm / 8000.0 * 0.22, 0.0, 1.0))
			_turbo_phase = wrapf(_turbo_phase + turbo_hz * TAU * inv_mix, 0.0, TAU)
			sample += (sin(_turbo_phase) * 0.78 + sin(_turbo_phase * 1.5) * 0.22) * cur_boost * turbo_whine_gain * 0.22

		# Straight-cut rally / transfer-case gear whine (only when moving)
		if cur_gw > 0.001:
			var gw_hz: float = clampf(260.0 + _smooth_speed * 26.0 + cur_rpm * 0.05, 220.0, 1850.0)
			_gear_phase = wrapf(_gear_phase + gw_hz * TAU * inv_mix, 0.0, TAU)
			sample += (sin(_gear_phase) * 0.72 + sin(_gear_phase * 2.0) * 0.28) * cur_gw * 0.26

		sample = clampf(sample, -0.85, 0.85)
		pb.push_frame(Vector2(sample, sample))


func _update_surface_foley(speed_mps: float, dt: float) -> void:
	var grounded_count: int = 0
	var max_slip: float = 0.0
	var dominant_surface: int = SurfaceMaterialResource.SurfaceType.DRY_ASPHALT
	var max_fluid_depth: float = 0.0
	var best_priority: int = -1

	for w in _vehicle.wheels:
		if w == null or not w.is_grounded:
			continue
		grounded_count += 1
		var slip_mag: float = maxf(absf(w.slip_ratio), absf(w.slip_angle_deg) / 28.0)
		max_slip = maxf(max_slip, slip_mag)
		max_fluid_depth = maxf(max_fluid_depth, w.current_fluid_depth_m)

		var prio: int = _surface_priority(w.current_surface_type)
		if prio > best_priority:
			best_priority = prio
			dominant_surface = w.current_surface_type

	# STRICT ZERO-NOISE GATE: silent when airborne or stationary with no slip
	if grounded_count == 0 or (speed_mps <= 1.0 and max_slip <= 0.25):
		_surface_timer = 0.0
		_slide_timer = 0.0
		return

	var splash_gain: float = float(_profile.get("splash_gain", 1.0))
	var speed_t: float = clampf((speed_mps - 1.0) / 22.0, 0.0, 1.0)
	var slip_t: float = clampf((max_slip - 0.20) / 1.1, 0.0, 1.0)

	_surface_timer -= dt
	_slide_timer -= dt

	match dominant_surface:
		SurfaceMaterialResource.SurfaceType.DRY_ASPHALT:
			# Dry tarmac ONLY plays foley under meaningful slip (no constant tire hiss!)
			if max_slip > 0.25 and _slide_timer <= 0.0:
				var vol_db: float = lerpf(-16.0, -5.0, slip_t)
				var pitch: float = _rng.randf_range(0.88, 1.18) + speed_t * 0.14
				if _rng.randf() < 0.65:
					_play_surface_from_bank(_slip_slides, vol_db, pitch)
				else:
					_play_surface_from_bank(_stone_scrapes, vol_db - 2.0, pitch * 1.15)
				_slide_timer = lerpf(0.32, 0.14, slip_t)

		SurfaceMaterialResource.SurfaceType.DIRT_GRAVEL:
			if speed_mps > 1.0 and _surface_timer <= 0.0:
				var vol_db: float = lerpf(-17.0, -6.5, speed_t) + slip_t * 2.5
				var pitch: float = lerpf(0.85, 1.28, speed_t) * _rng.randf_range(0.92, 1.08)
				_play_surface_from_bank(_stone_steps, vol_db, pitch)
				_surface_timer = lerpf(0.30, 0.09, speed_t)
			if max_slip > 0.25 and _slide_timer <= 0.0:
				var g_vol_db: float = lerpf(-15.0, -6.0, slip_t) + linear_to_db(maxf(splash_gain, 0.5)) * 0.35
				_play_surface_from_bank(_crumbles, g_vol_db, _rng.randf_range(0.85, 1.18))
				_slide_timer = lerpf(0.34, 0.16, slip_t)

		SurfaceMaterialResource.SurfaceType.WET_PUDDLE:
			if _surface_timer <= 0.0:
				var depth_boost: float = clampf(max_fluid_depth / 0.06, 0.4, 1.3)
				var w_vol_db: float = lerpf(-13.0, -2.5, speed_t) + linear_to_db(maxf(splash_gain * depth_boost, 0.5)) * 0.5
				if speed_mps > 3.5 or _rng.randf() < 0.7:
					_play_surface_from_bank(_water_splashes, clampf(w_vol_db, -20.0, -1.0), _rng.randf_range(0.86, 1.16))
				else:
					_play_surface_from_bank(_water_rips, clampf(w_vol_db - 2.0, -22.0, -2.0), _rng.randf_range(0.90, 1.14))
				_surface_timer = lerpf(0.28, 0.10, speed_t)

		SurfaceMaterialResource.SurfaceType.MUD_BOG, SurfaceMaterialResource.SurfaceType.SLUSH_RIDGE:
			if _surface_timer <= 0.0:
				var m_vol_db: float = lerpf(-14.0, -3.5, maxf(speed_t, slip_t * 0.7)) + linear_to_db(maxf(splash_gain, 0.5)) * 0.55
				if _rng.randf() < 0.58:
					_play_surface_from_bank(_splats, clampf(m_vol_db, -20.0, -1.0), _rng.randf_range(0.76, 1.12))
				else:
					_play_surface_from_bank(_water_splashes, clampf(m_vol_db - 1.5, -22.0, -2.0), _rng.randf_range(0.72, 0.98))
				_surface_timer = lerpf(0.32, 0.12, maxf(speed_t, slip_t * 0.8))

		SurfaceMaterialResource.SurfaceType.PACKED_SNOW, SurfaceMaterialResource.SurfaceType.BLACK_ICE:
			if speed_mps > 1.0 and _surface_timer <= 0.0:
				var s_vol_db: float = lerpf(-18.0, -7.5, speed_t)
				var s_pitch: float = lerpf(0.88, 1.24, speed_t) * _rng.randf_range(0.92, 1.08)
				_play_surface_from_bank(_snow_steps, s_vol_db, s_pitch)
				_surface_timer = lerpf(0.32, 0.11, speed_t)
			if max_slip > 0.25 and _slide_timer <= 0.0:
				var ice_bias: float = 2.0 if dominant_surface == SurfaceMaterialResource.SurfaceType.BLACK_ICE else 0.0
				var sc_vol_db: float = lerpf(-16.0, -6.5, slip_t) + ice_bias
				_play_surface_from_bank(_stone_scrapes, clampf(sc_vol_db, -22.0, -2.5), _rng.randf_range(1.05, 1.42))
				_slide_timer = lerpf(0.36, 0.16, slip_t)


func _surface_priority(surface_type: int) -> int:
	match surface_type:
		SurfaceMaterialResource.SurfaceType.WET_PUDDLE:
			return 5
		SurfaceMaterialResource.SurfaceType.MUD_BOG:
			return 4
		SurfaceMaterialResource.SurfaceType.SLUSH_RIDGE:
			return 3
		SurfaceMaterialResource.SurfaceType.BLACK_ICE, SurfaceMaterialResource.SurfaceType.PACKED_SNOW:
			return 2
		SurfaceMaterialResource.SurfaceType.DIRT_GRAVEL:
			return 1
		_:
			return 0


func _update_mechanical_sfx(
	gear: int,
	boost: float,
	throttle: float,
	handbrake: bool,
	dt: float
) -> void:
	# 1. Gear shift clunk / light click
	var gear_changed: bool = (gear != _last_gear)
	if gear_changed:
		var shift_gain: float = float(_profile.get("shift_clunk_gain", 0.65))
		var shift_pitch: float = float(_profile.get("shift_pitch", 1.0)) * _rng.randf_range(0.94, 1.06)
		var shift_db: float = clampf(-9.0 + linear_to_db(maxf(shift_gain, 0.1)), -22.0, -2.0)
		_play_sfx_from_bank(_metal_steps, shift_db, shift_pitch)

	# 2. Turbo BOV release / flutter on throttle lift or upshift from boost > 0.35
	var bov_gain: float = float(_profile["bov_gain"])
	var lifted_from_boost: bool = (throttle < 0.25 and _last_throttle >= 0.35 and _last_boost > 0.35)
	var shifted_under_boost: bool = (gear_changed and gear > _last_gear and maxf(boost, _last_boost) > 0.35)
	if bov_gain > 0.05 and _bov_cooldown <= 0.0 and (lifted_from_boost or shifted_under_boost):
		var bov_pitch: float = float(_profile.get("bov_pitch", 1.55)) * _rng.randf_range(0.95, 1.06)
		var bov_db: float = clampf(-7.5 + linear_to_db(maxf(bov_gain, 0.15)), -18.0, -1.5)
		_play_sfx_from_bank(_geyser_blasts, bov_db, bov_pitch)
		if bool(_profile.get("bov_flutter", false)):
			_flutter_remaining = 2
			_flutter_timer = 0.085
			_flutter_pitch = bov_pitch * 1.08
			_flutter_vol_db = bov_db - 2.5
		_bov_cooldown = 0.45

	if _flutter_remaining > 0:
		_flutter_timer -= dt
		if _flutter_timer <= 0.0:
			_play_sfx_from_bank(_geyser_blasts, _flutter_vol_db, _flutter_pitch)
			_flutter_remaining -= 1
			_flutter_timer = 0.09
			_flutter_pitch *= 0.94
			_flutter_vol_db -= 3.5

	# 3. Handbrake ratchet on rising edge
	if handbrake and not _last_handbrake and _handbrake_ratchet != null:
		_play_sfx_stream(_handbrake_ratchet, -6.5, _rng.randf_range(0.92, 1.06))

	# 4. Suspension hard impact / bumpstop thud & soft chassis creak
	var grounded_count: int = 0
	var max_load: float = 0.0
	var in_rough_fluid: bool = false
	for w in _vehicle.wheels:
		if w == null or not w.is_grounded:
			continue
		grounded_count += 1
		max_load = maxf(max_load, w.normal_load)
		if w.current_surface_type == SurfaceMaterialResource.SurfaceType.MUD_BOG or w.current_surface_type == SurfaceMaterialResource.SurfaceType.SLUSH_RIDGE:
			in_rough_fluid = true

	var load_delta: float = max_load - _prev_max_load
	var landed_hard: bool = (_last_grounded_count == 0 and grounded_count > 0 and max_load > 4500.0)
	if _thud_cooldown <= 0.0 and (load_delta > 8500.0 or landed_hard):
		var thud_gain: float = float(_profile.get("thud_gain", 0.85))
		var intensity: float = clampf(maxf(load_delta, max_load * 0.65) / 16000.0, 0.35, 1.0)
		var thud_db: float = clampf(-11.0 + intensity * 6.0 + linear_to_db(maxf(thud_gain, 0.2)) * 0.6, -20.0, -1.5)
		_play_sfx_from_bank(_thuds, thud_db, _rng.randf_range(0.80, 1.08))
		_thud_cooldown = 0.24

	# Soft chassis creak when lifted or bouncing through heavy mud/slush
	var want_creak: bool = (_vehicle.is_lifted or in_rough_fluid) and (load_delta > 2800.0 or (_last_grounded_count > grounded_count))
	if _creak_cooldown <= 0.0 and want_creak and _vehicle.get_speed_mps() > 0.8:
		var creak_gain: float = float(_profile.get("creak_gain", 0.55))
		var creak_db: float = clampf(-15.5 + linear_to_db(maxf(creak_gain, 0.2)) * 0.6, -24.0, -6.0)
		_play_sfx_from_bank(_creaks, creak_db, _rng.randf_range(0.82, 1.12))
		_creak_cooldown = 0.85

	_prev_max_load = max_load
	_last_grounded_count = grounded_count


func _play_surface_from_bank(bank: Array[AudioStream], volume_db: float, pitch_scale: float) -> void:
	if bank.is_empty() or _surface_players.is_empty():
		return
	var stream: AudioStream = bank[_rng.randi_range(0, bank.size() - 1)]
	var p: AudioStreamPlayer = _surface_players[_surface_pool_idx]
	_surface_pool_idx = (_surface_pool_idx + 1) % _surface_players.size()
	if not p.is_inside_tree():
		return
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = maxf(0.25, pitch_scale)
	p.play()


func _play_sfx_from_bank(bank: Array[AudioStream], volume_db: float, pitch_scale: float) -> void:
	if bank.is_empty():
		return
	var stream: AudioStream = bank[_rng.randi_range(0, bank.size() - 1)]
	_play_sfx_stream(stream, volume_db, pitch_scale)


func _play_sfx_stream(stream: AudioStream, volume_db: float, pitch_scale: float) -> void:
	if stream == null or _sfx_players.is_empty():
		return
	var p: AudioStreamPlayer = _sfx_players[_sfx_pool_idx]
	_sfx_pool_idx = (_sfx_pool_idx + 1) % _sfx_players.size()
	if not p.is_inside_tree():
		return
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = maxf(0.25, pitch_scale)
	p.play()


static func get_referenced_audio_paths() -> Array[String]:
	var paths: Array[String] = []
	paths.append_array(SNOW_STEP_PATHS)
	paths.append_array(STONE_SCRAPE_PATHS)
	paths.append_array(STONE_STEP_PATHS)
	paths.append_array(METAL_STEP_PATHS)
	paths.append_array(CRUMBLE_PATHS)
	paths.append_array(SLIP_SLIDE_PATHS)
	paths.append_array(WATER_SPLASH_PATHS)
	paths.append_array(WATER_RIP_PATHS)
	paths.append_array(SPLAT_PATHS)
	paths.append_array(GEYSER_BLAST_PATHS)
	paths.append_array(THUD_HEAVY_PATHS)
	paths.append_array(CREAK_PATHS)
	paths.append(HANDBRAKE_RATCHET_PATH)
	return paths
