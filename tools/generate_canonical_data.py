"""
Generates canonical BBC Micro Elite data JSON files and JSON schemas for Elite Reimagined.
Extracts exact 6502 data tables:
- QQ23 commodity table (17 commodities)
- Two-letter system name tokens (32 tokens)
- System data bit rules
- Equipment pricing and Tech Level availability
- Combat rank kill thresholds
- Gameplay rules & physics constants
"""
import json
import os
from pathlib import Path
import jsonschema

DATA_DIR = Path(__file__).resolve().parent.parent / "data"
SCHEMA_DIR = Path(__file__).resolve().parent.parent / "schemas"

os.makedirs(DATA_DIR, exist_ok=True)
os.makedirs(SCHEMA_DIR, exist_ok=True)

# 1. COMMODITIES (QQ23)
# base_price, economic_factor, unit, base_availability, mask, illegal
commodities_data = {
    "commodities": [
        {
            "id": "food",
            "name": "Food",
            "base_price": 19,
            "economic_factor": -2,
            "unit": "t",
            "base_availability": 6,
            "mask": 1,
            "illegal": False
        },
        {
            "id": "textiles",
            "name": "Textiles",
            "base_price": 20,
            "economic_factor": -1,
            "unit": "t",
            "base_availability": 10,
            "mask": 3,
            "illegal": False
        },
        {
            "id": "radioactives",
            "name": "Radioactives",
            "base_price": 65,
            "economic_factor": -3,
            "unit": "t",
            "base_availability": 2,
            "mask": 7,
            "illegal": False
        },
        {
            "id": "slaves",
            "name": "Slaves",
            "base_price": 40,
            "economic_factor": -5,
            "unit": "t",
            "base_availability": 226,
            "mask": 31,
            "illegal": True
        },
        {
            "id": "liquor_wines",
            "name": "Liquor/Wines",
            "base_price": 83,
            "economic_factor": -5,
            "unit": "t",
            "base_availability": 251,
            "mask": 15,
            "illegal": False
        },
        {
            "id": "luxuries",
            "name": "Luxuries",
            "base_price": 196,
            "economic_factor": 8,
            "unit": "t",
            "base_availability": 54,
            "mask": 3,
            "illegal": False
        },
        {
            "id": "narcotics",
            "name": "Narcotics",
            "base_price": 235,
            "economic_factor": 29,
            "unit": "t",
            "base_availability": 8,
            "mask": 120,
            "illegal": True
        },
        {
            "id": "computers",
            "name": "Computers",
            "base_price": 154,
            "economic_factor": 14,
            "unit": "t",
            "base_availability": 56,
            "mask": 3,
            "illegal": False
        },
        {
            "id": "machinery",
            "name": "Machinery",
            "base_price": 117,
            "economic_factor": 6,
            "unit": "t",
            "base_availability": 40,
            "mask": 7,
            "illegal": False
        },
        {
            "id": "alloys",
            "name": "Alloys",
            "base_price": 78,
            "economic_factor": 1,
            "unit": "t",
            "base_availability": 17,
            "mask": 31,
            "illegal": False
        },
        {
            "id": "firearms",
            "name": "Firearms",
            "base_price": 124,
            "economic_factor": 13,
            "unit": "t",
            "base_availability": 29,
            "mask": 7,
            "illegal": True
        },
        {
            "id": "furs",
            "name": "Furs",
            "base_price": 176,
            "economic_factor": -9,
            "unit": "t",
            "base_availability": 220,
            "mask": 63,
            "illegal": False
        },
        {
            "id": "minerals",
            "name": "Minerals",
            "base_price": 32,
            "economic_factor": -1,
            "unit": "t",
            "base_availability": 53,
            "mask": 3,
            "illegal": False
        },
        {
            "id": "gold",
            "name": "Gold",
            "base_price": 97,
            "economic_factor": -1,
            "unit": "k",
            "base_availability": 66,
            "mask": 7,
            "illegal": False
        },
        {
            "id": "platinum",
            "name": "Platinum",
            "base_price": 171,
            "economic_factor": -2,
            "unit": "k",
            "base_availability": 55,
            "mask": 31,
            "illegal": False
        },
        {
            "id": "gem_stones",
            "name": "Gem-Stones",
            "base_price": 45,
            "economic_factor": -1,
            "unit": "g",
            "base_availability": 250,
            "mask": 15,
            "illegal": False
        },
        {
            "id": "alien_items",
            "name": "Alien Items",
            "base_price": 53,
            "economic_factor": 15,
            "unit": "t",
            "base_availability": 192,
            "mask": 7,
            "illegal": False
        }
    ]
}

