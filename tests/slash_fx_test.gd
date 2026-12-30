extends SceneTree

const Fx := preload("res://scripts/fx.gd")
const Sound := preload("res://scripts/sound.gd")
const Land := preload("res://scripts/terrain.gd")
const T := preload("res://scripts/tuning.gd")
const STEP := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_flesh_sound()
	_test_effects()
	quit(1 if failures else 0)


func _test_flesh_sound() -> void:
	var audio := Sound.new()
	root.add_child(audio)
	audio.setup()
	for key in ["wind", "crack", "blast", "pain", "land", "armor", "dash", "vortex", "soul", "flesh"]:
		_check(audio.sounds.has(key), "sound layer '%s' exists" % key)
	var voice := audio.sounds.get("flesh") as AudioStreamPlayer
	_check(voice != null and voice.stream is AudioStreamWAV, "flesh is a procedural WAV one-shot")
	if voice != null and voice.stream is AudioStreamWAV:
		var sample := voice.stream as AudioStreamWAV
		var data := sample.data
		var count := data.size() / 2
		var duration := float(count) / float(sample.mix_rate)
		_check(sample.format == AudioStreamWAV.FORMAT_16_BITS and sample.mix_rate == Sound.RATE,
			"flesh uses the shared 16-bit mono rate")
		_check(duration > 0.09 and duration < 0.22, "flesh is a short dry hit (%.3f s)" % duration)
		_check(voice.max_polyphony >= 2 and voice.volume_db > -15.0, "flesh has crowd headroom and audible level")
		var peak := 0
		var early := 0.0
		var late := 0.0
		var cut := int(float(count) * 0.55)
		var early_count := maxi(1, int(float(count) * 0.35))
		for i in count:
			var raw := data.decode_s16(i * 2)
			peak = maxi(peak, absi(raw))
			var value := float(raw) / 32768.0
			if i < early_count:
				early += value * value
			elif i >= cut:
				late += value * value
		var early_rms := sqrt(early / float(early_count))
		var late_rms := sqrt(late / float(maxi(1, count - cut)))
		_check(peak > 6000 and peak < 32000, "flesh has a strong soft-clipped peak without clipping (%d)" % peak)
		_check(early_rms > 0.08 and late_rms < early_rms * 0.24,
			"flesh attack is immediate and decays without ringing (%.3f -> %.3f)" % [early_rms, late_rms])
		var armor_player := audio.sounds["armor"] as AudioStreamPlayer
		var crack_player := audio.sounds["crack"] as AudioStreamPlayer
		var armor := armor_player.stream as AudioStreamWAV
		var crack := crack_player.stream as AudioStreamWAV
		_check(data != armor.data and data != crack.data, "flesh is distinct from armor ring and lethal crack")
		_check(data.size() < armor.data.size() and data.size() < crack.data.size(), "flesh is shorter than armor and crack")
	audio.muted = true
	audio.play("flesh")
	audio.free()


func _test_effects() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0.0, 12.0, 9.0)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	camera.current = true
	var fx := Fx.new()
	root.add_child(fx)
	fx.setup()
	var nodes := fx.get_child_count()
	_check(fx._cuts != null and fx._streaks != null and fx._glints != null
		and fx._petals != null and fx._cores != null and fx._smoke != null,
		"new effect batches are created once in setup")
	_check_crescent_shape(fx._cuts.mesh.mesh as ArrayMesh, "campaign crescent", true)
	_check_crescent_shape(fx._streaks.mesh.mesh as ArrayMesh, "white streak arc", false)
	_test_legacy_slash(fx)
	_test_campaign_slash(fx, nodes)
	_test_glint(fx, camera, nodes)
	_test_explosion(fx, nodes)
	fx.free()
	camera.free()


