class_name StationUINode
extends Control

## Complete docked station interface for Elite Reimagined.
## Houses Status, Market Prices, Equip Ship, Short/Long-Range Charts, System Data, and Save/Load.

@onready var label_header_commander: Label = $Header/Margin/HBox/CommanderLabel
@onready var label_header_system: Label = $Header/Margin/HBox/SystemLabel
@onready var label_header_credits: Label = $Header/Margin/HBox/CreditsLabel
@onready var label_header_fuel: Label = $Header/Margin/HBox/FuelLabel
@onready var label_header_cargo: Label = $Header/Margin/HBox/CargoLabel
@onready var label_header_rank: Label = $Header/Margin/HBox/RankLabel
@onready var label_header_legal: Label = $Header/Margin/HBox/LegalLabel

var settings_menu: SettingsMenu = null

@onready var tab_container: TabContainer = $Body/TabContainer
@onready var status_panel: Control = $Body/TabContainer/Status
@onready var market_panel: Control = $Body/TabContainer/Market
@onready var equip_panel: Control = $Body/TabContainer/Equip
@onready var short_chart_panel: Control = $Body/TabContainer/ShortChart
@onready var long_chart_panel: Control = $Body/TabContainer/LongChart
@onready var data_panel: Control = $Body/TabContainer/SystemData
@onready var save_panel: Control = $Body/TabContainer/SaveLoad

# Dynamic sub-components
@onready var market_table: VBoxContainer = $Body/TabContainer/Market/Scroll/Table
@onready var equip_table: VBoxContainer = $Body/TabContainer/Equip/Scroll/Table
@onready var short_chart: ShortRangeChart = $Body/TabContainer/ShortChart/ChartContainer/Chart
@onready var long_chart: LongRangeChart = $Body/TabContainer/LongChart/HBox/ChartContainer/Chart
@onready var search_input: LineEdit = $Body/TabContainer/LongChart/SearchBox/LineEdit

# Sidebar info labels
@onready var short_target_info: Label = $Body/TabContainer/ShortChart/Sidebar/TargetInfo
@onready var btn_short_jump: Button = $Body/TabContainer/ShortChart/Sidebar/JumpButton
@onready var long_target_info: Label = $Body/TabContainer/LongChart/HBox/Sidebar/TargetInfo
@onready var btn_long_jump: Button = $Body/TabContainer/LongChart/HBox/Sidebar/JumpButton

# Feedback & Status labels
@onready var market_feedback: Label = $Body/TabContainer/Market/FeedbackLabel
@onready var equip_feedback: Label = $Body/TabContainer/Equip/FeedbackLabel
@onready var status_details: RichTextLabel = $Body/TabContainer/Status/DetailsLabel
@onready var system_data_text: RichTextLabel = $Body/TabContainer/SystemData/DataText
@onready var save_feedback: Label = $Body/TabContainer/SaveLoad/FeedbackLabel

var state: UniverseStateNode
var market_rnd: int = 42
var selected_target: Dictionary = {}
var btn_galactic_jump: Button = null
var _portrait_widget: PortraitRenderer = null
var _status_action_bar: HBoxContainer = null
var _dock_notice_text: String = ""
var _bulletin_panel: Control = null
var _bulletin_vbox: VBoxContainer = null
var _bulletin_feedback: Label = null
var _bulletin_btn: Button = null

func _ready() -> void:
	state = get_node_or_null("/root/UniverseState") as UniverseStateNode
	if not state:
		state = UniverseStateNode.new()
		add_child(state)

	roll_market_random()
	if not state.docked_at_hermit:
		TradeManager.audit_contraband(state)
	selected_target = state.get_current_system()

	# Check Supernova evacuation completion & procedural contract completion upon docking
	var active_m: Dictionary = MissionManager.get_active_mission(state)
	if not active_m.is_empty() and str(active_m.get("id", "")) == "mission_3_supernova":
		if state.supernova_active_system >= 0 and state.current_system_index != state.supernova_active_system:
			var done_sn: Dictionary = MissionManager.complete_mission("mission_3_supernova", state)
			if not done_sn.is_empty():
				_dock_notice_text = str(done_sn.get("completion_text", "SUPERNOVA EVACUATION COMPLETE!"))
	var done_contract: Dictionary = MissionManager.check_contract_completion(state)
	if not done_contract.is_empty():
		_dock_notice_text = str(done_contract.get("completion_text", "CONTRACT DELIVERED: %s (+%.0f Cr)" % [done_contract.get("title", "Contract"), float(done_contract.get("reward_credits", 0.0))]))

	_setup_station_extras()

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		eb.player_docked.emit(state.current_system_index)
		if eb.has_signal("credits_changed"):
			eb.credits_changed.connect(func(_val: float): refresh_header())

	# Connect chart signals
	if short_chart:
		short_chart.system_selected.connect(_on_system_selected)
	if long_chart:
		long_chart.system_selected.connect(_on_system_selected)
	if search_input:
		search_input.text_changed.connect(_on_search_text_changed)

	if btn_short_jump:
		btn_short_jump.pressed.connect(_on_jump_pressed)
	if btn_long_jump:
		btn_long_jump.pressed.connect(_on_jump_pressed)
		var long_sidebar := btn_long_jump.get_parent()
		if long_sidebar != null:
			btn_galactic_jump = Button.new()
			btn_galactic_jump.name = "GalacticJumpButton"
			btn_galactic_jump.text = "Galactic Jump"
			btn_galactic_jump.pressed.connect(_on_galactic_jump_pressed)
			long_sidebar.add_child(btn_galactic_jump)

	# Connect nav buttons
	$Nav/StatusBtn.pressed.connect(func(): tab_container.current_tab = 0)
	$Nav/MarketBtn.pressed.connect(func(): tab_container.current_tab = 1)
	$Nav/EquipBtn.pressed.connect(func(): tab_container.current_tab = 2)
	$Nav/ShortBtn.pressed.connect(func(): tab_container.current_tab = 3)
	$Nav/LongBtn.pressed.connect(func(): tab_container.current_tab = 4)
	$Nav/DataBtn.pressed.connect(func(): tab_container.current_tab = 5)
	$Nav/SaveBtn.pressed.connect(func(): tab_container.current_tab = 6)
	if has_node("Nav/HangarBtn"):
		$Nav/HangarBtn.pressed.connect(_on_hangar_pressed)
	$Nav/LaunchBtn.pressed.connect(_on_launch_pressed)

	var env_tab := OS.get_environment("ELITE_STATION_TAB")
	if env_tab == "market":
		tab_container.current_tab = 1
	elif env_tab == "equip":
		tab_container.current_tab = 2
	elif env_tab == "short_chart":
		tab_container.current_tab = 3
	elif env_tab == "long_chart":
		tab_container.current_tab = 4
	elif env_tab == "system_data":
		tab_container.current_tab = 5
	elif env_tab == "save":
		tab_container.current_tab = 6
	elif env_tab == "bulletin":
		tab_container.current_tab = 7

	# Connect save slot buttons
	for slot_id in ["1", "2", "3"]:
		var save_btn: Button = get_node_or_null("Body/TabContainer/SaveLoad/SlotContainer/Slot_%s/SaveBtn" % slot_id)
		var load_btn: Button = get_node_or_null("Body/TabContainer/SaveLoad/SlotContainer/Slot_%s/LoadBtn" % slot_id)
		if save_btn:
			save_btn.pressed.connect(func(): on_save_slot_pressed(slot_id))
		if load_btn:
			load_btn.pressed.connect(func(): on_load_slot_pressed(slot_id))
	var auto_load: Button = get_node_or_null("Body/TabContainer/SaveLoad/SlotContainer/Slot_autosave/LoadBtn")
	if auto_load:
		auto_load.pressed.connect(func(): on_load_slot_pressed("autosave"))

	refresh_all()

	KeybindingsManager.ensure_initialized()
	settings_menu = preload("res://game/ui/settings_menu.tscn").instantiate() as SettingsMenu
	settings_menu.visible = false
	settings_menu.closed.connect(refresh_all)
	add_child(settings_menu)

