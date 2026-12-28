extends Node3D

var camera := Camera3D.new()
var yaw := 3.84
var tilt := 0.267
var distance := 7.70

func setup() -> void:
	var sky := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("f3cfb6")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e2efff")
	env.ambient_light_energy = 0.85
	env.fog_enabled = true
	env.fog_light_color = Color("9cb9ce")
	env.fog_density = 0.002
	env.fog_sky_affect = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	sky.environment = env
	add_child(sky)
	for main in [true,false]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-48, -32, 0) if main else Vector3(-26,152,0)
		sun.light_color = Color("fff0d9" if main else "ceeaff")
		sun.light_energy = 1.60 if main else 0.84
		sun.shadow_enabled = main
		sun.directional_shadow_max_distance = 20.0
		sun.shadow_bias = 0.025
		sun.shadow_normal_bias = 0.4
		add_child(sun)
	var floor_view := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(220,220)
	floor_view.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
varying vec2 p;
void vertex(){ p = VERTEX.xz + vec2(0.,0.92); }
void fragment(){
	float r = length(p);
	float angle = atan(p.y,p.x);
	float tick = smoothstep(0.992,0.999,cos(angle*32.));
	float ring = 1.-smoothstep(.012,.022,abs(r-3.78));
	ring += 1.-smoothstep(.016,.03,abs(r-3.90));
	ring += tick*(1.-smoothstep(.06,.08,abs(r-3.65)));
	vec3 a = mix(vec3(0.022,0.044,0.065),vec3(.011,.022,.038),smoothstep(3.88,3.91,r));
	a = mix(a,vec3(.075,.145,.164),0.5*ring);
	ALBEDO = a;
	ROUGHNESS = 1.0;
	EMISSION = vec3(.055,.078,.115)*smoothstep(4.,27.,r);
	ALBEDO *= 1.-0.37*pow(length(SCREEN_UV-.5),1.2);
}
"""
	floor_view.material_override = mat
	add_child(floor_view)
	# Flat, distant layers give a horizon reference when orbiting.
	for layer in 3:
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		var prev := Vector3.ZERO
		for i in 161:
			var a := i*TAU/160
			var h := 2.1+layer*2.35+sin(a*8+layer*4)*1.3+sin(a*17+layer*1.3)*0.84+sin(a*35)*0.56
			var now := Vector3(sin(a)*(28+layer*9),h,cos(a)*(28+layer*9))
			if i:
				var base := Vector3(now.x,-1,now.z)
				var last := Vector3(prev.x,-1,prev.z)
				for vert in [prev,now,base,prev,base,last]:
					s.add_vertex(vert)
			prev = now
		var m := MeshInstance3D.new()
		m.mesh = s.commit()
		var ink := StandardMaterial3D.new()
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		ink.albedo_color = Color(["405a72","627d94","92a6b0"][layer])
		m.material_override = ink
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
	add_child(camera)
	camera.current = true
	camera.fov = 34.0
	camera.near = 0.08

func follow(at: Vector3) -> void:
	var focus := Vector3(at.x*0.68,1.52+maxf(at.y,0.0)*0.74,at.z*0.74-0.18)
	camera.position = focus + Vector3(sin(yaw)*cos(tilt),sin(tilt),cos(yaw)*cos(tilt))*distance
	camera.look_at(focus)
