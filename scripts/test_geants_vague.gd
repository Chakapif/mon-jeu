extends SceneTree
## =============================================================================
## test_geants_vague.gd — Un éléphant ou un infernal, au hasard, dans les vagues
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_geants_vague.gd
## Le tirage, la place qu'il prend, sa venue dans de vraies vagues de la carte
## d'essai, puis les cartes où rien ne doit bouger.

const Cartes := preload("res://scripts/cartes.gd")
const Geants := preload("res://scripts/geants_vague.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const DONNEES := "res://scripts/bdd/data/"
const ELEPHANT := "elephant_guerre"
const INFERNAL := "infernal"
const TIRAGES := 4000
const PETITS := ["squelette_guerrier", "squelette_bretteur", "squelette_hache", "squelette_hache_bouclier", "squelette_arbaletrier"]

var _echecs := 0
var _vagues: Node
var _geants: Node
var _joueur: CharacterBody3D
var _carnet: Node
var _finies: Array[int] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin and i > 10:
			break
	await _images(5)


func _lancer() -> void:
	print("=== Géants des vagues ===")
	await _ouvrir("jeu")
	_verifier(current_scene.get_node_or_null("Vagues") == null and Geants.possibles().is_empty(), "carte de jeu : ni vague, ni géant")
	_verifier(not Catalogue.lister_systemes().has(Geants.SYSTEME), "et F1 n'y propose pas de l'allumer")

	await _ouvrir("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_vagues = current_scene.get_node("Vagues")
	_geants = _vagues.get_node("GeantsVague")
	_joueur = current_scene.get_node("Player")
	get_first_node_in_group("meteorites").set_physics_process(false)
	var personnage: Personnage = root.get_node("Joueur").personnage
	personnage.definir_pv_max(1000000)
	personnage.definir_pv(1000000)
	_carnet = load("res://scripts/debug_log.gd").new()
	_carnet.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_carnet.verbosite = "minimal"
	root.add_child(_carnet)
	root.get_node("Debug")._modules["log"] = _carnet

	_fiches()
	_tirage()
	_places()
	_commande()
	await _un_elephant()
	await _un_infernal()
	await _pas_de_place()
	await _vague_videe()
	await _chez_les_autres()

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _fiches() -> void:
	print("-- Les réglages --")
	for geant: Dictionary in Catalogue.reglages_geants()["geants"]:
		_verifier(not Catalogue.obtenir_pnj(geant["ennemi"]).is_empty() and Catalogue.lister_systemes().has(geant["systeme"]),
			"%s : sa fiche et son système existent" % geant["ennemi"])
	_verifier(not Catalogue.systeme_actif("vagues_solides"), "les vagues solides restent éteintes")


func _tirage() -> void:
	print("-- Au hasard --")
	_geants.tirage.seed = 7
	var reglages := Catalogue.reglages_geants()
	var premiere := int(reglages["premiere_vague"])
	var tot := range(1, premiere).any(func(n: int) -> bool:
		return range(200).any(func(_i: int) -> bool: return not _geants.tirer(n).is_empty()))
	_verifier(not tot, "aucun avant la vague %d" % premiere)
	var venus := {ELEPHANT: 0, INFERNAL: 0}
	var plusieurs := false
	for i in TIRAGES:
		var tires: Array = _geants.tirer(premiere)
		plusieurs = plusieurs or tires.size() > 1
		for geant: Dictionary in tires:
			venus[geant["ennemi"]] += 1
	var part := float(venus[ELEPHANT] + venus[INFERNAL]) / TIRAGES
	_verifier(absf(part - float(reglages["chance"])) < 0.04, "dès la vague %d, une fois sur %.1f (%.0f %%)" % [premiere, 1.0 / part, part * 100.0])
	_verifier(absf(float(venus[ELEPHANT]) / TIRAGES / part - 0.5) < 0.05, "l'un ou l'autre, aussi souvent %s" % [venus])
	_verifier(not plusieurs, "jamais deux à la fois")
	var garde: Array = reglages["sauf_vagues"]
	reglages["sauf_vagues"] = [7.0]
	_verifier(range(200).all(func(_i: int) -> bool: return _geants.tirer(7).is_empty()), "une vague à laisser tranquille n'en a jamais")
	reglages["sauf_vagues"] = garde
	Catalogue.forcer_systeme("elephants_guerre", false)
	var seuls := range(200).all(func(_i: int) -> bool:
		return _geants.tirer(premiere).all(func(g: Dictionary) -> bool: return g["ennemi"] == INFERNAL))
	Catalogue.forcer_systeme("meteorites", false)
	var aucun := range(200).all(func(_i: int) -> bool: return _geants.tirer(premiere).is_empty())
	Catalogue.forcer_systeme("elephants_guerre", true)
	Catalogue.forcer_systeme("meteorites", true)
	_verifier(seuls and aucun, "un géant dont le système est éteint ne vient pas")


# La composition telle que vagues.gd la donne, sans lancer la vague.
func _avec_un(id: String, composition: Array) -> Array:
	_geants.commande(PackedStringArray([id]))
	_geants._sur_vague_preparee(3, composition)
	return composition


func _places() -> void:
	print("-- La place qu'il prend --")
	var cinq := ["squelette_guerrier", "squelette_bretteur", "squelette_hache", "squelette_guerrier", "squelette_hache"]
	_verifier(_avec_un(ELEPHANT, cinq.duplicate()) == ["squelette_guerrier", "squelette_bretteur", ELEPHANT],
		"cinq petits : il en reste deux, les premiers, et le géant")
	var douze: Array = cinq + cinq + ["squelette_guerrier", "squelette_guerrier"]
	var places: int = Catalogue.reglages_geants()["geants"][0]["places"]
	_verifier(_avec_un(INFERNAL, douze.duplicate()) == douze.slice(0, 12 - places) + [INFERNAL], "douze petits : il en remplace %d" % places)
	var solide := ["squelette_guerrier", "squelette_guerrier", "squelette_guerrier", "squelette_chevalier"]
	_verifier(_avec_un(INFERNAL, solide.duplicate()) == ["squelette_guerrier", "squelette_guerrier", "squelette_chevalier", INFERNAL],
		"vague solide : il ne prend la place que des petits")
	_verifier(_avec_un(ELEPHANT, []) == [], "une vague vidée par un autre système le reste")
	_geants._impose = ""


func _commande() -> void:
	print("-- /geant --")
	_verifier(_geants.commande(PackedStringArray(["elephant"])).ends_with("Éléphant de guerre."), "/geant elephant")
	_verifier(_geants.tirer(1)[0]["ennemi"] == ELEPHANT and _geants._impose == "", "à la prochaine vague, même la première, et une fois seulement")
	_verifier(_geants.commande(PackedStringArray(["chat"])).begins_with("Usage"), "un nom inconnu : l'usage")


# Lance la vague [param n] avec ce géant et attend qu'il soit là ; null : jamais venu.
func _vague_avec(id: String, n: int) -> Node3D:
	_geants.commande(PackedStringArray([id]))
	_vagues.lancer(n)
	for i in 900:
		await physics_frame
		for ennemi: Node3D in _vagues.ennemis_vivants():
			if ennemi.id_pnj == id:
				return ennemi
	return null


func _petits() -> int:
	return _vagues.ennemis_vivants().filter(func(e: Node) -> bool: return e.id_pnj in PETITS).size()


func _tuer_la_vague() -> void:
	for ennemi in _vagues.ennemis_vivants():
		ennemi.subir_degats(10000000)
	await _images(10)


func _un_elephant() -> void:
	print("-- Une vague avec un éléphant --")
	_vagues.vague_finie.connect(func(n: int) -> void: _finies.append(n))
	var elephant := await _vague_avec(ELEPHANT, 5)
	_verifier(elephant != null, "il vient")
	if elephant == null:
		return
	var vers := _joueur.global_position - elephant.global_position
	var distance := Vector2(vers.x, vers.z).length()
	_verifier(distance > 18.0 and distance < 34.0, "de loin : %.0f m" % distance)
	_verifier(PlaceDeCombat.libre(current_scene, elephant.global_position), "là où il a la place")
	_verifier(elephant.avant().dot(Vector3(vers.x, 0.0, vers.z).normalized()) > 0.9, "déjà tourné vers le héros")
	await _images(5)
	_verifier(_petits() == 7 - 4 and _vagues.restants() == 4, "vague 5 : trois petits et lui, au lieu de sept")
	_verifier("vague 5 : un géant, elephant_guerre" in _journal(), "c'est dans le journal")
	await _images(300)
	_verifier(Vector2(elephant.global_position.x - _joueur.global_position.x, elephant.global_position.z - _joueur.global_position.z).length() < distance
		or elephant.occupe(), "il vient au combat")
	elephant._annuler_la_charge()
	elephant.global_position = _joueur.global_position + Vector3(0.0, 0.0, 300.0)
	await _images(30)
	distance = elephant.global_position.distance_to(_joueur.global_position)
	_verifier(distance > 18.0 and distance < 36.0, "semé, il revient, pas collé au héros (%.0f m)" % distance)
	for ennemi in _vagues.ennemis_vivants():
		if ennemi != elephant:
			ennemi.subir_degats(10000000)
	await _images(10)
	_verifier(_finies.is_empty() and _vagues.restants() == 1, "la vague ne finit pas sans lui")
	await _tuer_la_vague()
	_verifier(_finies == [5], "lui mort, elle est finie")
	_vagues.arreter()


func _un_infernal() -> void:
	print("-- Une vague avec un infernal --")
	_finies.clear()
	_geants.commande(PackedStringArray([INFERNAL]))
	_vagues.lancer(5)
	await _images(100)
	_verifier(get_first_node_in_group("meteorites").get_child_count() == 1 and _petits() == 3, "une météorite tombe, avec trois petits au lieu de sept")
	await _tuer_la_vague()
	_verifier(_finies.is_empty(), "la vague l'attend")
	var infernal: Node3D = null
	for i in 600:
		await physics_frame
		if not _vagues.ennemis_vivants().is_empty():
			infernal = _vagues.ennemis_vivants()[0]
			break
	_verifier(infernal != null and infernal.id_pnj == INFERNAL, "il sort du cratère")
	_verifier("vague 5 : un géant, infernal" in _journal(), "c'est dans le journal")
	await _images(200)
	await _tuer_la_vague()
	_verifier(_finies == [5], "lui mort, elle est finie")
	_vagues.arreter()


func _pas_de_place() -> void:
	print("-- Pas assez de place pour un éléphant --")
	var fiche: Dictionary = Catalogue.reglages_geants()["geants"][0]
	var loin: float = fiche["loin_m"]
	fiche["loin_m"] = 5000.0
	_geants.commande(PackedStringArray([ELEPHANT]))
	_vagues.lancer(5)
	await _images(200)
	fiche["loin_m"] = loin
	_verifier(_petits() == 7 and _vagues.restants() == 7, "les sept petits viennent (%d)" % _petits())
	_verifier("pas de place pour elephant_guerre, 4 petits à la place" in _journal(), "c'est dans le journal")
	_vagues.arreter()
	await _images(5)


# Un évènement de la carte prend une vague pour lui, après le tirage.
func _vague_videe() -> void:
	print("-- Une vague prise par un autre système --")
	_finies.clear()
	var vider := func(_n: int, composition: Array) -> void: composition.clear()
	_vagues.vague_preparee.connect(vider)
	_geants.commande(PackedStringArray([ELEPHANT]))
	_vagues.lancer(6)
	await _images(120)
	_verifier(_vagues.ennemis_vivants().is_empty() and not "vague 6 : un géant" in _journal(), "ni géant, ni trace de lui")
	_verifier(_finies.has(6), "et la vague peut finir")
	_vagues.vague_preparee.disconnect(vider)
	_vagues.arreter()


# Jeanzantest reprend les réglages de la carte d'essai et n'est pas sur main : on en
# fait une ici. Le droit d'allumer n'allume rien.
func _chez_les_autres() -> void:
	print("-- Jeanzantest : permis, mais éteint tant que cette carte ne le demande pas --")
	var copie := "user://test_geants_%d/" % OS.get_process_id()
	var sous := ["", "essai/", "essai+jeanzantest/", "jeanzantest/"]
	for dossier in sous:
		DirAccess.make_dir_recursive_absolute(copie + dossier)
	for dossier in ["", "essai/"]:
		for fichier in DirAccess.get_files_at(DONNEES + dossier):
			DirAccess.copy_absolute(DONNEES + dossier + fichier, copie + dossier + fichier)
	for fichier in DirAccess.get_files_at(DONNEES + "essai/"):
		DirAccess.copy_absolute(DONNEES + "essai/" + fichier, copie + "essai+jeanzantest/" + fichier)
	Catalogue.dossier = copie
	Catalogue.choisir_reglages("essai+jeanzantest")
	Catalogue.recharger()
	var trois := [Geants.SYSTEME, "elephants_guerre", "meteorites"]
	_verifier(Catalogue.systeme_actif("vagues") and trois.all(func(s: String) -> bool: return not Catalogue.systeme_actif(s)),
		"elle a les vagues, et rien de nouveau ne s'allume tout seul")
	var fichier := FileAccess.open(copie + "jeanzantest/systemes.json", FileAccess.WRITE)
	fichier.store_string(JSON.stringify({Geants.SYSTEME: true, "elephants_guerre": true, "meteorites": true, "murs_cassables": true}))
	fichier.close()
	Catalogue.recharger()
	_verifier(trois.all(func(s: String) -> bool: return Catalogue.systeme_actif(s)) and Geants.possibles().size() == 2,
		"allumés dans son dossier : les deux géants peuvent venir")
	_verifier(not Catalogue.systeme_actif("murs_cassables"), "les murs qui se cassent restent à la carte d'essai")
	Catalogue.dossier = ""
	Catalogue.choisir_reglages("essai")
	Catalogue.recharger()
	sous.reverse()
	for dossier: String in sous:
		for reste in DirAccess.get_files_at(copie + dossier):
			DirAccess.remove_absolute(copie + dossier + reste)
		DirAccess.remove_absolute(copie + dossier)
	await _images(1)


func _journal() -> String:
	return FileAccess.get_file_as_string(_carnet._chemin_fichier)
