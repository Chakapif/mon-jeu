extends SceneTree
## =============================================================================
## test_reveil.gd — Au réveil, trois équipements blancs devant le héros, un seul à prendre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_reveil.gd
## La partie passe par le vrai fichier : la carte est quittée, le Joueur remis à neuf, puis
## la carte rouverte. Ce qui reste à choisir est une note dans la partie, jamais deviné.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Reveil := preload("res://scripts/reveil.gd")
const CHEMIN := "user://test_reveil.json"
const DAGUE := "dague_rouillee"
const LUTHIEN := "pnj_villageoise"
const INTRODUCTION := "quete_premiers_os"
const VAGUES := "quete_vagues"
const CHOISIR := "Choisis ton équipement : un seul"
## Style, arme, tenue, premier sort, dans l'ordre où ils sont posés.
const STYLES := [
	["guerrier", "epee", "cuirasse", "coup_simple"],
	["elfe", "arc", "cape_elfe", "tir_puissant"],
	["mage", "baton", "robe_magicien", "boule_de_feu"],
]

var _echecs := 0
var _auto: Node
var _joueur: Node
var _corps: CharacterBody3D
var _offrandes: Node
var _reveil: Node
var _annonces := []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_reveil_manches.cfg"
	_joueur.sorts_nouveaux.connect(func(ids: Array) -> void: _annonces.append(ids))
	_nettoyer()
	root.size = Vector2i(1280, 720)
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	_auto.chemin = CHEMIN
	_auto.demarrer()
	await _ouvrir()

	await _devant_le_heros()
	await _les_trois_styles()
	await _un_seul_a_la_fois()
	await _rien_choisi()
	await _apres_le_choix()
	await _les_anciennes_parties()
	await _mort_sur_la_meme_carte()
	_les_autres_cartes()

	_auto.actif = false
	_nettoyer()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_reveil"):
			DirAccess.remove_absolute("user://" + fichier)


func _images(nombre := 12) -> void:
	for i in nombre:
		await physics_frame
		await process_frame


func _aller(scene: String) -> void:
	paused = false
	change_scene_to_file(scene)
	for i in 1800:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene and current_scene.is_node_ready():
			break


func _ouvrir() -> void:
	await _aller(Cartes.CARTES["jeanzantest"]["scene"])
	_corps = current_scene.get_node("Player")
	_offrandes = current_scene.get_node("Offrandes")
	_reveil = current_scene.get_node("Reveil")
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await _images()


# Fermer le jeu, puis le relancer. [param changer] reçoit la partie écrite, pour la vieillir.
func _quitter_et_revenir(changer := Callable()) -> void:
	_auto.conclure()
	await _aller(Cartes.ACCUEIL)
	_auto.fermer_carte()
	if changer.is_valid():
		var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
		changer.call(lu["partie"]["joueur"])
		var fichier := FileAccess.open(CHEMIN, FileAccess.WRITE)
		fichier.store_string(JSON.stringify(lu))
		fichier.close()
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	_auto.chemin = CHEMIN
	_auto.demarrer()
	await _ouvrir()


# Une partie écrite avant le réveil : elle n'a pas la note.
func _sans_la_note(joueur: Dictionary) -> void:
	joueur["assaut"].erase("reveil")


# Par le bouton de F1, comme le ferait la personne.
func _tout_remettre_a_zero() -> void:
	var panneau: Node = current_scene.get_node("Essais/PanneauF1")
	for i in 2:  # il demande confirmation
		panneau.tout_effacer()
	await _images()


func _touche_f() -> void:
	for appui in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = KEY_F
		touche.keycode = KEY_F
		touche.pressed = appui
		root.push_input(touche)
	await _images()


# Un clic droit bref, à [param a_cote] pixels à droite de là où [param point] se voit.
func _clic_droit(point: Vector3, a_cote := 0.0) -> void:
	for appui in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.position = root.get_camera_3d().unproject_position(point) + Vector2(a_cote, 0.0)
		clic.global_position = clic.position
		clic.pressed = appui
		root.push_input(clic)
	await _images()


func _poses() -> Array:
	return _offrandes._corps_marques()


func _se_placer(point: Vector3) -> void:
	_corps.global_position = point + Vector3.UP * 0.1
	_corps.velocity = Vector3.ZERO
	await _images()


func _prendre(rang: int) -> void:
	await _se_placer(_poses()[rang].global_position)
	_annonces.clear()
	await _touche_f()


func _porte(emplacement: String) -> String:
	return _joueur.personnage.equipement.obtenir(emplacement)


