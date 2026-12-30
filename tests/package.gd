extends SceneTree

# The local Windows build uses the same official Godot binary as the project.
# Include project.godot and sources directly so a template download is unnecessary.
func _initialize() -> void:
	var pack_dir := "res://build/"
	if "--showcase-pack" in OS.get_cmdline_user_args():
		pack_dir = "res://build/Showcase/"
	var path := ProjectSettings.globalize_path(pack_dir)
	DirAccess.make_dir_recursive_absolute(path)
	var pack := PCKPacker.new()
	var result := pack.pck_start(path + "RIFT.pck")
	var files := ["project.godot", "main.tscn", "tests/playtest.gd", "assets/KatanaMoves.bin", "lab/katana.gd", "lab/pose_baker.gd", "assets/Knight.glb", "assets/Swordsman.glb", "assets/Quaternius-CREDITS.txt", "assets/LICENSE.txt", "assets/MakeHumanHead.json", "assets/MakeHuman-CREDITS.txt"]
	for filename in DirAccess.get_files_at("res://scripts"):
		if filename.ends_with(".gd"):
			files.append("scripts/" + filename)
	for file in files:
		if result == OK:
			result = pack.add_file("res://" + file, "res://" + file)
	if result == OK:
		result = pack.flush()
	if result != OK:
		push_error(error_string(result))
		quit(1)
		return
	var license := FileAccess.open(path + "GODOT-LICENSE.txt", FileAccess.WRITE)
	license.store_line(Engine.get_license_text())
	for item in Engine.get_copyright_info():
		license.store_line(item.name)
		for part in item.parts:
			license.store_line("  " + part.license)
			for notice in part.copyright:
				license.store_line("  " + notice)
	var licenses := Engine.get_license_info()
	for key in licenses:
		license.store_line(key)
		license.store_line(licenses[key])
	license.close()
	print("Packed ", files.size(), " files in ", path)
	quit()
