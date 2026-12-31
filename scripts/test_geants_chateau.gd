extends "res://scripts/test_vagues_chateau.gd"
## =============================================================================
## test_geants_chateau.gd — Un géant avec les vagues du château (Jeanzantest)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_geants_chateau.gd
## D'abord Jeanzantest telle quelle : rien ne doit s'y allumer tout seul. Puis avec les
## lignes à ajouter pour l'y mettre (README_donnees.md), dans une copie des données.

const Styles_ := preload("res://scripts/styles.gd")
const PlaceDeCombat_ := preload("res://scripts/place_de_combat.gd")
const Projectile_ := preload("res://scripts/projectile.gd")
const DONNEES := "res://scripts/bdd/data/"
const ELEPHANT := "elephant_guerre"
const INFERNAL := "infernal"
const TROIS := ["geants_vague", "elephants_guerre", "meteorites"]
const LIGNES := {
	"systemes": {"geants_vague": true, "elephants_guerre": true, "meteorites": true, "murs_cassables": true},
	"geants_vague": {"sauf_vagues": [7]},
	"elephants_guerre": {"postes": []},
	"meteorites": {"toutes_les_s": 0},
	"pnjs": [
		{"id": ELEPHANT, "niveaux_donnes": 0, "experience_donnee": 200, "points_de_vie": 1200},
		{"id": INFERNAL, "niveaux_donnes": 0, "experience_donnee": 200, "points_de_vie": 800},
	],
}
const PASSE_A_M := 9.0  # plus près que la portée des tireurs de Jeanzantest : 12 m
const FORCE := {"vie": 1.0, "vie_par_niveau": 0.1, "vie_au_plus": 1.0, "vie_au_plus_par_niveau": 0.1,
	"degats": 1.0, "degats_par_niveau": 0.0}

var _geants: Node
var _copie := "user://test_geants_chateau_%d/" % OS.get_process_id()


func _lancer() -> void:
	print("=== Les géants et le château ===")
	await _ouvrir_la_carte()
	_telle_quelle()
	_ajouter_les_lignes()
	change_scene_to_file(Cartes.CARTES["jeu"]["scene"])
	for i in 60:
		await process_frame
	await _ouvrir_la_carte()
	_avec_les_lignes()
	await _un_elephant(3)
	await _tetu()
	await _sa_mort(3)
	for numero in [4, 5]:  # le sud, puis l'ouest ou le nord
		await _un_elephant(numero)
		await _sa_mort(numero)
	await _un_infernal(6)
	await _arrets()
	Catalogue.dossier = ""
	Catalogue.recharger()
	_effacer(_copie)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _telle_quelle() -> void:
	print("-- Sans rien ajouter --")
	_verifier(TROIS.all(func(s: String) -> bool: return not Catalogue.systeme_actif(s) and not Catalogue.lister_systemes().has(s))
		and not Catalogue.systeme_actif("vagues_solides"), "permis, mais éteints")
	_verifier(_vagues.get_node_or_null("GeantsVague") == null and get_first_node_in_group("meteorites") == null and _aucun_geant(),
		"ni géant, ni météorite")


func _ajouter_les_lignes() -> void:
	_copier("")
	for table: String in LIGNES:
		var chemin := _copie + "jeanzantest/%s.json" % table
		var siennes: Variant = LIGNES[table]
		if FileAccess.file_exists(chemin):
			siennes = JSON.parse_string(FileAccess.get_file_as_string(chemin))
			if siennes is Array:
				siennes.append_array(LIGNES[table])
			else:
				siennes.merge(LIGNES[table], true)
		var fichier := FileAccess.open(chemin, FileAccess.WRITE)
		fichier.store_string(JSON.stringify(siennes))
		fichier.close()
	for famille in ["elephant", INFERNAL]:
		Styles_.reglages()["ennemis"][famille] = FORCE
	Catalogue.dossier = _copie
	Catalogue.recharger()


func _avec_les_lignes() -> void:
	print("-- Avec les lignes ajoutées --")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	_verifier(TROIS.all(func(s: String) -> bool: return Catalogue.systeme_actif(s)), "les trois systèmes sont allumés")
	_verifier(not Catalogue.systeme_actif("murs_cassables"), "pas les murs qui se cassent : ils restent à la carte d'essai")
	_verifier(_aucun_geant() and not get_first_node_in_group("meteorites").is_physics_processing(),
		"ni éléphant posé d'avance, ni météorite de temps en temps")
	_geants = _vagues.get_node("GeantsVague")
	_verifier(range(300).all(func(_i: int) -> bool: return _geants.tirer(2).is_empty() and _geants.tirer(7).is_empty()),
		"jamais aux vagues 2 et 7")
	_verifier(range(300).any(func(_i: int) -> bool: return not _geants.tirer(3).is_empty()), "possible dès la vague 3")