commodities_schema = {
    "$schema": "http://json-schema.org/draft-07/schema#",
    "title": "CommoditiesConfig",
    "type": "object",
    "required": ["commodities"],
    "properties": {
        "commodities": {
            "type": "array",
            "items": {
                "type": "object",
                "required": ["id", "name", "base_price", "economic_factor", "unit", "base_availability", "mask", "illegal"],
                "properties": {
                    "id": {"type": "string"},
                    "name": {"type": "string"},
                    "base_price": {"type": "integer", "minimum": 0, "maximum": 255},
                    "economic_factor": {"type": "integer"},
                    "unit": {"type": "string", "enum": ["t", "k", "g"]},
                    "base_availability": {"type": "integer", "minimum": 0, "maximum": 255},
                    "mask": {"type": "integer", "minimum": 0, "maximum": 255},
                    "illegal": {"type": "boolean"}
                }
            }
        }
    }
}

# 2. NAME TOKENS (cpl)
name_tokens_data = {
    "tokens": [
        "??", "LE", "XE", "GE", "ZA", "CE", "BI", "SO",
        "US", "ES", "AR", "MA", "IN", "DI", "RE", "A",
        "ER", "AT", "EN", "BE", "RA", "LA", "VE", "TI",
        "ED", "OR", "QU", "AN", "TE", "IS", "RI", "ON"
    ]
}

name_tokens_schema = {
    "$schema": "http://json-schema.org/draft-07/schema#",
    "title": "NameTokensConfig",
    "type": "object",
    "required": ["tokens"],
    "properties": {
        "tokens": {
            "type": "array",
            "minItems": 32,
            "maxItems": 32,
            "items": {"type": "string"}
        }
    }
}

# 3. UNIVERSE CONFIG (Galaxies & System Seeds)
universe_config_data = {
    "galaxy_count": 8,
    "systems_per_galaxy": 256,
    "galaxy_0_seed": [23114, 584, 46931],  # 0x5A4A, 0x0248, 0xB753
    "economies": [
        "Rich Industrial",
        "Average Industrial",
        "Poor Industrial",
        "Mainly Industrial",
        "Mainly Agricultural",
        "Rich Agricultural",
        "Average Agricultural",
        "Poor Agricultural"
    ],
    "governments": [
        "Anarchy",
        "Feudal",
        "Multi-government",
        "Dictatorship",
        "Communist",
        "Confederacy",
        "Democracy",
        "Corporate State"
    ],
    "species_adjectives_1": ["Large ", "Fierce ", "Small "],
    "species_adjectives_2": ["Green ", "Red ", "Yellow ", "Blue ", "Black ", "Harmless "],
    "species_adjectives_3": ["Slimy ", "Bug-Eyed ", "Horned ", "Bony ", "Fat ", "Furry "],
    "species_names": ["Rodents", "Frogs", "Lizards", "Lobsters", "Birds", "Humanoids", "Felines", "Insects"]
}

universe_config_schema = {
    "$schema": "http://json-schema.org/draft-07/schema#",
    "title": "UniverseConfig",
    "type": "object",
    "required": ["galaxy_count", "systems_per_galaxy", "galaxy_0_seed", "economies", "governments"],
    "properties": {
        "galaxy_count": {"type": "integer"},
        "systems_per_galaxy": {"type": "integer"},
        "galaxy_0_seed": {
            "type": "array",
            "items": {"type": "integer"},
            "minItems": 3,
            "maxItems": 3
        },
        "economies": {"type": "array", "items": {"type": "string"}},
        "governments": {"type": "array", "items": {"type": "string"}},
        "species_adjectives_1": {"type": "array", "items": {"type": "string"}},
        "species_adjectives_2": {"type": "array", "items": {"type": "string"}},
        "species_adjectives_3": {"type": "array", "items": {"type": "string"}},
        "species_names": {"type": "array", "items": {"type": "string"}}
    }
}

