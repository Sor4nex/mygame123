extends RefCounted

# Origin midway between the palms. Local -Z follows the straight handle.
const GUARD := 0.172
const LENGTH := 1.46
const INTERVAL := 0.085
const TIP := Vector3(0,0.084,-LENGTH)
const GOLD := Color("efb55e")
const BLACK := Color("192033")
const EDGE := Color("e1fbff")
var stretch := 1.0
var surface := SurfaceTool.new()

func vertex(v: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.add_vertex(v)

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color) -> void:
	for v in [a,b,c,a,c,d]:
		vertex(v,color)

func collar(z0: float,z1: float,w: float,h: float,color: Color) -> void:
	for i in 16:
		var a := i*TAU/16
		var b := (i+1)*TAU/16
		var p := Vector3(w*cos(a),h*sin(a),0)
		var q := Vector3(w*cos(b),h*sin(b),0)
		var top := Vector3.FORWARD*z1
		var bottom := Vector3.FORWARD*z0
		quad(p+bottom,q+bottom,q+top,p+top,color)
		for v in [top,p+top,q+top,bottom,q+bottom,p+bottom]:
			vertex(v,color)

func section(t: float, side: float) -> PackedVector3Array:
	var center := point(t,stretch)
	var w := lerpf(0.030,0.019,t)
	var thickness := 0.009*side
	var point := smoothstep(0.908,1.0,t)
	var spine := w
	var edge := w*(1.55*point-1.0)
	return PackedVector3Array([
		center+Vector3(0,spine,0),
		center+Vector3(thickness,spine*0.78,0),
		center+Vector3(thickness*0.8,lerpf(edge,spine,0.255),0),
		center+Vector3(0,edge,0)
	])

static func point(t: float, scale_factor: float) -> Vector3:
	return Vector3(0,0.066*t*t if t<1 else TIP.y,-GUARD-(LENGTH-GUARD)*t*scale_factor)

func build(scale_factor := 1.0) -> MeshInstance3D:
	stretch = scale_factor
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	# Tapered steel planes, bright edge and a sweeping point.
	for side in [-1,1]:
		var a := section(0,side)
		for i in range(1,25):
			var b := section(i/24.0,side)
			if i==24:
				b.fill(point(1.0,stretch))
			for k in 3:
				var tint: Color = [Color("354965"),Color("91afc8"),EDGE][k]
				if side == 1:
					quad(a[k],b[k],b[k+1],a[k+1],tint)
				else:
					quad(a[k+1],b[k+1],b[k],a[k],tint)
			a = b
	# Dark cord and small diamonds on either side of the grip.
	collar(-0.177,0.161,0.022,0.026,BLACK)
	for side in [-1,1]:
		for i in 12:
			var p := Vector3(side*0.0225,0,-0.14+i*0.025)
			var u := Vector3.UP*0.009
			var v := Vector3.FORWARD*0.010
			quad(p-u,p-v,p+u,p+v,Color("53b8ae"))
	collar(-0.186,-0.164,0.024,0.028,GOLD)
	collar(0.137,0.158,0.025,0.030,GOLD)
	collar(0.158,0.178,0.068,0.076,BLACK)
	collar(0.164,0.171,0.071,0.079,GOLD)
	collar(0.178,0.213,0.017,0.034,GOLD)
	surface.generate_normals()
	var view := MeshInstance3D.new()
	view.mesh = surface.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.32
	mat.metallic = 0.34
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	view.material_override = mat
	return view
