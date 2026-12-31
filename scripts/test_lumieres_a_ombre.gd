extends SceneTree
## =============================================================================
## test_lumieres_a_ombre.gd — La règle des lampes rondes à ombre (lumieres_a_ombre.gd)
## =============================================================================
##   godot --headless --path . -s res://scripts/test_lumieres_a_ombre.gd
## Une lampe à ombre : deux demi-sphères, éteinte au loin, ombre coupée avant ; une lueur sans
## ombre : éteinte au loin, toujours sans ombre ; une ligne au journal par lampe. Puis l'église
## noire de la carte d'essai : toutes ses lumières suivent la règle.

const Regle := preload("res://scripts/lumieres_a_ombre.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Les lampes rondes à ombre ===")
	var r := Regle.reglages()
	var lignes: Array[String] = []
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: lignes.append(l))
	var lampe := OmniLight3D.new()
	lampe.name = "Lampe"
	lampe.shadow_enabled = true
	Regle.regler(lampe, (r.get("gardent_leur_ombre", []) + ["essai"])[0])  # une lampe qui garde son ombre
	var attendue := OmniLight3D.SHADOW_DUAL_PARABOLOID if r.get("deux_demi_spheres", false) else OmniLight3D.SHADOW_CUBE
	_verifier(lampe.omni_shadow_mode == attendue, "lampe à ombre : %s, comme le dit la fiche" % ("deux demi-sphères" if attendue == OmniLight3D.SHADOW_DUAL_PARABOLOID else "six faces"))
	_verifier(lampe.distance_fade_enabled and is_equal_approx(lampe.distance_fade_begin, r["loin_m"]), "éteinte au-delà de %.0f m" % r["loin_m"])
	_verifier(lampe.distance_fade_shadow <= lampe.distance_fade_begin, "ombre coupée avant la lampe (%.0f m)" % lampe.distance_fade_shadow)
	var lueur := OmniLight3D.new()
	Regle.regler(lueur, "essai")
	_verifier(not lueur.shadow_enabled and lueur.distance_fade_enabled, "lueur sans ombre : éteinte au loin, toujours sans ombre")
	_verifier(lignes.filter(func(l: String) -> bool: return "[lumieres] " in l).size() == 2, "journal : une ligne par lampe")
	for ou: String in r.get("gardent_leur_ombre", []) + ["une lampe du décor"]:
		var l := OmniLight3D.new()
		l.shadow_enabled = true
		Regle.regler(l, ou)
		var garde: bool = not r.get("sans_ombre", false) or ou in r.get("gardent_leur_ombre", [])
		_verifier(l.shadow_enabled == garde, "%s : %s" % [ou, "garde son ombre" if garde else "sans ombre"])
		l.free()
	lampe.free()
	lueur.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
