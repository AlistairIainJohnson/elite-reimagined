class_name KeybindingsManager
extends RefCounted

## Manages input action mappings, custom user keybindings persistence,
## and dynamic runtime key remapping for Elite Reimagined.

const USER_BINDINGS_PATH: String = "user://custom_keybindings.json"


static func ensure_initialized() -> void:
	var kb_data: Dictionary = GameData.get_keybindings()
	var actions: Array = kb_data.get("actions", [])

	for act in actions:
		if not (act is Dictionary):
			continue
		var act_id: String = str(act.get("id", ""))
		if act_id.is_empty():
			continue

		if not InputMap.has_action(act_id):
			InputMap.add_action(act_id)

		# If action has no events assigned yet, register defaults
		if InputMap.action_get_events(act_id).is_empty():
			_register_action_defaults(act)

	# Load user overrides if saved
	_load_user_bindings()


static func _register_action_defaults(act: Dictionary) -> void:
	var act_id: String = str(act.get("id", ""))
	var def_key_str: String = str(act.get("default_key", ""))
	if not def_key_str.is_empty():
		var keycode: Key = _string_to_keycode(def_key_str)
		if keycode != KEY_NONE:
			var evt := InputEventKey.new()
			evt.physical_keycode = keycode
			InputMap.action_add_event(act_id, evt)

	for alt in act.get("alt_keys", []):
		var alt_str: String = str(alt)
		var alt_code: Key = _string_to_keycode(alt_str)
		if alt_code != KEY_NONE:
			var alt_evt := InputEventKey.new()
			alt_evt.physical_keycode = alt_code
			InputMap.action_add_event(act_id, alt_evt)


static func get_bound_key_string(action_id: String) -> String:
	if not InputMap.has_action(action_id):
		return "UNBOUND"

	var events: Array[InputEvent] = InputMap.action_get_events(action_id)
	# Prefer keyboard key representation first
	for evt in events:
		if evt is InputEventKey:
			var key_code: Key = (evt as InputEventKey).physical_keycode
			if key_code == KEY_NONE:
				key_code = (evt as InputEventKey).keycode
			return _keycode_to_display_string(key_code)

	# Fallback to mouse buttons if no keyboard event assigned
	for evt in events:
		if evt is InputEventMouseButton:
			match (evt as InputEventMouseButton).button_index:
				MOUSE_BUTTON_LEFT: return "MOUSE LEFT"
				MOUSE_BUTTON_RIGHT: return "MOUSE RIGHT"
				MOUSE_BUTTON_MIDDLE: return "MOUSE MID"
				_: return "MOUSE"

	return "UNBOUND"


static func remap_action(action_id: String, new_keycode: Key) -> void:
	if not InputMap.has_action(action_id):
		InputMap.add_action(action_id)

	# Retain mouse button events if action had them
	var existing_mouse: Array[InputEvent] = []
	for evt in InputMap.action_get_events(action_id):
		if evt is InputEventMouseButton:
			existing_mouse.append(evt)

	InputMap.action_erase_events(action_id)

	for m_evt in existing_mouse:
		InputMap.action_add_event(action_id, m_evt)

	var new_evt := InputEventKey.new()
	new_evt.physical_keycode = new_keycode
	InputMap.action_add_event(action_id, new_evt)

	_save_user_bindings()


static func reset_to_defaults() -> void:
	if FileAccess.file_exists(USER_BINDINGS_PATH):
		DirAccess.remove_absolute(USER_BINDINGS_PATH)

	var kb_data: Dictionary = GameData.get_keybindings()
	var actions: Array = kb_data.get("actions", [])
	for act in actions:
		if not (act is Dictionary):
			continue
		var act_id: String = str(act.get("id", ""))
		if act_id.is_empty():
			continue

		var mouse_events: Array[InputEvent] = []
		if InputMap.has_action(act_id):
			for evt in InputMap.action_get_events(act_id):
				if evt is InputEventMouseButton:
					mouse_events.append(evt)
			InputMap.action_erase_events(act_id)
		else:
			InputMap.add_action(act_id)

		for m_evt in mouse_events:
			InputMap.action_add_event(act_id, m_evt)

		_register_action_defaults(act)