func _check_crescent_shape(mesh: ArrayMesh, label: String, full: bool) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var max_radius := 0.0
	var min_radius := 10.0
	var min_angle := 100.0
	var max_angle := -100.0
	var flat := true
	for v: Vector3 in verts:
		var radius := Vector2(v.x, v.z).length()
		max_radius = maxf(max_radius, radius)
		min_radius = minf(min_radius, radius)
		var angle := rad_to_deg(atan2(v.x, -v.z))
		min_angle = minf(min_angle, angle)
		max_angle = maxf(max_angle, angle)
		flat = flat and absf(v.y) < 0.00001
	_check(flat and absf(max_radius - 1.0) < 0.0005, "%s is a flat unit circular arc" % label)
	_check(absf(min_angle + 45.0) < 0.001 and absf(max_angle - 45.0) < 0.001 and absf((max_angle - min_angle) - 90.0) < 0.002,
		"%s spans exactly 90 degrees around forward" % label)
	var tip_a: Vector3 = verts[0]
	var tip_b: Vector3 = verts[1]
	var tip_c: Vector3 = verts[verts.size() - 1]
	var tip_d: Vector3 = verts[verts.size() - 2]
	_check(tip_a.distance_to(tip_b) < 0.0001 and tip_c.distance_to(tip_d) < 0.0001,
		"%s closes to sharp points at both tips" % label)
	if full:
		_check(min_radius < 0.70, "%s tapers into a thick belly (inner %.3f)" % [label, min_radius])
	else:
		_check(min_radius > 0.90, "%s stays a thin luminous line (inner %.3f)" % [label, min_radius])


func _test_legacy_slash(fx: Fx) -> void:
	var pos := Vector3(1.0, 0.0, -2.0)
	fx.slash(pos, Vector3.FORWARD, 1.9)
	_check(fx._blades.count == 2 and fx._cuts.count == 0 and fx._streaks.count == 0,
		"legacy slash still uses only the two old blade pulses")
	var first = fx._blades.slots[0]
	var second = fx._blades.slots[1]
	_check(is_equal_approx(first.start_radius, 1.9 * 0.52) and is_equal_approx(first.end_radius, 1.9 * 1.02)
		and is_equal_approx(first.life, 0.16) and is_equal_approx(first.spin, 4.0),
		"legacy slash timing and radius are unchanged")
	_check(is_equal_approx(second.start_radius, 1.9 * 0.42) and is_equal_approx(second.end_radius, 1.9 * 0.92)
		and is_equal_approx(second.life, 0.13) and is_equal_approx(second.spin, 5.6),
		"legacy slash inner blade is unchanged")
	_check(Color(first.tint, 1.0).is_equal_approx(Fx.TURQUOISE)
		and Color(second.tint, 1.0).is_equal_approx(Fx.ICE),
		"legacy slash keeps its turquoise and ice colors")
	_check(is_equal_approx(first.origin.y, Land.elevation(pos) + 0.98),
		"legacy slash height is unchanged")
	for i in 14:
		fx.step(STEP)
	_check(fx._blades.count == 0 and fx._blades.mesh.visible_instance_count == 0,
		"legacy blades expire on schedule")


