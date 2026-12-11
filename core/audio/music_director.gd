class_name MusicDirectorNode
extends Node

## Adaptive Orchestral Soundtrack Director and SFX Manager for Elite Reimagined.
##
## Architectural Invariants:
## 1. Zero hardcoded domain rules, audio paths, or volume levels in GDScript.
##    All movements, stems, threat curves, and SFX are configured in data/music_manifest.json.
## 2. Invariant (Godot Proposal #12957): Never nest AudioStreamInteractive inside
##    AudioStreamPlaybackSynchronized. Instead, horizontal movement transitions and vertical
##    4-stem layering are managed via dual synchronized stem banks with sample-accurate loop flags.
## 3. Dynamic threat-scaled volume tweening across 4 orchestral stems:
##    Track 0: Strings, Track 1: Winds/Harp, Track 2: Brass, Track 3: Percussion.

signal movement_changed(movement_name: String)
signal threat_changed(threat_level: float)
signal sfx_played(sfx_id: String)

const STEM_IDS: Array[String] = ["strings", "winds", "brass", "percussion"]
const SFX_POOL_SIZE: int = 8

var _manifest: Dictionary = {}
var _current_state: String = ""
var _threat_level: float = 0.0

# Dual Stem Player Banks (A and B) for clickless crossfades
var _bank_a_players: Dictionary = {} # stem_id -> AudioStreamPlayer
var _bank_b_players: Dictionary = {} # stem_id -> AudioStreamPlayer
var _active_bank: String = "A" # "A" or "B"
var _crossfade_tween: Tween = null
var _threat_tween: Tween = null

# Audio Stream Resource Cache
var _stream_cache: Dictionary = {}

# SFX Player Pool
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_index: int = 0

# Web-Optimized Single Stream Playback
var _is_web: bool = false
var _web_player_a: AudioStreamPlayer
var _web_player_b: AudioStreamPlayer
var _web_active_a: bool = true
var _web_tween: Tween


func _ready() -> void:
	_is_web = OS.has_feature("web")
	_manifest = GameData.get_music_manifest()
	_setup_stem_banks()
	if _is_web:
		_web_player_a = AudioStreamPlayer.new()
		_web_player_a.name = "WebMusicA"
		_web_player_a.bus = &"Music"
		_web_player_a.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		add_child(_web_player_a)

		_web_player_b = AudioStreamPlayer.new()
		_web_player_b.name = "WebMusicB"
		_web_player_b.bus = &"Music"
		_web_player_b.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		add_child(_web_player_b)
	_setup_sfx_pool()
	_connect_event_bus()

	var default_state: String = str(_manifest.get("default_state", "docked"))
	if not default_state.is_empty():
		switch_state(default_state, true)


func _setup_stem_banks() -> void:
	for stem_id: String in STEM_IDS:
		# Bank A
		var pa := AudioStreamPlayer.new()
		pa.name = "StemA_%s" % stem_id
		pa.bus = &"Music"
		pa.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		add_child(pa)
		_bank_a_players[stem_id] = pa

		# Bank B
		var pb := AudioStreamPlayer.new()
		pb.name = "StemB_%s" % stem_id
		pb.bus = &"Music"
		pb.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		add_child(pb)
		_bank_b_players[stem_id] = pb


func _setup_sfx_pool() -> void:
	for i: int in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SFXPlayer_%d" % i
		p.bus = &"SFX"
		p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		add_child(p)
		_sfx_players.append(p)


func _connect_event_bus() -> void:
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb == null:
		return
	if eb.has_signal("player_docked"):
		eb.player_docked.connect(func(_sys: int): switch_state("docked"))
	if eb.has_signal("player_launched"):
		eb.player_launched.connect(func(): switch_state("cruise"))
	if eb.has_signal("docking_approach_started"):
		eb.docking_approach_started.connect(func(): switch_state("approach"))
	if eb.has_signal("witchspace_entered"):
		eb.witchspace_entered.connect(func(): switch_state("hyperspace"))
	if eb.has_signal("music_state_requested"):
		eb.music_state_requested.connect(func(st: String): switch_state(st))
	if eb.has_signal("player_destroyed"):
		eb.player_destroyed.connect(func(): switch_state("gameover"))
	if eb.has_signal("threat_level_changed"):
		eb.threat_level_changed.connect(func(th: float): set_threat_level(th))
	if eb.has_signal("player_fired_laser"):
		eb.player_fired_laser.connect(func(_m: int, _h: bool): play_sfx("laser_pulse"))
	if eb.has_signal("missile_fired"):
		eb.missile_fired.connect(func(_t: Node3D): play_sfx("missile_launch"))
	if eb.has_signal("player_took_damage"):
		eb.player_took_damage.connect(func(s_dmg: float, h_dmg: float):
			if s_dmg > 0.0:
				play_sfx("shield_impact")
			elif h_dmg > 0.0:
				play_sfx("hull_hit")
		)


