extends Node3D
## First-person rig: the rigged arms, the equipped weapon and its attachments.
##
## Only one weapon model is ever resident: loading a new one frees the previous
## mesh and its resources before the next model is read.

signal weapon_loaded(weapon: WeaponResource)
signal attachment_visibility_changed(suppressor: bool, laser: bool)

const ARMS_PATH := "res://assets/models/arms/arms.glb"
const ACCESSORY_DIR := "res://assets/models/weapons/Accessories/"
const SUPPRESSOR_MODEL := ACCESSORY_DIR + "Silencer_1.obj"

## Resting place of the weapon in camera space (reference image 1 framing).
const MOUNT_POSITION := Vector3(0.30, -0.085, -0.38)
const SHOULDER_RIGHT := Vector3(0.54, -0.46, 0.08)
const SHOULDER_LEFT := Vector3(0.20, -0.44, -0.16)
const MOUNT_ROTATION_DEG := Vector3(-1.0, 15.0, 0.0)

const TARGET_LENGTH := {
	"PISTOL": 0.22,
	"SMG": 0.44,
	"AR": 0.62,
	"SNIPER": 0.82,
}

## The armature is a T-pose pointing along +X; this yaw swings it so the right
## hand lands on the grip and both arms run back towards the shoulder off-screen.
const ARMS_YAW_DEG := 110.0
const ARMS_ROLL_DEG := -16.0

@onready var weapon_mount: Node3D = $WeaponMount
@onready var arms_anchor: Node3D = $ArmsAnchor
@onready var muzzle_point: Node3D = $MuzzlePoint
@onready var muzzle_light: OmniLight3D = $MuzzleFlash
@onready var muzzle_mesh: MeshInstance3D = $MuzzleFlash/MuzzleFlashMesh

var current_weapon: WeaponResource = null
var arms_scale: float = 0.34

var _weapon_root: Node3D = null
var _suppressor_root: Node3D = null
var _laser_root: Node3D = null
var _laser_beam: MeshInstance3D = null
var _arms_instance: Node3D = null
var _skeleton: Skeleton3D = null
var _hand_attachment: BoneAttachment3D = null
var _right_hand_bone: int = -1
var _left_hand_bone: int = -1
var _right_arm_bones: Array[int] = []
var _left_arm_bones: Array[int] = []
var _right_shoulder_bone: int = -1
var _aim_reported: bool = false
var _left_shoulder_bone: int = -1

var _sway: Vector3 = Vector3.ZERO
var _sway_rot: Vector3 = Vector3.ZERO
var _recoil: Vector3 = Vector3.ZERO
var _recoil_rot: Vector3 = Vector3.ZERO
var _breath: float = 0.0
var _reload_tilt: float = 0.0
var _reload_lift: float = 0.0
var _reload_roll: float = 0.0
var _muzzle_flash_timer: float = 0.0
var _weapon_length: float = 0.6


func _ready() -> void:
	weapon_mount.position = MOUNT_POSITION
	weapon_mount.rotation_degrees = MOUNT_ROTATION_DEG
	muzzle_light.visible = false
	muzzle_mesh.visible = false
	_build_arms()
	load_weapon(GameState.equipped_weapon())


# ------------------------------------------------------------------- arms --
func _build_arms() -> void:
	var packed: PackedScene = load(ARMS_PATH)
	if packed == null:
		push_warning("FpsRig: arms.glb missing, running without arms")
		return
	_arms_instance = packed.instantiate() as Node3D
	if _arms_instance == null:
		return
	arms_anchor.add_child(_arms_instance)
	_skeleton = _find_skeleton(_arms_instance)
	if _skeleton == null:
		push_warning("FpsRig: no Skeleton3D inside arms.glb")
		return

	_right_hand_bone = _find_bone(["Hand_1.R", "Hand.R", "RightHand", "hand_r", "mixamorig:RightHand"])
	_left_hand_bone = _find_bone(["Hand_1.L", "Hand.L", "LeftHand", "hand_l", "mixamorig:LeftHand"])
	_right_arm_bones = _bones_matching(["Arm_1.R", "Arm_2.R"])
	_left_arm_bones = _bones_matching(["Arm_1.L", "Arm_2.L"])
	_right_shoulder_bone = _find_bone(["Arm_1.R"])
	_left_shoulder_bone = _find_bone(["Arm_1.L"])

	_attach_weapon_to_hand()
	_darken_arm_materials()
	_arms_instance.rotation_degrees = Vector3.ZERO
	_arms_instance.position = Vector3.ZERO
	_arms_instance.scale = Vector3.ONE
	_place_arms_on_weapon()
	_aim_arms()


