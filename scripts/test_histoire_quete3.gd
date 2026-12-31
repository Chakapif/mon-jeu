extends SceneTree
## =============================================================================
## test_histoire_quete3.gd — Quête 3 : du chemin à la trappe, en suivant le repère
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_quete3.gd
## Sans aucune option, comme un joueur neuf.
## Sur la vraie carte d'essai : Isaure parle, Gaspard aussi, et son étal s'ouvre au clic
## suivant ; à pied jusqu'à la halte, le chauffeur parle, puis propose le départ, que le
## héros laisse. Il part du chemin au sud de la
## forteresse et marche (des pas de 0,6 m, au sol) vers ce que l'écran lui montre, rien
## d'autre. Les étapes doivent venir dans l'ordre (route, tables, portes, plancher), chacune
## finie près de son repère, sans qu'une en saute une autre ; l'objectif dit le geste, sans
## point cardinal ; à la trappe, l'enfant sort.
## Code 1 si échec.
## Essai ciblé, avec aides : il vérifie que les étapes s'enchaînent, pas qu'un joueur y arrive.
## Aides : héros immortel, quête prise à son début (preparer), placé près de Gaspard et au chemin,
## pas posés au sol. Il s'arrête quand l'enfant est rendu à Isaure.

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const EcranHistoire := preload("res://scripts/histoire/ecran_histoire.gd")
const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
const Village := preload("res://scripts/histoire/acte1a/village_vide.gd")
const MarcheAuClavier := preload("res://scripts/marche_au_clavier.gd")
const DEPART := Vector3(90, 0, 45)  # le chemin, au sud de la forteresse
const PAS_M := 0.6  # par dixième de seconde : le pas de course
const ORDRE := ["route", "tables", "portes", "plancher"]
const GESTES := {"tables": "table", "portes": "porte", "plancher": "trappe"}
const CARDINAUX := ["nord", "sud", "est", "ouest"]

var _echecs := 0
var _histoire: Node
var _ecran: Node
var _acte: Node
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
	_histoire.deroulement.preparer(3)
	var dite: String = _histoire.replique("pnj_marchande_armes")
	_verifier(_etape() == "sac", "Isaure : « %s », Gaspard d'abord (%s)" % [dite, _etape()])
	await _le_sac()
	await _la_halte()
	_verifier(_etape() == "route", "on prend la route (%s)" % _etape())
	_poser(DEPART)
	await _secondes(1.0)
	await _marcher()
	_finir()


func _pnj(id_pnj: String) -> Node3D:
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		if str(pnj.get("id_pnj")) == id_pnj:
			return pnj as Node3D
	return null


# Le premier clic : il parle, l'étape est faite. Le suivant ouvre son étal, avec le sac de 40 cases.
func _le_sac() -> void:
	var dialogue: Node = current_scene.get_node("Dialogue")
	var boutique: Node = current_scene.get_node("Boutique")
	var gaspard := _pnj("pnj_marchand")
	_poser(gaspard.global_position + Vector3(1.5, 0, 0))
	await _secondes(0.6)
	var repere: Variant = _ecran.ou_aller()
	_verifier(repere is Vector3 and Acte.a_plat(repere, gaspard.global_position) < 3.0, "le repère est sur Gaspard")
	dialogue._ouvrir(gaspard)
	await _secondes(0.3)
	_verifier("sacs plus grands" in dialogue.texte.text and _etape() == "halte", "Gaspard : « %s »" % dialogue.texte.text.replace("\n", " / "))
	dialogue.fermer()
	dialogue._ouvrir(gaspard)
	await _secondes(0.3)
	_verifier(boutique.est_ouvert() and boutique._pnj == gaspard, "le clic suivant ouvre son étal")
	_verifier(root.get_node("Joueur").marchand.stock.has("sac_40"), "il y vend le sac de 40 cases")
	boutique.fermer()


# À pied de la cour au quai ; le chauffeur parle, puis son départ s'ouvre, et le héros peut rester.
func _la_halte() -> void:
	var dialogue: Node = current_scene.get_node("Dialogue")
	var gare: Node = get_first_node_in_group("gare")
	var chauffeur: Node3D = gare.chauffeur
	_verifier(await MarcheAuClavier.par_les_chemins(_heros, chauffeur.global_position, "jusqu'à la halte", 90.0,
		func() -> bool: return _heros.global_position.distance_to(chauffeur.global_position) < 2.5), "à pied, de Gaspard à la halte du train")
	dialogue._ouvrir(chauffeur)
	await _secondes(0.3)
	_verifier("Personne n'est monté" in dialogue.texte.text and _etape() == "route", "le chauffeur : « %s »" % dialogue.texte.text.replace("\n", " / "))
	dialogue.fermer()
	dialogue._ouvrir(chauffeur)
	await _secondes(0.3)
	_verifier(gare.fenetre.est_ouverte() and gare.etat == gare.Etat.A_QUAI, "le clic suivant propose le départ ; le train attend")
	gare.fenetre.fermer()
	await _secondes(0.3)


