extends SceneTree

# The local Windows build uses the same official Godot binary as the project.
# Include project.godot and sources directly so a template download is unnecessary.
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var showcase_pack: bool = args.has("--showcase-pack")
	var dojo_pack: bool = args.has("--dojo-pack")
	if showcase_pack and dojo_pack:
		push_error("Cannot combine --showcase-pack and --dojo-pack")
		quit(1)
		return
	var pack_dir: String = "res://build/"
	if showcase_pack:
		pack_dir = "res://build/Showcase/"
	elif dojo_pack:
		pack_dir = "res://build/Dojo/"
	var path: String = ProjectSettings.globalize_path(pack_dir)
	DirAccess.make_dir_recursive_absolute(path)
	var pack: PCKPacker = PCKPacker.new()
	var result: Error = pack.pck_start(path + "RIFT.pck")
	var files: Array[String] = ["project.godot", "main.tscn", "tests/playtest.gd", "assets/KatanaMoves.bin", "lab/katana.gd", "lab/pose_baker.gd", "assets/Knight.glb", "assets/Swordsman.glb", "assets/Quaternius-CREDITS.txt", "assets/LICENSE.txt", "assets/MakeHumanHead.json", "assets/MakeHuman-CREDITS.txt"]
	var script_files: PackedStringArray = DirAccess.get_files_at("res://scripts")
	for filename: String in script_files:
		if filename.ends_with(".gd"):
			files.append("scripts/" + filename)
	for file: String in files:
		if result == OK:
			result = pack.add_file("res://" + file, "res://" + file)
	if result == OK:
		result = pack.flush()
	if result != OK:
		push_error(error_string(result))
		quit(1)
		return
	var license: FileAccess = FileAccess.open(path + "GODOT-LICENSE.txt", FileAccess.WRITE)
	license.store_line(Engine.get_license_text())
	for item: Dictionary in Engine.get_copyright_info():
		var item_name: String = str(item.get("name", ""))
		license.store_line(item_name)
		var parts: Array = item.get("parts", [])
		for part: Dictionary in parts:
			var part_license: String = str(part.get("license", ""))
			license.store_line("  " + part_license)
			var notices: Array = part.get("copyright", [])
			for notice_value: Variant in notices:
				var notice: String = str(notice_value)
				license.store_line("  " + notice)
	var licenses: Dictionary = Engine.get_license_info()
	for key: Variant in licenses:
		var key_text: String = str(key)
		var license_text: String = str(licenses[key])
		license.store_line(key_text)
		license.store_line(license_text)
	license.close()
	print("Packed ", files.size(), " files in ", path)
	quit()