func roll_market_random() -> void:
	# 8-bit random byte generated on entering/docking in a system
	market_rnd = randi() % 256
	if state != null:
		var econ_idx: int = int(state.get_current_system().get("economy_index", 0))
		state.init_station_market(econ_idx, market_rnd)

func _unhandled_input(event: InputEvent) -> void:
	if settings_menu != null and settings_menu.visible:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F1, KEY_O:
				if settings_menu != null:
					settings_menu.show_menu()
					get_viewport().set_input_as_handled()
			KEY_1: tab_container.current_tab = 0
			KEY_2: tab_container.current_tab = 1
			KEY_3: tab_container.current_tab = 2
			KEY_4: tab_container.current_tab = 3
			KEY_5: tab_container.current_tab = 4
			KEY_6: tab_container.current_tab = 5
			KEY_7: tab_container.current_tab = 6
			KEY_8: tab_container.current_tab = 7
			KEY_H: _on_hangar_pressed()
			KEY_ESCAPE:
				if settings_menu != null and settings_menu.visible:
					settings_menu.hide_menu()
				else:
					get_tree().change_scene_to_file("res://game/ui/title_shell.tscn")
			KEY_SPACE:
				if tab_container.current_tab != 1:  # Not while typing in market
					_on_launch_pressed()

func refresh_all() -> void:
	refresh_header()
	refresh_status_tab()
	refresh_market_tab()
	refresh_equip_tab()
	refresh_charts()
	refresh_system_data_tab()
	refresh_save_tab()
	refresh_bulletin_tab()

func refresh_header() -> void:
	var cur := state.get_current_system()
	label_header_commander.text = "Cmdr %s" % state.commander_name
	label_header_system.text = ("Rock Hermit (%s)" % cur.get("name", "Unknown")) if state.docked_at_hermit else ("System: %s" % cur.get("name", "Unknown"))
	label_header_credits.text = "Cash: %.1f Cr" % state.credits
	label_header_fuel.text = "Fuel: %.1f / %.1f LY" % [state.fuel_light_years, state.max_fuel_light_years]
	var cur_tonnage := TradeManager.get_current_tonnage(state)
	label_header_cargo.text = "Hold: %d / %d t" % [cur_tonnage, state.cargo_capacity_tonnes]
	label_header_rank.text = "Rating: %s" % state.get_combat_rank()
	label_header_legal.text = "Legal: %s" % state.get_legal_status_string()

