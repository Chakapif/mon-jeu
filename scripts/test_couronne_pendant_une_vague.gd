extends "res://scripts/test_horloge_du_monde.gd"
## =============================================================================
## test_couronne_pendant_une_vague.gd — Quête 9 : la couronne se prend pendant une vague au château
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_couronne_pendant_une_vague.gd
## L'étape « roi » arrête l'horloge du monde ; une vague venue à son heure ne finit donc pas. La
## couronne ne doit pas l'attendre. Sur la vraie carte, la vague appelée par l'horloge :
## 1. elle est là quand le héros arrive ; 2. il est déjà devant le roi quand elle arrive ; 3. la partie
## fermée pendant qu'elle attaque, puis rouverte. À chaque fois F prend la couronne, le roi s'éveille ;
## l'étape finie, l'horloge repart et la vague finit. Les dragons, eux, empêchent toujours de la prendre.
## Fabriqué : la 9 est amenée par /histoire, l'étape du roi est finie par l'histoire. Code 1 si échec.

const Histoire := preload("res://scripts/histoire/histoire.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")

var _lieu: Node3D


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	print("\n-- 1. La vague est là, le héros arrive --")
	await _au_roi()
	await _faire_venir()
	await _face_au_roi()
	await _prendre("la vague déjà là")
	await _tout_finit()

	print("\n-- 2. Le héros est devant le roi, la vague arrive --")
	await _au_roi()
	await _face_au_roi()
	_verifier(_lieu.couronne.prenable, "sans vague, la couronne se prend")
	await _faire_venir()
	await _secondes(2.0)
	await _prendre("la vague arrivée ensuite")
	await _tout_finit()

	print("\n-- 3. La partie fermée pendant la vague, puis rouverte --")
	await _au_roi()
	await _faire_venir()
	await _face_au_roi()
	await _quitter()
	await _rouvrir()
	await _secondes(3.0)
	_trouver_le_lieu()
	_verifier(_etape() == "roi" and _horloge.etat("vagues") == Horloge.LA, "rouverte : l'étape du roi, et la vague toujours là")
	await _face_au_roi()
	await _prendre("la partie rouverte")
	await _tout_finit()

	print("\n-- 4. Les dragons empêchent toujours --")
	await _au_roi()
	_horloge.memoire["evenements"]["dragons"]["etat"] = Horloge.LA  # sans eux : seule l'attente est jugée
	await _face_au_roi()
	await _touche_f()
	_verifier(Porteur.de(_corps).porte() == null and _lieu.pas_calme() != "", "les dragons là, elle ne se prend pas (%s)" % _lieu.pas_calme())
	_horloge.memoire["evenements"]["dragons"]["etat"] = Horloge.ATTENTE

	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _d():
	return Histoire.ici(current_scene).deroulement


func _etape() -> String:
	return str(_d().etape_en_cours().get("id", ""))


func _trouver_le_lieu() -> void:
	_lieu = Lieu.trouver(self, "tumulus")


# Une partie neuve, à l'étape du roi. Le roi y est, laissé vivant par test_horloge_du_monde.gd ou non.
func _au_roi() -> void:
	Horloge.imposee = -1
	if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"]:
		await _quitter()
	DirAccess.remove_absolute(CHEMIN)
	DirAccess.remove_absolute(CHEMIN + ".precedent")
	root.get_node("Joueur").reinitialiser()
	await _rouvrir()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_trouver_le_lieu()
	_d().preparer(9)
	for i in 15:
		if _etape() == "roi":
			break
		_d().finir_etape(_etape())
	_verifier(_etape() == "roi", "à l'étape du roi (« %s »)" % _etape())
	await _secondes(2.0)
	_verifier(get_nodes_in_group("retient_le_monde").any(func(n: Node) -> bool: return n.en_cours()), "le monde attend")


func _faire_venir() -> void:
	var evenement: Dictionary = _horloge.memoire["evenements"]["vagues"]
	evenement["quand_s"] = float(_horloge.memoire["temps_s"]) + float(_horloge.reglages["evenements"]["vagues"]["signes_s"])
	_horloge._commencer_les_signes("vagues")
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.LA, 200.0)
	await _secondes(1.0)
	_verifier(_horloge.etat("vagues") == Horloge.LA and _horloge.en_cours() == "vagues", "la vague est là, au château")


func _face_au_roi() -> void:
	_placer(_lieu.to_global(Vector3(0.0, 0.1, -5.3)))
	var vers: Vector3 = _lieu.roi.global_position - _corps.global_position
	_corps.tourner(angle_difference(_corps.cap, atan2(vers.x, vers.z)))
	await _secondes(1.0)


func _touche_f() -> void:
	for presse: bool in [true, false]:
		var touche: InputEvent = InputMap.action_get_events("fouiller")[0].duplicate()
		touche.pressed = presse
		Input.parse_input_event(touche)
		await _secondes(0.05)


func _prendre(quand: String) -> void:
	await _touche_f()
	_verifier(Porteur.de(_corps).porte() == _lieu.couronne, "%s : F prend la couronne tout de suite" % quand)
	_verifier(_lieu.engage and _lieu.etape == "eveille", "%s : le roi s'éveille (« %s »)" % [quand, _lieu.etape])
	_verifier(_horloge.etat("vagues") == Horloge.LA, "la vague, elle, continue")


# L'étape finie, le vrai battement de l'horloge reprend ; poussée ensuite, la vague va jusqu'au bout.
func _tout_finit() -> void:
	Horloge.imposee = 1
	var temps := float(_horloge.memoire["temps_s"])
	await _secondes(3.0)
	_verifier(float(_horloge.memoire["temps_s"]) == temps, "tant que le roi se bat, l'horloge attend (%s)" % _horloge.pourquoi_arretee())
	_lieu.se_degager(Lieu.QUITTE)
	Porteur.de(_corps).poser()
	_d().finir_etape("roi")
	_placer(LOIN)
	await _secondes(4.0)
	_verifier(float(_horloge.memoire["temps_s"]) > temps, "l'étape finie : l'horloge repart (%s)" % _horloge.pourquoi_arretee())
	Horloge.imposee = -1
	var passe := 0.0
	while passe < 1500.0 and _horloge.etat("vagues") != Horloge.ATTENTE:
		_horloge.avancer(0.5)
		passe += 0.5
		if int(passe * 2.0) % 20 == 0:
			await _secondes(0.1)
	_verifier(_horloge.etat("vagues") == Horloge.ATTENTE and _horloge.dans("vagues") > 0.0, "la vague finit, après %.0f s ; la suivante dans %.0f s" % [passe, _horloge.dans("vagues")])
