extends SceneTree
## =============================================================================
## test_coffres_s_ouvrent.gd — Chaque sorte de coffre s'ouvre vraiment (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . --script res://scripts/test_coffres_s_ouvrent.gd
##
## Chêne, fer, ferrures (tours) et coffre personnel : au clic droit et par F, le couvercle se
## lève et le héros fait le geste. Sac plein, il reste levé et rien n'est perdu. Vidé, il reste
## levé, encore après avoir rouvert la partie, puis retombe quand il est plein. Ailleurs, les
## anciens coffres ne bougent pas.

const Cartes := preload("res://scripts/cartes.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const FICHIER := "user://test_coffres_s_ouvrent.json"

var _echecs := 0
var _joueur: CharacterBody3D
var _butin: Node
var _donnees: Node
var _sauvegarde: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _ouvrir_la_carte(carte: String) -> void:
	print("\n-- Carte : %s --" % carte)
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.scene_file_path == chemin and current_scene.is_node_ready():
			break
	await _images(5)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = current_scene.get_node("Player")
	_butin = current_scene.get_node("ButinJoueur")


# Un coffre de chaque modèle : « chêne », « fer », « ferrures ».
func _un_de_chaque() -> Dictionary:
	var trouves := {}
	for coffre: Node3D in get_nodes_in_group("coffres"):
		trouves[ObjetsRealistes.coffre_de(coffre.sorte if coffre.sorte != "" else String(coffre.name))] = coffre
	return trouves


func _devant(coffre: Node3D) -> void:
	_joueur.global_position = coffre.to_global(Vector3(0, 0.1, 1.6))
	_joueur.velocity = Vector3.ZERO
	await _images(40)  # le geste d'avant est fini


func _angle(coffre: Node3D) -> float:
	return coffre._couvercle.rotation_degrees.x


# Aussi grand ouvert que le mur de derrière le permet ; en plein champ, tout à fait.
func _leve(coffre: Node3D) -> bool:
	return absf(_angle(coffre) - coffre.angle_libre(coffre, coffre._couvercle)) < 0.5 and _angle(coffre) < -54.0 \
		and (coffre.name != "CoffrePlaine" or _angle(coffre) < -104.0)


func _touche_f() -> InputEventKey:
	var touche := InputEventKey.new()
	touche.physical_keycode = KEY_F
	touche.pressed = true
	return touche


func _clic_droit(coffre: Node3D) -> void:
	var camera := root.get_camera_3d()
	camera.global_position = coffre.to_global(Vector3(0.0, 2.0, 4.0))
	camera.look_at(coffre.global_position)
	_butin._sur_clic(camera.unproject_position(coffre.global_position + Vector3(0.0, 0.4, 0.0)))


func _fait_le_geste() -> bool:
	return _joueur.get_node("ArbreAnimation")._geste.animation == &"vie/Interact"


func _oublier_le_geste() -> void:
	_joueur.get_node("ArbreAnimation")._geste.animation = &"vie/Hit_A"


func _tester_un_coffre(modele: String, coffre: Node3D, par_f: bool) -> void:
	print("\n-- %s (%s), %s --" % [modele, coffre.name, "touche F" if par_f else "clic droit"])
	_donnees.reinitialiser()
	coffre.remplir()
	await _devant(coffre)
	var ferme := _angle(coffre)
	_verifier(not coffre.est_ouvert() and ferme > -40.0, "fermé, à %.0f degrés" % ferme)
	# Sac plein : il s'ouvre, et garde son butin.
	# Sans hasard, la hache prend la place du premier objet, et ce qu'il note une fois pris.
	var note: Dictionary = {GainsFixes.GAIN: coffre.butin[GainsFixes.GAIN]} if coffre.butin.has(GainsFixes.GAIN) else {}
	coffre.butin = {"id": "hache", "rarete": "legendaire", "quantite": 1}.merged(note)
	var bourrage := []
	for objet: String in Catalogue._objets:
		while _donnees.inventaire.peut_recevoir(objet, 1) and bourrage.size() < 4000:
			_donnees.inventaire.ajouter(objet, 1)
			bourrage.append(objet)
	_oublier_le_geste()
	_butin.fouiller(coffre)
	_verifier(_fait_le_geste(), "le héros fait le geste")
	await _images(30)
	_verifier(coffre.est_ouvert() and _leve(coffre) and coffre.butin.get("id", "") == "hache"
		and _haches() == 0, "sac plein : ouvert (%.0f degrés), et rien n'est perdu" % _angle(coffre))
	for objet: String in bourrage:
		_donnees.inventaire.retirer(objet, 1)
	await _devant(coffre)
	if par_f:
		_butin._unhandled_input(_touche_f())
	else:
		_clic_droit(coffre)
	await _images(30)
	_verifier(_haches() == 1 and coffre.butin.is_empty(), "la hache est dans le sac, une fois")
	_verifier(coffre.est_ouvert() and _leve(coffre), "vidé, il reste ouvert, à %.0f degrés" % _angle(coffre))
	# Sans hasard (carte d'essai), c'est le héros qui sait l'avoir ouvert : il ne se remplit plus.
	var sans_hasard := GainsFixes.actif()
	_verifier(_sauvegarde.coffres.has(str(coffre.get_path())) or (sans_hasard and GainsFixes.deja(_donnees, coffre.source())),
		"la partie le sait vide")
	coffre.remplir()
	await _images(30)
	if sans_hasard:
		_verifier(coffre.est_ouvert() and _leve(coffre) and coffre.butin.is_empty(), "sans hasard, ouvert par ce héros : il reste ouvert et vide")
	else:
		_verifier(not coffre.est_ouvert() and absf(_angle(coffre) - ferme) < 0.5 and not coffre.butin.is_empty()
			and not _sauvegarde.coffres.has(str(coffre.get_path())), "plein à nouveau, il est refermé")
	# Du premier coup : fermé, plein, un seul geste.
	coffre.butin = {"id": "lingot_or", "rarete": "commun", "quantite": 100}
	var avant: int = _donnees.inventaire.pieces
	await _devant(coffre)
	if par_f:
		_butin._unhandled_input(_touche_f())
	else:
		_clic_droit(coffre)
	await _images(30)
	_verifier(_donnees.inventaire.pieces == avant + 100 and coffre.est_ouvert() and _leve(coffre), "d'un seul geste : ouvert et vidé")


# Le sien s'arrête un peu avant le mur, où des rondins dépassent (coffre_personnel.gd).
func _grand_ouvert(coffre: Node3D) -> bool:
	return absf(_angle(coffre) - coffre.Coffre.angle_libre(coffre, coffre._couvercle, coffre.MARGE_DU_MUR)) < 0.5 \
		and _angle(coffre) < -90.0


func _tester_le_coffre_personnel() -> void:
	print("\n-- Coffre personnel --")
	var coffre: Node3D = current_scene.get_node("Essais/CoffrePersonnel")
	for par_f: bool in [false, true]:
		await _devant(coffre)
		var ferme := _angle(coffre)
		_oublier_le_geste()
		if par_f:
			coffre._shortcut_input(_touche_f())
		else:
			coffre.clic_droit()
		_verifier(_fait_le_geste(), "%s : le héros fait le geste" % ("F" if par_f else "clic droit"))
		await _images(30)
		_verifier(coffre.fenetre.est_ouverte() and _grand_ouvert(coffre), "ouvert avec sa fenêtre (%.0f degrés)" % _angle(coffre))
		coffre.fenetre.fermer()
		await _images(30)
		_verifier(absf(_angle(coffre) - ferme) < 0.5, "refermé avec elle (%.0f degrés)" % _angle(coffre))
	# Rouvert aussitôt fermé : un seul mouvement à la fois.
	coffre.fenetre.ouvrir()
	coffre.fenetre.fermer()
	coffre.fenetre.ouvrir()
	await _images(30)
	_verifier(_grand_ouvert(coffre), "fermé et rouvert d'affilée : ouvert")
	coffre.fenetre.fermer()


# Écrite, relue, la carte rouverte : le coffre vidé est ouvert et vide, les autres fermés et pleins.
func _tester_la_partie_rouverte() -> void:
	print("\n-- La partie rouverte --")
	if GainsFixes.actif():
		await _tester_la_partie_rouverte_sans_hasard()
		return
	var coffres := _un_de_chaque()
	for coffre: Node3D in coffres.values():
		if coffre.butin.is_empty():
			coffre.remplir()
	var vide: Node3D = coffres["coffre_fer"]
	var chemin := str(vide.get_path())
	await _devant(vide)
	vide.butin = {"id": "lingot_or", "rarete": "commun", "quantite": 100}
	_butin.fouiller(vide)
	_sauvegarde.chemin = FICHIER
	_verifier(_sauvegarde.sauvegarder(Vector3.ZERO, _donnees), "partie écrite")
	_sauvegarde.coffres = {}
	_verifier(_sauvegarde.charger(_donnees)["reussite"] and _sauvegarde.coffres.keys() == [chemin], "relue : %s" % [_sauvegarde.coffres])
	change_scene_to_file(Cartes.ACCUEIL)  # il oublie la partie, qui se relit en ouvrant la carte
	await _images(10)
	_verifier(_sauvegarde.coffres.is_empty(), "revenu à l'accueil : rien n'en reste en mémoire")
	_sauvegarde.charger(_donnees)
	_sauvegarde.coffres[chemin] = 4.0  # sans attendre 30 s
	await _ouvrir_la_carte("essai")
	vide = root.get_node(chemin)
	var pleins := get_nodes_in_group("coffres").filter(func(c: Node) -> bool: return c != vide)
	_verifier(pleins.all(func(c: Node) -> bool: return not c.est_ouvert() and not c.butin.is_empty()), "les %d autres sont fermés et pleins" % pleins.size())
	if vide.butin.is_empty():
		_verifier(vide.est_ouvert() and _leve(vide), "le coffre vidé est ouvert, et vide")
		_butin.fouiller(vide)
	else:
		_verifier(false, "le coffre vidé est déjà plein")
	await _images(300)
	_verifier(not vide.est_ouvert() and not vide.butin.is_empty() and _sauvegarde.coffres.is_empty(), "son temps passé, il se referme, plein")
	for lu: Variant in [["pas", "un", "dictionnaire"], {"a": "b"}, {"a": -3.0}]:
		var abimes := []
		_verifier(_sauvegarde._lire_coffres(lu, abimes).is_empty() and abimes == ["coffres"], "illisible, écarté et noté : %s" % [lu])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FICHIER))