func refresh_status_tab() -> void:
	var cur := state.get_current_system()
	var text := ""
	if not _dock_notice_text.is_empty():
		text += "[b][color=#00FF58]%s[/color][/b]\n\n" % _dock_notice_text
	if state.docked_at_hermit:
		text += "[b][color=#FFB31A]DOCKED AT ROCK HERMIT OUTPOST (NO POLICE JURISDICTION)[/color][/b]\n\n"
	text += "[b]COMMANDER STATUS[/b]\n"
	text += "Commander Name: %s\n" % state.commander_name
	text += "Current System: %s (Galaxy %d, Index %d)\n" % [cur.get("name", ""), state.current_galaxy, state.current_system_index]
	text += "Economy: %s\n" % cur.get("economy", "")
	text += "Government: %s\n" % cur.get("government", "")
	text += "Tech Level: %d (Displayed %d)\n" % [cur.get("tech_level", 0), cur.get("tech_level_displayed", 1)]
	text += "Legal Status: %s (%d)\n" % [state.get_legal_status_string(), state.legal_status]
	text += "Combat Rating: %s (Kills: %d)\n" % [state.get_combat_rank(), state.kill_count]
	text += "Credits: %.1f Cr\n" % state.credits
	text += "Hyperspace Fuel: %.1f / %.1f LY\n" % [state.fuel_light_years, state.max_fuel_light_years]
	var used_tonnage: int = TradeManager.get_current_tonnage(state)
	var free_tonnage: int = maxi(0, state.cargo_capacity_tonnes - used_tonnage)
	text += "Cargo Hold: %d / %d tonnes used (%d free)\n\n" % [used_tonnage, state.cargo_capacity_tonnes, free_tonnage]

	text += "[b]FITTED EQUIPMENT[/b]\n"
	text += "Front Laser: %s\n" % state.equipment.get("front_laser", "none").capitalize()
	text += "Rear Laser: %s\n" % state.equipment.get("rear_laser", "none").capitalize()
	text += "Left Laser: %s\n" % state.equipment.get("left_laser", "none").capitalize()
	text += "Right Laser: %s\n" % state.equipment.get("right_laser", "none").capitalize()
	text += "Missiles: %d / 4\n" % int(state.equipment.get("missiles", 0))
	text += "Large Cargo Bay: %s\n" % ("Fitted (35t)" if state.equipment.get("large_cargo_bay", false) else "None (20t)")
	text += "E.C.M. System: %s\n" % ("Fitted" if state.equipment.get("ecm_system", false) else "None")
	text += "Fuel Scoops: %s\n" % ("Fitted" if state.equipment.get("fuel_scoops", false) else "None")
	text += "Escape Pod: %s\n" % ("Fitted" if state.equipment.get("escape_pod", false) else "None")
	text += "Energy Bomb: %d carried\n" % int(state.equipment.get("energy_bomb", 0))
	text += "Extra Energy Unit: %s\n" % ("Fitted" if state.equipment.get("energy_unit", false) else "None")
	text += "Docking Computer: %s\n" % ("Fitted" if state.equipment.get("docking_computer", false) else "None")
	text += "Galactic Hyperspace: %d fitted\n" % int(state.equipment.get("galactic_hyperdrive", 0))
	text += "Cloaking Device: %s\n" % ("Fitted" if state.equipment.get("cloaking_device", false) else "None")
	text += "E.C.M. Jammer: %s\n" % ("Fitted" if state.equipment.get("ecm_jammer", false) else "None")
	if state.trumble_count > 0:
		text += "[color=#FFB31A]Cabin Pests: %d Trumbles onboard (Skim sun to purge!)[/color]\n" % state.trumble_count
	text += "\n"

	text += "[b]CARGO HOLD INVENTORY[/b]\n"
	var held_any: bool = false
	for comm in GameData.get_commodities():
		var id: String = str(comm.get("id", ""))
		var qty: int = int(state.cargo_inventory.get(id, 0))
		if qty > 0:
			held_any = true
			text += "%-16s: %d %s\n" % [comm.get("name", ""), qty, comm.get("unit", "t")]
	if not held_any:
		text += "(Hold is empty)\n"

	# Active & Available Missions
	var active_m: Dictionary = MissionManager.get_active_mission(state)
	if not active_m.is_empty():
		var act_lbl: String = str(active_m.get("act_label", "ACTIVE NAVAL MISSION"))
		var sender: String = str(active_m.get("sender_name", "Naval Command"))
		text += "\n[b][color=#FFD030]%s[/color][/b]\n" % act_lbl
		text += "[color=#40D8FF]%s[/color] (From: %s)\n" % [active_m.get("title", ""), sender]
		text += "%s\n" % active_m.get("briefing_text", "")
		text += "Target: %s | Reward: %.0f Cr\n" % [active_m.get("target_system_hint", ""), active_m.get("reward_credits", 0.0)]
	else:
		var avail_m: Dictionary = MissionManager.get_available_mission(state)
		if not avail_m.is_empty():
			var act_lbl: String = str(avail_m.get("act_label", "INCOMING SPECIAL NAVAL DISPATCH"))
			var sender: String = str(avail_m.get("sender_name", "Naval Command"))
			var hook: String = str(avail_m.get("narrative_hook", ""))
			text += "\n[b][color=#00FF58]%s[/color][/b]\n" % act_lbl
			if not hook.is_empty():
				text += "[i]%s[/i]\n" % hook
			text += "[color=#40D8FF]%s[/color] (From: %s)\n" % [avail_m.get("title", ""), sender]
			text += "%s\n" % avail_m.get("briefing_text", "")
			text += "Reward: %.0f Cr (Auto-accepted upon departure)\n" % avail_m.get("reward_credits", 0.0)
			MissionManager.accept_mission(str(avail_m["id"]), state)

	if not state.active_contract.is_empty():
		text += "\n[b][color=#40D8FF]ACTIVE CONTRACT — %s[/color][/b]\n" % str(state.active_contract.get("faction", "GalCop"))
		text += "%s\n" % str(state.active_contract.get("briefing_text", ""))
		text += "Destination: %s | Reward: %.0f Cr\n" % [state.active_contract.get("target_system_name", ""), float(state.active_contract.get("reward_credits", 0.0))]

	if not state.active_exploration_lead.is_empty():
		text += "\n[b][color=#FFD030]ACTIVE EXPLORATION LEAD — %s[/color][/b]\n" % str(state.active_exploration_lead.get("title", "Survey"))
		text += "%s\n" % str(state.active_exploration_lead.get("briefing_text", ""))
		text += "Target System: %s | Survey Bonus: %.0f Cr (follow [EXP] compass beacon)\n" % [state.active_exploration_lead.get("target_system_name", ""), float(state.active_exploration_lead.get("reward_credits", 0.0))]

	status_details.text = text
	_refresh_status_action_bar()

