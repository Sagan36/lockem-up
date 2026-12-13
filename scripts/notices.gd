extends SceneTree
# Keep the notices paired with the specific Godot executable being packaged.
func _initialize() -> void:
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_line("Godot Engine " + Engine.get_version_info().string + "\n")
	file.store_line(Engine.get_license_text())
	for component in Engine.get_copyright_info():
		file.store_line("\n" + component.name)
		for part in component.parts:
			file.store_line("Files: " + ", ".join(part.files))
			file.store_line("Copyright: " + "\n".join(part.copyright))
			file.store_line("License: " + part.license)
	var licenses := Engine.get_license_info()
	for key in licenses:
		file.store_line("\n" + key + "\n" + licenses[key])
	file.close()
	quit()
