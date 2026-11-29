class_name GoatSoup
extends RefCounted

## Canonical 1984 BBC Micro Elite procedural extended system description generator ("Goat Soup").
## All grammar tokens, ERND lookup indices, and random digrams are loaded from data/goat_soup_tokens.json.


static func generate_description(system: Dictionary) -> String:
	var data: Dictionary = GameData.get_goat_soup_tokens()
	if data.is_empty():
		return ""

	var sys_name: String = str(system.get("name", ""))
	var seeds: Array = system.get("seeds", [0, 0, 0])
	var s1: int = int(seeds[1]) if seeds.size() > 1 else 0
	var s2: int = int(seeds[2]) if seeds.size() > 2 else 0

	var mtin: Array = data.get("mtin", [])
	var rand_pairs: Array = data.get("rand_pairs", [])
	var tokens: Dictionary = data.get("tokens", {})
	var root_token: int = int(data.get("root_token", 5))

	# Seed 4-byte BBC PRNG state (RAND..RAND+3) from s1 & s2 (low byte, high byte)
	var r: Array[int] = [
		s1 & 0xFF,
		(s1 >> 8) & 0xFF,
		s2 & 0xFF,
		(s2 >> 8) & 0xFF
	]
	var state: Dictionary = {
		"mode": "lower",
		"cap_next": false,
		"parts": []
	}

	_expand_token(root_token, sys_name, r, state, mtin, rand_pairs, tokens)

	var joined: String = "".join(state["parts"])
	var words: PackedStringArray = joined.split(" ", false)
	var collapsed: String = " ".join(words).strip_edges()
	return collapsed.replace(" .", ".")


static func _dornd(r: Array[int]) -> int:
	# Exact BBC 6502 .DORND with C=0 on entry (as guaranteed by BCC DT6 / CLC)
	var val: int = r[0] << 1
	var c1: int = 1 if (val & 0x100) != 0 else 0
	var x: int = val & 0xFF
	var s: int = x + r[2] + c1
	var c2: int = 1 if (s & 0x100) != 0 else 0
	r[0] = s & 0xFF
	r[2] = x
	var x2: int = r[1]
	var s2_v: int = x2 + r[3] + c2
	r[1] = s2_v & 0xFF
	r[3] = x2
	return r[1]


static func _emit_str(text: String, state: Dictionary) -> void:
	var parts: Array = state["parts"]
	for i in range(text.length()):
		var ch: String = text[i]
		if ch == "?":
			continue
		if ch == "`":
			ch = "'"
		var code: int = ch.unicode_at(0)
		var is_alpha: bool = (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
		if is_alpha:
			if state["cap_next"]:
				parts.append(ch.to_upper())
				state["cap_next"] = false
			else:
				parts.append(ch.to_lower())
		else:
			parts.append(ch)
			if ch == " " and state["mode"] == "sentence":
				state["cap_next"] = true


static func _expand_token(
	token_id: int,
	sys_name: String,
	r: Array[int],
	state: Dictionary,
	mtin: Array,
	rand_pairs: Array,
	tokens: Dictionary
) -> void:
	var ops: Array = tokens.get(str(token_id), [])
	for item in ops:
		if not (item is Array) or item.size() < 2:
			continue
		var op: String = str(item[0])
		if op == "TXT":
			_emit_str(str(item[1]), state)
		elif op == "TOK":
			_expand_token(int(item[1]), sys_name, r, state, mtin, rand_pairs, tokens)
		elif op == "RND":
			var rnd_idx: int = int(item[1])
			if rnd_idx < 0 or rnd_idx >= mtin.size():
				continue
			var a: int = _dornd(r)
			var bucket: int = (
				(1 if a >= 51 else 0) +
				(1 if a >= 102 else 0) +
				(1 if a >= 153 else 0) +
				(1 if a >= 204 else 0)
			)
			_expand_token(int(mtin[rnd_idx]) + bucket, sys_name, r, state, mtin, rand_pairs, tokens)
		elif op == "JMP":
			var jmp_id: int = int(item[1])
			if jmp_id == 2:
				state["mode"] = "sentence"
				state["cap_next"] = true
			elif jmp_id == 13:
				state["mode"] = "lower"
			elif jmp_id == 19:
				state["cap_next"] = true
			elif jmp_id == 3:
				var prev_mode_3: String = state["mode"]
				state["cap_next"] = true
				state["mode"] = "lower"
				_emit_str(sys_name, state)
				state["mode"] = prev_mode_3
			elif jmp_id == 17:
				var prev_mode_17: String = state["mode"]
				state["cap_next"] = true
				state["mode"] = "lower"
				var adj: String = sys_name
				if adj.length() > 0:
					var last_upper: String = adj.right(1).to_upper()
					if last_upper in ["A", "E", "I", "O", "U"]:
						adj = adj.left(adj.length() - 1)
				_emit_str(adj + "ian", state)
				state["mode"] = prev_mode_17
			elif jmp_id == 18:
				state["cap_next"] = true
				var cnt: int = (_dornd(r) & 3) + 1
				for _j in range(cnt):
					var pair_idx: int = (_dornd(r) & 62) >> 1
					if pair_idx >= 0 and pair_idx < rand_pairs.size():
						_emit_str(str(rand_pairs[pair_idx]), state)