func refresh_market_tab() -> void:
	if not market_table:
		return

	for child in market_table.get_children():
		child.queue_free()

	var cur := state.get_current_system()
	var econ: int = int(cur.get("economy_index", 0))
	var market: Array[Dictionary] = MarketEngine.get_market_for_system(econ, market_rnd)
	var hermit_comms: Array = GameData.get_docking_config().get("rock_hermit", {}).get("frontier_commodities", []) if state.docked_at_hermit else []

	# Table Header Row
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 12)
	_add_cell(header_row, "COMMODITY", 220, true)
	_add_cell(header_row, "UNIT", 50, true)
	_add_cell(header_row, "PRICE (CR)", 100, true)
	_add_cell(header_row, "AVAIL", 70, true)
	_add_cell(header_row, "IN HOLD", 80, true)
	_add_cell(header_row, "ACTIONS", 260, true)
	market_table.add_child(header_row)

	var sep := HSeparator.new()
	market_table.add_child(sep)

	for item in market:
		var comm_id: String = str(item.get("id", ""))
		if state.docked_at_hermit and not hermit_comms.is_empty() and comm_id not in hermit_comms:
			continue
		var name_str: String = str(item.get("name", ""))
		var unit_str: String = str(item.get("unit", "t"))
		var comm_full: Dictionary = GameData.get_commodity(comm_id)
		var price: float = TradeManager.get_effective_price(comm_full, econ, market_rnd, state) if not comm_full.is_empty() else float(item.get("price", 0.0))
		var rumor_mult: float = state.get_market_price_multiplier(comm_id)
		var avail: int = TradeManager.get_available_quantity(comm_id, econ, market_rnd, state)
		var held: int = int(state.cargo_inventory.get(comm_id, 0))
		var icon_path: String = str(item.get("icon", ""))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)

		var name_box := HBoxContainer.new()
		name_box.custom_minimum_size.x = 220
		name_box.add_theme_constant_override("separation", 8)

		if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
			var tex_rect := TextureRect.new()
			tex_rect.texture = load(icon_path)
			tex_rect.custom_minimum_size = Vector2(20, 20)
			tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			name_box.add_child(tex_rect)

		var name_color: Color = Color(1.0, 0.35, 0.35) if item.get("illegal", false) else Color(0.95, 0.95, 0.95)
		var name_lbl := Label.new()
		name_lbl.text = name_str + (" *" if item.get("illegal", false) else "")
		name_lbl.add_theme_color_override("font_color", name_color)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_box.add_child(name_lbl)
		row.add_child(name_box)

		_add_cell(row, unit_str, 50, false)
		if rumor_mult > 1.01:
			var pct: int = int(roundf((rumor_mult - 1.0) * 100.0))
			_add_cell(row, "%.1f (+%d%%)" % [price, pct], 115, false, Color(1.0, 0.62, 0.12))
		else:
			_add_cell(row, "%.1f" % price, 115, false, Color(1.0, 0.85, 0.2))
		_add_cell(row, str(avail), 70, false, Color(0.3, 1.0, 0.5) if avail > 0 else Color(0.5, 0.5, 0.5))
		_add_cell(row, str(held), 80, false, Color(0.2, 0.9, 1.0) if held > 0 else Color(0.5, 0.5, 0.5))

		# Action buttons
		var actions := HBoxContainer.new()
		actions.custom_minimum_size.x = 260

		var btn_buy1 := Button.new()
		btn_buy1.text = "+1"
		btn_buy1.disabled = (avail <= 0 or state.credits < price)
		btn_buy1.pressed.connect(func(): _on_buy_commodity(comm_id, 1))
		actions.add_child(btn_buy1)

		var btn_buy_max := Button.new()
		btn_buy_max.text = "+Max"
		btn_buy_max.disabled = (avail <= 0 or state.credits < price)
		btn_buy_max.pressed.connect(func(): _on_buy_max_commodity(comm_id, price, avail))
		actions.add_child(btn_buy_max)

		var btn_sell1 := Button.new()
		btn_sell1.text = "-1"
		btn_sell1.disabled = (held <= 0)
		btn_sell1.pressed.connect(func(): _on_sell_commodity(comm_id, 1))
		actions.add_child(btn_sell1)

		var btn_sell_all := Button.new()
		btn_sell_all.text = "-All"
		btn_sell_all.disabled = (held <= 0)
		btn_sell_all.pressed.connect(func(): _on_sell_commodity(comm_id, held))
		actions.add_child(btn_sell_all)

		row.add_child(actions)
		market_table.add_child(row)

func _add_cell(parent: HBoxContainer, text: String, width: int, is_header: bool = false, color: Color = Color.WHITE) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.custom_minimum_size.x = width
	if is_header:
		lbl.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
	else:
		lbl.add_theme_color_override("font_color", color)
	parent.add_child(lbl)
	return lbl

func _on_buy_commodity(comm_id: String, amount: int) -> void:
	var cur := state.get_current_system()
	var econ: int = int(cur.get("economy_index", 0))
	var ok: bool = TradeManager.buy(comm_id, amount, econ, market_rnd, state)
	if ok:
		market_feedback.text = "Bought %d of %s." % [amount, comm_id]
		market_feedback.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
	else:
		var check := TradeManager.can_buy(comm_id, amount, econ, market_rnd, state)
		market_feedback.text = "Cannot buy: %s" % check.get("reason", "Unknown error")
		market_feedback.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
	refresh_header()
	refresh_market_tab()
	refresh_status_tab()

func _on_buy_max_commodity(comm_id: String, unit_price: float, avail: int) -> void:
	var cur := state.get_current_system()
	var comm := GameData.get_commodity(comm_id)
	var unit := str(comm.get("unit", "t"))

	var max_by_credits: int = int(state.credits / maxf(0.1, unit_price))
	var max_amount: int = mini(avail, max_by_credits)
	if unit == "t":
		var free_space: int = state.cargo_capacity_tonnes - TradeManager.get_current_tonnage(state)
		max_amount = mini(max_amount, free_space)

	if max_amount > 0:
		_on_buy_commodity(comm_id, max_amount)
	else:
		market_feedback.text = "Cannot buy max: insufficient funds or cargo hold full."
		market_feedback.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))

