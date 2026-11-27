class_name ShipBlueprint
extends RefCounted

## Canonical Ship Blueprint Model for Elite Reimagined.
## Encapsulates all 6502 BBC Micro blueprint parameters and dimensions.

var id: String = ""
var name: String = ""
var ship_class: String = ""
var canisters_max: int = 0
var scoop_item: Variant = null
var targetable_area: int = 0
var gun_vertex: int = 0
var explosion_count: int = 0
var vertex_count: int = 0
var edge_count: int = 0
var bounty: float = 0.0
var face_count: int = 0
var visibility_distance: int = 0
var max_energy: int = 0
var max_speed: int = 0
var normal_scale: int = 0
var laser_power: int = 0
var missiles: int = 0
var newb_flags: Dictionary = {}
var dimensions: Vector3 = Vector3.ZERO
var vertices: Array = []
var edges: Array = []
var faces: Array = []
var mesh_path: String = ""


static func from_dict(data: Dictionary) -> ShipBlueprint:
	var bp := ShipBlueprint.new()
	bp.id = str(data.get("id", ""))
	bp.name = str(data.get("name", ""))
	bp.ship_class = str(data.get("ship_class", ""))
	bp.canisters_max = int(data.get("canisters_max", 0))
	bp.scoop_item = data.get("scoop_item", null)
	bp.targetable_area = int(data.get("targetable_area", 0))
	bp.gun_vertex = int(data.get("gun_vertex", 0))
	bp.explosion_count = int(data.get("explosion_count", 0))
	bp.vertex_count = int(data.get("vertex_count", 0))
	bp.edge_count = int(data.get("edge_count", 0))
	bp.bounty = float(data.get("bounty", 0.0))
	bp.face_count = int(data.get("face_count", 0))
	bp.visibility_distance = int(data.get("visibility_distance", 0))
	bp.max_energy = int(data.get("max_energy", 0))
	bp.max_speed = int(data.get("max_speed", 0))
	bp.normal_scale = int(data.get("normal_scale", 0))
	bp.laser_power = int(data.get("laser_power", 0))
	bp.missiles = int(data.get("missiles", 0))
	bp.newb_flags = data.get("newb_flags", {}).duplicate(true)
	
	var dims: Dictionary = data.get("dimensions", {})
	bp.dimensions = Vector3(
		float(dims.get("x", 0.0)),
		float(dims.get("y", 0.0)),
		float(dims.get("z", 0.0))
	)
	
	bp.vertices = data.get("vertices", []).duplicate(true)
	bp.edges = data.get("edges", []).duplicate(true)
	bp.faces = data.get("faces", []).duplicate(true)
	bp.mesh_path = str(data.get("mesh_path", ""))
	return bp
