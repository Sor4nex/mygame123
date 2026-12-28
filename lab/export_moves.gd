extends SceneTree
# Run with Godot --headless --script lab/export_moves.gd after changing choreography.
const Hero := preload("res://scripts/hero_view.gd")
const Baker := preload("res://lab/pose_baker.gd")
const A := preload("res://lab/crescent.gd")
const B := preload("res://lab/swallow.gd")
const W := preload("res://lab/whirl.gd")

func _initialize():
	export_moves.call_deferred()

func export_moves():
	var hero := Hero.new()
	root.add_child(hero)
	hero.setup(true)
	var baker := Baker.new(hero)
	var moves := []
	for spec in [[A,0.28,0.78],[A,0.91,1.42],[A,1.63,2.32],
			[B,0.19,0.68],[B,0.72,1.47],[B,1.62,2.24],[W,1.16,1.91]]:
		var source = spec[0]
		var clip := []
		for p in baker.bake(source.KEYS,source.FEET,source.ROLL,Vector2(spec[1],spec[2])):
			clip.append([p.root*p.blade,p.root,p.bones,p.cape,p.wind])
		moves.append(clip)
	var out := FileAccess.open("res://assets/KatanaMoves.bin",FileAccess.WRITE)
	out.store_var(moves)
	out.close()
	hero.free()
	quit()
