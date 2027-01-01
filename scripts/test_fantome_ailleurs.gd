extends "res://scripts/test_ton_fantome.gd"
## =============================================================================
## test_fantome_ailleurs.gd — Mort dans un autre monde ou dans un lieu vivant, le héros
## retrouve son fantôme, le bat et reprend un objet
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_fantome_ailleurs.gd
## Tous les mondes de mondes.json et tous les lieux vivants de la carte y passent : un de
## plus est essayé sans rien changer ici.

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const DEPART := Vector3(63, 1, 35)  # au pied des remparts, loin des squelettes

var _dit := ""   # ce que le jeu dit de sa place


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_moi = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_fantome.cfg"
	_nettoyer()
	_ouvrir_le_journal()
	_auto._automatique = true
	_auto._autre_chemin = FICHIER
	_regle_du_fantome()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre_la_carte()
	for monde: String in PassageMonde.mondes():
		if not monde.begins_with("_"):
			await _mourir_dans_un_monde(monde)
	var lieux := get_nodes_in_group(LieuVivant.GROUPE).map(func(l: Node) -> String: return l.id)
	_verifier(not lieux.is_empty(), "des lieux vivants à essayer : %s" % [lieux])
	for lieu: String in lieux:
		await _mourir_dans_un_lieu(lieu)
	_fermer_le_journal()
	_nettoyer()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _mourir_dans_un_monde(monde: String) -> void:
	print("-- Mourir dans « %s » --" % monde)
	_preparer_le_heros(DEPART)
	await _pas(60)
	var parti_de := _corps.global_position
	var passage := PassageMonde.de(_corps)
	_verifier(passage.partir(_corps, monde), "il part")
	for i in 900:
		await physics_frame
		if passage.ailleurs() and not passage._en_route:
			break
	await _pas(30)
	_verifier(passage.nom == monde and _corps.global_position.distance_to(parti_de) > 500.0, "il est dans l'autre monde, loin de la carte")
	await _mourir()
	_verifier(_figures().size() == 1 and _figures()[0].fantome["monde"] == monde, "un fantôme, qui sait d'où il vient")
	await _retrouver(parti_de, "là d'où il était parti")
	_verifier("d'où tu étais parti" in _dit, "et le jeu le dit : « %s »" % _dit)
	await _reprendre()


func _mourir_dans_un_lieu(id: String) -> void:
	print("-- Mourir au lieu « %s » --" % id)
	var lieu := LieuVivant.trouver(self, id)
	lieu.amener_le_heros()  # chaque lieu sait où l'on arrive : celui des feux couvre toute la carte
	_preparer_le_heros(_corps.global_position)
	await _pas(60)
	var tombe := _corps.global_position
	await _mourir()
	await _retrouver(tombe, "là où il est tombé")
	_verifier("où tu es tombé" in _dit, "et le jeu le dit : « %s »" % _dit)
	await _reprendre()


func _preparer_le_heros(ou: Vector3) -> void:
	_moi.inventaire.retirer(PORTE["arme"], _moi.inventaire.compter(PORTE["arme"]))
	_habiller()
	_corps.global_position = ou
	_corps.velocity = Vector3.ZERO


func _mourir() -> void:
	_moi.personnage.repit = false
	_moi.personnage.definir_pv(0)
	await _pas(5)
	_verifier(_auto.tout_perdu() and not _auto.actif, "la partie est perdue, comme partout")
	await _attendre_la_carte()


func _retrouver(attendu: Vector3, ou: String) -> void:
	if _figures().is_empty():
		_verifier(false, "aucun fantôme sur la carte")
		return
	var figure: Node3D = _figures()[0]
	_dit = Registre.ou_il_attend(figure.fantome)
	_verifier(figure.global_position.distance_to(attendu) < 3.0, "il attend %s, à %.1f m" % [ou, figure.global_position.distance_to(attendu)])
	var depart: Vector3 = current_scene.get_node("SpawnPoint").global_position
	_verifier(_fantomes._navigation.mene_a(depart, figure.global_position), "un chemin y mène depuis le départ")


# Le défier, l'abattre, choisir l'épée : la règle du fantôme rend un seul objet.
func _reprendre() -> void:
	if _figures().is_empty():
		return
	var figure: Node3D = _figures()[0]
	_corps.global_position = figure.global_position + Vector3(0, 0.3, 2)
	await _pas(5)
	_verifier(figure.clic_droit(), "un clic droit le défie")
	await _pas(5)
	_moi.personnage.restaurer_tout()
	Explosion.blesser(_lui(), 10000000)
	await _pas(240)
	figure = _figures()[0]
	_corps.global_position = figure.global_position + Vector3(0, 0.3, 2)
	await _pas(5)
	figure.clic_droit()
	await _pas(2)
	var boutons: Array = _fantomes.fenetre.liste.boutons
	_verifier(boutons.size() == PORTE.size(), "tout ce qu'il portait est au choix : %d objets" % boutons.size())
	for bouton: Button in boutons:
		if bouton.get_meta("cle") == PORTE["arme"]:
			bouton.button_pressed = true
	_fantomes.fenetre.bouton_prendre.pressed.emit()
	await _pas(200)
	_verifier(_moi.inventaire.compter(PORTE["arme"]) == 1 and _figures().is_empty(), "son épée est reprise, le fantôme est parti")


# Le fantôme ne se montre que là où la mort fait tout perdre : la carte d'essai n'a plus cette règle, elle est
# allumée ici pour lui, avant que la carte s'ouvre.
func _regle_du_fantome() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("ton_fantome", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
