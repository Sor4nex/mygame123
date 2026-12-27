extends Node3D
# Fitted armor and face in rest space, animated by the imported rig.
var rig: Skeleton3D
var sockets := {}
var legs := []
var palette := {}
func piece(parent: Node3D, at: Vector3, size: Vector3, tint: String, taper := -1.0) -> Node3D:
	var n := MeshInstance3D.new()
	if taper < 0:
		var s := SphereMesh.new()
		s.radial_segments = 10
		s.rings = 5
		n.mesh = s
	else:
		var c := CylinderMesh.new()
		c.height = 1
		c.top_radius = taper * 0.5
		c.bottom_radius = 0.5
		c.radial_segments = 9
		n.mesh = c
	if not palette.has(tint):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(tint)
		m.roughness = 0.62
		palette[tint] = m
	n.material_override = palette[tint]
	parent.add_child(n)
	n.position = at
	n.scale = size
	return n

func socket(key: String) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	sockets[rig.find_bone(key)] = node
	return node

func setup(skeleton: Skeleton3D) -> void:
	rig = skeleton
	for key in ["Knight_Head","head/Knight_Helmet","Knight_LegLeft","Knight_LegRight"]:
		rig.get_node(key).hide()
	var head := socket("head")
	var gold := "dfa64b"
	var steel := "566780"
	head.scale = Vector3.ONE * 1.11
	_build_head(head)
	# Remaining pieces form the layered collar and articulated armor.
	var chest := socket("chest")
	piece(chest,Vector3(0,0.255,0),Vector3(0.53,0.155,0.46),"184657",1.14)
	piece(chest,Vector3(0,0.17,0.32),Vector3(0.115,0.15,0.07),gold)
	for side in [-1,1]:
		var suffix := ".l" if side == 1 else ".r"
		var x := float(side)
		var shoulder := socket("upperarm"+suffix)
		piece(shoulder,Vector3(0.105*x,0.021,0),Vector3(0.355,0.335,0.438),gold)
		piece(shoulder,Vector3(0.105*x,0.055,0),Vector3(0.349,0.317,0.439),steel)
		var upper := piece(self,Vector3.ZERO,Vector3.ONE,"302a39",1.29)
		var lower := piece(self,Vector3.ZERO,Vector3.ONE,steel,1.35)
		var knee := piece(self,Vector3.ZERO,Vector3(0.23,0.21,0.254),gold)
		var boot := piece(self,Vector3.ZERO,Vector3(0.217,0.215,0.37),"312735")
		legs.append([suffix, upper, lower, knee, boot])

func _build_head(parent: Node3D) -> void:
	var shape: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/MakeHumanHead.json"))
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	for point in shape.vertices:
		var at := Vector3(point[0], point[1], point[2])
		vertices.append(at)
		var warmth := exp(-pow((at.y - 0.155) * 23.0, 2)) * clampf(at.z * 6.0,0,1)
		var skin := Color("bd8c70").lerp(Color("b77257"), warmth * 0.42)
		var hairline := lerpf(0.13,0.267,smoothstep(0.013,0.116,at.z))
		var hair := smoothstep(hairline-0.008,hairline+0.008,at.y)
		var grain := sin(at.x*190.0 + at.z*31.0)*0.5+0.5
		skin = skin.lerp(Color("241b19").lerp(Color("53382c"),grain),hair)
		var eyebrow := exp(-pow((at.y-0.215-absf(at.x-0.013)*0.05)*233.0,2))
		eyebrow *= smoothstep(0.012,0.026,absf(at.x)) * (1.0-smoothstep(0.044,0.066,absf(at.x))) * smoothstep(0.104,0.130,at.z)
		colors.append(skin.lerp(Color("39241c"),eyebrow).srgb_to_linear())
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in vertices.size():
		surf.set_color(colors[i])
		surf.add_vertex(vertices[i])
	for index in range(0,shape.triangles.size(),3):
		surf.add_index(int(shape.triangles[index]))
		surf.add_index(int(shape.triangles[index+2]))
		surf.add_index(int(shape.triangles[index+1]))
	surf.generate_normals()
	var skin_material := StandardMaterial3D.new()
	skin_material.vertex_color_use_as_albedo = true
	skin_material.roughness = 0.88
	surf.set_material(skin_material)
	var face := MeshInstance3D.new()
	face.mesh = surf.commit()
	parent.add_child(face)
	for eye in shape.eyes:
		var at := Vector3(eye[0], eye[1], eye[2])
		piece(parent,at,Vector3.ONE*0.033,"e1d4c8")
		piece(parent,at+Vector3(0,0,0.015),Vector3(0.013,0.013,0.006),"3b3327")
		piece(parent,at+Vector3(0,0,0.018),Vector3(0.006,0.007,0.003),"1b1512")

func joint(key: String) -> Vector3:
	return rig.to_global(rig.get_bone_global_pose(rig.find_bone(key)).origin)

func segment(node: Node3D, a: Vector3, b: Vector3, width: float) -> void:
	var vec := a-b
	node.global_transform = Transform3D(Basis(Quaternion(Vector3.UP,vec.normalized())).scaled_local(Vector3(width,vec.length()+0.065,width)),(a+b)*0.5)

func update_pose() -> void:
	for i in sockets:
		var pose := rig.get_bone_global_pose(i)
		pose.basis *= rig.get_bone_global_rest(i).basis.inverse()
		var socket_node: Node3D = sockets[i]
		var socket_transform := rig.global_transform * pose
		if i == rig.find_bone("head"):
			socket_transform.origin += socket_transform.basis.y * 0.045
			socket_transform.basis = socket_transform.basis.scaled_local(Vector3.ONE * 1.11)
		socket_node.global_transform = socket_transform
	for leg in legs:
		var hip := joint("upperleg"+leg[0])
		var knee := joint("lowerleg"+leg[0]) - Vector3.UP*0.235
		var foot := joint("foot"+leg[0]) - Vector3.UP*0.51
		segment(leg[1],hip,knee,0.216)
		segment(leg[2],knee,foot,0.177)
		leg[3].global_position = knee
		leg[4].global_position = foot + rig.global_basis.z * 0.059
		leg[4].global_basis = rig.global_basis.scaled_local(Vector3(0.217,0.215,0.37))
