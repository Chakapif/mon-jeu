extends SceneTree
## =============================================================================
## test_histoire_quete1.gd — Quête 1 : le repère est là où sont les squelettes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_quete1.gd
## Sans aucune option, comme un joueur neuf.
## Sur la vraie carte d'essai, déplacements d'essai compris : après Maëlle, le tremplin du grand
## chemin, pris à pied, d'où il plane vers la suite ; le loup à terre sur la
## route (relevé avec sa potion, rendue s'il l'a bue ; déjà à nos côtés, l'étape passe) ; puis le repère
## de « os » a trois squelettes au moins à moins de 30 m ; on les couche, la quête se finit.
## Code 1 si échec.
## Essai ciblé, avec aides : il vérifie que les étapes s'enchaînent, pas qu'un joueur y arrive.
## Aides : héros immortel, ennemis couchés d'un coup, quête remise à son début (preparer), un
## déplacement direct à la fin. Il s'arrête au début de la quête 2.

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const MarcheAuClavier := preload("res://scripts/marche_au_clavier.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const RAYON_M := 30.0

var _echecs := 0
var _histoire: Node
var _heros: CharacterBody3D
var _lignes: Array[String] = []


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
	await _le_souffle()
	await _le_loup()
	_verifier(_etape() == "01_trois_tas_d_os/os", "le loup debout : aux os (%s)" % _etape())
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
	# Un quatrième se bat encore : elle resterait à distance (accompagnement.gd, « distance_combat »).
	for ennemi: Node in get_nodes_in_group("ennemis"):
		if ennemi is Node3D and str(ennemi.get("id_pnj")) in cibles and ennemi.global_position.distance_to(_heros.global_position) < RAYON_M:
			ennemi.subir_degats(10000000)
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
	await _le_loup_deja_la_ou_attendu()
	_finir()


# Le tremplin du grand chemin : à pied dedans, puis « avancer » tenu en l'air, tourné vers le loup.
func _le_souffle() -> void:
	var joueur := root.get_node("Joueur")
	_verifier(_etape() == "01_trois_tas_d_os/souffle", "Maëlle montre le souffle (%s)" % _etape())
	await _secondes(1.0)
	_verifier(joueur.inventaire.compter("potion_vie") == 1 and _vu("[histoire] reçu : potion_vie"), "sa fiole est dans le sac, au journal")
	var vol: Node = _heros.get_node("VolPlane")
	var tremplin: Node3D = current_scene.get_node("Essais/Tremplin")
	var repere: Array = _histoire.deroulement.etape_en_cours().get("lieu", [0, 0, 0])
	_verifier(Vector2(tremplin.global_position.x - repere[0], tremplin.global_position.z - repere[2]).length() < 1.0, "le repère est sur le tremplin")
	_verifier(await _a_pied(tremplin.global_position, "jusqu'au souffle", func() -> bool: return vol.actif()) and vol.actif(),
		"à pied, dans le souffle : il décolle")
	await _secondes(0.5)
	_verifier(_etape() == "01_trois_tas_d_os/loup", "en l'air : la bête à terre (%s)" % _etape())
	var but := Vector3(25.0, 0.0, 40.0)
	var t := 0.0
	Input.action_press("avancer")
	while vol.actif() and t < 60.0 and Vector2(but.x - _heros.global_position.x, but.z - _heros.global_position.z).length() > 12.0:
		var vers := but - _heros.global_position
		_heros.tourner(angle_difference(_heros.cap, atan2(vers.x, vers.z)))
		await physics_frame
		t += 1.0 / 60.0
	Input.action_release("avancer")
	print("        après %.0f s de vol, à %.0f m de la bête" % [t, Vector2(but.x - _heros.global_position.x, but.z - _heros.global_position.z).length()])
	_verifier(Vector2(but.x - _heros.global_position.x, but.z - _heros.global_position.z).length() < 40.0, "il a volé jusque près d'elle")
	vol.arreter()
	await _secondes(4.0)  # il retombe


# À pied par les chemins ; pris contre un tronc de la forêt, il s'écarte d'un pas et repart, comme un joueur.
func _a_pied(ou: Vector3, nom: String, fini: Callable) -> bool:
	for essai in 4:
		if await MarcheAuClavier.par_les_chemins(_heros, ou, nom, 60.0, fini):
			return true
		var cap := float(_heros.cap)
		var a_cote := _heros.global_position + Vector3(cos(cap), 0.0, -sin(cap)) * (2.0 if essai % 2 == 0 else -2.0)
		await MarcheAuClavier.vers(_heros, [a_cote], "un pas de côté", 0.4, 2.0)
	return false


# Sur la route des os : le loup à terre, ses gardiens, et la potion de Maëlle qui le relève.
func _le_loup() -> void:
	var joueur := root.get_node("Joueur")
	_verifier(_etape() == "01_trois_tas_d_os/loup", "la bête à terre (%s)" % _etape())
	var meute := get_first_node_in_group("loup_de_la_carte")
	var loup: Node3D = meute.loup if meute != null else null
	_verifier(loup != null, "le loup est sur la carte")
	if loup == null:
		return
	var repere: Array = _histoire.deroulement.etape_en_cours().get("lieu", [0, 0, 0])
	_verifier(Vector2(loup.global_position.x - repere[0], loup.global_position.z - repere[2]).length() < 4.0, "le repère est sur lui")
	var pres := func() -> bool: return _heros.global_position.distance_to(loup.global_position) < 2.5
	_verifier(await _a_pied(loup.global_position, "jusqu'au loup", pres), "à pied jusqu'au loup")
	for gardien: Variant in meute.gardiens:
		if is_instance_valid(gardien):
			gardien.subir_degats(10000000)
	await _secondes(1.0)
	await MarcheAuClavier.touche(self, "fouiller")
	await _secondes(1.0)
	_verifier(loup.debout() and not joueur.compagnon.is_empty() and joueur.inventaire.compter("potion_vie") == 0,
		"F, la vraie touche : la fiole le relève, il suit")


# Une partie qui a déjà son loup : l'étape passe. Sinon elle attend, où qu'il aille ; sa potion bue, il en
# retrouve une près de la bête.
func _le_loup_deja_la_ou_attendu() -> void:
	var joueur := root.get_node("Joueur")
	_histoire.deroulement.preparer(1)
	_histoire.replique("maelle")
	_histoire.deroulement.finir_etape("souffle")
	await _secondes(1.0)
	_verifier(_etape() == "01_trois_tas_d_os/os" and joueur.histoire.valeur("passe:01_trois_tas_d_os/loup") == "déjà", "un loup déjà à ses côtés : l'étape passe (%s)" % _etape())
	joueur.compagnon = {}
	var maelle: Node3D = current_scene.get_node("Pnjs/Maelle")
	_heros.global_position = maelle.global_position + Vector3(2.0, 0.3, 0.0)
	_histoire.deroulement.preparer(1)
	_histoire.replique("maelle")
	await _secondes(1.0)
	var fioles: int = joueur.inventaire.compter("potion_vie")
	_histoire.deroulement.relancer()  # la carte rouverte
	await _secondes(1.0)
	_verifier(_etape() == "01_trois_tas_d_os/souffle" and joueur.inventaire.compter("potion_vie") == fioles,
		"rouverte : la même étape, la fiole donnée une seule fois (%s, %d)" % [_etape(), fioles])
	_heros.global_position = Vector3(25.0, 1.0, 60.0)
	await _secondes(2.0)
	_verifier(_etape() == "01_trois_tas_d_os/souffle", "venu à pied près de la bête : le souffle attend toujours (%s)" % _etape())
	_histoire.deroulement.finir_etape("souffle")
	if joueur.inventaire.compter("potion_vie") > 0:
		joueur.inventaire.retirer("potion_vie", joueur.inventaire.compter("potion_vie"))
	var os: Array = Recit.par_numero(1)["etapes"].filter(func(e: Dictionary) -> bool: return e["id"] == "os")[0]["lieu"]
	var y: Variant = PlaceDeCombat.terrain(_heros, Vector3(os[0], 60.0, os[2] + 20.0))
	_heros.global_position = Vector3(os[0], (y if y != null else 0.0) + 0.3, os[2] + 20.0)
	await _secondes(2.0)
	_verifier(_etape() == "01_trois_tas_d_os/loup" and joueur.inventaire.compter("potion_vie") == 0, "il a filé aux os : le loup attend (%s)" % _etape())
	_heros.global_position = Vector3(25.0, 1.0, 55.0)
	await _secondes(2.0)
	_verifier(joueur.inventaire.compter("potion_vie") == 1 and _vu("[histoire] rendu : potion_vie"), "revenu sans potion : une fiole est là, au journal")


func _vu(morceau: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return morceau in l)


func _au_journal(ligne: String) -> void:
	_lignes.append(ligne)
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