# --- L'éléphant ---------------------------------------------------------------------

func _un_elephant(numero: int) -> void:
	print("-- Vague %d, un éléphant --" % numero)
	var elephant := await _vague_avec("elephant", ELEPHANT, numero)
	if elephant == null:
		return
	_verifier(not elephant in _vagues.ennemis_vivants() and _suivi_compte_les_petits(), "à côté : tous les petits sont là, et le suivi ne compte qu'eux")
	print("  départ %s, %.0f m à marcher, vie %d, héros niveau %d" % [elephant.global_position.round(), elephant.marche.restant(),
		elephant.pv_max, _joueur.personnage.obtenir_niveau()])
	var secondes := 0.0
	var sauts := 0
	var avant := elephant.global_position
	while secondes < 120.0 and not elephant.marche.arrive():
		await _secondes(0.25)
		secondes += 0.25
		_tuer_les_petits()
		if elephant.global_position.distance_to(avant) > 4.0:
			sauts += 1
			print("  saut de %s à %s" % [avant.round(), elephant.global_position.round()])
		avant = elephant.global_position
	_verifier(elephant.marche.arrive() and sauts == 0, "il marche jusque devant la porte en %.0f s, sans rester coincé (%d saut) %s" % [
		secondes, sauts, elephant.global_position.round()])
	for i in 400:
		if _vagues.restants() == 0:
			break
		_tuer_les_petits()
		await _secondes(0.25)
	var vie: float = _joueur.assaut.vie
	await _secondes(6.0)
	_verifier(_vagues.en_cours() and elephant.est_vivant(), "les petits morts, la vague l'attend")
	_verifier(elephant.marche.arrive() and _vagues.dedans() == 0 and _joueur.assaut.vie == vie, "il reste dehors : le château ne perd rien")


func _tetu() -> void:
	print("-- Têtu --")
	var elephant := _le_geant()
	if elephant == null:
		return
	_poser(_a_decouvert(elephant))
	var tirs := [0]
	var noter := func(noeud: Node) -> void:
		if noeud.is_in_group("projectiles_ennemis"):
			tirs[0] += 1
	node_added.connect(noter)
	await _secondes(6.0)
	node_added.disconnect(noter)
	_verifier(elephant.etat == elephant.Etat.MARCHE, "le héros passe à %.0f m, il ne s'en occupe pas" % PASSE_A_M)
	_verifier(tirs[0] > 0, "mais ses archers tirent (%d fois en 6 s)" % tirs[0])
	var charges := [0]
	var compter := func(_resultat: String, _contre: Node) -> void: charges[0] += 1
	elephant.charge_finie.connect(compter)
	for i in 12:
		elephant.subir_degats(1)
		await _secondes(1.0)
	elephant.charge_finie.disconnect(compter)
	_verifier(charges[0] > 0, "frappé, il charge le héros (%d fois en 12 s)" % charges[0])
	_poser(LOIN)
	await _secondes(30.0)
	_verifier(elephant.marche.arrive(), "le héros parti, il retourne devant la porte")


# À PASSE_A_M de lui, là où ses archers voient le héros : un arbre ou un mur les
# arrêterait, comme tous les tireurs.
func _a_decouvert(elephant: Node3D) -> Vector3:
	var archers: Array = elephant.equipage.filter(func(a: Variant) -> bool: return is_instance_valid(a) and a.est_vivant())
	var espace := elephant.get_world_3d().direct_space_state
	for i in 16:
		var ici := elephant.global_position + Vector3.LEFT.rotated(Vector3.UP, TAU * i / 16.0) * PASSE_A_M
		var sol: Variant = PlaceDeCombat_.terrain(elephant, ici + Vector3.UP * 2.0)
		if sol == null:
			continue
		ici.y = sol
		if archers.all(func(archer: Node3D) -> bool: return espace.intersect_ray(PhysicsRayQueryParameters3D.create(
				archer.global_position + archer.HAUTEUR_TIR, ici + archer.HAUTEUR_TIR, Projectile_.MASQUE_ENNEMI)).is_empty()):
			return ici + Vector3.UP * 0.5
	_verifier(false, "une place à découvert, à %.0f m de l'éléphant" % PASSE_A_M)
	return elephant.global_position + Vector3(-PASSE_A_M, 0.5, 0.0)


