class_name UiAudioManager
extends Node

const BUS_ENGINE: StringName = &"Engine"
const BUS_SURFACE: StringName = &"TireSurface"
const BUS_SFX: StringName = &"SFX"
const BUS_UI: StringName = &"UI"

const POOL_SIZE: int = 3

const CLICK_01_PATH: String = "res://assets/audio/ui/click_01.ogg"
const CLICK_02_PATH: String = "res://assets/audio/ui/click_02.ogg"
const SWITCH_PATH: String = "res://assets/audio/ui/switch.ogg"
const TOGGLE_ON_PATH: String = "res://assets/audio/ui/toggle_on.ogg"
const TOGGLE_OFF_PATH: String = "res://assets/audio/ui/toggle_off.ogg"
const MENU_OPEN_PATH: String = "res://assets/audio/ui/menu_open.ogg"
const MENU_CLOSE_PATH: String = "res://assets/audio/ui/menu_close.ogg"
const CONFIRM_PATH: String = "res://assets/audio/ui/confirm.ogg"
const BACK_PATH: String = "res://assets/audio/ui/back.ogg"

const CLIP_CLICK_01: AudioStream = preload("res://assets/audio/ui/click_01.ogg")
const CLIP_CLICK_02: AudioStream = preload("res://assets/audio/ui/click_02.ogg")
const CLIP_SWITCH: AudioStream = preload("res://assets/audio/ui/switch.ogg")
const CLIP_TOGGLE_ON: AudioStream = preload("res://assets/audio/ui/toggle_on.ogg")
const CLIP_TOGGLE_OFF: AudioStream = preload("res://assets/audio/ui/toggle_off.ogg")
const CLIP_MENU_OPEN: AudioStream = preload("res://assets/audio/ui/menu_open.ogg")
const CLIP_MENU_CLOSE: AudioStream = preload("res://assets/audio/ui/menu_close.ogg")
const CLIP_CONFIRM: AudioStream = preload("res://assets/audio/ui/confirm.ogg")
const CLIP_BACK: AudioStream = preload("res://assets/audio/ui/back.ogg")

var _players: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _click_toggle: bool = false


func _ready() -> void:
	_ensure_buses()
	_players.clear()
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "UiPlayer_%d" % i
		p.bus = BUS_UI
		add_child(p)
		_players.append(p)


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


func _play(clip: AudioStream, volume_db: float = -2.0, pitch_scale: float = 1.0) -> void:
	if clip == null or _players.is_empty():
		return
	var p: AudioStreamPlayer = _players[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _players.size()
	if not p.is_inside_tree():
		return
	p.stream = clip
	p.volume_db = volume_db
	p.pitch_scale = pitch_scale
	p.play()


func play_click() -> void:
	_click_toggle = not _click_toggle
	var clip: AudioStream = CLIP_CLICK_01 if _click_toggle else CLIP_CLICK_02
	_play(clip, -3.0, 1.0 if _click_toggle else 1.04)


func play_switch() -> void:
	_play(CLIP_SWITCH, -2.5, 1.0)


func play_toggle(on: bool) -> void:
	_play(CLIP_TOGGLE_ON if on else CLIP_TOGGLE_OFF, -2.0, 1.0)


func play_menu(open: bool) -> void:
	_play(CLIP_MENU_OPEN if open else CLIP_MENU_CLOSE, -2.0, 1.0)


func play_confirm() -> void:
	_play(CLIP_CONFIRM, -1.5, 1.0)


func play_back() -> void:
	_play(CLIP_BACK, -2.0, 1.0)


func toggle_mute() -> bool:
	var master_idx: int = AudioServer.get_bus_index(&"Master")
	if master_idx == -1:
		return false
	var next_muted: bool = not AudioServer.is_bus_mute(master_idx)
	AudioServer.set_bus_mute(master_idx, next_muted)
	return next_muted


func is_muted() -> bool:
	var master_idx: int = AudioServer.get_bus_index(&"Master")
	if master_idx == -1:
		return false
	return AudioServer.is_bus_mute(master_idx)


static func get_referenced_audio_paths() -> Array[String]:
	return [
		CLICK_01_PATH,
		CLICK_02_PATH,
		SWITCH_PATH,
		TOGGLE_ON_PATH,
		TOGGLE_OFF_PATH,
		MENU_OPEN_PATH,
		MENU_CLOSE_PATH,
		CONFIRM_PATH,
		BACK_PATH,
	]