## The weapon mount is parented under a BoneAttachment3D bound to the right
## hand bone, so the gun rides the hand like the reference setup asks for.
func _attach_weapon_to_hand() -> void:
	if _skeleton == null or _right_hand_bone < 0 or weapon_mount == null:
		return
	if _hand_attachment != null and is_instance_valid(_hand_attachment):
		return
	_hand_attachment = BoneAttachment3D.new()
	_hand_attachment.name = "RightHandAttachment"
	_hand_attachment.bone_name = _skeleton.get_bone_name(_right_hand_bone)
	_skeleton.add_child(_hand_attachment)
	weapon_mount.reparent(_hand_attachment, true)


## Scales the armature so each arm is just long enough to reach from its
## shoulder to the hand position on the weapon, then puts the shoulders where a
## shooter's shoulders would be: below and behind the camera.
func _place_arms_on_weapon() -> void:
	if _skeleton == null or _arms_instance == null:
		return
	if _right_shoulder_bone < 0 or _right_hand_bone < 0:
		_arms_instance.position = SHOULDER_RIGHT
		return
	var shoulder_rest: Vector3 = _skeleton.get_bone_global_rest(_right_shoulder_bone).origin
	var hand_rest: Vector3 = _skeleton.get_bone_global_rest(_right_hand_bone).origin
	var raw_arm: float = maxf(shoulder_rest.distance_to(hand_rest), 0.0001)
	var reach: float = SHOULDER_RIGHT.distance_to(grip_position())
	var scale_factor: float = reach / raw_arm
	_arms_instance.scale = Vector3.ONE * scale_factor
	_arms_instance.position = Vector3.ZERO
	# Measure where the shoulder actually sits, then slide it onto SHOULDER_RIGHT.
	var shoulder_now: Vector3 = arms_anchor.global_transform.affine_inverse() * (_skeleton.global_transform * shoulder_rest)
	_arms_instance.position = SHOULDER_RIGHT - shoulder_now



## Rotates each upper arm so its hand lands on the grip / foregrip.
func _aim_arms() -> void:
	_aim_arm(_right_shoulder_bone, _right_hand_bone, grip_position())
	_aim_arm(_left_shoulder_bone, _left_hand_bone, foregrip_position())
	if not _aim_reported and _skeleton != null and _right_hand_bone >= 0:
		_aim_reported = true
		var rh: Vector3 = arms_anchor.global_transform.affine_inverse() * (_skeleton.global_transform * _skeleton.get_bone_global_pose(_right_hand_bone).origin)
		var lh: Vector3 = arms_anchor.global_transform.affine_inverse() * (_skeleton.global_transform * _skeleton.get_bone_global_pose(_left_hand_bone).origin)
		print("[aim] right hand=", rh, " target=", grip_position(), " | left hand=", lh, " target=", foregrip_position())


func _aim_arm(shoulder_bone: int, hand_bone: int, target_rig_space: Vector3) -> void:
	if _skeleton == null or shoulder_bone < 0 or hand_bone < 0:
		return
	var rest: Transform3D = _skeleton.get_bone_global_rest(shoulder_bone)
	var shoulder: Vector3 = rest.origin
	var target_world: Vector3 = arms_anchor.global_transform * target_rig_space
	var target: Vector3 = _skeleton.global_transform.affine_inverse() * target_world
	var q_rest: Quaternion = rest.basis.get_rotation_quaternion()
	var pose: Quaternion = _skeleton.get_bone_pose_rotation(shoulder_bone)
	# The rest orientation of the chain is not axis aligned, so solve it
	# numerically: measure where the hand actually is, rotate towards the target,
	# and repeat until it lands.
	for _i in 6:
		var hand_now: Vector3 = _skeleton.get_bone_global_pose(hand_bone).origin
		var from_dir: Vector3 = (hand_now - shoulder).normalized()
		var to_dir: Vector3 = (target - shoulder).normalized()
		if from_dir.is_zero_approx() or to_dir.is_zero_approx():
			break
		if from_dir.dot(to_dir) > 0.9995:
			break
		var q_world := Quaternion(from_dir, to_dir)
		pose = pose * (q_rest.inverse() * q_world * q_rest)
		_skeleton.set_bone_pose_rotation(shoulder_bone, pose)


