extends Node3D
const Hero := preload("res://scripts/hero_view.gd")
const Baker := preload("res://lab/pose_baker.gd")
const A := preload("res://lab/crescent.gd")
const Spin := preload("res://lab/whirl.gd")
const B := preload("res://lab/swallow.gd")
const Katana := preload("res://lab/katana.gd")
var actor := Hero.new()
var clips := []
var ids: Array[int]
var enabled := true
var shadows: Array[MeshInstance3D] = []

func setup() -> void:
	add_child(actor)
	actor.classic = false
	actor.setup(true)
	actor._extension.hide()
	actor._weapon.scale = Vector3.ONE
	actor._hilt.hide()
	actor._steel.hide()
	actor._weapon.add_child(Katana.new().build())
	for i in 2:
		var blob := MeshInstance3D.new()
		blob.mesh = PlaneMesh.new()
		blob.mesh.size = Vector2(0.65,0.77)
		var shadow := ShaderMaterial.new()
		shadow.shader = Shader.new()
		shadow.shader.code = """
shader_type spatial;
render_mode unshaded;
uniform float strength;
void fragment(){
	ALBEDO = vec3(.005,.013,.024);
	ALPHA = strength*pow(max(0.,1.-length(UV-.5)*2.),2.);
}
"""
		blob.material_override = shadow
		blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(blob)
		shadows.append(blob)
	var baker := Baker.new(actor)
	ids = baker.ids
	var started := Time.get_ticks_msec()
	clips = [baker.bake(A.KEYS,A.FEET,A.ROLL),baker.bake(B.KEYS,B.FEET,B.ROLL),baker.bake(Spin.KEYS,Spin.FEET,Spin.ROLL)]
	print("Baked ",clips.size()," clips in ",Time.get_ticks_msec()-started," ms")
	for index in clips.size():
		var low := INF
		var high := -INF
		for pose in clips[index]:
			var tip: Vector3 = pose.root * pose.blade * Katana.TIP
			low = minf(low,tip.y)
			high = maxf(high,tip.y)
		print("Blade Y range ",index,": ",low," to ",high)
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """
shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
void fragment() {
	float u = UV.x;
	float v = UV.y;
	float sharp = 1.0-smoothstep(0.018,0.055,u);
	float line = 1.0-smoothstep(.002,.012,abs(u-.112-v*.036));
	vec3 col = mix(COLOR.rgb,vec3(1.),sharp+0.69*line);
	ALBEDO = col;
	EMISSION = col*(.44+sharp);
	ALPHA = COLOR.a * (1.-v*v) * min(1.,pow(1.-u,2.)*.77+sharp+.34*line);
}
"""
	actor._trail.material_override = material

func play_at(index: int, t: float) -> void:
	var frames: Array = clips[index]
	var number := clampf(t*Baker.FPS,0,frames.size()-1)
	var i := mini(floori(number),frames.size()-2)
	var f := number-i
	var a: Baker.Pose = frames[i]
	var b: Baker.Pose = frames[i+1]
	actor.transform = a.root.interpolate_with(b.root,f)
	for j in ids.size():
		actor._skeleton.set_bone_pose(ids[j],a.bones[j].interpolate_with(b.bones[j],f))
	for foot in 2:
		var tr := actor._skeleton.global_transform * actor._skeleton.get_bone_global_pose(ids[14+foot*4])
		var blob := shadows[foot]
		blob.global_position = Vector3(tr.origin.x,0.006,tr.origin.z)
		blob.material_override.set_shader_parameter("strength",0.86*(1.0-smoothstep(0.1,0.56,tr.origin.y)))
	actor.ranger._cape.transform = a.cape.interpolate_with(b.cape,f)
	actor._fabric.set_shader_parameter("wind",lerpf(a.wind,b.wind,f))
	actor._fabric.set_shader_parameter("clock",t*TAU/Baker.DURATION)
	actor._weapon.transform = a.blade.interpolate_with(b.blade,f)
	var light := lerpf(a.light,b.light,f)
	var ribbon := actor._trail_mesh
	ribbon.clear_surfaces()
	actor._trail.visible = false
	if not enabled or i < 1:
		return
	var current := actor._weapon.global_transform
	var color := Color("09bdc8") if index==0 else Color("ff732a")
	for age in mini(24,i+1):
		var prev: Baker.Pose = frames[i-age]
		if light < 0.015 and prev.light < 0.015:
			break
		if age==0:
			ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			actor._trail.visible = true
		var before := prev.root*prev.blade
		var alpha := float(age)/24
		var beta := float(age+1)/24
		for corner in [0,1,2,2,1,3]:
			var old: bool = corner >= 2
			var across: int = corner%2
			var power := prev.light if old else light
			var tr := before if old else current
			color.a = sqrt(power)*0.97
			ribbon.surface_set_color(color)
			ribbon.surface_set_uv(Vector2(across,beta if old else alpha))
			ribbon.surface_add_vertex(tr * Katana.TIP.lerp(Vector3.FORWARD*Katana.GUARD,across*(0.19+power*0.56)))
		current = before
		light = prev.light
	if actor._trail.visible:
		ribbon.surface_end()