func _sa_mort(numero: int) -> void:
	var elephant := _le_geant()
	if elephant == null:
		_vagues.commande(PackedStringArray(["stop"]))
		return
	var en_haut: int = elephant.reglages["equipage"]["nombre"]
	_tuer(elephant)
	await _secondes(2.0)
	var archers: Array = _geants._chateau._debout.duplicate()
	_verifier(archers.size() == en_haut and _vagues.en_cours(), "lui mort, ses %d archers restent à battre" % archers.size())
	archers.map(_tuer)
	await _secondes(0.5)
	_verifier(_repoussee(numero), "tous morts, la vague est repoussée")


# --- L'infernal, et les arrêts ---------------------------------------------------------

func _un_infernal(numero: int) -> void:
	print("-- Vague %d, un infernal --" % numero)
	var infernal := await _vague_avec("infernal", INFERNAL, numero)
	if infernal == null:
		_vagues.commande(PackedStringArray(["stop"]))
		return
	_verifier(infernal.global_position.distance_to(_corps.global_position) < 30.0, "il sort d'une météorite, près du héros")
	for i in 400:
		if _vagues.restants() == 0:
			break
		_tuer_les_petits()
		await _secondes(0.25)
	_verifier(_vagues.en_cours(), "les petits morts, la vague l'attend")
	await _secondes(3.0)
	_tuer(infernal)
	await _secondes(0.5)
	_verifier(_repoussee(numero), "lui mort, la vague est repoussée")


func _arrets() -> void:
	print("-- Arrêter, mourir --")
	await _vague_avec("elephant", ELEPHANT, 5)
	_vagues.commande(PackedStringArray(["stop"]))
	await _secondes(0.5)
	_verifier(_aucun_geant() and _vagues._retenues.is_empty(), "/vague stop : il s'en va, avec ses archers")
	await _vague_avec("elephant", ELEPHANT, 5)
	_increvable = false
	_corps.get_node("CombatJoueur").tuer(true, "essai")
	for i in 80:  # mourir fait tout perdre : la carte se recharge
		await _secondes(0.25)
		if not is_instance_valid(_vagues):
			break
		if _vagues._ecran != null:
			_vagues._sur_ecran_ferme(false)
	_verifier(not is_instance_valid(_vagues), "le héros mort, la carte se recharge")
	await _suivre_la_carte()
	_verifier(not _vagues.en_cours() and _aucun_geant() and _vagues._retenues.is_empty(), "et la partie recommence sans lui")


# --- Outils ---------------------------------------------------------------------------

# Lance la vague avec ce géant, le héros au loin ; null s'il n'est pas venu.
func _vague_avec(nom: String, id: String, numero: int) -> Node3D:
	_poser(LOIN)
	_geants.commande(PackedStringArray([nom]))
	await _lancer_la(numero)
	for i in 160:
		_joueur.assaut.vie = 1.0
		await _secondes(0.25)
		if _le_geant() != null:
			break
	var geant := _le_geant()
	_verifier(geant != null and geant.id_pnj == id, "il vient")
	return geant


func _le_geant() -> Node3D:
	var debout: Array = _geants._chateau._debout
	return debout[0] if not debout.is_empty() else null


func _tuer_les_petits() -> void:
	_joueur.assaut.vie = 1.0
	_vagues.ennemis_vivants().map(_tuer)


func _repoussee(numero: int) -> bool:
	return not _vagues.en_cours() and _joueur.assaut.prochaine == numero + 1


func _suivi_compte_les_petits() -> bool:
	var petits := 0
	for paquet: Dictionary in _vagues._paquets:
		petits += paquet["taille"]
	return "Squelettes abattus %d/%d" % [_vagues._abattus, petits] in _suivi()


# Les corps de ceux des vagues d'avant ne comptent pas.
func _aucun_geant() -> bool:
	return get_nodes_in_group("ennemis").all(func(e: Node) -> bool:
		return e.is_queued_for_deletion() or not e.est_vivant() or e.get("id_pnj") not in [ELEPHANT, INFERNAL] and not "monture" in e)


func _copier(sous: String) -> void:
	DirAccess.make_dir_recursive_absolute(_copie + sous)
	for fichier in DirAccess.get_files_at(DONNEES + sous):
		DirAccess.copy_absolute(DONNEES + sous + fichier, _copie + sous + fichier)
	for dossier in DirAccess.get_directories_at(DONNEES + sous):
		_copier(sous + dossier + "/")


func _effacer(dossier: String) -> void:
	for sous in DirAccess.get_directories_at(dossier):
		_effacer(dossier + sous + "/")
	for fichier in DirAccess.get_files_at(dossier):
		DirAccess.remove_absolute(dossier + fichier)
	DirAccess.remove_absolute(dossier)