## The mount's rest pose in rig space. The weapon node itself lives under the
## right-hand bone, so its local transform is hand relative and cannot be used
## as a world reference for the hands.
func base_mount_pose() -> Transform3D:
	return Transform3D(Basis.from_euler(MOUNT_ROTATION_DEG * (PI / 180.0)), MOUNT_POSITION)


func grip_position() -> Vector3:
	return base_mount_pose() * Vector3(0.02, -0.055, 0.13)


func foregrip_position() -> Vector3:
	return base_mount_pose() * Vector3(0.0, -0.045, -_weapon_length * 0.30)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_bone(prefixes: Array) -> int:
	if _skeleton == null:
		return -1
	for i in _skeleton.get_bone_count():
		var bone_name := _skeleton.get_bone_name(i)
		for prefix in prefixes:
			if bone_name.begins_with(str(prefix)):
				return i
	return -1


func _bones_matching(prefixes: Array) -> Array[int]:
	var out: Array[int] = []
	if _skeleton == null:
		return out
	for i in _skeleton.get_bone_count():
		var bone_name := _skeleton.get_bone_name(i)
		for prefix in prefixes:
			if bone_name.begins_with(str(prefix)):
				out.append(i)
				break
	return out


## The source arms are lit for a studio; tone them down for the viewmodel.
func _darken_arm_materials() -> void:
	if _arms_instance == null:
		return
	for child in _arms_instance.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var local := mi.mesh.duplicate() as Mesh
		if local == null:
			continue
		for i in local.get_surface_count():
			var source := local.surface_get_material(i)
			if source is StandardMaterial3D:
				var mat := (source as StandardMaterial3D).duplicate() as StandardMaterial3D
				var c := mat.albedo_color
				mat.albedo_color = Color(c.r * 0.62, c.g * 0.58, c.b * 0.55, c.a)
				mat.roughness = 0.85
				local.surface_set_material(i, mat)
		mi.mesh = local


# ----------------------------------------------------------------- weapon --
func load_weapon(weapon: WeaponResource) -> void:
	if weapon == null:
		return
	_unload_weapon()
	current_weapon = weapon
	var path := WeaponDatabase.model_path(weapon)
	var mesh: Mesh = ResourceLoader.load(path, "Mesh", ResourceLoader.CACHE_MODE_REUSE) as Mesh
	if mesh == null:
		push_warning("FpsRig: could not load %s" % path)
		weapon_loaded.emit(weapon)
		return

	_weapon_root = Node3D.new()
	_weapon_root.name = "WeaponModel"
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Body"
	mesh_instance.mesh = mesh
	_weapon_root.add_child(mesh_instance)
	weapon_mount.add_child(_weapon_root)
	_lift_materials(mesh_instance, mesh)

	var target_length: float = float(TARGET_LENGTH.get(weapon.category, 0.6))
	_weapon_length = _fit_mesh(_weapon_root, mesh, target_length)
	if _skeleton != null:
		_place_arms_on_weapon()
		_aim_arms()
	_rebuild_attachments()
	weapon_loaded.emit(weapon)


## The scanned guns are almost black; a gentle lift keeps the shape readable
## against a bright camera feed without changing the design.
func _lift_materials(instance: MeshInstance3D, mesh: Mesh) -> void:
	# Work on a private copy of the mesh so the cached resource keeps its
	# original (near black) materials and every load lifts exactly once.
	var local := mesh.duplicate() as Mesh
	if local == null:
		return
	for i in local.get_surface_count():
		var source := local.surface_get_material(i)
		if source is StandardMaterial3D:
			var mat := (source as StandardMaterial3D).duplicate() as StandardMaterial3D
			var c := mat.albedo_color
			mat.albedo_color = Color(minf(c.r * 2.6 + 0.02, 1.0), minf(c.g * 2.6 + 0.02, 1.0), minf(c.b * 2.6 + 0.02, 1.0), c.a)
			mat.metallic = 0.45
			mat.roughness = 0.6
			local.surface_set_material(i, mat)
	instance.mesh = local


func _unload_weapon() -> void:
	if is_instance_valid(_weapon_root):
		weapon_mount.remove_child(_weapon_root)
		_weapon_root.queue_free()
	_weapon_root = null
	_suppressor_root = null
	_laser_root = null
	_laser_beam = null
	if is_instance_valid(muzzle_mesh):
		muzzle_mesh.visible = false


