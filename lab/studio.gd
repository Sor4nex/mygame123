extends Node
@onready var root := get_tree().root
const Stage := preload("res://lab/stage.gd")
const Playback := preload("res://lab/playback.gd")
const DURATION := 3.2
var stage := Stage.new()
var demo := Playback.new()
var clip := 0
var cursor := 0.0
var speed := 1.0
var hold := false
var drag := false
var playing := false
var hud := CanvasLayer.new()
var title := Label.new()
var status := Label.new()
var meter := ColorRect.new()
var controls := Label.new()
var args := OS.get_cmdline_user_args()

func _ready():
	_boot.call_deferred()

func _boot():
	root.title = "RIFT   /   Катана"
	root.add_child(stage)
	stage.setup()
	root.add_child(demo)
	demo.setup()
	_ui()
	root.window_input.connect(_on_window_input)
	show_frame()
	if "--stills" in args or "--movie" in args:
		await _capture()
		get_tree().quit()
	elif "--check" in args:
		for n in demo.clips.size():
			clip = n
			var low := INF
			var turn := 0.0
			var error := 0.0
			var clear := INF
			var elbow_min := 180.0
			var forward := Vector3.ZERO
			var worst := ""
			for step in (demo.clips[n].size()*2-1):
				var i: int = step >> 1
				cursor = float(step)/(2*demo.Baker.FPS)
				show_frame()
				var blade := demo.actor._weapon.global_transform
				assert(blade.is_finite())
				var skull := demo.actor._skeleton.global_transform * demo.actor._skeleton.get_bone_global_pose(demo.ids[5]).origin
				var head := blade.affine_inverse() * (skull + Vector3.UP*0.06)
				clear = minf(clear,head.distance_to(Vector3(0,0,clampf(head.z,-0.18,0.18))))
				var tip := blade * demo.Katana.TIP
				for hand in 2:
					var sk := demo.actor._skeleton
					var grip: Vector3 = sk.global_transform * sk.get_bone_global_pose(demo.ids[8+hand*3]) * demo.Baker.PALMS[hand]
					var target: Vector3 = blade * (Vector3.FORWARD * (hand*2.0-1.0) * demo.Katana.INTERVAL)
					error = maxf(error,grip.distance_to(target))
					var j := 6+hand*3
					var elbow := sk.get_bone_global_pose(demo.ids[j+1]).origin
					var upper := sk.get_bone_global_pose(demo.ids[j]).origin-elbow
					var lower := sk.get_bone_global_pose(demo.ids[j+2]).origin-elbow
					elbow_min = minf(elbow_min,rad_to_deg(upper.angle_to(lower)))
				stage.camera.force_update_transform()
				var rel := stage.camera.to_local(tip)
				low = minf(low,540.0*(0.5+rel.y/(2.0*rel.z*tan(deg_to_rad(stage.camera.fov)*0.5))))
				assert(tip.y > 0)
				var strike := 0 if cursor<0.82 else (1 if cursor<1.56 else 2)
				forward[strike] = maxf(forward[strike],-tip.z)
				if i and step%2==0:
					var pose: Playback.Baker.Pose = demo.clips[n][i]
					for j in pose.bones.size():
						var prev: Transform3D = demo.clips[n][i-1].bones[j]
						var change := rad_to_deg(prev.basis.get_rotation_quaternion().angle_to(pose.bones[j].basis.get_rotation_quaternion()))
						if change > turn:
							turn = change
							worst = str(demo.Baker.BONES[j]," t=",cursor)
			print("Grip error mm ",error*1000,". Head to handle ",clear)
			print("Minimum elbow angle ",elbow_min," forward reach ",forward)
			assert(elbow_min > 164)
			if n < 2:
				assert(forward.z > maxf(forward.x,forward.y))
			assert(error < 0.002)
			assert(clear > 0.22 and low > 0.0)
			print("min tip pixels ",low," max joint delta ",turn, " ",worst)
		get_tree().quit()
	else:
		playing = true

func _ui():
	root.add_child(hud)
	for item in [title,status,controls]:
		hud.add_child(item)
		item.add_theme_color_override("font_color",Color("ffffff"))
		item.add_theme_color_override("font_outline_color", Color(0.03,0.12,0.18,0.45))
		item.add_theme_constant_override("outline_size",5)
		item.add_theme_font_size_override("font_size",22)
	title.add_theme_font_size_override("font_size",34)
	controls.add_theme_font_size_override("font_size",20)
	title.position = Vector2(44,32)
	status.position = Vector2(46,79)
	controls.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	controls.position = Vector2(42,846)
	var rail := ColorRect.new()
	hud.add_child(rail)
	rail.position = Vector2(44,823)
	rail.size = Vector2(1512,4)
	rail.color = Color(1,1,1,0.32)
	rail.add_child(meter)
	controls.text = "1 / 2   связка    3   вихрь       Пробел   пауза       S   скорость       ← →   кадр       R   повтор       T   след       H   интерфейс       Мышь   камера"
	controls.visible = not ("--movie" in args or "--stills" in args)

func _process(dt):
	if playing and not hold:
		cursor = fmod(cursor+minf(dt,0.05)*speed,DURATION)
		show_frame()

func show_frame():
	demo.play_at(clip,cursor)
	stage.follow(demo.actor.position)
	title.text = ["01    /    Полумесяц","02    /    Ласточка","03    /    Вихрь"][clip]
	status.text = "КАТАНА     /     " + ("ПАУЗА" if hold else ("1" if speed==1 else str(speed).replace(".", ","))+"×")
	meter.color = Color("42f1e4" if clip==0 else "ffb868")
	meter.size = Vector2(1512*cursor/DURATION,4)

func _on_window_input(event: InputEvent):
	if not playing:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1,KEY_2,KEY_3:
				clip = event.physical_keycode-KEY_1
				cursor = 0.0
				hold = false
			KEY_SPACE: hold = not hold
			KEY_R:
				cursor = 0
				hold = false
			KEY_T: demo.enabled = not demo.enabled
			KEY_H: hud.visible = not hud.visible
			KEY_S: speed = 0.5 if speed==1.0 else (0.25 if speed==0.5 else 1.0)
			KEY_LEFT,KEY_RIGHT:
				hold = true
				cursor = fposmod(cursor + (-1 if event.physical_keycode==KEY_LEFT else 1)/60.0,DURATION)
			KEY_ESCAPE: get_tree().quit()
	elif event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			drag = event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			stage.distance = clampf(stage.distance + (-0.45 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 0.45),3.2,15)
	elif event is InputEventMouseMotion and drag:
		stage.yaw -= event.relative.x*0.006
		stage.tilt = clampf(stage.tilt + event.relative.y*0.005,0.02,1.42)
	else:
		return
	show_frame()

func _capture():
	for i in 5:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	for n in demo.clips.size():
		clip = n
		var movie := "--movie" in args
		var times := [0.0,0.34,0.53,0.69,1.16,1.30,1.62,1.95,2.1,2.27]
		for i in (144 if movie else times.size()):
			speed = 0.75 if movie else 1.0
			cursor = i/45.0 if movie else times[i]
			show_frame()
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			if movie:
				img.save_webp("res://.engine/lab%d-%03d.webp" % [n,i],true,0.88)
			else:
				img.save_png("res://.engine/novo-lab%d-%d.png" % [n,i])
