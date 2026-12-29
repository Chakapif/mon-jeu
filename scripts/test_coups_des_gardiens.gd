extends SceneTree
## =============================================================================
## test_coups_des_gardiens.gd — Ce que retire le coup d'un gardien des îles
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coups_des_gardiens.gd
## Carte d'essai : un vrai coup retire un quart de la vie au plus au héros pour lequel
## les gardiens sont réglés, la moitié au plus sans armure. Rien d'autre ne change dans
## le combat, ni rien sur les autres cartes.

const Cartes := preload("res://scripts/cartes.gd")
const Realistes := preload("res://scripts/gardiens_realistes.gd")
const Regle := preload("res://scripts/regle_degats.gd")
const Butin := preload("res://scripts/butin.gd")
const Vagues := preload("res://scripts/vagues.gd")
const COMMUNS := "res://scripts/bdd/data/gardiens_iles.json"
const MAX := 0.25
const MAX_SANS_ARMURE := 0.5
const NIVEAUX := [1, 30, 60]
const PLAFOND := 0.5
const VAGUES := [10, 20, 40, 100, 1000]

var _echecs := 0
var _iles: Node3D
var _gardiens: Node3D
var _joueur: CharacterBody3D
var _perso: Personnage


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_perso = root.get_node("Joueur").personnage
	var communs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COMMUNS))["monstres"]
	print("\n-- Les autres cartes --")
	for carte: String in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		_verifier(Realistes.parts_des_coups().is_empty(), "%s : rien ne change" % carte)
	await _installer_les_iles()
	var de_jeanzantest: Dictionary = Styles.reglages()["gardiens_degats_part"]
	_verifier(de_jeanzantest.keys().all(func(id: String) -> bool:
		return _gardiens.reglages["monstres"][id]["degats_part"] == de_jeanzantest[id]), "jeanzantest garde ses propres parts")

	print("\n-- Carte d'essai --")
	await _ouvrir("essai")
	await _installer_les_iles()
	var regles: Dictionary = _gardiens.reglages["monstres"]
	_verifier(Realistes.parts_des_coups().keys().all(func(id: String) -> bool: return regles.has(id))
		and Realistes.parts_des_coups().size() == communs.size(), "les %d gardiens ont leur part" % communs.size())
	for id: String in communs:
		var pareil := true
		for cle: String in ["attaque", "annonce_s", "repos_s", "rayon_m", "portee_m"]:
			pareil = pareil and regles[id][cle] == communs[id][cle]
		_verifier(pareil, "%s : même attaque, même rythme" % id)
		for niveau: int in NIVEAUX:
			_perso.perdre_les_niveaux()
			_perso.gagner_niveaux(niveau - 1)
			var rarete := Regle.rarete_de_reference(id, "gardien")
			_tout_equiper(rarete, niveau)
			var equipe := await _un_coup(id)
			_tout_equiper("", niveau)
			var nu := await _un_coup(id)
			_verifier(equipe > 0.0 and equipe <= MAX + 0.002, "%s, niveau %d : son coup retire %.1f %% de la vie, en %s" % [
				id, niveau, equipe * 100.0, rarete])
			_verifier(nu > equipe and nu <= MAX_SANS_ARMURE, "sans armure : %.1f %%" % (nu * 100.0))
	await _aux_vagues_elevees(regles.keys()[0])

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Les gardiens frappent plus fort de vague en vague : jamais plus de la moitié de la vie.
func _aux_vagues_elevees(id: String) -> void:
	print("\n-- Aux vagues élevées --")
	var avant := {}
	for vague: int in VAGUES:
		_gardiens.force = Vagues.renfort("degats_par_vague", vague, 10)
		for rarete: String in ["", "peu_commun", "rare", "legendaire"]:
			_tout_equiper(rarete, 60)
			var part := await _un_coup(id)
			_verifier(part >= avant.get(rarete, 0.0) - 0.002 and part > 0.0 and part <= PLAFOND + 0.002,
				"vague %d (force %.2f), équipement « %s » : %.1f %% de la vie" % [vague, _gardiens.force, rarete, part * 100.0])
			avant[rarete] = part
	_verifier(avant[""] > PLAFOND - 0.01, "sans armure, le plafond est bien atteint")
	_gardiens.force = 1.0


# La part de la vie que retire une vraie attaque, annoncée puis reçue sans bouger.
func _un_coup(id: String) -> float:
	_perso.invulnerable = true
	var monstre := await _faire_venir(id)
	if monstre == null or monstre.id_pnj != id:
		return -1.0
	monstre._attente = 99.0
	_joueur.global_position = monstre.global_position + Vector3(0, 0.1, 2.5)
	_joueur.velocity = Vector3.ZERO
	await _images(5)
	if not monstre.attaquer():
		return -1.0
	monstre._attente = 99.0
	var ou: Vector3 = monstre.zones[0]["centre"]
	_joueur.global_position = Vector3(ou.x, monstre.centre_ile.y + 0.1, ou.z)
	_perso.restaurer_tout()
	_perso.invulnerable = false
	var avant := _perso.obtenir_pv()
	while not monstre.zones.is_empty():
		_joueur.global_position = Vector3(ou.x, monstre.centre_ile.y + 0.1, ou.z)
		_joueur.velocity = Vector3.ZERO
		_perso.restaurer_tout()
		await physics_frame
	var perdus := avant - _perso.obtenir_pv()
	_perso.invulnerable = true
	return perdus / float(_perso.pv_max_sans_equipement())


func _tout_equiper(rarete: String, niveau: int) -> void:
	for emplacement in Catalogue.lister_emplacements():
		if rarete == "":
			_perso.equipement.retirer_objet(emplacement["id"])
			continue
		var mieux := {}
		for objet in Catalogue.filtrer_objets(func(o) -> bool: return o["emplacement"] == emplacement["accepte"]):
			if mieux.is_empty() or objet["armure"] + objet["pv_max"] > mieux["armure"] + mieux["pv_max"]:
				mieux = objet
		if emplacement["id"] == "arme":
			mieux = Catalogue.obtenir_objet("arc")
		_perso.equipement.equiper_objet(emplacement["id"], Butin.cle(mieux["id"], rarete, niveau))


func _faire_venir(id: String) -> Node3D:
	_gardiens.reinitialiser()
	await _images(5)
	var garde: Dictionary = _gardiens.reglages["monstres"]
	_gardiens.reglages["monstres"] = {id: garde[id]}
	_gardiens.dernier = ""
	_joueur.global_position = _iles.to_global(_iles.centre(3)) + Vector3(0.0, 0.2, float(_iles.positions[3].w) * 0.5)
	_joueur.velocity = Vector3.ZERO
	for i in 600:
		await physics_frame
		if _gardiens.gardien != null and _gardiens.gardien.actif:
			break
	_gardiens.reglages["monstres"] = garde
	return _gardiens.gardien


# Des îles à elles, sans le reste des combats.
func _installer_les_iles() -> void:
	for nom in ["EvenementManche", "Essais/EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis", "BulleEnnemis"]:
		var noeud := current_scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_joueur = current_scene.get_node("Player")
	_iles = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	_iles.au_chargement = true
	current_scene.add_child(_iles)
	while not _iles.presentes:
		await physics_frame
	await _images(10)
	_gardiens = _iles.get_node("Gardiens")


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	await _images(10)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
