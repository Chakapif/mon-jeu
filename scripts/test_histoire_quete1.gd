extends SceneTree
## =============================================================================
## test_histoire_quete1.gd — Quête 1 : le repère est là où sont les squelettes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_quete1.gd
## Sans aucune option, comme un joueur neuf.
## Sur la vraie carte d'essai, déplacements d'essai compris : après Maëlle, le repère de
## « os » a trois squelettes au moins à moins de 30 m ; on les couche, la quête se finit.
## Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const MarcheAuClavier := preload("res://scripts/marche_au_clavier.gd")
const RAYON_M := 30.0

var _echecs := 0
var _histoire: Node
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(_au_journal)
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	await _secondes(2.0)
	_verifier(root.get_node("Debug").module("log") == null, "joué sans journal : l'histoire n'en dépend pas")
	_histoire = root.get_node_or_null("Histoire")
	_heros = get_first_node_in_group("joueur")
	_heros.get_node("CombatJoueur").intouchable = true
	root.get_node("Joueur").personnage.immortel = true
	_verifier(_etape() == "01_trois_tas_d_os/reveil", "quête 1, au réveil (%s)" % _etape())
	_histoire.replique("maelle")
	_verifier(_etape() == "01_trois_tas_d_os/os", "Maëlle envoie aux os (%s)" % _etape())
	var etape: Dictionary = _histoire.deroulement.etape_en_cours()
	var lieu: Array = etape.get("lieu", [0, 0, 0])
	var repere := Vector3(lieu[0], 0, lieu[2])
	var cibles: Array = etape.get("cible", [])
	var voulu := int(etape.get("quantite", 1))
	var proches := 0
	for poste: Dictionary in get_first_node_in_group("postes_ennemis").obtenir_postes():
		var p: Vector3 = poste["position"]
		if poste["vivant"] and poste["id_pnj"] in cibles and Vector2(p.x - repere.x, p.z - repere.z).length() < RAYON_M:
			proches += 1
	_verifier(proches >= voulu, "%d squelettes à moins de %d m du repère %s (%d demandés)" % [proches, int(RAYON_M), lieu, voulu])
	# Le héros y va à pied, la touche avancer tenue, par les chemins de la carte : elle fait
	# paraître les postes autour de lui, on en couche trois.
	_verifier(await MarcheAuClavier.par_les_chemins(_heros, Vector3(repere.x + 6.0, 0.0, repere.z), "jusqu'aux os", 120.0),
		"à pied, du réveil jusqu'aux os")
	await _secondes(4.0)
	var couches := 0
	for ennemi: Node in get_nodes_in_group("ennemis"):
		if couches >= voulu:
			break
		if ennemi is Node3D and str(ennemi.get("id_pnj")) in cibles and ennemi.global_position.distance_to(repere) < RAYON_M:
			ennemi.subir_degats(10000000)
			couches += 1
			print("        couché : %s, vie %d" % [ennemi.name, ennemi.personnage.obtenir_pv()])
	_verifier(couches >= voulu, "sur place, %d squelettes à coucher" % couches)
	await _secondes(1.0)
	_verifier(_etape() == "01_trois_tas_d_os/retour", "les trois couchés : Maëlle vient (%s)" % _etape())
	# Elle court jusqu'au héros (accompagnement.gd), au lieu de parler de loin.
	var maelle: Node3D = carte.get_node("Pnjs/Maelle")
	var loin := INF
	for i in 30:
		await _secondes(1.0)
		loin = Vector2(maelle.global_position.x - _heros.global_position.x, maelle.global_position.z - _heros.global_position.z).length()
		if loin < 4.0:
			break
	_verifier(loin < 4.0, "elle arrive près du héros (%.1f m)" % loin)
	_histoire.replique("maelle")
	await _secondes(1.0)
	_verifier(_etape().begins_with("02_la_porte/"), "elle lui parle : la quête 1 est finie, la quête 2 commence (%s)" % _etape())
	_finir()


func _au_journal(ligne: String) -> void:
	if ligne.begins_with("[ennemi] mort") or ligne.begins_with("[histoire]"):
		print("        journal : ", ligne)


func _etape() -> String:
	var d = _histoire.deroulement
	return "%s/%s" % [d.quete_en_cours().get("id", "aucune"), d.etape_en_cours().get("id", "aucune")]


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _finir() -> void:
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
