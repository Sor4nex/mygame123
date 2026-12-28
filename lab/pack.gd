extends SceneTree

func _initialize() -> void:
	var dir := ProjectSettings.globalize_path("res://build/SwordLab/")
	DirAccess.make_dir_recursive_absolute(dir)
	var config := FileAccess.get_file_as_string("res://project.godot")
	config = config.replace("res://main.tscn","res://lab/studio.tscn").replace('config/name="RIFT"', 'config/name="RIFT Sword Lab"')
	var file := FileAccess.open(dir+"lab.cfg",FileAccess.WRITE)
	file.store_string(config)
	file.close()
	var pack := PCKPacker.new()
	var result := pack.pck_start(dir+"SwordLab.pck")
	if result == OK:
		result = pack.add_file("res://project.godot",dir+"lab.cfg")
	for path in ["lab/studio.tscn","lab/studio.gd","lab/stage.gd","lab/whirl.gd","lab/katana.gd","lab/playback.gd","lab/pose_baker.gd",
		"lab/crescent.gd","lab/swallow.gd","scripts/hero_view.gd","scripts/ranger.gd","scripts/fighter.gd",
		"scripts/katana_motion.gd","scripts/tuning.gd","assets/Swordsman.glb","assets/Quaternius-CREDITS.txt"]:
		if result == OK:
			result = pack.add_file("res://"+path,"res://"+path)
	if result == OK:
		result = pack.flush()
	if result != OK:
		push_error(error_string(result))
	quit(result)