func _barre() -> Array:
	return _joueur.personnage.sorts.obtenir_barre()


# Portées ou dans le sac : l'arme et la tenue de chaque style.
func _nombre_de_tenues() -> int:
	return STYLES.reduce(func(total: int, style: Array) -> int:
		return total + int(_porte("torse") == style[2]) + _joueur.inventaire.compter(style[2]), 0)


func _attendent() -> int:
	var fiches: Array = _offrandes.posees()
	return fiches[0]["choix"].size() if fiches.size() == 1 else 0


func _suivi() -> String:
	return str(current_scene.get_node("SuiviQuetes").panneau.find_children("*", "Label", true, false).map(
		func(l: Label) -> String: return l.text))


# Le suivi envoie vers les équipements, pas encore vers Luthien.
func _a_choisir() -> bool:
	return CHOISIR in _suivi() and not "Va voir Luthien" in _suivi()


# --- Les cas ----------------------------------------------------------------------

func _devant_le_heros() -> void:
	print("\n-- Une partie neuve --")
	var depart: Vector3 = current_scene.get_node("SpawnPoint").global_position
	_verifier(_attendent() == 3 and Reveil.a_faire(_joueur) and _joueur.assaut.reveil == "a_faire", "partie neuve : trois équipements devant le héros")
	var noms: Array = _offrandes.posees()[0]["choix"].map(func(choix: Dictionary) -> String: return choix["nom"])
	_verifier(noms == ["Chevalier", "Elfe", "Magicien"], "un par style %s" % [noms])
	var regard: Vector3 = _corps.get_node("Knight").global_basis.z
	var loin := []
	var libres := 0
	for vue: Node3D in _poses():
		var ecart := Vector3(vue.global_position.x - depart.x, 0.0, vue.global_position.z - depart.z)
		loin.append(snappedf(ecart.length(), 0.01))
		var dessus := vue.global_position + Vector3.UP
		var espace := _corps.get_world_3d().direct_space_state
		var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(dessus, dessus + Vector3.DOWN * 3.0, Calques.DECOR, [_corps.get_rid()]))
		var mur := espace.intersect_ray(PhysicsRayQueryParameters3D.create(depart + Vector3.UP * 0.2, dessus, Calques.OBSTACLES, [_corps.get_rid()]))
		libres += int(ecart.dot(regard) > 0.0 and mur.is_empty() and not sol.is_empty() and absf(sol["position"].y - vue.global_position.y) < 0.05)
	_verifier(loin == [3.0, 3.0, 3.0] and libres == 3, "à 3 m, devant lui, posés sur le sol, sans rien au milieu %s, %d sur 3" % [loin, libres])
	var entre := range(2).map(func(i: int) -> float:
		return snappedf(_poses()[i].global_position.distance_to(_poses()[i + 1].global_position), 0.1))
	_verifier(entre == [2.2, 2.2], "2,2 m entre deux %s" % [entre])
	_verifier(_auto.au_sol.is_empty() and get_nodes_in_group("objets_jetes").is_empty(), "ce ne sont pas des objets jetés : rien dans la sauvegarde du sol")
	await _touche_f()
	_verifier(_attendent() == 3 and _porte("arme") == DAGUE, "trop loin, F ne prend rien")
	_verifier(_joueur.quetes.quete_du_donneur(LUTHIEN) == VAGUES, "Luthien propose tout de suite la vague 1")
	_verifier(_a_choisir(), "mais le suivi dit d'abord de choisir, un seul : %s" % _suivi())
	_verifier(_poses().all(func(vue: Node3D) -> bool: return vue.get_node("SigneButin/Invite").text.begins_with("F : choisir\n")), "« F : choisir », pas « ramasser », sur les trois")
	_reveil.reposer()
	_reveil.reposer()
	_verifier(_attendent() == 3 and _poses().size() == 3, "jamais posés deux fois")


func _les_trois_styles() -> void:
	print("\n-- Les trois styles --")
	for rang in STYLES.size():
		var style: Array = STYLES[rang]
		await _tout_remettre_a_zero()
		_verifier(_attendent() == 3 and _porte("arme") == DAGUE and _a_choisir(), "%s : « Tout remettre à zéro » les fait revenir, et le suivi le dit" % style[0])
		await _prendre(rang)
		_verifier(_porte("arme") == style[1] and _porte("torse") == style[2] and _porte("casque") == "" and _porte("bouclier") == "",
			"%s : %s et %s sur lui, rien sur la tête ni en main gauche" % [style[0], _porte("arme"), _porte("torse")])
		_verifier(_barre().count("") == 1 and _barre()[0] == style[3] and _barre()[5] == "" and not _joueur.inventaire.possede(DAGUE)
			and _joueur.inventaire.places_prises() == 0, "%s : cinq sorts, plus de dague %s" % [style[0], _barre()])
		_verifier(_offrandes.posees().is_empty() and _poses().is_empty() and _joueur.assaut.reveil == "fait" and _joueur.tenue_trouvee,
			"%s : les deux autres s'en vont" % style[0])
		_verifier("Va voir Luthien" in _suivi() and not CHOISIR in _suivi(), "%s : le suivi envoie alors vers Luthien" % style[0])
		_verifier(_annonces.is_empty(), "%s : pas cinq annonces à la suite %s" % [style[0], _annonces])