func _test_campaign_slash(fx: Fx, nodes: int) -> void:
	var cool_pos := Vector3(1.0, 0.0, -2.0)
	var cool_dir := Vector3.RIGHT
	fx.slash(cool_pos, cool_dir, 1.9, false, true)
	_check(fx._blades.count == 0 and fx._cuts.count == 2 and fx._streaks.count == 1,
		"cool campaign slash adds a crescent, an echo and a thin streak")
	var main = fx._cuts.slots[0]
	var echo = fx._cuts.slots[1]
	var cool_strength: float = main.tint.a
	_check(is_equal_approx(main.start_radius, 1.9) and main.end_radius >= 1.9
		and is_zero_approx(main.delay) and is_equal_approx(main.width, 1.0),
		"main crescent reaches the supplied radius on impact as a true circle")
	_check(echo.delay > 0.0 and echo.end_radius <= 1.9, "cool echo follows quickly inside the hit radius")
	_check(main.tint.b > main.tint.r and echo.tint.b > echo.tint.r, "normal slash uses subtle ice colors")
	_check(is_equal_approx(main.yaw, atan2(-cool_dir.x, -cool_dir.z)), "campaign crescent yaw matches the legacy blade axis")
	_check(is_equal_approx(main.origin.y, Land.elevation(cool_pos) + 0.98), "campaign slash keeps legacy height")
	_check(fx._shards.count == 3 and fx._sparks.count == 2, "cool slash sheds a few icy trailing shards and streaks")
	fx.step(STEP)
	_check(fx._cuts.mesh.visible_instance_count == 1 and fx._cuts.count == 2,
		"delayed echo stays hidden on the impact frame")
	var xf := fx._cuts.mesh.get_instance_transform(0)
	var facing := -xf.basis.z.normalized()
	var extent := xf.basis.z.length()
	_check_gpu(facing.dot(cool_dir) > 0.995, "rendered crescent points along the supplied direction")
	_check_gpu(extent >= 1.9 and extent < 1.9 * 1.06, "rendered crescent outer edge starts at the supplied radius (%.3f)" % extent)
	for i in 34:
		fx.step(STEP)
	_check(fx._cuts.count == 0 and fx._streaks.count == 0 and fx._shards.count == 0 and fx._sparks.count == 0,
		"cool campaign slash and its trails expire")
	var cool_after: int = fx.get_child_count()
	_check(cool_after == nodes, "campaign slash allocates no nodes")

	var hot_dir := Vector3.BACK
	fx.slash(Vector3(-2.0, 0.0, 1.0), hot_dir, 2.2, true, true)
	_check(fx._cuts.count == 2 and fx._streaks.count == 2 and fx._shards.count == 6 and fx._sparks.count == 5,
		"hot campaign slash adds a heavier echo, white streak, lilac streak and more shards")
	var hot_main = fx._cuts.slots[0]
	var hot_echo = fx._cuts.slots[1]
	var white = fx._streaks.slots[0]
	_check(is_equal_approx(hot_main.start_radius, 2.2) and hot_main.end_radius > 2.2
		and hot_main.life > 0.20 and hot_main.tint.a > cool_strength,
		"hot crescent is a stronger, longer cut starting at full radius")
	_check(hot_main.tint.b > hot_main.tint.r and hot_main.tint.r > hot_main.tint.g
		and hot_main.tint.b > 0.85, "hot crescent is violet-purple")
	_check(hot_echo.tint.b > hot_echo.tint.r and hot_echo.tint.r > hot_echo.tint.g and hot_echo.delay > 0.0,
		"hot echo is deep purple and delayed")
	_check(white.tint.r > 0.90 and white.tint.g > 0.85 and white.tint.b > 0.90 and white.tint.a > 1.0,
		"hot finisher carries a luminous white streak")
	_check(white.start_radius > 2.1 and white.delay < 0.02, "white streak hugs the outer edge on impact")
	var violet_shards := true
	for i in fx._shards.count:
		var tint: Color = fx._shards.slots[i].tint
		violet_shards = violet_shards and tint.b > tint.g
	_check(violet_shards, "hot trailing shards are lilac-white")
	fx.step(STEP)
	var hot_xf := fx._cuts.mesh.get_instance_transform(0)
	_check_gpu((-hot_xf.basis.z.normalized()).dot(hot_dir) > 0.995, "hot crescent aligns with its supplied direction")
	_check(fx._streaks.mesh.visible_instance_count == 1, "white streak is visible immediately, lilac echo follows")
	for i in 42:
		fx.step(STEP)
	_check(fx._cuts.count == 0 and fx._streaks.count == 0 and fx._shards.count == 0 and fx._sparks.count == 0,
		"hot campaign slash and its trails expire")
	_check(fx._cuts.mesh.visible_instance_count == 0 and fx._streaks.mesh.visible_instance_count == 0,
		"campaign batches hide when empty")

	for i in 200:
		fx.slash(Vector3.ZERO, Vector3.FORWARD, 2.0, i % 2 == 0, true)
	_check(fx._cuts.count == Fx.CRESCENT_LIMIT and fx._streaks.count == Fx.STREAK_LIMIT
		and fx._shards.count == Fx.SHARD_LIMIT and fx._sparks.count == Fx.SPARK_LIMIT,
		"many campaign slashes stay inside fixed pool caps")
	_check(fx.get_child_count() == nodes, "saturated campaign slashes still allocate no nodes")
	for i in 50:
		fx.step(STEP)
	_check(fx._cuts.count == 0 and fx._streaks.count == 0 and fx._shards.count == 0
		and fx._sparks.count == 0 and fx._cuts.mesh.visible_instance_count == 0
		and fx._streaks.mesh.visible_instance_count == 0 and fx._shards.mesh.visible_instance_count == 0,
		"saturated campaign pools drain cleanly")
	var before := fx._cuts.count
	fx.slash(Vector3.ZERO, Vector3.FORWARD, 0.0, true, true)
	_check(fx._cuts.count == before, "zero radius campaign slash is ignored")


