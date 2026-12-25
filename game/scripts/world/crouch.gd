extends SkeletonModifier3D

# Both imported rigs use Z-up skeleton space. Their animated feet are children
# of the root, separate from the thigh/shin chains. Keep those foot tracks intact.
const FORWARD := Vector3(0, -1, 0)
var lowered := false
var amount := 0.0


func _process_modification_with_delta(delta: float) -> void:
	amount = move_toward(amount, 1.0 if lowered else 0.0, maxf(0.0, delta) * 7.0)
	if amount <= 0.0:
		return
	var rig := get_skeleton()
	var root := rig.find_bone("Body")
	var hips := rig.get_bone_global_pose(root)
	var height := rig.get_bone_global_rest(root).origin.z
	var drop := Vector3(0, 0.12, -0.32) * height * amount
	hips.origin += drop
	rig.set_bone_global_pose(root, hips)
	for part in ["Abdomen", "Neck"]:
		var index := rig.find_bone(part)
		var pose := rig.get_bone_global_pose(index)
		var angle := 0.53 if part == "Abdomen" else -0.40
		pose.basis = Basis(Vector3.RIGHT, angle * amount) * pose.basis
		rig.set_bone_global_pose(index, pose)
	for side in [".L", ".R"]:
		bend_knee(rig, side, drop)


func bend_knee(rig: Skeleton3D, side: String, drop: Vector3) -> void:
	var thigh := rig.find_bone("UpperLeg" + side)
	var shin := rig.find_bone("LowerLeg" + side)
	var upper := rig.get_bone_global_pose(thigh)
	var lower := rig.get_bone_global_pose(shin)
	var foot := rig.get_bone_global_pose(rig.find_bone("Foot" + side)).origin
	var leg := foot - upper.origin
	var a := lower.origin - upper.origin
	var b := foot + drop - lower.origin
	if leg.length_squared() < 0.0000001 or b.length_squared() < 0.0000001:
		return
	# Two-bone solution. The knee moves forward as the pelvis lowers.
	var axis := leg.normalized()
	var along := (
		(leg.length_squared() + a.length_squared() - b.length_squared()) / (2 * leg.length())
	)
	var bend := sqrt(maxf(0, a.length_squared() - along * along))
	var knee := upper.origin + axis * along + FORWARD.slide(axis).normalized() * bend
	var new_upper := knee - upper.origin
	var new_lower := foot - knee
	upper.basis = Basis(Quaternion(a.normalized(), new_upper.normalized())) * upper.basis
	lower.basis = Basis(Quaternion(b.normalized(), new_lower.normalized())) * lower.basis
	lower.origin = knee
	rig.set_bone_global_pose(thigh, upper)
	rig.set_bone_global_pose(shin, lower)
