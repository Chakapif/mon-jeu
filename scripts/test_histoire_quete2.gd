extends SceneTree
## =============================================================================
## test_histoire_quete2.gd — Quête 2 jouée depuis le départ au sud, jusqu'à Isaure
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_quete2.gd
## Sans aucune option, comme un joueur neuf, sur la vraie carte d'essai.
## Le héros se lève au départ, au sud. Il parle à Maëlle, marche vers ce que l'écran montre,
## relève le loup et couche trois tas d'os ; puis, toujours au repère, il va à la grande porte,
## reçoit les bombes de Gaspard, place un point de talent,
## ferme les portes une à une, tient la vague, dépèce un mort, reçoit Roland à l'aube, ouvre le
## coffre du donjon et va trouver Isaure (quête 3). Il avance
## par pas de 0,8 m au sol (la course), jamais d'un coup. Chaque étape doit avoir un repère,
## finir près de lui, et rien ne doit rester coincé. Les phrases dites sont écrites, pour les
## relire ; la forteresse doit se voir là où la quête 2 commence.
## Code 1 si échec.
## Essai ciblé, avec aides : il vérifie que les étapes s'enchaînent, pas qu'un joueur y arrive.
## Aides : héros immortel, ennemis couchés d'un coup, pas posés au sol (0,8 m), le tremplin passé,
## point de talent et fouille d'un mort demandés au code. Il s'arrête chez Isaure, quête 3.

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const EcranHistoire := preload("res://scripts/histoire/ecran_histoire.gd")
const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const MarcheAuClavier := preload("res://scripts/marche_au_clavier.gd")
const PAS_M := 0.8  # par dixième de seconde
const VITESSE_HEROS := 10.0  # m/s, sa course, pour dire le temps à pied

var _echecs := 0
var _histoire: Node
var _ecran: Node
var _acte: Node
var _heros: CharacterBody3D
var _lignes: Array[String] = []
var _dites: Array[String] = []
var _tombes: Array = []  # les morts de la vague, leurs os dans leur butin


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
		await _avant_la_nuit()
	if _etape() == "02_la_porte/portes":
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
	await _secondes(1.0)  # la fiole de Maëlle est dans le sac
	_histoire.deroulement.finir_etape("souffle")  # test_histoire_quete1 le prend et vole
	await _marcher("01_trois_tas_d_os/loup", 2.0)
	for gardien: Variant in get_first_node_in_group("loup_de_la_carte").gardiens:
		if is_instance_valid(gardien):
			gardien.subir_degats(10000000)
	await _secondes(1.0)
	await MarcheAuClavier.touche(self, "fouiller")
	await _secondes(1.0)
	_verifier(_etape() == "01_trois_tas_d_os/os" and not root.get_node("Joueur").compagnon.is_empty(),
		"le loup relevé avec la fiole de Maëlle : aux os (%s)" % _etape())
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


# --- Quête 2 : la route, Gaspard, un point de talent -----------------------------------

func _avant_la_nuit() -> void:
	var joueur := root.get_node("Joueur")
	var t := await _marcher("02_la_porte/route")
	print("        à la grande porte en %.0f s de course" % t)
	_verifier(_etape() == "02_la_porte/bombes", "à la grande porte (%s)" % _etape())
	_verifier(not _vu("[histoire] la porte : la nuit tombe"), "pas de cloche encore")
	var avant: int = joueur.inventaire.compter("bombe_feu")
	# Par la porte, à pied : tout droit, le mur est entre les deux.
	var la: Vector3 = _ecran.ou_aller()
	_verifier(await MarcheAuClavier.par_les_chemins(_heros, la, "jusqu'à Gaspard", 30.0,
		func() -> bool: return Acte.a_plat(_heros.global_position, la) < 3.0), "à pied, par la grande porte, jusqu'à Gaspard")
	_histoire.replique("pnj_marchand")
	await _secondes(1.0)
	_verifier(joueur.inventaire.compter("bombe_feu") == avant + 3, "Gaspard : trois bombes (%d)" % joueur.inventaire.compter("bombe_feu"))
	_verifier(_etape() == "02_la_porte/point", "un point de talent à placer, au niveau %d (%s)" % [joueur.personnage.obtenir_niveau(), _etape()])
	var libres: Array = joueur.talents.talents().filter(func(un: Dictionary) -> bool: return joueur.talents.refus(str(un["id"])) == "")
	if _etape() == "02_la_porte/point" and not libres.is_empty():
		root.find_child("PanneauTalents", true, false)._mettre(str(libres[0]["id"]))
	await _secondes(0.5)
	_verifier(_etape() == "02_la_porte/portes" and _vu("[talents] ") and joueur.talents.points_mis() > 0, "le point placé : les portes (%s)" % _etape())


