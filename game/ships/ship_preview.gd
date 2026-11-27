class_name ShipPreview
extends Node3D

@export var ship_to_show: String = "cobra_mk_3"
@export var show_wireframe: bool = false
@export var ship_rotation_deg: Vector3 = Vector3(15.0, -35.0, 10.0)

@onready var visual: ShipVisual = $ShipVisual
@onready var label: Label = $CanvasLayer/Label


func _ready() -> void:
	if visual != null:
		visual.ship_id = ship_to_show
		visual.set_wireframe_mode(show_wireframe)
		visual.rotation_degrees = ship_rotation_deg
	
	if label != null:
		var mode_str := "CLASSIC 1984 WIREFRAME" if show_wireframe else "MODERN FACETED PBR"
		label.text = "%s [%s]" % [ship_to_show.to_upper(), mode_str]
