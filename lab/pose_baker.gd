extends RefCounted

# Precompute both short clips once. No IK, physics or navigation runs during playback.
const Katana := preload("res://lab/katana.gd")
# Local centres of the fingers closed around the handle, in skeleton space.
const PALMS := [Vector3(0.030,0.091,0.002),Vector3(-0.030,0.091,0.002)]
const FPS := 180
const DURATION := 3.2
const SIZE := 1.18
const FLIP := Basis(Vector3.UP, PI)
const BONES := ["pelvis","spine_01","spine_02","spine_03","neck_01","Head",
	"upperarm_l","lowerarm_l","hand_l","upperarm_r","lowerarm_r","hand_r",
	"thigh_l","calf_l","foot_l","ball_l","thigh_r","calf_r","foot_r","ball_r"]
class Pose:
	var root: Transform3D
	var bones: Array[Transform3D] = []
	var blade: Transform3D
	var cape: Transform3D
	var wind: float
	var light: float

var ids: Array[int] = []
var hero
var rig: Skeleton3D
var rest: Array[Transform3D] = []
var world: Transform3D

func _init(actor):
	hero = actor
	rig = actor._skeleton
	actor._knight.position.y = 0.0
	# Mirror the posed sword fingers, including the thumb, onto the off hand.
	for finger in ["index","middle","ring","pinky","thumb"]:
		for joint in range(1,4):
			var prefix := "%s_0%d_" % [finger,joint]
			var curl := rig.get_bone_pose_rotation(rig.find_bone(prefix+"r"))
			rig.set_bone_pose_rotation(rig.find_bone(prefix+"l"),Quaternion(curl.x,-curl.y,-curl.z,curl.w))
	for name in BONES:
		var b := rig.find_bone(name)
		ids.append(b)
		var tr := rig.get_bone_global_rest(b)
		rest.append(Transform3D(FLIP * tr.basis, FLIP * tr.origin * SIZE))

# Cubic Hermite interpolation with monotone tangents. Hold planted feet
# exactly still when adjacent keys specify the same position.
func sample(keys: Array, t: float) -> PackedFloat32Array:
	var i := 0
	while i < keys.size()-2 and t > keys[i+1][0]:
		i += 1
	var a: Array = keys[maxi(i-1,0)]
	var b: Array = keys[i]
	var c: Array = keys[i+1]
	var d: Array = keys[mini(i+2,keys.size()-1)]
	var dt: float = c[0]-b[0]
	var u := clampf((t-b[0])/dt,0,1)
	var v := 1.0-u
	var result := PackedFloat32Array([t])
	for k in range(1,b.size()):
		var slope: float = (c[k]-b[k])/dt
		var m := tangent(slope,(b[k]-a[k])/maxf(0.001,b[0]-a[0]))
		var n := tangent(slope,(d[k]-c[k])/maxf(0.001,d[0]-c[0]))
		result.append(lerpf(b[k],c[k],u*u*(3.0-2.0*u)) + u*v*dt*(v*m-u*n))
	return result

func tangent(a: float,b: float) -> float:
	return 0.0 if a*b <= 0 else 2.0*a*b/(a+b)

func turn(degrees: float) -> Basis:
	return Basis(Vector3.UP, -deg_to_rad(degrees))

func direction(az: float, el: float) -> Vector3:
	return turn(az) * (Basis(Vector3.RIGHT,deg_to_rad(el)) * Vector3.FORWARD)

func get_pose(k: int) -> Transform3D:
	var tr := rig.get_bone_global_pose(ids[k])
	return Transform3D(FLIP * tr.basis, FLIP * tr.origin * SIZE)

func put(k: int, basis: Basis) -> void:
	var tr := rig.get_bone_global_pose(ids[k])
	tr.basis = FLIP * basis
	rig.set_bone_global_pose(ids[k], tr)

func aim_bone(k: int, target: Vector3, ref: Basis) -> void:
	var start := (ref * (rest[k+1].origin-rest[k].origin)).normalized()
	var goal := (target-get_pose(k).origin).normalized()
	put(k, Basis(Quaternion(start,goal)) * ref * rest[k].basis)

# Analytic two-link solution. Pole determines which way a knee or elbow bends.
func limb(k: int, goal: Vector3, pole: Vector3, ref: Basis) -> void:
	var p := get_pose(k).origin
	var a := rest[k+1].origin.distance_to(rest[k].origin)
	var b := rest[k+2].origin.distance_to(rest[k+1].origin)
	var axis := (goal-p).normalized()
	var dist := clampf(p.distance_to(goal),absf(a-b)+0.01,a+b-0.0002)
	var along := (dist*dist+a*a-b*b)/(2.0*dist)
	var mid := p + axis*along + pole.slide(axis).normalized()*sqrt(maxf(0,a*a-along*along))
	aim_bone(k,mid,ref)
	var forearm := ref
	if k == 6 or k == 9:
		# Start a folded forearm facing ahead to avoid a 180° twist near the chest.
		forearm = ref*turn(75 if k==6 else -75)
	aim_bone(k+1,p+axis*dist,forearm)