func _on_sell_commodity(comm_id: String, amount: int) -> void:
	var cur := state.get_current_system()
	var econ: int = int(cur.get("economy_index", 0))
	var ok: bool = TradeManager.sell(comm_id, amount, econ, market_rnd, state)
	if ok:
		market_feedback.text = "Sold %d of %s." % [amount, comm_id]
		market_feedback.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
	else:
		var check := TradeManager.can_sell(comm_id, amount, econ, market_rnd, state)
		market_feedback.text = "Cannot sell: %s" % check.get("reason", "Unknown error")
		market_feedback.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
	refresh_header()
	refresh_market_tab()
	refresh_status_tab()

func refresh_equip_tab() -> void:
	if not equip_table:
		return

	for child in equip_table.get_children():
		child.queue_free()

	var cur := state.get_current_system()
	var cur_tl: int = int(cur.get("tech_level", 0))
	var items: Array = GameData.get_equipment_list()

	for item in items:
		var item_id: String = str(item.get("id", ""))
		var name_str: String = str(item.get("name", ""))
		var price: float = float(item.get("price_credits", 0.0))
		var req_tl: int = int(item.get("tech_level", 0))
		var price_type: String = str(item.get("price_type", "upgrade"))
		var desc: String = str(item.get("description", ""))

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)

		var name_lbl := Label.new()
		name_lbl.text = name_str
		name_lbl.custom_minimum_size.x = 220
		row.add_child(name_lbl)

		var tl_lbl := Label.new()
		tl_lbl.text = "TL %d" % (req_tl + 1)
		tl_lbl.custom_minimum_size.x = 70
		if cur_tl < req_tl:
			tl_lbl.add_theme_color_override("font_color", Color(0.6, 0.3, 0.3))
		else:
			tl_lbl.add_theme_color_override("font_color", Color(0.3, 0.9, 0.4))
		row.add_child(tl_lbl)

		var price_lbl := Label.new()
		price_lbl.text = "%.1f Cr" % price if item_id != "fuel" else "2.0 Cr/0.1LY"
		price_lbl.custom_minimum_size.x = 110
		price_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
		row.add_child(price_lbl)

		if price_type == "weapon_mount":
			var mount_picker := OptionButton.new()
			mount_picker.add_item("Front Mount", 0)
			mount_picker.add_item("Rear Mount", 1)
			mount_picker.add_item("Left Mount", 2)
			mount_picker.add_item("Right Mount", 3)
			row.add_child(mount_picker)

			var btn_buy := Button.new()
			btn_buy.text = "Equip Mount"
			var mount_names: Array[String] = ["front", "rear", "left", "right"]
			btn_buy.pressed.connect(func():
				var mount: String = mount_names[mount_picker.selected]
				_on_buy_equipment(item_id, mount)
			)
			row.add_child(btn_buy)
		else:
			var btn_buy := Button.new()
			btn_buy.text = "Buy Upgrade" if item_id != "fuel" else "Fill Fuel Tank"
			var check := EquipmentManager.can_buy_equipment(item_id, cur_tl, state)
			btn_buy.disabled = not check.get("ok", false)
			btn_buy.pressed.connect(func(): _on_buy_equipment(item_id))
			row.add_child(btn_buy)

		equip_table.add_child(row)

func _on_buy_equipment(item_id: String, mount: String = "front") -> void:
	var cur := state.get_current_system()
	var cur_tl: int = int(cur.get("tech_level", 0))
	var ok: bool = EquipmentManager.buy_equipment(item_id, cur_tl, state, mount)
	if ok:
		equip_feedback.text = "Equipped %s." % item_id
		equip_feedback.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
	else:
		var check := EquipmentManager.can_buy_equipment(item_id, cur_tl, state, mount)
		equip_feedback.text = "Cannot buy: %s" % check.get("reason", "Unknown error")
		equip_feedback.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))

	refresh_header()
	refresh_equip_tab()
	refresh_status_tab()

func refresh_charts() -> void:
	var cur := state.get_current_system()
	if selected_target.is_empty():
		selected_target = cur

	if short_chart:
		short_chart.setup(cur, selected_target, state.current_galaxy_systems, state.fuel_light_years)
	if long_chart:
		long_chart.setup(cur, selected_target, state.current_galaxy_systems)

	_update_target_sidebars()

func _on_system_selected(system: Dictionary) -> void:
	selected_target = system
	if state != null and system.has("index"):
		state.target_system_index = int(system.get("index", state.current_system_index))
	refresh_charts()
	refresh_system_data_tab()

func _on_search_text_changed(text: String) -> void:
	if long_chart:
		long_chart.set_search_filter(text)

func _update_target_sidebars() -> void:
	var cur := state.get_current_system()
	var cur_coords: Vector2i = cur.get("coordinates", Vector2i.ZERO)
	var tgt_coords: Vector2i = selected_target.get("coordinates", Vector2i.ZERO)
	var dist_ly: float = GalaxyGenerator.calculate_distance_ly(cur_coords, tgt_coords)

	var text := "[b]%s[/b]\n" % selected_target.get("name", "Unknown")
	text += "Distance: %.1f LY\n" % dist_ly
	text += "Economy: %s\n" % selected_target.get("economy", "")
	text += "Government: %s\n" % selected_target.get("government", "")
	text += "Tech Level: %d\n" % selected_target.get("tech_level_displayed", 1)

	var in_range: bool = (dist_ly <= state.fuel_light_years and dist_ly > 0.05)
	if short_target_info:
		short_target_info.text = text
	if long_target_info:
		var long_txt: String = text
		if long_chart != null and long_chart.planned_route.size() >= 2:
			long_txt += "Route: %d jump(s)\n" % (long_chart.planned_route.size() - 1)
		long_target_info.text = long_txt

	if btn_short_jump:
		btn_short_jump.disabled = not in_range
		btn_short_jump.text = "Jump (%.1f LY)" % dist_ly if in_range else ("Out of Range" if dist_ly > state.fuel_light_years else "Current System")
	if btn_long_jump:
		btn_long_jump.disabled = not in_range
		btn_long_jump.text = "Jump (%.1f LY)" % dist_ly if in_range else ("Out of Range" if dist_ly > state.fuel_light_years else "Current System")
	if btn_galactic_jump:
		var g_drives: int = int(state.equipment.get("galactic_hyperdrive", 0))
		btn_galactic_jump.disabled = (g_drives <= 0)
		btn_galactic_jump.text = "Galactic Jump (G%d)" % ((state.current_galaxy + 1) % 8) if g_drives > 0 else "Galactic Jump (None)"