static func _save_user_bindings() -> void:
	var bindings: Dictionary = {}
	var kb_data: Dictionary = GameData.get_keybindings()
	var actions: Array = kb_data.get("actions", [])

	for act in actions:
		var act_id: String = str(act.get("id", ""))
		if act_id.is_empty() or not InputMap.has_action(act_id):
			continue

		for evt in InputMap.action_get_events(act_id):
			if evt is InputEventKey:
				var key_code: Key = (evt as InputEventKey).physical_keycode
				if key_code == KEY_NONE:
					key_code = (evt as InputEventKey).keycode
				bindings[act_id] = int(key_code)
				break

	var file := FileAccess.open(USER_BINDINGS_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(bindings, "  "))


static func _load_user_bindings() -> void:
	if not FileAccess.file_exists(USER_BINDINGS_PATH):
		return

	var file := FileAccess.open(USER_BINDINGS_PATH, FileAccess.READ)
	if not file:
		return

	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not (json.data is Dictionary):
		return

	var bindings: Dictionary = json.data as Dictionary
	for act_id in bindings.keys():
		var act_name: String = str(act_id)
		var key_code_val: int = int(bindings[act_id])
		if key_code_val > 0:
			if not InputMap.has_action(act_name):
				InputMap.add_action(act_name)

			var mouse_events: Array[InputEvent] = []
			for evt in InputMap.action_get_events(act_name):
				if evt is InputEventMouseButton:
					mouse_events.append(evt)

			InputMap.action_erase_events(act_name)
			for m in mouse_events:
				InputMap.action_add_event(act_name, m)

			var new_evt := InputEventKey.new()
			new_evt.physical_keycode = key_code_val as Key
			InputMap.action_add_event(act_name, new_evt)


static func _string_to_keycode(name: String) -> Key:
	match name.to_upper():
		"SPACE": return KEY_SPACE
		"TAB": return KEY_TAB
		"ESCAPE", "ESC": return KEY_ESCAPE
		"SLASH": return KEY_SLASH
		"BACKSLASH": return KEY_BACKSLASH
		"COMMA": return KEY_COMMA
		"PERIOD": return KEY_PERIOD
		"UP": return KEY_UP
		"DOWN": return KEY_DOWN
		"LEFT": return KEY_LEFT
		"RIGHT": return KEY_RIGHT
		"ENTER", "RETURN": return KEY_ENTER
		"F1": return KEY_F1
		"F2": return KEY_F2
		"F3": return KEY_F3
		"F4": return KEY_F4
		"F5": return KEY_F5
		"F6": return KEY_F6
		"F7": return KEY_F7
		"F8": return KEY_F8
		"F9": return KEY_F9
		"F10": return KEY_F10
		"F11": return KEY_F11
		"F12": return KEY_F12
		_:
			var code: Key = OS.find_keycode_from_string(name)
			if code != KEY_NONE:
				return code
			if name.length() == 1:
				var c: int = name.unicode_at(0)
				if c >= 65 and c <= 90:
					return (KEY_A + (c - 65)) as Key
				elif c >= 48 and c <= 57:
					return (KEY_0 + (c - 48)) as Key
			return KEY_NONE


static func _keycode_to_display_string(code: Key) -> String:
	match code:
		KEY_SPACE: return "SPACE"
		KEY_TAB: return "TAB"
		KEY_ESCAPE: return "ESC"
		KEY_COMMA: return "COMMA (,)"
		KEY_PERIOD: return "PERIOD (.)"
		KEY_SLASH: return "SLASH (/)"
		KEY_BACKSLASH: return "BACKSLASH (\\)"
		KEY_UP: return "ARROW UP"
		KEY_DOWN: return "ARROW DOWN"
		KEY_LEFT: return "ARROW LEFT"
		KEY_RIGHT: return "ARROW RIGHT"
		_:
			var s: String = OS.get_keycode_string(code)
			return s.to_upper() if not s.is_empty() else "KEY %d" % int(code)