# The two wrist reach spheres intersect in a circle. Project the keyed
# direction onto that circle so both elbows stay extended together.
func two_hands(q: PackedFloat32Array, chest: Basis, roll: float) -> Transform3D:
	var frame := turn(q[9])*Basis(Vector3.RIGHT,deg_to_rad(q[10]))
	var forward := -frame.z
	var shoulders := [get_pose(6).origin,get_pose(9).origin]
	var reach_dir := direction(q[5]+q[7],q[8])
	var bases: Array[Basis] = []
	var offsets := PackedVector3Array()
	for i in 2:
		var sign_x := i*2.0-1.0
		var palm := (-frame.y-frame.x*sign_x*0.52).normalized()
		var basis := Basis(palm.cross(forward),palm,forward)
		bases.append(basis)
		offsets.append(forward*sign_x*Katana.INTERVAL - basis*(PALMS[i]*SIZE))
	var left: Vector3 = shoulders[0]-offsets[0]
	var right: Vector3 = shoulders[1]-offsets[1]
	var normal := (right-left).normalized()
	var reach := lerpf(0.5792,0.57975,smoothstep(0.35,0.54,q[11]))
	var radius := sqrt(reach*reach-left.distance_squared_to(right)*0.25)
	var center := (left+right)*0.5+reach_dir.slide(normal).normalized()*radius
	for i in 2:
		var sign_x := i*2.0-1.0
		var pole := chest * Vector3(sign_x*0.77,-1.0,0.30)
		limb(6+i*3,center+offsets[i],pole,chest)
		put(8+i*3,bases[i])
	return Transform3D(frame*Basis(Vector3.BACK,deg_to_rad(roll)),center)

func bake(keys: Array, feet: Array, rolls: Array, window := Vector2.ZERO) -> Array[Pose]:
	var clip: Array[Pose] = []
	var game := window.y > window.x
	var steps := 96 if game else roundi(DURATION*FPS)
	for frame in steps+1:
		var phase := float(frame)/steps
		var t := lerpf(window.x,window.y,phase) if game else phase*DURATION
		var q := sample(keys,t)
		var f := sample(feet,t)
		var roll := sample(rolls,t)[1]
		if game:
			# Cut the continuous demonstration into individually triggerable
			# moves. Keep the step relative to its start and return to guard.
			var anchor := sample(keys,window.x)
			var weight := smoothstep(0,0.19,phase)*(1.0-smoothstep(0.80,1,phase))
			var turns := roundf((anchor[4] if phase<0.5 else sample(keys,window.y)[4])/360.0)*360.0
			for i in [1,2]:
				q[i] -= anchor[i]
				f[i] -= anchor[i]
				f[i+4] -= anchor[i]
			for i in range(1,q.size()):
				q[i] = lerpf(keys[0][i]+(turns if i==4 else 0.0),q[i],weight)
			for i in range(1,f.size()):
				f[i] = lerpf(feet[0][i]+(turns if i==4 or i==8 else 0.0),f[i],weight)
			roll *= weight
		var pose := Pose.new()
		world = Transform3D(turn(q[4]),Vector3(q[1],q[3],q[2]))
		pose.root = world
		for idx in ids:
			rig.reset_bone_pose(idx)
		var hips := rig.get_bone_global_pose(ids[0])
		hips.origin = FLIP * Vector3(0, f[9], 0) / SIZE
		rig.set_bone_global_pose(ids[0],hips)
		var pitch := deg_to_rad(-q[6])
		var chest := turn(q[5])*Basis(Vector3.RIGHT,pitch)
		for j in range(1,4):
			put(j,Basis.IDENTITY.slerp(chest,j / 3.0)*rest[j].basis)
		var gaze := turn(q[5]*0.37 + -sin(deg_to_rad(q[4]))*17.0)
		put(4,chest.slerp(gaze,0.68)*rest[4].basis)
		put(5,gaze * Basis(Vector3.RIGHT, pitch*0.23)*rest[5].basis)
		for side in 2:
			var j := 12+side*4
			var off := 1+side*4
			var toe := world.basis.inverse()*turn(f[off+3])
			var toe_pitch := -minf(f[off+2]*1.18,0.68)
			var foot := world.affine_inverse()*Vector3(f[off],0.105+f[off+2],f[off+1])
			limb(j,foot,toe*Vector3.FORWARD, toe)
			put(j+2,toe*Basis(Vector3.RIGHT,toe_pitch)*rest[j+2].basis)
		pose.blade = two_hands(q,chest,roll)
		pose.light = q[12]
		pose.wind = clampf(q[12]*0.65+0.45*absf(q[3])+q[6]*0.008,0,1)
		hero.ranger._move_cape()
		pose.cape = hero.ranger._cape.transform
		for idx in ids:
			pose.bones.append(rig.get_bone_pose(idx))
		clip.append(pose)
	return clip