func _on_jump_pressed() -> void:
	var cur := state.get_current_system()
	var cur_coords: Vector2i = cur.get("coordinates", Vector2i.ZERO)
	var tgt_coords: Vector2i = selected_target.get("coordinates", Vector2i.ZERO)
	var dist_ly: float = GalaxyGenerator.calculate_distance_ly(cur_coords, tgt_coords)

	if dist_ly > state.fuel_light_years or dist_ly <= 0.05:
		return

	# Deduct fuel
	state.fuel_light_years = maxf(0.0, state.fuel_light_years - dist_ly)
	var from_idx: int = state.current_system_index
	state.current_system_index = int(selected_target.get("index", state.current_system_index))

	roll_market_random()
	state.decay_legal_status()
	selected_target = state.get_current_system()

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		eb.player_docked.emit(state.current_system_index)
		if eb.has_signal("credits_changed"):
			eb.credits_changed.connect(func(_val: float): refresh_header())
		eb.hyperspace_jumped.emit(from_idx, state.current_system_index)
		eb.system_changed.emit(state.current_galaxy, state.current_system_index)

	# Auto-save on dock if enabled
	if not state.classic_1984_mode:
		SaveManager.save_game("autosave", state)

	refresh_all()


func _on_galactic_jump_pressed() -> void:
	if not state.execute_galactic_jump():
		return
	roll_market_random()
	selected_target = state.get_current_system()
	if not state.classic_1984_mode:
		SaveManager.save_game("autosave", state)
	refresh_all()

func refresh_system_data_tab() -> void:
	var sys: Dictionary = selected_target if not selected_target.is_empty() else state.get_current_system()
	var cur := state.get_current_system()
	var dist: float = GalaxyGenerator.calculate_distance_ly(cur.get("coordinates", Vector2i.ZERO), sys.get("coordinates", Vector2i.ZERO))

	var text := "[b]DATA ON %s[/b]\n\n" % str(sys.get("name", "")).to_upper()
	text += "Distance: %.1f Light Years\n" % dist
	text += "Economy: %s\n" % sys.get("economy", "")
	text += "Government: %s\n" % sys.get("government", "")
	text += "Tech Level: %d\n" % sys.get("tech_level_displayed", 1)
	text += "Population: %.1f Billion\n" % float(sys.get("population_billions", 0.0))
	text += "Gross Productivity: %d M CR\n" % int(sys.get("productivity_m_cr", 0))
	text += "Average Radius: %d km\n" % int(sys.get("radius_km", 0))
	text += "Inhabitants: %s\n" % sys.get("species", "")
	var soup_desc: String = GoatSoup.generate_description(sys)
	if not soup_desc.is_empty():
		text += "\n%s\n" % soup_desc

	text += "\n[b][color=#40D8FF]GALACTIC NEWS NETWORK (GNN)[/color][/b]\n"
	text += _generate_gnn_bulletin(sys) + "\n"

	if _portrait_widget != null:
		var p_role: String = "hermit" if state.docked_at_hermit else ("naval" if int(sys.get("government_index", 3)) >= 4 else "trader")
		_portrait_widget.configure(int(sys.get("index", 7)) + state.current_galaxy * 31, p_role)

	system_data_text.text = text

func refresh_save_tab() -> void:
	var slots := SaveManager.list_slots()
	for slot in slots:
		var slot_id: String = str(slot.get("slot_id", ""))
		var node_path: String = "Body/TabContainer/SaveLoad/SlotContainer/Slot_%s/Info" % slot_id
		var lbl: Label = get_node_or_null(node_path)
		if lbl:
			if slot.get("empty", false):
				lbl.text = "Empty Slot"
			else:
				lbl.text = "%s | %s | %.1f Cr | %s" % [
					slot.get("commander_name", ""),
					slot.get("system_name", ""),
					float(slot.get("credits", 0.0)),
					slot.get("combat_rank", "")
				]

func on_save_slot_pressed(slot_id: String) -> void:
	var ok: bool = SaveManager.save_game(slot_id, state)
	if ok:
		save_feedback.text = "Saved game to Slot %s." % slot_id
		save_feedback.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
	else:
		save_feedback.text = "Failed to save game to Slot %s." % slot_id
		save_feedback.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
	refresh_save_tab()

func on_load_slot_pressed(slot_id: String) -> void:
	var ok: bool = SaveManager.load_game(slot_id, state)
	if ok:
		selected_target = state.get_current_system()
		save_feedback.text = "Loaded game from Slot %s." % slot_id
		save_feedback.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
		refresh_all()
	else:
		save_feedback.text = "Failed to load game from Slot %s." % slot_id
		save_feedback.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))

func _on_launch_pressed() -> void:
	if not state.docked_at_hermit:
		TradeManager.audit_contraband(state)
	state.docked_at_hermit = false
	var eb: Node = state.get_node_or_null("/root/EventBus")
	if eb:
		eb.player_launched.emit()
	get_tree().change_scene_to_file("res://game/flight/flight_sandbox.tscn")