# 4. EQUIPMENT
equipment_data = {
    "equipment": [
        {
            "id": "fuel",
            "name": "Fuel",
            "price_credits": 140.0,
            "price_type": "full_tank",
            "tech_level": 0,
            "max_units": 70,  # 7.0 LY
            "description": "Hyperspace fuel up to 7.0 light years capacity (2.0 Cr per 0.1 LY)."
        },
        {
            "id": "missile",
            "name": "Missile",
            "price_credits": 30.0,
            "price_type": "unit",
            "tech_level": 0,
            "max_units": 4,
            "description": "Homing missile capable of tracking and destroying targeted vessels."
        },
        {
            "id": "large_cargo_bay",
            "name": "Large Cargo Bay",
            "price_credits": 400.0,
            "price_type": "upgrade",
            "tech_level": 0,
            "max_units": 1,
            "description": "Expands cargo hold from 20 to 35 tonnes."
        },
        {
            "id": "ecm_system",
            "name": "E.C.M. System",
            "price_credits": 600.0,
            "price_type": "upgrade",
            "tech_level": 2,
            "max_units": 1,
            "description": "Electronic Countermeasures to detonate incoming enemy missiles."
        },
        {
            "id": "pulse_laser",
            "name": "Pulse Laser",
            "price_credits": 400.0,
            "price_type": "weapon_mount",
            "tech_level": 3,
            "max_units": 4,
            "description": "Standard energy weapon, moderate rate of fire and heat generation."
        },
        {
            "id": "beam_laser",
            "name": "Beam Laser",
            "price_credits": 1000.0,
            "price_type": "weapon_mount",
            "tech_level": 4,
            "max_units": 4,
            "description": "High continuous beam damage, higher thermal buildup."
        },
        {
            "id": "fuel_scoops",
            "name": "Fuel Scoops",
            "price_credits": 525.0,
            "price_type": "upgrade",
            "tech_level": 5,
            "max_units": 1,
            "description": "Harvests free fuel from stellar coronas and retrieves cargo canisters/asteroids."
        },
        {
            "id": "escape_pod",
            "name": "Escape Pod",
            "price_credits": 1000.0,
            "price_type": "upgrade",
            "tech_level": 6,
            "max_units": 1,
            "description": "Ejection capsule ensuring survival and safe station transfer on ship loss."
        },
        {
            "id": "energy_bomb",
            "name": "Energy Bomb",
            "price_credits": 900.0,
            "price_type": "unit",
            "tech_level": 7,
            "max_units": 1,
            "description": "One-shot tactical superweapon releasing a lethal area-of-effect blast."
        },
        {
            "id": "energy_unit",
            "name": "Extra Energy Unit",
            "price_credits": 1500.0,
            "price_type": "upgrade",
            "tech_level": 8,
            "max_units": 1,
            "description": "Doubles shield/energy recharge rate."
        },
        {
            "id": "docking_computer",
            "name": "Docking Computer",
            "price_credits": 1000.0,
            "price_type": "upgrade",
            "tech_level": 9,
            "max_units": 1,
            "description": "Automated autopilot for safe approach and rotation matching into station docking slots."
        },
        {
            "id": "galactic_hyperdrive",
            "name": "Galactic Hyperspace",
            "price_credits": 5000.0,
            "price_type": "unit",
            "tech_level": 10,
            "max_units": 1,
            "description": "Single-use intergalactic hyperdrive jumping to the next galaxy."
        },
        {
            "id": "military_laser",
            "name": "Military Laser",
            "price_credits": 6000.0,
            "price_type": "weapon_mount",
            "tech_level": 11,
            "max_units": 4,
            "expanded_only": True,
            "description": "Maximum destructive output, naval-grade precision weapon."
        },
        {
            "id": "mining_laser",
            "name": "Mining Laser",
            "price_credits": 800.0,
            "price_type": "weapon_mount",
            "tech_level": 11,
            "max_units": 4,
            "expanded_only": True,
            "description": "Heavy industrial laser designed to shatter asteroids into collectable fragments."
        }
    ]
}

equipment_schema = {
    "$schema": "http://json-schema.org/draft-07/schema#",
    "title": "EquipmentConfig",
    "type": "object",
    "required": ["equipment"],
    "properties": {
        "equipment": {
            "type": "array",
            "items": {
                "type": "object",
                "required": ["id", "name", "price_credits", "price_type", "tech_level", "max_units", "description"],
                "properties": {
                    "id": {"type": "string"},
                    "name": {"type": "string"},
                    "price_credits": {"type": "number", "minimum": 0},
                    "price_type": {"type": "string", "enum": ["unit", "full_tank", "upgrade", "weapon_mount"]},
                    "tech_level": {"type": "integer", "minimum": 0},
                    "max_units": {"type": "integer", "minimum": 1},
                    "expanded_only": {"type": "boolean"},
                    "description": {"type": "string"}
                }
            }
        }
    }
}