func _un_seul_a_la_fois() -> void:
	print("\n-- Entre deux choix, un corps à côté --")
	await _tout_remettre_a_zero()
	var milieu: Vector3 = (_poses()[0].global_position + _poses()[1].global_position) / 2.0
	var mort: Node3D = current_scene.get_node("Essais/PanneauF1").appeler("squelette_guerrier")
	mort.process_mode = Node.PROCESS_MODE_DISABLED
	await _images()
	mort.subir_degats(100000)
	mort.butin = {"id": "piece", "rarete": "commun", "quantite": 10}
	mort.global_position = milieu + Vector3(0.0, 0.0, -1.0)
	var pieces: int = _joueur.inventaire.pieces
	await _se_placer(milieu + Vector3(-0.3, 0.0, 0.0))
	var invites := _poses().filter(func(vue: Node3D) -> bool: return vue.get_node("SigneButin/Invite").visible)
	_verifier(invites.size() == 1 and invites[0] == _poses()[0], "un seul des deux dit « F » : celui que F prendra")
	await _touche_f()
	_verifier(_joueur.inventaire.pieces > pieces and _attendent() == 3, "F : le corps à côté d'abord, rien n'est choisi par erreur")
	await _touche_f()
	_verifier(_nombre_de_tenues() == 1 and _porte("torse") == "cuirasse", "F encore : un seul choix, jamais deux, et le plus proche")
	await _touche_f()
	_verifier(_nombre_de_tenues() == 1 and _offrandes.posees().is_empty(), "une troisième fois : plus rien à prendre")
	mort.queue_free()

	await _tout_remettre_a_zero()
	var robe: Vector3 = _poses()[2].global_position
	await _clic_droit(robe)
	_verifier(_attendent() == 3 and _porte("arme") == DAGUE, "un clic droit depuis le départ : trop loin, rien n'est pris")
	await _se_placer(robe + Vector3(0.0, 0.0, 1.5))
	await _clic_droit(robe, 200.0)
	_verifier(_attendent() == 3, "un clic droit à côté, pour tourner la vue : rien n'est pris")
	await _clic_droit(robe)
	_verifier(_porte("torse") == "robe_magicien" and _nombre_de_tenues() == 1, "un clic droit bref dessus en prend un aussi")


# Il quitte sans avoir choisi, déjà au niveau 2 et avec mieux en main. Son sac est plein.
func _rien_choisi() -> void:
	print("\n-- Rien choisi, la partie quittée --")
	await _tout_remettre_a_zero()
	for i in 2:
		_joueur.personnage.ajouter_experience(50)
	_joueur.assaut.prochaine = 2
	for cle: String in ["hache:rare", "ecu"]:
		_joueur.inventaire.ajouter(cle)
	_joueur.equiper("arme", "hache:rare")
	_joueur.equiper("bouclier", "ecu")
	while _joueur.inventaire.peut_recevoir("dague"):
		_joueur.inventaire.ajouter("dague")
	await _quitter_et_revenir()
	_verifier(_joueur.personnage.obtenir_niveau() >= 2 and _attendent() == 3, "niveau %d sans avoir choisi : les trois équipements attendent encore" % _joueur.personnage.obtenir_niveau())
	_verifier(_a_choisir(), "après la vague 1 aussi, le suivi l'y ramène")
	await _prendre(1)
	_verifier(_porte("arme") == "arc" and _porte("torse") == "cape_elfe" and _joueur.inventaire.possede("hache:rare") and _porte("bouclier") == "ecu"
		and not _joueur.inventaire.possede(DAGUE), "il choisit enfin, sac plein : l'arme qu'il portait va dans son sac, son écu reste, la dague s'en va")