# --- Les portes, la vague, les morts, Roland, le coffre ----------------------------------

func _quete2() -> void:
	Horloge.imposee = 1  # un test arrête l'horloge du monde ; en jeu, elle tourne
	var la: Variant = _ecran.ou_aller()
	var depart := _heros.global_position
	_verifier(la is Vector3, "quête 2 : l'écran montre la grande porte (%s) — « %s »" % [la, _ecran.objectif_ecrit()])
	if la is Vector3:
		var vue := _se_voit(_heros.global_position + Vector3.UP * 1.7, (la as Vector3) + Vector3.UP * 4.0)
		print("        d'ici (%.0f, %.0f), la grande porte est à %.0f m, %.0f s à pied ; %s" % [depart.x, depart.z,
			Acte.a_plat(depart, la), Acte.a_plat(depart, la) / VITESSE_HEROS, vue])
	var t := 0.0
	await _secondes(1.0)
	_verifier(_vu("[histoire] la porte : la nuit tombe"), "la cloche sonne, la nuit tombe")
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
		# La vague qui s'annonce ferme elle-même des portes (vague_seule.gd) : pendant qu'il marchait, celle-ci
		# l'est peut-être déjà, et un clic la rouvrirait.
		var fermee: bool = not porte.ouverte or porte.basculer()
		print("        %s : %s" % [porte.reglages["nom"], "fermée" if fermee else "ne se ferme pas"])
		if not fermee:
			_degager_le_seuil(porte)
		await _secondes(1.0)
		t += 1.0
	_verifier(_etape() == "02_la_porte/vague", "les portes fermées : la vague (%s, %.0f s)" % [_etape(), t])
	# Les os ramassés à la quête 1 rendraient l'étape des os déjà faite (os_des_morts.gd, et
	# test_etapes_obligatoires_en_jeu.gd) : sans eux, elle demande vraiment de fouiller un mort.
	var sac: Inventaire = root.get_node("Joueur").inventaire
	for os: String in ["os_long", "os_calcine", "os_foudroye", "crane_intact", "moelle_noire"]:
		sac.retirer(os, sac.compter(os))
	# La vague : il tient, on couche ceux qui frappent.
	var vagues := get_first_node_in_group("vagues")
	t = 0.0
	var frappe := false
	var entres: Array = []
	while _etape() == "02_la_porte/vague" and t < 240.0:
		await _secondes(1.0)
		t += 1.0
		frappe = frappe or _vu("[vagues] coup 1 au château")
		# Entrés avant que la porte se ferme, ils s'en prennent au héros : il se défend.
		for ennemi in vagues.ennemis_vivants():
			if is_instance_valid(ennemi) and not frappe and ennemi.global_position.distance_to(_heros.global_position) < 6.0:
				if entres.is_empty():
					print("          contact à %.0f s : %s en %s ; portes %s" % [t, root.get_node("Debug").id_de(ennemi), ennemi.global_position.snappedf(0.1),
						chateau.portes.values().map(func(p: Node) -> String: return "%s %s%s" % [p.reglages["nom"], "ouverte" if p.ouverte else "fermée", " percée" if p.est_perce() else ""])])
				entres.append(ennemi)
				_tombes.append(ennemi)
				ennemi.subir_degats(10000000)
		if frappe:
			for ennemi in vagues.ennemis_vivants():
				if is_instance_valid(ennemi):
					_tombes.append(ennemi)
					ennemi.subir_degats(10000000)
	if not frappe:
		for ennemi in vagues.ennemis_vivants():
			if is_instance_valid(ennemi):
				print("          pas de coup au château ; %s en %s, état %s" % [root.get_node("Debug").id_de(ennemi), ennemi.global_position.snappedf(1.0), ennemi.get("etat")])
	_verifier((frappe or not entres.is_empty()) and _dit_par("roland", "Ils viennent"),
		"Roland annonce la vague ; %s" % ("elle frappe le château" if frappe else "%d sont entrés et se jettent sur le héros" % entres.size()))
	_verifier(_etape() == "02_la_porte/os_des_morts", "la vague tenue en %.0f s : les morts, devant les portes (%s)" % [t, _etape()])
	Horloge.imposee = 0
	await _ramasser_les_os()
	_verifier(_etape() == "02_la_porte/mur", "les os d'un mort ramassés : Roland, au mur (%s)" % _etape())
	var roland: Node3D = _acte.porte.roland()
	t = 0.0
	while roland.global_position.distance_to(_heros.global_position) > 4.0 and t < 40.0:
		await _secondes(0.5)
		t += 0.5
	_verifier(roland.global_position.distance_to(_heros.global_position) <= 4.0, "à l'aube, Roland vient au héros en %.0f s" % t)
	_histoire.replique("pnj_maitre_d_armes")
	_verifier(_etape() == "02_la_porte/coffre", "le nom gravé, le coffre du donjon (%s)" % _etape())
	await _ouvrir_le_coffre()
	_verifier(_etape() == "03_le_village_vide/isaure", "le coffre ouvert, la quête 3 commence (%s)" % _etape())