func _setup_station_extras() -> void:
	if status_panel != null and _status_action_bar == null:
		_status_action_bar = HBoxContainer.new()
		_status_action_bar.name = "StatusActionBar"
		_status_action_bar.add_theme_constant_override("separation", 10)
		_status_action_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_status_action_bar.offset_top = -42.0
		_status_action_bar.offset_left = 12.0
		_status_action_bar.offset_right = -12.0
		status_panel.add_child(_status_action_bar)

	if data_panel != null and _portrait_widget == null:
		_portrait_widget = PortraitRenderer.new()
		_portrait_widget.name = "ContactPortrait"
		_portrait_widget.custom_minimum_size = Vector2(76, 86)
		_portrait_widget.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_portrait_widget.offset_left = -96.0
		_portrait_widget.offset_top = 12.0
		_portrait_widget.offset_right = -16.0
		_portrait_widget.offset_bottom = 98.0
		data_panel.add_child(_portrait_widget)

	if tab_container != null and _bulletin_panel == null:
		var b_root := VBoxContainer.new()
		b_root.name = "BulletinBoard"
		b_root.add_theme_constant_override("separation", 8)
		_bulletin_feedback = Label.new()
		_bulletin_feedback.name = "BulletinFeedback"
		_bulletin_feedback.add_theme_color_override("font_color", Color("#00FF58"))
		b_root.add_child(_bulletin_feedback)

		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bulletin_vbox = VBoxContainer.new()
		_bulletin_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bulletin_vbox.add_theme_constant_override("separation", 10)
		scroll.add_child(_bulletin_vbox)
		b_root.add_child(scroll)

		tab_container.add_child(b_root)
		_bulletin_panel = b_root

		var nav_bar: Node = get_node_or_null("Nav")
		if nav_bar != null:
			_bulletin_btn = Button.new()
			_bulletin_btn.name = "BulletinBtn"
			_bulletin_btn.text = "[8] Bulletin"
			_bulletin_btn.pressed.connect(func(): tab_container.current_tab = 7)
			nav_bar.add_child(_bulletin_btn)
			var save_btn: Node = nav_bar.get_node_or_null("SaveBtn")
			if save_btn != null:
				nav_bar.move_child(_bulletin_btn, save_btn.get_index() + 1)


func _track_system_index(sys_idx: int, label_prefix: String) -> void:
	var tgt: Dictionary = state.get_system_by_index(sys_idx)
	if tgt.is_empty():
		return
	selected_target = tgt
	state.target_system_index = sys_idx
	refresh_charts()
	if _bulletin_feedback != null:
		_bulletin_feedback.text = "%s: Nav computer locked on %s." % [label_prefix, str(tgt.get("name", "UNKNOWN")).to_upper()]


func refresh_bulletin_tab() -> void:
	if _bulletin_vbox == null:
		return
	for ch in _bulletin_vbox.get_children():
		ch.queue_free()

	var cur: Dictionary = state.get_current_system()

	# 1. GNN Dispatch
	var gnn_hdr := Label.new()
	gnn_hdr.text = "GALACTIC NEWS NETWORK (GNN)"
	gnn_hdr.add_theme_color_override("font_color", Color("#40D8FF"))
	_bulletin_vbox.add_child(gnn_hdr)

	var gnn_lbl := Label.new()
	gnn_lbl.text = _generate_gnn_bulletin(cur)
	gnn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bulletin_vbox.add_child(gnn_lbl)
	_bulletin_vbox.add_child(HSeparator.new())

	# 2. Live Dockside Market Rumours (Shortages)
	var rum_hdr := Label.new()
	rum_hdr.text = "DOCKSIDE TRADE RUMOURS (LIVE MARKET SHORTAGES)"
	rum_hdr.add_theme_color_override("font_color", Color("#FFD030"))
	_bulletin_vbox.add_child(rum_hdr)

	var rumors: Array[Dictionary] = MissionManager.generate_market_rumors_for_system(state)
	if rumors.is_empty():
		var none_r := Label.new()
		none_r.text = "No verified shortage whispers in local range."
		_bulletin_vbox.add_child(none_r)
	else:
		for r in rumors:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var rl := Label.new()
			rl.text = str(r.get("headline", ""))
			rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(rl)
			var track_btn := Button.new()
			track_btn.text = "Set Nav Target"
			var r_idx: int = int(r.get("target_system_index", -1))
			track_btn.pressed.connect(func(): _track_system_index(r_idx, "TRADE RUMOUR"))
			row.add_child(track_btn)
			_bulletin_vbox.add_child(row)
	_bulletin_vbox.add_child(HSeparator.new())

	# 3. Exploration & Salvage Leads
	var exp_hdr := Label.new()
	exp_hdr.text = "EXPLORATION & SALVAGE LEADS"
	exp_hdr.add_theme_color_override("font_color", Color("#00FF58"))
	_bulletin_vbox.add_child(exp_hdr)

	if not state.active_exploration_lead.is_empty():
		var a_row := HBoxContainer.new()
		a_row.add_theme_constant_override("separation", 10)
		var al := Label.new()
		al.text = "ACTIVE: %s — %s (Survey Bonus: %.0f Cr)" % [
			str(state.active_exploration_lead.get("title", "Lead")),
			str(state.active_exploration_lead.get("briefing_text", "")),
			float(state.active_exploration_lead.get("reward_credits", 0.0))
		]
		al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		al.add_theme_color_override("font_color", Color("#00FF58"))
		a_row.add_child(al)
		var at_btn := Button.new()
		at_btn.text = "Set Nav Target"
		var a_idx: int = int(state.active_exploration_lead.get("target_system_index", -1))
		at_btn.pressed.connect(func(): _track_system_index(a_idx, "EXPLORATION LEAD"))
		a_row.add_child(at_btn)
		_bulletin_vbox.add_child(a_row)
	else:
		var leads: Array[Dictionary] = MissionManager.generate_exploration_leads_for_system(state)
		for ld in leads:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var ll := Label.new()
			ll.text = "%s: %s" % [str(ld.get("title", "Lead")), str(ld.get("briefing_text", ""))]
			ll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(ll)
			var acc_btn := Button.new()
			acc_btn.text = "Accept (+%.0f Cr)" % float(ld.get("reward_credits", 0.0))
			acc_btn.pressed.connect(func():
				if MissionManager.accept_exploration_lead(ld, state):
					_track_system_index(int(ld.get("target_system_index", -1)), "ACCEPTED LEAD")
					refresh_status_tab()
					refresh_bulletin_tab()
			)
			row.add_child(acc_btn)
			_bulletin_vbox.add_child(row)
	_bulletin_vbox.add_child(HSeparator.new())

	# 4. Local Courier & VIP Contracts
	var con_hdr := Label.new()
	con_hdr.text = "LOCAL COURIER & VIP CONTRACTS"
	con_hdr.add_theme_color_override("font_color", Color("#40D8FF"))
	_bulletin_vbox.add_child(con_hdr)

	if not state.active_contract.is_empty():
		var c_row := HBoxContainer.new()
		c_row.add_theme_constant_override("separation", 10)
		var cl := Label.new()
		cl.text = "ACTIVE (%s): %s | Reward: %.0f Cr" % [
			str(state.active_contract.get("faction", "GalCop")),
			str(state.active_contract.get("briefing_text", "")),
			float(state.active_contract.get("reward_credits", 0.0))
		]
		cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cl.add_theme_color_override("font_color", Color("#40D8FF"))
		c_row.add_child(cl)
		var ct_btn := Button.new()
		ct_btn.text = "Set Nav Target"
		var c_idx: int = int(state.active_contract.get("target_system_index", -1))
		ct_btn.pressed.connect(func(): _track_system_index(c_idx, "ACTIVE CONTRACT"))
		c_row.add_child(ct_btn)
		_bulletin_vbox.add_child(c_row)
	else:
		var contracts: Array[Dictionary] = MissionManager.generate_contracts_for_system(state)
		for c in contracts:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var cl := Label.new()
			cl.text = "%s (%s): %s" % [str(c.get("title", "Contract")), str(c.get("faction", "GalCop")), str(c.get("briefing_text", ""))]
			cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(cl)
			var cb := Button.new()
			cb.text = "Accept (+%.0f Cr)" % float(c.get("reward_credits", 0.0))
			cb.pressed.connect(func():
				if MissionManager.accept_contract(c, state):
					_track_system_index(int(c.get("target_system_index", -1)), "ACCEPTED CONTRACT")
					refresh_status_tab()
					refresh_bulletin_tab()
			)
			row.add_child(cb)
			_bulletin_vbox.add_child(row)


