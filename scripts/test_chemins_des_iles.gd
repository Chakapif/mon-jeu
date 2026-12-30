extends SceneTree
## =============================================================================
## test_chemins_des_iles.gd — Les gardiens contournent les arbres de leur île
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_chemins_des_iles.gd
## Sur la carte d'essai, système « chemins_des_iles ». D'abord l'endroit où l'Ogre et le
## Géant se bloquaient, puis chaque île, le joueur tout autour : le gardien part d'en face,
## comme à son arrivée, et doit venir à portée sans se bloquer. Éteint, et sur les autres
## cartes, rien ne change.

const Cartes := preload("res://scripts/cartes.gd")
const SYSTEME := "chemins_des_iles"
const CONTACT_M := 5.0  # un gardien qui frappe de plus loin s'arrête avant les arbres
const ILE := 3
const BLOQUE := Vector3(127.8, 28.0, -158.7)
const JOUEUR := Vector3(137.2, 28.0, -142.9)
const TOUR := 8        # places du joueur autour de chaque île
const DETOUR := 1.6    # temps permis, par rapport à la ligne droite
const MARGE_S := 1.5

var _echecs := 0
var _scene: Node
var _iles: Node3D
var _gardiens: Node3D
var _joueur: CharacterBody3D
var _monstre := ""


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== Chemins des îles ===")
	for carte: String in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(not Catalogue.systeme_actif(SYSTEME), "carte « %s » : éteint" % carte)
	await _ouvrir()
	_verifier(Catalogue.systeme_actif(SYSTEME), "carte d'essai : allumé")
	await _poser_les_iles()
	_verifier(_gardiens.chemins != null, "les îles ont leur carte des chemins")
	if _gardiens.chemins != null:
		var images := 0
		while not _gardiens.chemins.est_prete() and images < 1200:
			await physics_frame
			images += 1
		_verifier(_gardiens.chemins.est_prete(), "carte prête : %d polygones, lecture %d ms, calcul %d ms" % [
			_gardiens.chemins.nombre_polygones, _gardiens.chemins.duree_lecture_ms, _gardiens.chemins.duree_calcul_ms])
		await _au_point_bloque()
		await _tout_autour()
		await _en_bas()
	await _eteint()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir() -> void:
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	await _images(10)
	_scene = current_scene
	for nom in ["EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis", "BulleEnnemis"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_joueur = _scene.get_node("Player")
	_joueur.set_physics_process(false)  # c'est le test qui le place
	root.get_node("Joueur").personnage.invulnerable = true


func _poser_les_iles() -> void:
	_iles = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	_iles.au_chargement = true
	_scene.add_child(_iles)
	while not _iles.presentes:
		await physics_frame
	await _images(10)
	_gardiens = _iles.get_node("Gardiens")
	var monstres: Dictionary = _gardiens.reglages["monstres"]
	for id: String in monstres:
		if float(monstres[id]["portee_m"]) <= CONTACT_M:
			_monstre = id
	_verifier(_monstre != "", "un gardien qui se bat au contact : %s" % _monstre)


func _au_point_bloque() -> void:
	var fait := await _approcher(ILE, BLOQUE, JOUEUR)
	_verifier(fait["arrive"] and fait["bloque_s"] < 1.0, "là où l'Ogre et le Géant se bloquaient : %s" % _dire(fait))


# Chaque île gardée : le gardien naît en face du joueur, comme gardiens_iles.gd le fait.
func _tout_autour() -> void:
	for i: int in _gardiens.barrieres:
		var centre: Vector3 = _iles.to_global(_iles.centre(i))
		var rayon: float = _iles.positions[i].w
		var rates: Array[String] = []
		for k in TOUR:
			var vers := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / TOUR)
			var fait := await _approcher(i, centre - vers * (rayon - 3.5), centre + vers * (rayon - 2.0))
			if not fait["arrive"] or fait["bloque_s"] >= 1.0:
				rates.append("place %d : %s" % [k, _dire(fait)])
		_verifier(rates.is_empty(), "île %d : %d arrivées sur %d %s" % [i + 1, TOUR - rates.size(), TOUR, rates])