# Quelqu'un est sur le seuil : la porte ne se ferme pas (porte_du_chateau.gd). On dit qui ; un mort, on le couche.
func _degager_le_seuil(porte: Node3D) -> void:
	for groupe: String in ["ennemis", "pnj_amicaux", "joueur"]:
		for lui: Node in get_nodes_in_group(groupe):
			if lui is Node3D and Acte.a_plat(lui.global_position, porte.global_position) < 5.0:
				print("          près du seuil : %s, à %.1f m" % [root.get_node("Debug").id_de(lui), Acte.a_plat(lui.global_position, porte.global_position)])
				if groupe == "ennemis":
					lui.subir_degats(10000000)


# Un corps de la vague : ses os sont dans son butin (equarrisseur.gd), il suffit de le fouiller.
# Aucun mort ne se dépèce, et aucun ne porte d'autre signe que le losange du butin.
func _ramasser_les_os() -> void:
	var equarrisseur: Node = root.find_child("Equarrisseur", true, false)
	var corps: Array = _tombes.filter(func(c: Variant) -> bool: return is_instance_valid(c) and c.is_inside_tree())
	_verifier(equarrisseur != null and not corps.is_empty(), "%d morts de la vague encore là, sur %d" % [corps.size(), _tombes.size()])
	if equarrisseur == null:
		return
	var avec_os := corps.filter(func(c: Node3D) -> bool: return equarrisseur.os_a_prendre(c))
	_verifier(avec_os.size() == corps.size(), "chacun a ses os dans son butin (%d sur %d)" % [avec_os.size(), corps.size()])
	_verifier(not corps.any(func(c: Node3D) -> bool: return equarrisseur.a_depecer(c) or c.has_node("SigneDepecage")),
		"aucun ne se dépèce, aucun ne porte le signe du couteau")
	var sac: Inventaire = root.get_node("Joueur").inventaire
	for lui: Node3D in corps:
		_poser(lui.global_position + Vector3(1.2, 0.0, 0.0))
		await _secondes(1.5)
		if not is_instance_valid(lui):
			continue
		var avant := sac.compter("os_long")
		if not lui.butin.is_empty():
			root.find_child("ButinJoueur", true, false).fouiller(lui)
			await _secondes(0.5)
		if is_instance_valid(lui):
			_verifier(lui.butin.is_empty() and not lui.has_node("SigneButin") and not lui.has_node("SigneDepecage"),
				"fouillé : ni losange, ni autre signe ; %d os longs de plus" % (sac.compter("os_long") - avant))
		if _etape() != "02_la_porte/os_des_morts":
			break


# À pied par les chemins, la porte du donjon ouverte avec F, puis F devant le coffre.
func _ouvrir_le_coffre() -> void:
	var coffre: Node3D = _acte.get_parent().get_node("CoffrePersonnel")
	var la: Variant = _ecran.ou_aller()
	_verifier(la is Vector3 and Acte.a_plat(la, coffre.global_position) < 1.0, "le repère est sur le coffre (%s)" % la)
	var arrive: bool = await MarcheAuClavier.par_les_chemins(_heros, coffre.global_position, "jusqu'au coffre", 60.0,
		func() -> bool: return coffre.a_portee())
	_verifier(arrive and coffre.a_portee(), "à pied, dans le donjon, jusqu'au coffre (%s)" % _heros.global_position.snappedf(0.1))
	await MarcheAuClavier.touche(self, "fouiller")
	await _secondes(0.5)
	_verifier(coffre.fenetre.est_ouverte(), "F : le coffre s'ouvre")
	coffre.fenetre.fermer()


# --- Quête 3 : jusqu'à Isaure ------------------------------------------------------------

func _vers_isaure() -> void:
	await _secondes(1.0)
	var la: Variant = _ecran.ou_aller()
	_verifier(la is Vector3, "quête 3 : l'écran montre Isaure (%s) — « %s »" % [la, _ecran.objectif_ecrit()])
	var t := await _marcher("03_le_village_vide/isaure", 2.5)
	var dite: String = _histoire.replique("pnj_marchande_armes")
	_verifier(_etape() == "03_le_village_vide/sac" and dite != "", "Isaure, trouvée en %.0f s : « %s » (%s)" % [t, dite.replace("\n", " / "), _etape()])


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
	if ligne.begins_with("[vagues] ") or ligne.begins_with("[porte] ") or ligne.begins_with("[histoire] la porte") or ligne.begins_with("[histoire] étape ") or ligne.begins_with("[histoire] quête "):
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