# Sans hasard : le coffre vidé par ce héros, la partie écrite puis rouverte, reste ouvert et vide ;
# les autres sont fermés et pleins.
func _tester_la_partie_rouverte_sans_hasard() -> void:
	_donnees.reinitialiser()
	var coffres := _un_de_chaque()
	for coffre: Node3D in get_nodes_in_group("coffres"):
		coffre.remplir()
	var vide: Node3D = coffres["coffre_fer"]
	var chemin := str(vide.get_path())
	await _devant(vide)
	for i in 10:
		if vide.butin.is_empty():
			break
		_butin.fouiller(vide)
		await _images(2)
	var source: String = vide.source()  # le coffre disparaît avec la carte
	_verifier(vide.butin.is_empty() and GainsFixes.deja(_donnees, source), "sans hasard : vidé par ce héros")
	_sauvegarde.chemin = FICHIER
	_verifier(_sauvegarde.sauvegarder(Vector3.ZERO, _donnees), "partie écrite")
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	_donnees.reinitialiser()
	_verifier(_sauvegarde.charger(_donnees)["reussite"] and GainsFixes.deja(_donnees, source), "relue : le héros sait l'avoir ouvert")
	await _ouvrir_la_carte("essai")
	vide = root.get_node(chemin)
	var pleins := get_nodes_in_group("coffres").filter(func(c: Node) -> bool: return c != vide)
	_verifier(pleins.all(func(c: Node) -> bool: return not c.est_ouvert() and not c.butin.is_empty()), "les %d autres sont fermés et pleins" % pleins.size())
	_verifier(vide.butin.is_empty() and vide.est_ouvert() and _leve(vide), "le coffre vidé est ouvert, et vide, pour de bon")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FICHIER))
	_donnees.reinitialiser()


