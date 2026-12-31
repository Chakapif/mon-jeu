extends SceneTree
## licences_godot.gd <fichier> : écrit la licence de Godot et celles de ses composants (Engine), pour le
## dossier Licences de la version des joueurs (outils/livraison/fabriquer.py).

func _initialize() -> void:
	var sortie := OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://godot.txt"
	var t := PackedStringArray(["Godot Engine " + Engine.get_version_info()["string"], "", Engine.get_license_text(), "",
		"Composants de Godot et leurs licences", "======================================", ""])
	for info: Dictionary in Engine.get_copyright_info():
		t.append("- " + info["name"])
		for part: Dictionary in info["parts"]:
			t.append("  fichiers : %s ; licence : %s" % [", ".join(part["files"]), part["license"]])
			for c: String in part["copyright"]:
				t.append("  © " + c)
	t.append("")
	var licences := Engine.get_license_info()
	for nom: String in licences:
		t.append_array(["", "Licence " + nom, "-".repeat(8 + nom.length()), licences[nom]])
	var f := FileAccess.open(sortie, FileAccess.WRITE)
	f.store_string("\n".join(t) + "\n")
	f.close()
	print("licences de Godot écrites : ", sortie)
	quit()