func _apres_le_choix() -> void:
	print("\n-- Choisi, la partie quittée --")
	await _quitter_et_revenir()
	_verifier(not Reveil.a_faire(_joueur) and _offrandes.posees().is_empty() and _porte("torse") == "cape_elfe", "choisi : ils ne reviennent pas")
	_joueur.desequiper("torse")
	await _quitter_et_revenir()
	_verifier(_offrandes.posees().is_empty(), "même la tenue enlevée")


func _les_anciennes_parties() -> void:
	print("\n-- Une partie d'avant le réveil --")
	await _tout_remettre_a_zero()
	_joueur.quetes.enregistrer_quete(INTRODUCTION, 3).commencer()
	await _quitter_et_revenir(_sans_la_note)
	var a_faire_au_niveau_1: bool = Reveil.a_faire(_joueur) and _attendent() == 3
	_verifier(_joueur.quetes.quete_du_donneur(LUTHIEN) == VAGUES and _a_choisir(), "ancienne partie : Luthien n'est pas bloquée, et le suivi dit de choisir")
	_joueur.personnage.definir_niveau(5)
	await _quitter_et_revenir()
	_verifier(_attendent() == 3, "jugée une seule fois : montée au niveau 5, il peut encore choisir")
	await _quitter_et_revenir(_sans_la_note)
	var a_faire_au_niveau_5: bool = Reveil.a_faire(_joueur) or not _offrandes.posees().is_empty()
	_verifier(a_faire_au_niveau_1 and not a_faire_au_niveau_5 and _joueur.assaut.reveil == "fait", "partie d'avant : seulement si elle n'a pas commencé")
	_verifier("Va voir Luthien" in _suivi() and not CHOISIR in _suivi(), "déjà commencée : le suivi envoie vers Luthien, comme avant")
	for cas: Array in [["une tenue sur lui", func() -> void:
			_joueur.inventaire.ajouter("cuirasse")
			_joueur.equiper("torse", "cuirasse")],
			["une autre arme en main", func() -> void:
			_joueur.inventaire.ajouter("epee")
			_joueur.equiper("arme", "epee")],
			["la vague 1 repoussée", func() -> void: _joueur.assaut.prochaine = 2]]:
		await _tout_remettre_a_zero()
		cas[1].call()
		await _quitter_et_revenir(_sans_la_note)
		_verifier(not Reveil.a_faire(_joueur) and _offrandes.posees().is_empty(), "partie d'avant, %s : rien à choisir" % cas[0])
	await _quitter_et_revenir(func(joueur: Dictionary) -> void: joueur["assaut"]["reveil"] = "n'importe quoi")
	_verifier(_joueur.assaut.reveil == "fait", "un mot inconnu dans la partie : jugée comme une ancienne")


# Une carte qui ne se recharge pas après la mort.
func _mort_sur_la_meme_carte() -> void:
	print("\n-- La mort, sans recharger la carte --")
	await _tout_remettre_a_zero()
	await _prendre(2)
	_joueur.personnage.definir_niveau(5)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_joueur.personnage.definir_pv(0)
	var vagues := current_scene.get_node("Vagues")
	for i in 900:
		await physics_frame
		if vagues._ecran != null and vagues._ecran.est_ouvert():
			vagues._ecran._fermer()
			break
	for i in 900:
		await physics_frame
		if _joueur.personnage.est_vivant() and not _corps.get_node("RetourAuSpawn").en_cours():
			break
	await _images()
	_verifier(_joueur.personnage.obtenir_niveau() == 1 and _porte("arme") == DAGUE and _porte("torse") == "", "témoin : il a tout perdu")
	_verifier(_attendent() == 3 and Reveil.a_faire(_joueur) and _a_choisir(), "partie neuve sur la même carte : ils reviennent, et le suivi le dit")
	_joueur.inventaire.vider()
	await _prendre(0)
	_verifier(_porte("torse") == "cuirasse" and _nombre_de_tenues() == 1, "et il choisit de nouveau")
	_verifier(not current_scene.get_node("Vagues").recommencer() and _joueur.assaut.reveil == "a_faire", "une partie recommencée sans mourir aussi")
	await _images()
	_verifier(_attendent() == 3, "ils sont là")


func _les_autres_cartes() -> void:
	print("\n-- Le système éteint, comme dans les mines --")
	Catalogue.forcer_systeme("reveil_blanc", false)
	_joueur.reinitialiser()
	_joueur.donner_le_depart()
	Reveil.juger_une_ancienne_partie(_joueur)
	_verifier(_joueur.assaut.reveil == "" and not Reveil.a_faire(_joueur), "pas de note, rien à choisir")
	_verifier(_joueur.quetes.quete_du_donneur(LUTHIEN) == INTRODUCTION, "et la quête des trois squelettes y est toujours")