# Le héros marche vers ce que l'écran montre (ou_aller), sans rien savoir d'autre du village.
func _marcher() -> void:
	var village: Village = _acte.village
	var vues: Array[String] = []
	var but: Variant = null
	var immobile := 0.0
	var marche := 0.0
	var pos := _heros.global_position
	while marche < 400.0:
		var etape := _etape()
		if vues.is_empty() or vues[-1] != etape:
			if not vues.is_empty():
				var fin: float = Acte.a_plat(pos, but) if but is Vector3 else -1.0
				_verifier(fin >= 0.0 and fin <= 32.0, "%s finie à %.1f m de son repère" % [vues[-1], fin])
			vues.append(etape)
			await _secondes(0.6)  # le repère suit le héros au quart de seconde
			_lire_l_objectif(etape)
		if village.etat == Village.Etat.SORT:
			break
		var la: Variant = _ecran.ou_aller()
		if not (la is Vector3):
			_verifier(false, "%s : l'écran ne montre rien où aller" % etape)
			return
		but = la
		var avant := pos
		pos = pos.move_toward(Vector3(la.x, pos.y, la.z), PAS_M)
		_poser(pos)
		pos = _heros.global_position
		marche += Acte.a_plat(avant, pos)
		immobile = immobile + 0.1 if Acte.a_plat(avant, pos) < 0.05 else 0.0
		if immobile > 3.0:
			_verifier(false, "%s : sur le repère (%.0f, %.0f) depuis 3 s, rien ne se passe" % [etape, la.x, la.z])
			return
		await _secondes(0.1)
	print("        étapes vues : ", vues, ", %.0f m de marche" % marche)
	_verifier(vues == ORDRE, "les étapes dans l'ordre, aucune sautée : %s" % [vues])
	_verifier(village.etat == Village.Etat.SORT and village.enfant.visible,
		"à la trappe, l'enfant sort (%.1f m de la trappe)" % Acte.a_plat(_heros.global_position, village.trappe.global_position))
	await _ramener_l_enfant(village)
	for quoi in ["les tables", "les portes", "la trappe"]:
		_verifier(_lignes.any(func(l: String) -> bool: return ("village vide : " + quoi) in l), "au journal : « village vide : %s »" % quoi)


# L'enfant sorti, le héros court vers ce que l'écran montre, presque aussi vite qu'en jeu : la forge
# d'Isaure, ou l'enfant s'il s'est arrêté. Il doit arriver avec lui.
func _ramener_l_enfant(village: Village) -> void:
	await _secondes(3.0)
	var ecrit: String = _ecran.objectif_ecrit()
	_verifier(village.etat == Village.Etat.SUIT and "Emmène l'enfant chez Isaure" in ecrit, "l'enfant suit : « %s »" % ecrit)
	var pos := _heros.global_position
	var marche := 0.0
	var arrets := 0
	var suivait := true
	while _etape() == "plancher" and marche < 700.0:
		var la: Variant = _ecran.ou_aller()
		if not (la is Vector3):
			break
		if village.etat == Village.Etat.ATTEND and suivait:
			arrets += 1
			await _secondes(0.6)
			_verifier("s'est arrêté" in _ecran.objectif_ecrit(), "il s'arrête : « %s »" % _ecran.objectif_ecrit())
		suivait = village.etat != Village.Etat.ATTEND
		var avant := pos
		pos = pos.move_toward(Vector3(la.x, pos.y, la.z), 0.95)
		_poser(pos)
		pos = _heros.global_position
		marche += maxf(Acte.a_plat(avant, pos), 0.1)
		await _secondes(0.1)
	print("        jusqu'à la forge : %.0f m, il s'est arrêté %d fois" % [marche, arrets])
	_verifier(_etape() == "retour" and root.get_node("Joueur").histoire.sait("sauve:enfant"), "suivre le repère ramène l'enfant à Isaure (%s)" % _etape())


# Ce qu'on lit sous la minimap : le geste, la chose, et pas de point cardinal au village.
func _lire_l_objectif(etape: String) -> void:
	var ecrit: String = _ecran.objectif_ecrit()
	var ou: String = _ecran.endroit()
	print("        %s : « %s » — « %s »" % [etape, ecrit, ou])
	if not GESTES.has(etape):
		return
	var etape_d: Dictionary = _histoire.deroulement.etape_en_cours()
	# La flèche de l'écran (« à 25 m, au sud ») n'est pas de la fiche : on lit l'objectif et son « ou ».
	var dit := (ecrit + " " + str(etape_d.get("ou", ""))).to_lower()
	_verifier(GESTES[etape] in dit and "approche-toi" in dit, "%s : l'objectif dit quoi faire et à quoi (%s)" % [etape, ecrit])
	var sans := true
	for mot: String in CARDINAUX:
		if (" " + mot + " ") in (" " + dit.replace(",", " ").replace(".", " ") + " "):
			sans = false
	_verifier(sans, "%s : pas de point cardinal (« %s »)" % [etape, dit])
	var choses: Array = {"tables": _acte.village.tables, "portes": _acte.village.portes, "plancher": [_acte.village.trappe]}[etape]
	var la: Variant = _ecran.ou_aller()
	var proche: Node3D = null
	for chose: Node3D in choses:
		if proche == null or Acte.a_plat(_heros.global_position, chose.global_position) < Acte.a_plat(_heros.global_position, proche.global_position):
			proche = chose
	_verifier(la is Vector3 and Acte.a_plat(la, proche.global_position) < 0.2 and etape_d.get("repere") is Array,
		"%s : le repère est sur la %s la plus proche, à %.0f m" % [etape, GESTES[etape], Acte.a_plat(_heros.global_position, proche.global_position)])


func _au_journal(ligne: String) -> void:
	_lignes.append(ligne)
	if ligne.begins_with("[histoire]"):
		print("        journal : ", ligne)


func _poser(ou: Vector3) -> void:
	var y: Variant = PlaceDeCombat.terrain(_acte, Vector3(ou.x, 60.0, ou.z))
	_heros.global_position = Vector3(ou.x, (y + 0.3) if y != null else _heros.global_position.y, ou.z)
	_heros.velocity = Vector3.ZERO


func _etape() -> String:
	var d = _histoire.deroulement
	var q: String = d.quete_en_cours().get("id", "aucune")
	return str(d.etape_en_cours().get("id", "aucune")) if q == "03_le_village_vide" else q


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _finir() -> void:
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
