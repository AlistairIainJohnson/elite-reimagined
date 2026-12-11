class_name EventBusNode
extends Node

## Typed global event bus for decoupled gameplay, UI, audio, and mission signals.

# Universe & Flight Events
signal system_changed(galaxy_index: int, system_index: int)
signal hyperspace_countdown_started(duration_seconds: float)
signal hyperspace_jumped(from_system: int, to_system: int)
signal galactic_jumped(new_galaxy: int)
signal witchspace_entered()
signal wireframe_mode_toggled(enabled: bool)
signal render_mode_changed(mode: int)
signal model_detail_changed(detail_level: int)

# Docking & Station Events
signal player_docked(system_index: int)
signal hermit_docked()
signal player_launched()
signal docking_approach_started()
signal docking_failed(reason: String)

# Combat & Ship Events
signal player_fired_laser(mount_index: int, hit: bool)
signal player_took_damage(shield_damage: float, hull_damage: float)
signal missile_armed()
signal missile_fired(target: Node3D)
signal missile_unarmed()
signal ecm_activated()
signal energy_bomb_detonated()
signal cloak_toggled(active: bool)
signal trumbles_changed(count: int)
signal ship_destroyed(ship_id: String, bounty_credits: float)
signal player_destroyed()

# Economy & Outfitting Events
signal credits_changed(new_balance: float)
signal cargo_changed(commodity_id: String, new_amount: int)
signal equipment_bought(item_id: String)

# Progression & Missions
signal legal_status_changed(new_status: int, status_label: String)
signal rank_promoted(new_rank: String)
signal mission_triggered(mission_id: String, brief_text: String)
signal mission_completed(mission_id: String, reward_credits: float)

# Audio Director State Signals
signal music_state_requested(state_name: String)
signal threat_level_changed(threat_score: float)
