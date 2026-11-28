class_name TestAudioDirector
extends GutTest

## Test suite for Elite Reimagined adaptive orchestral soundtrack and SFX architecture.

const MusicDirectorScript = preload("res://core/audio/music_director.gd")

var _director: Node = null


func before_each() -> void:
	GameData.ensure_loaded()
	_director = MusicDirectorScript.new()
	add_child_autofree(_director)


func test_manifest_loaded_and_valid() -> void:
	var manifest: Dictionary = GameData.get_music_manifest()
	assert_not_null(manifest, "Manifest should be non-null")
	assert_true(manifest.has("movements"), "Manifest must have movements")
	assert_true(manifest.has("stems"), "Manifest must have stems")
	assert_true(manifest.has("sfx"), "Manifest must have sfx")

	var movements: Dictionary = manifest.get("movements", {})
	var required_movements: Array[String] = [
		"docked", "cruise", "approach", "combat", "thargoid", "hyperspace"
	]
	for mov: String in required_movements:
		assert_true(movements.has(mov), "Movement '%s' must be defined in manifest" % mov)

	# Verify The Blue Danube waltz metadata for approach
	var approach: Dictionary = movements.get("approach", {})
	assert_eq(approach.get("license"), "CC0 Public Domain", "The Blue Danube must be CC0 Public Domain")
	assert_true(str(approach.get("title")).contains("The Blue Danube"), "Approach waltz must be The Blue Danube")
	assert_true(str(approach.get("composer")).contains("Johann Strauss"), "Composer must be Strauss")
	assert_eq(int(approach.get("beats_per_bar")), 3, "Waltz must be 3/4 time")


func test_audio_assets_exist_and_loadable() -> void:
	var manifest: Dictionary = GameData.get_music_manifest()
	var movements: Dictionary = manifest.get("movements", {})

	for mov_id: String in movements:
		var mov: Dictionary = movements[mov_id]
		var stems: Dictionary = mov.get("stems", {})
		for stem_id: String in ["strings", "winds", "brass", "percussion"]:
			assert_true(stems.has(stem_id), "Stem '%s' missing in movement '%s'" % [stem_id, mov_id])
			var path: String = str(stems[stem_id])
			assert_true(ResourceLoader.exists(path), "Audio stem file must exist at '%s'" % path)
			var stream: Resource = load(path)
			assert_not_null(stream, "Audio stem must load successfully: '%s'" % path)

	var sfx: Dictionary = manifest.get("sfx", {})
	var required_sfx: Array[String] = [
		"laser_pulse", "missile_launch", "shield_impact", "hull_hit", "docking_chime", "alert_klaxon", "engine_hum"
	]
	for sfx_id: String in required_sfx:
		assert_true(sfx.has(sfx_id), "SFX '%s' missing in manifest" % sfx_id)
		var sfx_data: Dictionary = sfx[sfx_id]
		var path: String = str(sfx_data.get("file", ""))
		assert_true(ResourceLoader.exists(path), "SFX file must exist at '%s'" % path)
		var stream: Resource = load(path)
		assert_not_null(stream, "SFX must load successfully: '%s'" % path)


func test_movement_state_transitions_and_aliases() -> void:
	assert_eq(_director.get_current_state(), "docked", "Default state must start as docked")

	_director.switch_state("cruise", true)
	assert_eq(_director.get_current_state(), "cruise", "State should switch to cruise")

	_director.switch_state("approach", true)
	assert_eq(_director.get_current_state(), "approach", "State should switch to approach")

	_director.switch_state("combat", true)
	assert_eq(_director.get_current_state(), "combat", "State should switch to combat")

	_director.switch_state("thargoid", true)
	assert_eq(_director.get_current_state(), "thargoid", "State should switch to thargoid")

	_director.switch_state("hyperspace", true)
	assert_eq(_director.get_current_state(), "hyperspace", "State should switch to hyperspace")

	# Test alias resolution
	_director.switch_state("docking_approach", true)
	assert_eq(_director.get_current_state(), "approach", "Alias 'docking_approach' must resolve to 'approach'")

	_director.switch_state("cruising", true)
	assert_eq(_director.get_current_state(), "cruise", "Alias 'cruising' must resolve to 'cruise'")

	_director.switch_state("witchspace", true)
	assert_eq(_director.get_current_state(), "hyperspace", "Alias 'witchspace' must resolve to 'hyperspace'")


func test_threat_level_scaling_and_stem_volumes() -> void:
	_director.switch_state("combat", true)
	_director.set_threat_level(0.0)
	assert_eq(_director.get_threat_level(), 0.0, "Threat level should be 0.0")

	# In combat at threat 0.0, strings should be at min_db (-3.0) and percussion at min_db (-24.0)
	var strings_db: float = _director.get_stem_volume_db("strings")
	var perc_db: float = _director.get_stem_volume_db("percussion")
	assert_almost_eq(strings_db, -3.0, 0.5, "Strings at threat 0 should be near -3 dB")
	assert_almost_eq(perc_db, -24.0, 0.5, "Percussion at threat 0 should be near -24 dB")

	# At full threat 1.0, both should reach 0.0 dB
	_director.set_threat_level(1.0)
	assert_eq(_director.get_threat_level(), 1.0, "Threat level should be 1.0")


func test_sfx_playback_trigger() -> void:
	watch_signals(_director)
	_director.play_sfx("laser_pulse")
	assert_signal_emitted(_director, "sfx_played")

	_director.play_sfx("docking_chime")
	assert_signal_emitted(_director, "sfx_played")