func _load_stream(path: String, is_loop: bool = false) -> AudioStream:
	var cache_key: String = path + ("#loop" if is_loop else "#oneshot")
	if _stream_cache.has(cache_key):
		return _stream_cache[cache_key] as AudioStream
	if ResourceLoader.exists(path):
		var orig_stream: AudioStream = load(path) as AudioStream
		var stream: AudioStream = orig_stream
		if stream is AudioStreamWAV:
			var wav: AudioStreamWAV = (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
			if is_loop:
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_begin = 0
				var bytes_per_sample: int = 4 if wav.stereo else 2
				if wav.data.size() > 0:
					wav.loop_end = wav.data.size() / bytes_per_sample
			else:
				wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
			stream = wav
		elif stream is AudioStreamOggVorbis:
			var ogg: AudioStreamOggVorbis = (stream as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
			ogg.loop = is_loop
			stream = ogg
		_stream_cache[cache_key] = stream
		return stream
	return null


## Switch between musical movements (e.g. docked, cruise, approach, combat, thargoid, hyperspace)
func switch_state(new_state: String, force_instant: bool = false) -> void:
	# Normalize common aliases
	var normalized_state: String = new_state
	match new_state.to_lower():
		"cruising":
			normalized_state = "cruise"
		"docking_approach", "docking", "waltz":
			normalized_state = "approach"
		"witchspace":
			normalized_state = "hyperspace"

	if normalized_state == _current_state and not force_instant:
		return

	var movements: Dictionary = _manifest.get("movements", {})
	if not movements.has(normalized_state):
		push_warning("MusicDirector: Unknown movement state '%s'" % new_state)
		return

	var mov_data: Dictionary = movements[normalized_state] as Dictionary
	var crossfade_sec: float = 0.0 if force_instant else float(mov_data.get("crossfade_sec", 2.0))
	var mov_loop: bool = bool(mov_data.get("loop", true))

	if _is_web:
		var mix_path: String = "res://assets/audio/music/%s_mix.ogg" % normalized_state
		var stream: AudioStream = _load_stream(mix_path, mov_loop)
		if stream != null:
			var p_in: AudioStreamPlayer = _web_player_a if _web_active_a else _web_player_b
			var p_out: AudioStreamPlayer = _web_player_b if _web_active_a else _web_player_a
			_web_active_a = not _web_active_a

			p_in.stream = stream
			if _web_tween != null and _web_tween.is_valid():
				_web_tween.kill()
				_web_tween = null

			if force_instant or crossfade_sec <= 0.0:
				p_in.volume_db = 0.0
				p_in.play()
				p_out.stop()
			else:
				p_in.volume_db = -60.0
				p_in.play()
				_web_tween = create_tween()
				_web_tween.set_parallel(true)
				_web_tween.tween_property(p_in, "volume_db", 0.0, crossfade_sec)
				_web_tween.tween_property(p_out, "volume_db", -60.0, crossfade_sec)
				_web_tween.chain().tween_callback(func(): p_out.stop())

		_current_state = normalized_state
		movement_changed.emit(_current_state)
		return

	# Determine outgoing and incoming banks
	var outgoing_bank: Dictionary = _bank_a_players if _active_bank == "A" else _bank_b_players
	var incoming_bank: Dictionary = _bank_b_players if _active_bank == "A" else _bank_a_players
	var next_bank_id: String = "B" if _active_bank == "A" else "A"

	if _crossfade_tween != null and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
		_crossfade_tween = null

	if not force_instant and crossfade_sec > 0.0:
		_crossfade_tween = create_tween().set_parallel(true)

	var stem_paths: Dictionary = mov_data.get("stems", {})
	var curves: Dictionary = mov_data.get("threat_curves", {})

	# Start incoming bank with threat-calibrated volumes
	for stem_id: String in STEM_IDS:
		var p_in: AudioStreamPlayer = incoming_bank[stem_id]
		var path: String = str(stem_paths.get(stem_id, ""))
		var stream: AudioStream = _load_stream(path, mov_loop)

		if stream != null:
			p_in.stream = stream
			var target_db: float = _calculate_stem_db(stem_id, curves, _threat_level)
			if force_instant:
				p_in.volume_db = target_db
				p_in.play()
			else:
				p_in.volume_db = -60.0
				p_in.play()
				if _crossfade_tween:
					_crossfade_tween.tween_property(p_in, "volume_db", target_db, crossfade_sec)

		# Fade out outgoing bank
		var p_out: AudioStreamPlayer = outgoing_bank[stem_id]
		if force_instant:
			p_out.stop()
			p_out.volume_db = -60.0
		else:
			if _crossfade_tween:
				_crossfade_tween.tween_property(p_out, "volume_db", -60.0, crossfade_sec)

	if not force_instant and crossfade_sec > 0.0 and _crossfade_tween:
		_crossfade_tween.chain().tween_callback(func():
			for stem_id: String in STEM_IDS:
				var p_old: AudioStreamPlayer = outgoing_bank[stem_id]
				p_old.stop()
		)

	_current_state = normalized_state
	_active_bank = next_bank_id
	movement_changed.emit(_current_state)


## Dynamically calibrate stem volume levels based on real-time combat threat level (0.0 to 1.0)
func set_threat_level(threat: float) -> void:
	_threat_level = clampf(threat, 0.0, 1.0)
	threat_changed.emit(_threat_level)

	var movements: Dictionary = _manifest.get("movements", {})
	if not movements.has(_current_state):
		return

	var mov_data: Dictionary = movements[_current_state] as Dictionary
	var curves: Dictionary = mov_data.get("threat_curves", {})
	var active_bank: Dictionary = _bank_a_players if _active_bank == "A" else _bank_b_players

	if _threat_tween != null and _threat_tween.is_valid():
		_threat_tween.kill()
	_threat_tween = create_tween().set_parallel(true)

	for stem_id: String in STEM_IDS:
		var p: AudioStreamPlayer = active_bank[stem_id]
		if p.playing:
			var target_db: float = _calculate_stem_db(stem_id, curves, _threat_level)
			_threat_tween.tween_property(p, "volume_db", target_db, 0.4)


func _calculate_stem_db(stem_id: String, curves: Dictionary, threat: float) -> float:
	if not curves.has(stem_id):
		return 0.0
	var c: Dictionary = curves[stem_id] as Dictionary
	var min_db: float = float(c.get("min_db", -60.0))
	var max_db: float = float(c.get("max_db", 0.0))
	return lerpf(min_db, max_db, threat)


## Trigger a procedural sound effect from the manifest
func play_sfx(sfx_id: String, bus_override: String = "") -> void:
	var sfx_dict: Dictionary = _manifest.get("sfx", {})
	if not sfx_dict.has(sfx_id):
		push_warning("MusicDirector: Unknown SFX id '%s'" % sfx_id)
		return

	var sfx_data: Dictionary = sfx_dict[sfx_id] as Dictionary
	var file_path: String = str(sfx_data.get("file", ""))
	var is_loop: bool = bool(sfx_data.get("loop", false))
	var stream: AudioStream = _load_stream(file_path, is_loop)
	if stream == null:
		return

	var p: AudioStreamPlayer = _sfx_players[_sfx_index]
	_sfx_index = (_sfx_index + 1) % _sfx_players.size()

	p.stream = stream
	var target_bus: String = bus_override if not bus_override.is_empty() else str(sfx_data.get("bus", "SFX"))
	p.bus = StringName(target_bus)
	p.volume_db = float(sfx_data.get("volume_db", 0.0))
	p.pitch_scale = float(sfx_data.get("pitch_scale", 1.0))
	p.play()
	sfx_played.emit(sfx_id)


# Public Inspector Getters for HUD, Options & Testing
func get_current_state() -> String:
	return _current_state


func get_threat_level() -> float:
	return _threat_level


func get_stem_volume_db(stem_id: String) -> float:
	if _is_web:
		var p_active: AudioStreamPlayer = _web_player_b if _web_active_a else _web_player_a
		return p_active.volume_db if p_active != null else -60.0
	var active_bank: Dictionary = _bank_a_players if _active_bank == "A" else _bank_b_players
	if active_bank.has(stem_id):
		var p: AudioStreamPlayer = active_bank[stem_id]
		return p.volume_db
	return -60.0


func is_stem_playing(stem_id: String) -> bool:
	if _is_web:
		var p_active: AudioStreamPlayer = _web_player_b if _web_active_a else _web_player_a
		return p_active.playing if p_active != null else false
	var active_bank: Dictionary = _bank_a_players if _active_bank == "A" else _bank_b_players
	if active_bank.has(stem_id):
		var p: AudioStreamPlayer = active_bank[stem_id]
		return p.playing
	return false