## Orients the longest axis along -Z, scales it to target_length and puts the
## grip area on the mount origin. Returns the resulting weapon length.
func _fit_mesh(root: Node3D, mesh: Mesh, target_length: float) -> float:
	var aabb := mesh.get_aabb()
	var size := aabb.size
	var longest := 0
	if size.y > size[longest]:
		longest = 1
	if size.z > size[longest]:
		longest = 2

	var basis_rot := Basis.IDENTITY
	match longest:
		0:
			basis_rot = Basis(Vector3.UP, deg_to_rad(90.0))
		1:
			basis_rot = Basis(Vector3.RIGHT, deg_to_rad(-90.0))
		_:
			basis_rot = Basis(Vector3.UP, deg_to_rad(180.0))

	var length := maxf(size[longest], 0.001)
	var scale_factor := target_length / length
	var rotated_center: Vector3 = basis_rot * aabb.get_center()

	root.transform = Transform3D(
		basis_rot.scaled(Vector3.ONE * scale_factor),
		-rotated_center * scale_factor + Vector3(0.0, 0.0, target_length * 0.18))
	return target_length


func _rebuild_attachments() -> void:
	if _weapon_root == null or current_weapon == null:
		return
	var suppressor_on: bool = GameState.has_suppressor and current_weapon.category != "PISTOL"
	if current_weapon.built_in_suppressor:
		suppressor_on = true
	if suppressor_on:
		var silencer: Mesh = ResourceLoader.load(SUPPRESSOR_MODEL, "Mesh", ResourceLoader.CACHE_MODE_REUSE) as Mesh
		if silencer != null:
			_suppressor_root = Node3D.new()
			_suppressor_root.name = "Suppressor"
			var mi := MeshInstance3D.new()
			mi.mesh = silencer
			_suppressor_root.add_child(mi)
			weapon_mount.add_child(_suppressor_root)
			_fit_mesh(_suppressor_root, silencer, _weapon_length * 0.22)
			_suppressor_root.position = Vector3(0.0, 0.0, -_weapon_length * 0.42)

	if GameState.has_laser:
		_laser_root = Node3D.new()
		_laser_root.name = "Laser"
		var laser_mesh := BoxMesh.new()
		laser_mesh.size = Vector3(0.03, 0.03, 0.07)
		var body := MeshInstance3D.new()
		body.mesh = laser_mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.08, 0.08, 0.09)
		mat.metallic = 0.8
		mat.roughness = 0.3
		body.material_override = mat
		_laser_root.add_child(body)
		weapon_mount.add_child(_laser_root)
		_laser_root.position = Vector3(0.0, -0.035, -_weapon_length * 0.26)

		_laser_beam = MeshInstance3D.new()
		var beam_mesh := BoxMesh.new()
		beam_mesh.size = Vector3(0.006, 0.006, 6.0)
		_laser_beam.mesh = beam_mesh
		var beam_mat := StandardMaterial3D.new()
		beam_mat.albedo_color = Color(1.0, 0.05, 0.05)
		beam_mat.emission_enabled = true
		beam_mat.emission = Color(1.0, 0.08, 0.08)
		beam_mat.emission_energy_multiplier = 4.0
		beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_laser_beam.material_override = beam_mat
		_laser_beam.position = Vector3(0.0, -0.035, -3.2)
		weapon_mount.add_child(_laser_beam)

	attachment_visibility_changed.emit(suppressor_on, GameState.has_laser)
	_update_muzzle_point()


func _update_muzzle_point() -> void:
	var z := -_weapon_length * 0.5
	if _suppressor_root != null:
		z -= _weapon_length * 0.12
	muzzle_point.position = Vector3(0.0, 0.0, z)


func has_suppressor_mounted() -> bool:
	return _suppressor_root != null