func _refresh_status_action_bar() -> void:
	if _status_action_bar == null:
		return
	for ch in _status_action_bar.get_children():
		ch.queue_free()

	if state.active_contract.is_empty():
		var contracts: Array[Dictionary] = MissionManager.generate_contracts_for_system(state)
		for c in contracts:
			var btn := Button.new()
			btn.text = "Accept: %s -> %s (+%.0f Cr)" % [c.get("title", "Contract"), c.get("target_system_name", ""), float(c.get("reward_credits", 0.0))]
			btn.pressed.connect(func():
				MissionManager.accept_contract(c, state)
				refresh_status_tab()
			)
			_status_action_bar.add_child(btn)

	var t_cost: float = float(GameData.get_trumble_rules().get("offer_cost_credits", 30.0))
	if state.trumble_count == 0 and state.credits >= t_cost:
		var tr_btn := Button.new()
		tr_btn.text = "Buy Cute Pet Trumble (%.0f Cr)" % t_cost
		tr_btn.pressed.connect(func():
			if state.credits >= t_cost:
				state.credits -= t_cost
				state.trumble_count = 1
				var eb: Node = get_node_or_null("/root/EventBus")
				if eb:
					eb.credits_changed.emit(state.credits)
					if eb.has_signal("trumbles_changed"):
						eb.trumbles_changed.emit(state.trumble_count)
				refresh_header()
				refresh_status_tab()
		)
		_status_action_bar.add_child(tr_btn)


func _generate_gnn_bulletin(sys: Dictionary) -> String:
	var gnn: Dictionary = GameData.get_gnn_bulletins()
	if gnn.is_empty():
		return "No current galactic dispatches."
	var sys_name: String = str(sys.get("name", "UNKNOWN")).to_upper()
	var active_m: Dictionary = MissionManager.get_active_mission(state)
	var hints: Dictionary = gnn.get("mission_hints", {})
	if not active_m.is_empty() and hints.has(str(active_m.get("id", ""))):
		return str(hints[str(active_m["id"])])
	var completed: Array = state.equipment.get("completed_missions", [])
	var comp_news: Dictionary = gnn.get("completed_mission_news", {})
	if not completed.is_empty():
		var latest_done: String = str(completed[completed.size() - 1])
		if comp_news.has(latest_done):
			return str(comp_news[latest_done])
	var gov: int = int(sys.get("government_index", 3))
	if gov <= 1:
		var an_list: Array = gnn.get("anarchy_templates", [])
		if not an_list.is_empty():
			return str(an_list[int(sys.get("index", 0)) % an_list.size()]).replace("{SYSTEM}", sys_name)
	var gen_list: Array = gnn.get("general_templates", [])
	if not gen_list.is_empty():
		return str(gen_list[(int(sys.get("index", 0)) + state.current_galaxy) % gen_list.size()]).replace("{SYSTEM}", sys_name).replace("{GALAXY}", "GALAXY %d" % state.current_galaxy)
	return "All trade lanes nominal."

func _on_hangar_pressed() -> void:
	get_tree().change_scene_to_file("res://game/ships/ship_viewer.tscn")