func _test_glint(fx: Fx, camera: Camera3D, nodes: int) -> void:
	var world_pos := Vector3(2.0, 1.3, -1.0)
	_check(fx.get_viewport().get_camera_3d() == camera, "test camera is active for camera-facing checks")
	fx.glint(world_pos)
	_check(fx._glints.count == 1, "glint enters the pooled star batch")
	var g = fx._glints.slots[0]
	_check(g.origin.distance_to(fx.to_local(world_pos)) < 0.0001 and g.life <= 0.3 and g.size > 1.0,
		"glint is placed at the hit point with a short bright life")
	fx.step(STEP)
	_check(fx._glints.mesh.visible_instance_count == 1, "glint renders on its first frame")
	var xf := fx._glints.mesh.get_instance_transform(0)
	var cam_basis := camera.global_basis.orthonormalized()
	_check_gpu(xf.basis.z.normalized().dot(cam_basis.z) > 0.9999 and xf.basis.x.normalized().dot(cam_basis.x) > 0.9999,
		"glint quad lies exactly in the camera-facing plane")
	var sx := xf.basis.x.length()
	var sy := xf.basis.y.length()
	_check_gpu(sx > 0.3 and absf(sx - sy) < 0.0001, "glint keeps a uniform four-point star aspect")
	_check(fx._glints.mesh.mesh is QuadMesh, "glint uses one pooled quad mesh")
	for i in 60:
		fx.glint(world_pos + Vector3(float(i % 5), 0.0, float(i % 3)))
	fx.step(STEP)
	_check(fx._glints.count == Fx.GLINT_LIMIT and fx._glints.mesh.visible_instance_count <= Fx.GLINT_LIMIT,
		"glint bursts stay inside the fixed star pool")
	_check(fx.get_child_count() == nodes, "glint allocates no per-hit nodes")
	camera.position = Vector3(-9.0, 10.0, 5.0)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	fx.step(STEP)
	cam_basis = camera.global_basis.orthonormalized()
	var faces_camera := true
	for i in fx._glints.mesh.visible_instance_count:
		var star := fx._glints.mesh.get_instance_transform(i)
		faces_camera = faces_camera and star.basis.z.normalized().dot(cam_basis.z) > 0.9999
	_check_gpu(faces_camera and fx._glints.mesh.visible_instance_count > 0, "pooled glints re-orient when the camera moves")
	for i in 30:
		fx.step(STEP)
	_check(fx._glints.count == 0 and fx._glints.mesh.visible_instance_count == 0, "glints fade and return to the pool")
	fx.step(STEP)
	fx.glint(world_pos)
	fx.glint(world_pos + Vector3.LEFT)
	fx.step(STEP)
	fx.step(STEP)
	_check(fx._glints.count == 2 and fx._glints.mesh.visible_instance_count == 2, "reused glint slots render again")
	for i in 30:
		fx.step(STEP)
	_check(fx._glints.count == 0 and fx._glints.mesh.visible_instance_count == 0, "second glint wave expires")


