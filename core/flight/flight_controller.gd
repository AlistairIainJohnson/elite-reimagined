class_name FlightController
extends RefCounted

## 6DOF Orthonormal Vector Flight Controller for Elite Reimagined.
## Replicates the BBC Micro 6502 orthonormal basis flight simulation (TIDY)
## with dual support for Modernized Arcade-Sim and Classic 1984 Mode.

enum FlightMode {
	ARCADE_SIM = 0,
	CLASSIC_1984 = 1,
}

enum CockpitView {
	FRONT = 0,
	REAR = 1,
	LEFT = 2,
	RIGHT = 3,
}

# Current Orthonormal Transform (nose = -basis.z, roof = basis.y, side = basis.x)
var transform: Transform3D = Transform3D.IDENTITY
var position: Vector3 = Vector3.ZERO:
	get:
		return transform.origin
	set(value):
		transform.origin = value

# Flight Parameters loaded from GameData (zero hardcoded domain parameters)
var flight_mode: FlightMode = FlightMode.ARCADE_SIM
var current_view: CockpitView = CockpitView.FRONT

var max_speed: float = 60.0
var max_roll_rate: float = 2.2
var max_pitch_rate: float = 1.5
var max_yaw_rate: float = 1.0

# Current dynamic state
var speed: float = 0.0
var target_speed: float = 0.0
var acceleration: float = 25.0

# Rotational rates (rad/s)
var roll_rate: float = 0.0
var pitch_rate: float = 0.0
var yaw_rate: float = 0.0

# Damping factors
var angular_damping: float = 8.0


func _init() -> void:
	load_parameters()
	tidy_basis()


func load_parameters() -> void:
	var rules: Dictionary = GameData.get_gameplay_rules()
	if rules.has("flight_physics"):
		var fp: Dictionary = rules["flight_physics"]
		max_speed = float(fp.get("max_speed_cobra3", 60.0))
		max_roll_rate = float(fp.get("max_roll_rate_rad", 2.2))
		max_pitch_rate = float(fp.get("max_pitch_rate_rad", 1.5))
		max_yaw_rate = float(fp.get("max_yaw_rate_rad", 1.0))


## Enforces the TIDY invariant: orthonormalize the Basis every physics tick
## to permanently eliminate cumulative floating-point rounding drift.
func tidy_basis() -> void:
	transform.basis = transform.basis.orthonormalized()


## Calculates the maximum orthogonality error across the basis vectors.
## Used by automated soak tests to verify drift remains < 1e-5 over 10,000+ ticks.
func get_orthogonality_error() -> float:
	var x: Vector3 = transform.basis.x
	var y: Vector3 = transform.basis.y
	var z: Vector3 = transform.basis.z
	var dot_xy: float = abs(x.dot(y))
	var dot_yz: float = abs(y.dot(z))
	var dot_zx: float = abs(z.dot(x))
	var len_x_err: float = abs(x.length() - 1.0)
	var len_y_err: float = abs(y.length() - 1.0)
	var len_z_err: float = abs(z.length() - 1.0)
	return maxf(maxf(dot_xy, maxf(dot_yz, dot_zx)), maxf(len_x_err, maxf(len_y_err, len_z_err)))


## Steps the flight model by delta seconds given normalized input axes (-1.0 to +1.0).
func tick_flight(
	delta: float,
	pitch_input: float,
	roll_input: float,
	yaw_input: float,
	throttle_delta: float
) -> void:
	# 1. Throttle & Speed adjustment
	if absf(throttle_delta) > 0.001:
		target_speed = clampf(target_speed + throttle_delta * max_speed * delta, 0.0, max_speed)
	
	if flight_mode == FlightMode.CLASSIC_1984:
		# Classic 1984 has instantaneous throttle steps
		speed = target_speed
	else:
		# Modernized arcade-sim has smooth throttle spooling
		speed = move_toward(speed, target_speed, acceleration * delta)

	# 2. Angular rates calculation
	var target_pitch: float = -clampf(pitch_input, -1.0, 1.0) * max_pitch_rate
	var target_roll: float = -clampf(roll_input, -1.0, 1.0) * max_roll_rate
	var target_yaw: float = 0.0
	
	# In Classic 1984 Mode, Yaw is strictly disabled (pitch & roll banking only)
	if flight_mode == FlightMode.ARCADE_SIM:
		target_yaw = -clampf(yaw_input, -1.0, 1.0) * max_yaw_rate

	if flight_mode == FlightMode.CLASSIC_1984:
		pitch_rate = target_pitch
		roll_rate = target_roll
		yaw_rate = 0.0
	else:
		pitch_rate = move_toward(pitch_rate, target_pitch, angular_damping * delta * max_pitch_rate)
		roll_rate = move_toward(roll_rate, target_roll, angular_damping * delta * max_roll_rate)
		yaw_rate = move_toward(yaw_rate, target_yaw, angular_damping * delta * max_yaw_rate)

	# 3. Apply rotations using orthonormal local axes
	# Pitch: rotation around local X axis (basis.x)
	# Yaw: rotation around local Y axis (basis.y)
	# Roll: rotation around local Z axis (basis.z)
	if absf(pitch_rate) > 1e-5:
		transform.basis = transform.basis.rotated(transform.basis.x, pitch_rate * delta)
	if absf(yaw_rate) > 1e-5:
		transform.basis = transform.basis.rotated(transform.basis.y, yaw_rate * delta)
	if absf(roll_rate) > 1e-5:
		transform.basis = transform.basis.rotated(transform.basis.z, roll_rate * delta)

	# 4. TIDY invariant orthonormalization
	tidy_basis()

	# 5. Position translation along nose direction (-basis.z in Godot convention)
	var forward_dir: Vector3 = -transform.basis.z
	transform.origin += forward_dir * (speed * delta)


## Sets the active cockpit camera view (Front, Rear, Left, Right).
func set_view(view: CockpitView) -> void:
	current_view = view


## Returns the forward-facing vector for the currently active view.
func get_view_direction() -> Vector3:
	match current_view:
		CockpitView.FRONT:
			return -transform.basis.z
		CockpitView.REAR:
			return transform.basis.z
		CockpitView.LEFT:
			return -transform.basis.x
		CockpitView.RIGHT:
			return transform.basis.x
		_:
			return -transform.basis.z


## Returns the local rotation offset (in radians) for the active camera view.
func get_view_rotation_y() -> float:
	match current_view:
		CockpitView.FRONT:
			return 0.0
		CockpitView.REAR:
			return PI
		CockpitView.LEFT:
			return PI * 0.5
		CockpitView.RIGHT:
			return -PI * 0.5
		_:
			return 0.0