# Descendu de son île après le joueur, un gardien prend la carte du sol.
func _en_bas() -> void:
	var script := GDScript.new()
	script.source_code = "extends \"res://scripts/gardien.gd\"\nvar bas := false\nfunc en_bas() -> bool:\n\treturn bas\n"
	script.reload()
	var suiveur: Node3D = (load("res://scenes/ennemi.tscn") as PackedScene).instantiate()
	suiveur.set_script(script)
	suiveur.id_pnj = "gardien_ogre"
	suiveur.reglage = _gardiens.reglages["monstres"][_monstre]
	suiveur.gains = _gardiens.reglages["butin"]
	suiveur.chemins = _gardiens.chemins
	_gardiens.add_child(suiveur)
	_verifier(suiveur._carte_des_chemins() == _gardiens.chemins, "sur son île : la carte des îles")
	suiveur.bas = true
	_verifier(suiveur._carte_des_chemins() == preload("res://scripts/navigation_ennemis.gd").pour(suiveur),
		"en bas : la carte du sol")
	suiveur.queue_free()
	await physics_frame


func _dire(fait: Dictionary) -> String:
	return "%s en %.1f s (tout droit : %.1f s), immobile %.1f s au plus" % [
		"arrivé" if fait["arrive"] else "pas arrivé", fait["duree_s"], fait["droit_s"], fait["bloque_s"]]


# Le gardien va de "de" au joueur, posé en "a", sans jamais attaquer.
func _approcher(i: int, de: Vector3, a: Vector3) -> Dictionary:
	_joueur.global_position = a + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	_gardiens.ile = i
	_gardiens._etape = 4  # déjà arrivé : ni portail ni sorcier
	_gardiens._faire_sortir(_monstre, de)
	var gardien: Node3D = _gardiens.gardien
	gardien.actif = true
	var portee := float(gardien.reglage["portee_m"])
	var droit_s := maxf(_a_plat(de, a) - portee, 0.0) / float(gardien.vitesse)
	var limite := roundi((droit_s * DETOUR + MARGE_S) * 60.0)
	var fait := {"arrive": false, "duree_s": 0.0, "droit_s": droit_s, "bloque_s": 0.0}
	var ancre := gardien.global_position
	var depuis := 0
	for image in limite:
		gardien._attente = 10.0
		await physics_frame
		fait["duree_s"] = image / 60.0
		if _a_plat(gardien.global_position, a) <= portee:
			fait["arrive"] = true
			break
		depuis += 1
		if _a_plat(gardien.global_position, ancre) > 1.0:
			ancre = gardien.global_position
			depuis = 0
		fait["bloque_s"] = maxf(fait["bloque_s"], depuis / 60.0)
	gardien.queue_free()
	_gardiens.gardien = null
	_gardiens.ile = -1
	await physics_frame
	return fait


func _eteint() -> void:
	_iles.free()
	Catalogue.forcer_systeme(SYSTEME, false)
	await _poser_les_iles()
	_verifier(_gardiens.chemins == null, "éteint : pas de carte des chemins")
	_joueur.global_position = JOUEUR + Vector3.UP * 0.05
	_gardiens.ile = ILE
	_gardiens._etape = 4
	_gardiens._faire_sortir(_monstre, BLOQUE)
	var gardien: Node3D = _gardiens.gardien
	gardien.actif = true
	gardien._attente = 10.0
	await _images(5)
	var vers := (JOUEUR - gardien.global_position) * Vector3(1, 0, 1)
	_verifier(gardien.vitesse_voulue.normalized().dot(vers.normalized()) > 0.999, "éteint : il va tout droit, comme avant")
	_gardiens.reinitialiser()
	Catalogue.forcer_systeme(SYSTEME, true)


static func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