func _test_explosion(fx: Fx, nodes: int) -> void:
	var at := Vector3(3.0, 0.0, 3.0)
	var radius: float = T.BLAST_RADIUS
	fx.explosion(at, radius, 0)
	_check(fx._petals.count == 7 and fx._cores.count == 1 and fx._smoke.count == 3
		and fx._rings.count == 3 and fx._sparks.count == 14,
		"explosion spawns a fire bloom, core, smoke, shock rings and sparks")
	var quadrants := [0, 0, 0, 0]
	var fire_ok := true
	for i in fx._petals.count:
		var petal = fx._petals.slots[i]
		fire_ok = fire_ok and petal.tint.r > 0.9 and petal.tint.g < 0.72 and petal.tint.b < 0.22
		fire_ok = fire_ok and petal.size > 0.0 and petal.width < petal.size and petal.travel > 0.0
		var q := int(fposmod(petal.angle, TAU) / (PI * 0.5)) % 4
		quadrants[q] += 1
	_check(fire_ok, "petals use orange-red fire colors and expand outward")
	_check(not quadrants.has(0), "petal bloom covers all directions around the center")
	var core = fx._cores.slots[0]
	_check(core.tint.r > 0.9 and core.tint.g > 0.5 and core.size > 0.0, "bright fire core sits at the center")
	var smoke_ok := true
	for i in fx._smoke.count:
		var puff = fx._smoke.slots[i]
		smoke_ok = smoke_ok and puff.tint.r < 0.2 and puff.tint.g < 0.2 and puff.tint.b < 0.2
		smoke_ok = smoke_ok and puff.tint.a > 0.3 and puff.delay > 0.0
	_check(smoke_ok, "brief dark smoke puffs are delayed and dark")
	var shock = null
	var delayed := 0
	for i in fx._rings.count:
		var pulse = fx._rings.slots[i]
		if pulse.delay > 0.03:
			delayed += 1
			if pulse.end_radius >= radius * 0.95:
				shock = pulse
	_check(delayed == 2 and shock != null and shock.delay > 0.05 and shock.delay < 0.12,
		"shockwave ring is delayed behind the flash")
	_check(shock.tint.r > shock.tint.g and shock.tint.r > shock.tint.b, "shockwave is hot orange-red")
	var origin_ok: bool = absf(core.origin.y - (Land.elevation(at) + 0.46 + 0.08)) < 0.0001
	_check(origin_ok, "bloom is centered above the ground surface")
	fx.step(0.01)
	_check(fx._rings.mesh.visible_instance_count == 1 and fx._smoke.mesh.visible_instance_count == 0,
		"delayed shockwave and smoke are not drawn before their delay")
	var first_petal := fx._petals.mesh.get_instance_transform(0)
	var first_length := first_petal.basis.x.length()
	var first_at := first_petal.origin
	for i in 6:
		fx.step(STEP)
	var later_petal := fx._petals.mesh.get_instance_transform(0)
	_check_gpu(later_petal.basis.x.length() > first_length and later_petal.origin.distance_to(first_at) > 0.03,
		"fire petals visibly grow and travel outward")
	_check(fx._rings.mesh.visible_instance_count == 3 and fx._smoke.mesh.visible_instance_count == 3,
		"delayed shockwave and smoke arrive after the flash")
	for i in 60:
		fx.step(STEP)
	_check(fx._petals.count == 0 and fx._cores.count == 0 and fx._smoke.count == 0
		and fx._rings.count == 0 and fx._sparks.count == 0,
		"explosion bloom expires completely")
	_check(fx._petals.mesh.visible_instance_count == 0 and fx._cores.mesh.visible_instance_count == 0
		and fx._smoke.mesh.visible_instance_count == 0 and fx._rings.mesh.visible_instance_count == 0,
		"explosion batches hide when empty")

	for x in 12:
		for z in 10:
			fx.explosion(Vector3(float(x) * 2.5, 0.0, float(z) * 2.5), radius, (x + z) % 2)
	_check(fx._petals.count == Fx.PETAL_LIMIT and fx._cores.count == Fx.CORE_LIMIT
		and fx._smoke.count == Fx.SMOKE_LIMIT and fx._rings.count == Fx.RING_LIMIT
		and fx._sparks.count == Fx.SPARK_LIMIT,
		"many simultaneous explosions stay within every fixed cap")
	_check(fx.get_child_count() == nodes, "many simultaneous explosions allocate no nodes")
	for i in 60:
		fx.step(STEP)
	_check(fx._petals.count == 0 and fx._cores.count == 0 and fx._smoke.count == 0
		and fx._rings.count == 0 and fx._sparks.count == 0
		and fx._petals.mesh.visible_instance_count == 0 and fx._smoke.mesh.visible_instance_count == 0,
		"saturated explosion pools drain cleanly")


func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		failures += 1


func _check_gpu(passed: bool, label: String) -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP GPU READBACK ", label)
		return
	_check(passed, label)