# ------------------------------------------------------------------ motion --
func _process(delta: float) -> void:
	_breath += delta * 2.2
	var breath_offset := Vector3(0.0, sin(_breath) * 0.004, 0.0)
	var breath_rot := Vector3(sin(_breath * 0.5) * 0.6, 0.0, 0.0)

	_recoil = _recoil.lerp(Vector3.ZERO, clampf(delta * 9.0, 0.0, 1.0))
	_recoil_rot = _recoil_rot.lerp(Vector3.ZERO, clampf(delta * 7.0, 0.0, 1.0))

	var target_sway := Vector3(-_sway.x * 0.02, -_sway.y * 0.02, 0.0)
	_sway = _sway.lerp(Vector3.ZERO, clampf(delta * 10.0, 0.0, 1.0))
	_sway_rot = _sway_rot.lerp(Vector3.ZERO, clampf(delta * 10.0, 0.0, 1.0))

	var mount_deg: Vector3 = MOUNT_ROTATION_DEG + breath_rot + _recoil_rot \
		+ Vector3(0.0, 0.0, _reload_roll) + Vector3(_reload_tilt, 0.0, 0.0)
	var mount_pos: Vector3 = MOUNT_POSITION + breath_offset + _recoil + target_sway \
		+ Vector3(0.0, _reload_lift, 0.0)
	var mount_pose := Transform3D(Basis.from_euler(mount_deg * (PI / 180.0)), mount_pos)
	if _hand_attachment != null and is_instance_valid(_hand_attachment):
		weapon_mount.global_transform = get_global_transform() * mount_pose
	else:
		weapon_mount.transform = mount_pose

	if _arms_instance != null and _skeleton != null:
		# The hands ride with the weapon: re-aim every frame from the new grip.
		_aim_arms()

	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer -= delta
		if _muzzle_flash_timer <= 0.0:
			muzzle_light.visible = false
			muzzle_mesh.visible = false


func _arms_rest_position() -> Vector3:
	if _arms_instance == null:
		return Vector3.ZERO
	return _arms_instance.position


## Feeds the look motion into the weapon so it trails the camera.
func apply_look_sway(relative: Vector2) -> void:
	_sway += Vector3(relative.x, relative.y, 0.0)
	_sway = _sway.clamp(Vector3(-6.0, -6.0, 0.0), Vector3(6.0, 6.0, 0.0))


func kick(vertical: float, horizontal: float) -> void:
	_recoil += Vector3(0.0, 0.012 * vertical, 0.045 * vertical)
	_recoil_rot += Vector3(deg_to_rad(1.6 * vertical), deg_to_rad(0.5 * horizontal), deg_to_rad(1.2 * horizontal))


func flash_muzzle() -> void:
	if has_suppressor_mounted():
		return
	_muzzle_flash_timer = 0.04
	muzzle_light.visible = true
	muzzle_mesh.visible = true
	muzzle_mesh.rotation.z = randf() * TAU
	var s := randf_range(0.8, 1.2)
	muzzle_mesh.scale = Vector3(s, s, s)


# --------------------------------------------------------------- reloading --
## Progress t is 0..1 across the whole reload animation of the given style.
func apply_reload_pose(style: String, t: float) -> void:
	var tilt := 0.0
	var lift := 0.0
	var roll := 0.0
	match style:
		"AR_SMG":
			tilt = deg_to_rad(-45.0) * _pulse(t, 0.0, 0.15, 0.85, 1.0)
			roll = deg_to_rad(28.0) * _pulse(t, 0.0, 0.15, 0.85, 1.0)
			lift = 0.05 * _pulse(t, 0.0, 0.15, 0.85, 1.0)
		"TOP_MAG":
			roll = deg_to_rad(58.0) * _pulse(t, 0.0, 0.15, 0.85, 1.0)
			lift = 0.03 * _pulse(t, 0.0, 0.15, 0.85, 1.0)
		"PISTOL":
			tilt = deg_to_rad(50.0) * _pulse(t, 0.0, 0.18, 0.82, 1.0)
			roll = deg_to_rad(-34.0) * _pulse(t, 0.0, 0.18, 0.82, 1.0)
			lift = 0.02 * _pulse(t, 0.0, 0.18, 0.82, 1.0)
		"SNIPER_BOLT":
			tilt = deg_to_rad(-14.0) * _pulse(t, 0.0, 0.2, 0.8, 1.0)
			lift = 0.015 * _pulse(t, 0.0, 0.2, 0.8, 1.0)
	_reload_tilt = tilt
	_reload_lift = lift
	_reload_roll = roll


func clear_reload_pose() -> void:
	_reload_tilt = 0.0
	_reload_lift = 0.0
	_reload_roll = 0.0


## Eases 0 -> 1 -> 0 between the two ramps.
func _pulse(t: float, ramp_in_start: float, ramp_in_end: float, ramp_out_start: float, ramp_out_end: float) -> float:
	if t <= ramp_in_start:
		return 0.0
	if t < ramp_in_end:
		return (t - ramp_in_start) / maxf(ramp_in_end - ramp_in_start, 0.001)
	if t <= ramp_out_start:
		return 1.0
	if t < ramp_out_end:
		return 1.0 - (t - ramp_out_start) / maxf(ramp_out_end - ramp_out_start, 0.001)
	return 0.0


func muzzle_global_position() -> Vector3:
	return muzzle_point.global_position


func weapon_length() -> float:
	return _weapon_length