# 5. RANKS & LEGAL STATUS
ranks_data = {
    "ratings": [
        {"rank": "Harmless", "min_kills": 0, "max_kills": 7},
        {"rank": "Mostly Harmless", "min_kills": 8, "max_kills": 15},
        {"rank": "Poor", "min_kills": 16, "max_kills": 31},
        {"rank": "Average", "min_kills": 32, "max_kills": 63},
        {"rank": "Above Average", "min_kills": 64, "max_kills": 127},
        {"rank": "Competent", "min_kills": 128, "max_kills": 511},
        {"rank": "Dangerous", "min_kills": 512, "max_kills": 2559},
        {"rank": "Deadly", "min_kills": 2560, "max_kills": 6399},
        {"rank": "ELITE", "min_kills": 6400, "max_kills": 65535}
    ],
    "legal_statuses": [
        {"status": "Clean", "min_legal": 0, "max_legal": 0},
        {"status": "Offender", "min_legal": 1, "max_legal": 49},
        {"status": "Fugitive", "min_legal": 50, "max_legal": 255}
    ]
}

ranks_schema = {
    "$schema": "http://json-schema.org/draft-07/schema#",
    "title": "RanksConfig",
    "type": "object",
    "required": ["ratings", "legal_statuses"],
    "properties": {
        "ratings": {
            "type": "array",
            "items": {
                "type": "object",
                "required": ["rank", "min_kills", "max_kills"],
                "properties": {
                    "rank": {"type": "string"},
                    "min_kills": {"type": "integer", "minimum": 0},
                    "max_kills": {"type": "integer"}
                }
            }
        },
        "legal_statuses": {
            "type": "array",
            "items": {
                "type": "object",
                "required": ["status", "min_legal", "max_legal"],
                "properties": {
                    "status": {"type": "string"},
                    "min_legal": {"type": "integer"},
                    "max_legal": {"type": "integer"}
                }
            }
        }
    }
}

# 6. GAMEPLAY RULES
gameplay_rules_data = {
    "starting_commander": {
        "name": "Jameson",
        "credits": 100.0,
        "fuel_light_years": 7.0,
        "max_fuel_light_years": 7.0,
        "cargo_capacity_tonnes": 20,
        "galaxy": 0,
        "system_index": 7,  # Lave
        "legal_status": 0,
        "kills": 0,
        "equipment": {
            "front_laser": "pulse_laser",
            "rear_laser": "none",
            "left_laser": "none",
            "right_laser": "none",
            "missiles": 3,
            "large_cargo_bay": False,
            "ecm_system": False,
            "fuel_scoops": False,
            "escape_pod": False,
            "energy_bomb": 0,
            "energy_unit": False,
            "docking_computer": False,
            "galactic_hyperdrive": 0
        }
    },
    "flight_physics": {
        "floating_origin_threshold_meters": 2500.0,
        "safe_zone_radius_meters": 5000.0,
        "max_speed_cobra3": 60.0,
        "max_roll_rate_rad": 2.2,
        "max_pitch_rate_rad": 1.5,
        "max_yaw_rate_rad": 1.0,
        "docking_envelope": {
            "modern": {
                "max_offset_meters": 45.0,
                "max_angle_degrees": 25.0,
                "max_speed": 40.0
            },
            "classic_1984": {
                "max_offset_meters": 18.0,
                "max_angle_degrees": 10.0,
                "max_speed": 22.0
            }
        }
    },
    "contraband_penalties": {
        "slaves_fine_per_tonne": 12.0,
        "narcotics_fine_per_tonne": 25.0,
        "firearms_fine_per_tonne": 15.0,
        "legal_status_penalty_per_tonne": 4
    }
}

gameplay_rules_schema = {
    "$schema": "http://json-schema.org/draft-07/schema#",
    "title": "GameplayRulesConfig",
    "type": "object",
    "required": ["starting_commander", "flight_physics", "contraband_penalties"],
    "properties": {
        "starting_commander": {"type": "object"},
        "flight_physics": {"type": "object"},
        "contraband_penalties": {"type": "object"}
    }
}

files_to_save = [
    ("commodities.json", commodities_data, "commodities.schema.json", commodities_schema),
    ("name_tokens.json", name_tokens_data, "name_tokens.schema.json", name_tokens_schema),
    ("universe_config.json", universe_config_data, "universe_config.schema.json", universe_config_schema),
    ("equipment.json", equipment_data, "equipment.schema.json", equipment_schema),
    ("ranks.json", ranks_data, "ranks.schema.json", ranks_schema),
    ("gameplay_rules.json", gameplay_rules_data, "gameplay_rules.schema.json", gameplay_rules_schema),
]

for filename, data, schema_name, schema in files_to_save:
    jsonschema.validate(instance=data, schema=schema)
    with open(DATA_DIR / filename, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
    with open(SCHEMA_DIR / schema_name, "w", encoding="utf-8") as f:
        json.dump(schema, f, indent=2)
    print(f"Generated & validated {filename} against {schema_name}")

print("All canonical BBC Elite data JSON files and schemas generated successfully!")