func _tester_ailleurs(carte: String) -> void:
	_sauvegarde.coffres = {}
	for coffre: Node3D in get_nodes_in_group("coffres"):
		await _devant(coffre)
		coffre.butin = {"id": "lingot_or", "rarete": "commun", "quantite": 100}
		_oublier_le_geste()
		_butin.fouiller(coffre)
		await _images(5)
		_verifier(coffre.butin.is_empty() and coffre._couvercle == null and not _fait_le_geste() and _sauvegarde.coffres.is_empty(),
			"%s : %s se vide comme avant, rien ne bouge" % [carte, coffre.name])


func _lancer() -> void:
	_donnees = root.get_node("Joueur")
	_sauvegarde = root.get_node("Sauvegarde")
	_sauvegarde.actif = false
	await _ouvrir_la_carte("essai")
	var coffres := _un_de_chaque()
	_verifier(coffres.size() == 3 and get_nodes_in_group("coffres").all(func(c: Node) -> bool: return c._couvercle != null),
		"trois sortes, et %d coffres à couvercle : %s" % [get_nodes_in_group("coffres").size(), coffres.keys()])
	for modele: String in coffres:
		await _tester_un_coffre(modele, coffres[modele], modele == "coffre_chene")
	await _tester_le_coffre_personnel()
	await _tester_la_partie_rouverte()
	await _ouvrir_la_carte("jeanzantest")
	await _tester_ailleurs("jeanzantest")
	CarteHeritiere.preparer()
	await _ouvrir_la_carte("essai")
	await _tester_ailleurs("carte qui hérite de l'essai")
	CarteHeritiere.ranger()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Prise dans un coffre, elle reçoit une tendance : sa clé s'allonge.
func _haches() -> int:
	var nombre := 0
	var sac: Dictionary = _donnees.inventaire.vers_dictionnaire()
	for cle: String in sac:
		nombre += int(sac[cle]) if cle.begins_with("hache:legendaire") else 0
	return nombre
