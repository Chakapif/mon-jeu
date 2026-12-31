extends SceneTree
## =============================================================================
## test_sans_chemins.gd — La doublure de la carte des chemins répond à tout
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sans_chemins.gd
## Sans aucune option.
##   1. sans_chemins.gd a toutes les fonctions de navigation_ennemis.gd, avec autant
##      d'arguments, et toutes celles que le code demande à un « _navigation » ;
##   2. le navire, le phare et ton ombre s'en servent, et n'en ont plus à eux ;
##   3. sur la carte d'essai, un noyé du navire (sa doublure, comme equipage.gd) mordu,
##      repoussé, retenu, se bat encore après, là où il était.
## Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const SansChemins := preload("res://scripts/sans_chemins.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
## Ce que tout Node sait déjà faire : pas à la doublure de le dire.
const DE_NODE := ["new", "free", "has_method", "get", "set", "call", "queue_free"]

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	print("\n-- 1. Tout ce qu'a la vraie, et tout ce que le code demande --")
	var siennes := {}
	for m: Dictionary in (load("res://scripts/sans_chemins.gd") as Script).get_script_method_list():
		siennes[m["name"]] = m["args"].size()
	var manquent: Array[String] = []
	var vraies := 0
	for m: Dictionary in (load("res://scripts/navigation_ennemis.gd") as Script).get_script_method_list():
		var nom: String = m["name"]
		if nom.begins_with("_") or m["flags"] & METHOD_FLAG_STATIC:
			continue
		vraies += 1
		if not siennes.has(nom) or siennes[nom] != m["args"].size():
			manquent.append("%s (%d arguments)" % [nom, m["args"].size()])
	_verifier(manquent.is_empty(), "les %d fonctions de navigation_ennemis.gd : %s" % [vraies, "toutes là" if manquent.is_empty() else "manquent " + ", ".join(manquent)])
	var demandees := {}
	var motif := RegEx.create_from_string("\\b_?navigation\\.([a-z][a-z_]*)\\(")
	for chemin in _scripts("res://scripts"):
		for trouve in motif.search_all(FileAccess.get_file_as_string(chemin)):
			var nom := trouve.get_string(1)
			if not nom in DE_NODE:
				demandees[nom] = demandees.get(nom, []) + [chemin.get_file()]
	var sans: Array = demandees.keys().filter(func(nom: String) -> bool: return not siennes.has(nom))
	_verifier(sans.is_empty(), "les %d fonctions demandées à « navigation » dans le code : %s" % [demandees.size(),
		"toutes là" if sans.is_empty() else ", ".join(sans.map(func(n: String) -> String: return "%s (%s)" % [n, demandees[n][0]]))])
	var doublure := SansChemins.new()
	_verifier(not doublure.est_prete() and doublure.chemin(Vector3.ZERO, Vector3.ONE).is_empty() \
		and doublure.point_praticable(Vector3(3, 4, 5)) == Vector3(3, 4, 5) and not doublure.mene_a(Vector3.ZERO, Vector3.ONE),
		"elle répond comme une carte pas encore prête")
	doublure.free()

	print("\n-- 2. Une seule doublure --")
	for chemin in ["res://scripts/navire/equipage.gd", "res://scripts/histoire_acte1b/phare.gd", "res://scripts/boss_final/sorcier/ton_ombre.gd"]:
		var texte := FileAccess.get_file_as_string(chemin)
		_verifier("preload(\"res://scripts/sans_chemins.gd\")" in texte and not "class SansChemins" in texte,
			"%s se sert de sans_chemins.gd" % chemin.get_file())

	print("\n-- 3. Un noyé mordu, repoussé, retenu --")
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	await _secondes(2.0)
	var acte := Acte.ici(carte)
	var heros: CharacterBody3D = get_first_node_in_group("joueur")
	root.get_node("Joueur").personnage.immortel = true
	var ici := _au_sol(acte, Vector3(-20, 0, 184))
	heros.global_position = ici
	heros.velocity = Vector3.ZERO
	var noye := Apparition.creer("noye_gabier")
	noye.position = _au_sol(acte, ici + Vector3(4, 0, 0))
	carte.add_child(noye, true)
	noye.route = null
	var la_sienne := SansChemins.new()
	noye.add_child(la_sienne)
	noye._navigation = la_sienne
	noye.distance_abandon = 0.0
	noye.hauteur_abandon = 0.0
	noye.reapparition = 0.0
	await _secondes(2.0)
	var depart := noye.global_position
	var controles: Node = Controles.de(noye)
	_verifier(controles != null, "il a ses contrôles")
	for i in 3:
		noye.subir_degats(1)  # mordu
		await _secondes(0.4)
	var pousse: bool = controles.repousser((noye.global_position - heros.global_position).normalized(), 5.0)
	await _secondes(1.5)
	var tenu: bool = controles.immobiliser(1.5)
	await _secondes(4.0)
	var etat: String = noye.Etat.keys()[noye.etat]
	var loin := Vector2(noye.global_position.x - depart.x, noye.global_position.z - depart.z).length()
	print("        repoussé %s, retenu %s ; après : %s, à %.1f m d'où il était, retour %.1f s, vivant %s" % [pousse, tenu, etat, loin, controles._retour, noye.est_vivant()])
	_verifier(pousse and tenu, "il a été repoussé et retenu")
	_verifier(noye.est_vivant() and etat in ["POURSUITE", "ATTAQUE"], "il se bat encore (%s)" % etat)
	_verifier(controles._retour <= 0.0 and loin < 12.0, "il n'est parti nulle part (%.1f m)" % loin)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _scripts(dossier: String) -> Array[String]:
	var tous: Array[String] = []
	for fichier in DirAccess.get_files_at(dossier):
		if fichier.ends_with(".gd") and not fichier.begins_with("test_") and fichier != "navigation_ennemis.gd":
			tous.append(dossier.path_join(fichier))
	for sous in DirAccess.get_directories_at(dossier):
		tous.append_array(_scripts(dossier.path_join(sous)))
	return tous


func _au_sol(acte: Node, ou: Vector3) -> Vector3:
	var y: Variant = PlaceDeCombat.terrain(acte, Vector3(ou.x, 60.0, ou.z))
	return Vector3(ou.x, (y if y != null else ou.y) + 0.3, ou.z)


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame
