extends SceneTree
## =============================================================================
## test_histoire_quete2.gd — Quête 2 jouée depuis le départ au sud, jusqu'à Isaure
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_quete2.gd
## Sans aucune option, comme un joueur neuf, sur la vraie carte d'essai.
## Le héros se lève au départ, au sud. Il parle à Maëlle, marche vers ce que l'écran montre et
## couche trois tas d'os ; puis, toujours au repère, il va à la grande porte, ferme les portes
## une à une, tient la vague, reçoit Roland à l'aube et va trouver Isaure (quête 3). Il avance
## par pas de 0,8 m au sol (la course), jamais d'un coup. Chaque étape doit avoir un repère,
## finir près de lui, et rien ne doit rester coincé. Les phrases dites sont écrites, pour les
## relire ; la forteresse doit se voir là où la quête 2 commence.
## Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const EcranHistoire := preload("res://scripts/histoire/ecran_histoire.gd")
const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const PAS_M := 0.8  # par dixième de seconde
const VITESSE_HEROS := 10.0  # m/s, sa course, pour dire le temps à pied

var _echecs := 0
var _histoire: Node
var _ecran: Node
var _acte: Node
var _heros: CharacterBody3D
var _lignes: Array[String] = []
var _dites: Array[String] = []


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
	_histoire = root.get_node_or_null("Histoire")
	_ecran = EcranHistoire.ici(carte)
	_acte = Acte.ici(carte)
	_heros = get_first_node_in_group("joueur")
	_verifier(_histoire != null and _ecran != null and _acte != null, "l'histoire, son écran et l'acte 1 sont sur la carte d'essai")
	if _histoire == null or _ecran == null or _acte == null:
		_finir()
		return
	_heros.get_node("CombatJoueur").intouchable = true
	root.get_node("Joueur").personnage.immortel = true
	print("        départ : héros en (%.0f, %.0f)" % [_heros.global_position.x, _heros.global_position.z])
	await _quete1()
	if _etape() == "02_la_porte/route":
		await _quete2()
	if _etape() == "03_le_village_vide/isaure":
		await _vers_isaure()
	print("        phrases dites :")
	for une in _dites:
		print("          ", une)
	_finir()


# --- Quête 1 : Maëlle, puis trois tas d'os ------------------------------------------------

func _quete1() -> void:
	_verifier(_etape() == "01_trois_tas_d_os/reveil", "au réveil (%s)" % _etape())
	await _marcher("01_trois_tas_d_os/reveil", 3.0)  # jusqu'à elle
	_histoire.replique("maelle")
	_histoire.deroulement.finir_etape("souffle")  # sur la route : essayés par test_histoire_quete1
	_histoire.deroulement.finir_etape("loup")
	_verifier(_etape() == "01_trois_tas_d_os/os", "Maëlle envoie aux os (%s)" % _etape())
	var cibles: Array = _histoire.deroulement.etape_en_cours().get("cible", [])
	var t := 0.0
	while _etape() == "01_trois_tas_d_os/os" and t < 120.0:
		# Il marche au repère ; un tas d'os à 15 m, il se bat : on le couche.
		var proche := _os_proche(cibles, 15.0)
		if proche != null:
			proche.subir_degats(10000000)
			await _secondes(0.5)
			t += 0.5
			continue
		var avance: bool = await _un_pas()
		if not avance:
			await _secondes(0.5)
			t += 0.5
		t += 0.1
	_verifier(_etape() == "01_trois_tas_d_os/retour", "trois tas d'os couchés en %.0f s : Maëlle vient (%s)" % [t, _etape()])
	var maelle: Node3D = null
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		if pnj.name == "Maelle":
			maelle = pnj
	t = 0.0
	# Tant que le héros se bat, elle attend à dix pas (accompagnement.gd), et le champ des morts en relève
	# toujours : le héros fait les derniers pas, comme un joueur.
	while maelle != null and Acte.a_plat(maelle.global_position, _heros.global_position) > 11.0 and t < 60.0:
		var reste := _os_proche(cibles, 15.0)
		if reste != null:
			reste.subir_degats(10000000)
		await _secondes(0.5)
		t += 0.5
	_verifier(maelle != null and Acte.a_plat(maelle.global_position, _heros.global_position) <= 11.0, "Maëlle est venue près du héros en %.0f s" % t)
	_histoire.replique("maelle")
	_verifier(_etape() == "02_la_porte/route", "elle a parlé : la quête 2 commence (%s)" % _etape())


func _os_proche(cibles: Array, loin_m: float) -> Node3D:
	for ennemi: Node in get_nodes_in_group("ennemis"):
		if ennemi is Node3D and str(ennemi.get("id_pnj")) in cibles and ennemi.has_method("subir_degats") \
				and ennemi.personnage.obtenir_pv() > 0 and Acte.a_plat(ennemi.global_position, _heros.global_position) < loin_m:
			return ennemi
	return null


# --- Quête 2 : la grande porte, les portes, la vague, Roland -----------------------------

func _quete2() -> void:
	Horloge.imposee = 1  # un test arrête l'horloge du monde ; en jeu, elle tourne
	var la: Variant = _ecran.ou_aller()
	var depart := _heros.global_position
	_verifier(la is Vector3, "quête 2 : l'écran montre la grande porte (%s) — « %s »" % [la, _ecran.objectif_ecrit()])
	if la is Vector3:
		var vue := _se_voit(_heros.global_position + Vector3.UP * 1.7, (la as Vector3) + Vector3.UP * 4.0)
		print("        d'ici (%.0f, %.0f), la grande porte est à %.0f m, %.0f s à pied ; %s" % [depart.x, depart.z,
			Acte.a_plat(depart, la), Acte.a_plat(depart, la) / VITESSE_HEROS, vue])
	var t := await _marcher("02_la_porte/route")
	_verifier(_etape() == "02_la_porte/portes", "à la grande porte en %.0f s de course (%s)" % [t, _etape()])
	_verifier(_dit_par("roland", "Ferme les portes"), "Roland : « Ferme les portes. »")
	# Il ferme toutes les portes ouvertes, la plus proche d'abord, du dedans, comme avec F.
	var chateau := get_first_node_in_group("chateau_cassable")
	t = 0.0
	while _etape() in ["02_la_porte/portes", "02_la_porte/vague"] and t < 90.0:
		var ouvertes: Array = chateau.portes.values().filter(func(p: Node) -> bool: return p.ouverte)
		if ouvertes.is_empty():
			break
		ouvertes.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return a.global_position.distance_to(_heros.global_position) < b.global_position.distance_to(_heros.global_position))
		var porte: Node3D = ouvertes[0]
		var dedans: Vector3 = porte.global_position - porte.global_basis.z.normalized() * 2.5
		t += await _aller_a(dedans)
		print("        %s : %s" % [porte.reglages["nom"], "fermée" if porte.basculer() else "ne se ferme pas"])
		await _secondes(1.0)
		t += 1.0
	_verifier(_etape() == "02_la_porte/vague", "les portes fermées : la vague (%s, %.0f s)" % [_etape(), t])
	# La vague : il tient, on couche ceux qui frappent.
	var vagues := get_first_node_in_group("vagues")
	t = 0.0
	var frappe := false
	while _etape() == "02_la_porte/vague" and t < 240.0:
		await _secondes(1.0)
		t += 1.0
		frappe = frappe or _vu("[vagues] coup 1 au château")
		if frappe:
			for ennemi in vagues.ennemis_vivants():
				if is_instance_valid(ennemi):
					ennemi.subir_degats(10000000)
	_verifier(frappe and _dit_par("roland", "Ils viennent"), "Roland annonce la vague, elle frappe")
	_verifier(_etape() == "02_la_porte/mur", "la vague tenue en %.0f s : Roland, au mur (%s)" % [t, _etape()])
	Horloge.imposee = 0
	var roland: Node3D = _acte.porte.roland()
	t = 0.0
	while roland.global_position.distance_to(_heros.global_position) > 4.0 and t < 40.0:
		await _secondes(0.5)
		t += 0.5
	_verifier(roland.global_position.distance_to(_heros.global_position) <= 4.0, "à l'aube, Roland vient au héros en %.0f s" % t)
	_histoire.replique("pnj_maitre_d_armes")
	_verifier(_etape() == "03_le_village_vide/isaure", "le nom gravé, la quête 3 commence (%s)" % _etape())


# --- Quête 3 : jusqu'à Isaure ------------------------------------------------------------

func _vers_isaure() -> void:
	await _secondes(1.0)
	var la: Variant = _ecran.ou_aller()
	_verifier(la is Vector3, "quête 3 : l'écran montre Isaure (%s) — « %s »" % [la, _ecran.objectif_ecrit()])
	var t := await _marcher("03_le_village_vide/isaure", 2.5)
	var dite: String = _histoire.replique("pnj_marchande_armes")
	_verifier(_etape() == "03_le_village_vide/route" and dite != "", "Isaure, trouvée en %.0f s : « %s » (%s)" % [t, dite.replace("\n", " / "), _etape()])


# --- Marcher ------------------------------------------------------------------------------

# Vers ce que l'écran montre, tant que l'étape [param etape] dure ; s'arrête à [param pres_m]
# du repère (pour parler). Rend les secondes de marche.
func _marcher(etape: String, pres_m := 0.0) -> float:
	var t := 0.0
	var immobile := 0.0
	while _etape() == etape and t < 120.0:
		var la: Variant = _ecran.ou_aller()
		if not (la is Vector3):
			_verifier(false, "%s : l'écran ne montre rien où aller" % etape)
			return t
		if Acte.a_plat(_heros.global_position, la) <= pres_m:
			return t
		var avant := _heros.global_position
		await _un_pas()
		t += 0.1
		immobile = immobile + 0.1 if Acte.a_plat(avant, _heros.global_position) < 0.05 else 0.0
		if immobile > 3.0:
			_verifier(false, "%s : sur le repère (%.0f, %.0f) depuis 3 s, rien ne se passe" % [etape, la.x, la.z])
			return t
	return t


func _un_pas() -> bool:
	var la: Variant = _ecran.ou_aller()
	if not (la is Vector3):
		return false
	var pos := _heros.global_position
	_poser(pos.move_toward(Vector3(la.x, pos.y, la.z), PAS_M))
	await _secondes(0.1)
	return true


func _aller_a(ou: Vector3) -> float:
	var t := 0.0
	while Acte.a_plat(_heros.global_position, ou) > 0.3 and t < 30.0:
		var pos := _heros.global_position
		_poser(pos.move_toward(Vector3(ou.x, pos.y, ou.z), PAS_M))
		await _secondes(0.1)
		t += 0.1
	return t


func _poser(ou: Vector3) -> void:
	var y: Variant = PlaceDeCombat.terrain(_acte, Vector3(ou.x, ou.y + 3.0, ou.z))
	_heros.global_position = Vector3(ou.x, (y + 0.3) if y != null else _heros.global_position.y, ou.z)
	_heros.velocity = Vector3.ZERO


func _se_voit(de: Vector3, vers: Vector3) -> String:
	var demande := PhysicsRayQueryParameters3D.create(de, vers)
	demande.exclude = [_heros.get_rid()]
	var touche := _heros.get_world_3d().direct_space_state.intersect_ray(demande)
	if touche.is_empty() or (touche["position"] as Vector3).distance_to(vers) < 6.0:
		return "elle se voit d'ici"
	var quoi: Object = touche["collider"]
	return "cachée par %s à %.0f m" % [quoi.name if quoi is Node else "?", (touche["position"] as Vector3).distance_to(de)]


# --- Ce qui se passe ----------------------------------------------------------------------

func _au_journal(ligne: String) -> void:
	_lignes.append(ligne)
	if ligne.begins_with("[histoire] dit : "):
		_dites.append(ligne.trim_prefix("[histoire] dit : "))
	if ligne.begins_with("[histoire] étape ") or ligne.begins_with("[histoire] quête "):
		print("        journal : ", ligne)


func _dit_par(qui: String, debut: String) -> bool:
	return _dites.any(func(l: String) -> bool: return l.begins_with("%s : %s" % [qui, debut]))


func _vu(debut: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return l.begins_with(debut))


func _etape() -> String:
	var d = _histoire.deroulement
	return "%s/%s" % [d.quete_en_cours().get("id", "aucune"), d.etape_en_cours().get("id", "aucune")]


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _finir() -> void:
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
