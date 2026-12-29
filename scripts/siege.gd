extends Node3D
## =============================================================================
## siege.gd — Le siège du château : dix vagues, trois portes, un coffre à défendre
## =============================================================================
## Système « siege » (data/systemes.json), posé par chateau_cassable.gd ; réglages dans
## data/siege.json. Il ne commence que si le joueur le lance : deux clics droits sur la
## cloche de la cour, ou /siege. Une minute d'alerte, puis les vagues, avec une pause
## entre deux pour réparer. Chaque groupe annonce sa porte avant d'arriver.
##
## Gagné : la dernière vague est battue, et un coffre attend près de la cloche
## ("recompense", CHOIX PROVISOIRE). Perdu : le coffre personnel est détruit, le
## joueur tombe, ou le jeu est quitté (le siège commencé est écrit dans la partie ; relu
## sans être fini, il compte comme une défaite).
##
## Les ennemis visent le coffre par une mission (mission.gd), sauf ceux qui visent le héros.

signal commence
signal vague_commencee(numero: int)
signal fini(gagne: bool)

enum Etat { CALME, ALERTE, VAGUE, PAUSE }

const Apparition := preload("res://scripts/apparition.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const CoffreDeCamp := preload("res://scripts/coffre_de_camp.gd")
const Compagnie := preload("res://scripts/compagnie.gd")
const MortDuChef := preload("res://scripts/mort_du_chef.gd")
const Mission := preload("res://scripts/mission.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const OuvreurDeMurs := preload("res://scripts/ouvreur_de_murs.gd")
const RetourAuSpawn := preload("res://scripts/retour_au_spawn.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const DONNEES := "res://scripts/bdd/data/siege.json"
const GROUPE := &"siege"
const OR := Color("#c9a24a")
const PAR_RANG := 4
const ECART := 1.5          # m entre deux ennemis au départ
const COINCE_S := 8.0       # sans avancer : replacé sur la carte des chemins
const CHOIX_S := 1.0         # entre deux regards d'un infernal sur son chemin
const CORPS_S := 60.0        # le siège fini, le temps de les fouiller

var etat := Etat.CALME
var numero := 0             # la vague en cours, ou la prochaine pendant une pause
var reglages: Dictionary
var chateau: Node3D         # chateau_cassable.gd

var _attente := 0.0         # secondes avant la suite, en alerte et en pause
var _a_venir: Array[Dictionary] = []  # groupes pas encore annoncés
var _en_approche: Array[Dictionary] = []  # groupes annoncés : {"groupe", "dans", "reste": [ids]}
var _vivants: Array[Node] = []
var _dernier_groupe: Array[Node] = []
var _corps: Array[Node] = []  # à fouiller jusqu'à la vague suivante
var compagnie: Compagnie    # les mercenaires
var _cible: Node3D
var _barre: BarreBoss
var _titre: Label
var _annonce: Tween
var _confirmer := 0.0       # secondes pour le second clic sur la cloche
var _ouvreur: OuvreurDeMurs
var _choix_dans := 0.0
var _tues := 0
var _duree := 0.0


func _init(le_chateau: Node3D) -> void:
	chateau = le_chateau
	name = "Siege"


func _ready() -> void:
	add_to_group(GROUPE)
	reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	_ouvreur = OuvreurDeMurs.new(chateau, reglages["ouvre_les_murs"])
	_barre = BarreBoss.new()
	_barre.colorer(OR)
	add_child(_barre)
	_titre = _nouveau_titre()
	chateau.cloche.rendre_cliquable(_texte_de_la_cloche, _cliquer_la_cloche)
	get_node("/root/Joueur").personnage.pv_change.connect(_sur_pv_du_heros)
	Commandes.ajouter("siege", "le siège du château (N : à la vague N, stop : arrêter sans rien perdre)", commande)
	compagnie = Compagnie.new(self)
	add_child(compagnie)
	_poser_la_recompense.call_deferred()  # gagnée avant de quitter, pas encore prise
	_perdre_s_il_a_ete_quitte()


func en_cours() -> bool:
	return etat != Etat.CALME


func ennemis_vivants() -> Array[Node]:
	return _vivants.filter(_est_debout)


## La vie du coffre à défendre.
func cible() -> Node3D:
	return _cible


# --- Commencer -------------------------------------------------------------------------

func _texte_de_la_cloche() -> String:
	if en_cours():
		return ""
	return "encore une fois, et le siège commence" if _confirmer > 0.0 else "sonner la cloche, pour lancer le siège"


func _cliquer_la_cloche() -> bool:
	var non := empechement()
	if non != "":
		_dire(non)
		return false
	if _confirmer > 0.0:
		_confirmer = 0.0
		return commencer()
	_confirmer = float(reglages["confirmer_s"])
	_dire("%d vagues attaquent le château. Clique encore la cloche pour commencer." % reglages["vagues"].size())
	return true


func _process(delta: float) -> void:
	_confirmer = maxf(_confirmer - delta, 0.0)


## Pourquoi il ne peut pas commencer maintenant, "" s'il peut.
func empechement() -> String:
	if en_cours():
		return "Le siège a déjà commencé."
	if not get_node("/root/Joueur").personnage.est_vivant():
		return "Pas maintenant."
	for vagues: Node in get_tree().get_nodes_in_group("vagues"):
		if vagues.en_cours():
			return "Finis d'abord la vague en cours."
	for boss: Node in get_tree().get_nodes_in_group("boss"):
		if boss.has_method("en_combat") and boss.en_combat():
			return "Pas pendant un combat de boss."
	if coffre_a_defendre(get_tree()) == null:
		return "Il n'y a pas de coffre à défendre."
	if _vivants.any(_est_debout):
		return "Il reste des ennemis du dernier siège."
	return ""


func commencer(a_la_vague := 1) -> bool:
	if empechement() != "":
		return false
	_vivants.clear()
	_retirer_les_corps()
	numero = clampi(a_la_vague, 1, reglages["vagues"].size())
	_tues = 0
	_duree = 0.0
	for porte: Node in chateau.portes.values():
		porte.fermer()
	_cible = CibleDeMission.poser(coffre_a_defendre(get_tree()), "Ton coffre", int(reglages["vie_du_coffre"]), float(reglages["coffre_rayon_m"]))
	_barre.definir(_cible.nom, _cible.pv_max)
	_barre.visible = true
	_cible.touchee.connect(func(pv: int, _de: Node3D) -> void: _barre.actualiser(pv))
	_cible.detruite.connect(func(_de: Node3D) -> void: perdre("coffre"))
	_changer(Etat.ALERTE, float(reglages["alerte_s"]))
	_ecrire(true)
	_noter("commence à la vague %d" % numero)
	chateau.cloche.sonner()
	_annoncer("Le siège commence", "Ils arrivent dans %d secondes" % roundi(_attente))
	commence.emit()
	return true


static func coffre_a_defendre(arbre: SceneTree) -> Node3D:
	# Celui de la cour : la maison peut en avoir un aussi (maison.gd).
	for coffre: Node3D in arbre.get_nodes_in_group("coffre_personnel"):
		if not coffre.has_meta("place"):
			return coffre
	return null


func _changer(voulu: Etat, attente := 0.0) -> void:
	etat = voulu
	_attente = attente


# --- Les vagues ------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if etat == Etat.CALME:
		return
	_duree += delta
	_vivants = _vivants.filter(_est_debout)
	if etat == Etat.VAGUE:
		_mener_la_vague(delta)
		return
	_attente -= delta
	if _attente <= 0.0:
		_lancer_la_vague()


# Sans type : un ennemi retiré du jeu ne passerait pas.
static func _est_debout(ennemi) -> bool:
	return is_instance_valid(ennemi) and ennemi.est_vivant()


func _lancer_la_vague() -> void:
	_retirer_les_corps()
	_changer(Etat.VAGUE)
	_a_venir.assign(reglages["vagues"][numero - 1]["groupes"].duplicate(true))
	_dernier_groupe.clear()
	_noter("vague %d" % numero)
	compagnie.nouvelle_vague(numero)
	vague_commencee.emit(numero)
	_annoncer_le_suivant("Vague %d sur %d" % [numero, reglages["vagues"].size()])


func _mener_la_vague(delta: float) -> void:
	_dernier_groupe = _dernier_groupe.filter(_est_debout)
	for approche: Dictionary in _en_approche:
		approche["dans"] -= delta
		if approche["dans"] <= 0.0 and not approche["reste"].is_empty() and _vivants.size() < _debout_max():
			_faire_entrer(approche)  # un par image : pas d'à-coup
			break
	_en_approche = _en_approche.filter(func(a: Dictionary) -> bool: return not a["reste"].is_empty())
	if _en_approche.is_empty() and _dernier_groupe.size() <= int(reglages["reste_avant"]) and not _a_venir.is_empty():
		_annoncer_le_suivant()
	elif _en_approche.is_empty() and _a_venir.is_empty() and _vivants.is_empty():
		_finir_la_vague()
	_debloquer()
	_choix_dans -= delta
	if _choix_dans <= 0.0:
		_choix_dans = CHOIX_S
		_ouvrir_des_murs()


func _debout_max() -> int:
	return int(reglages["vagues"][numero - 1]["debout_max"])


# Le prochain groupe, et ceux qui partent avec lui.
func _annoncer_le_suivant(titre := "") -> void:
	var cotes: Array[String] = []
	_dernier_groupe.clear()
	while not _a_venir.is_empty() and (cotes.is_empty() or _a_venir[0].get("avec", false)):
		var groupe: Dictionary = _a_venir.pop_front()
		if groupe.has("tombe") and _fiche(groupe["tombe"]).is_empty():
			continue  # l'infernal n'est pas encore dans ce jeu
		var reste: Array[String] = []
		for id: String in groupe.get("ennemis", {}):
			for i in int(groupe["ennemis"][id]):
				reste.append(id)
		if groupe.has("tombe"):
			reste.append(groupe["tombe"])
		_en_approche.append({"groupe": groupe, "dans": float(reglages["annonce_s"]), "reste": reste, "rang": 0})
		var cote: String = reglages["entrees"][groupe["par"]]["nom"] if groupe.has("par") else "du ciel"
		if groupe.has("par") and cotes.is_empty():
			compagnie.defendre(chateau.portes[reglages["entrees"][groupe["par"]]["porte"]])
		if not cote in cotes:
			cotes.append(cote)
	if cotes.is_empty():
		return
	var ou := cotes[0] if cotes.size() == 1 else ", ".join(cotes.slice(0, -1)) + " et " + cotes[-1]
	_noter("vague %d, ils arrivent %s" % [numero, ou])
	chateau.cloche.sonner()
	_annoncer(titre, "Ils arrivent %s" % ou)


func _faire_entrer(approche: Dictionary) -> void:
	var id: String = approche["reste"].pop_front()
	var groupe: Dictionary = approche["groupe"]
	var fiche := _fiche(id)
	if fiche.is_empty():
		push_warning("siege.json : pas d'ennemi « %s » dans ce jeu" % id)
		return
	var ennemi := Apparition.creer(fiche["pnj"])
	var rang: int = approche["rang"]
	approche["rang"] += 1
	var navigation := Navigation.pour(self)
	if groupe.has("par"):
		var entree: Dictionary = reglages["entrees"][groupe["par"]]
		var depart := Vector3(entree["depart"][0], 0.0, entree["depart"][1])
		var vers: Vector3 = chateau.portes[entree["porte"]].global_position - depart
		vers.y = 0.0
		vers = vers.normalized()
		depart += vers.cross(Vector3.UP) * (rang % PAR_RANG - (PAR_RANG - 1) / 2.0) * ECART - vers * (rang / PAR_RANG) * ECART
		ennemi.position = navigation.au_plus_pres(depart) + Vector3.UP * 0.05
	else:
		ennemi.position = navigation.au_plus_pres(_cible.global_position + Vector3(-20, 0, 0)) + Vector3.UP * 0.05
	ennemi.set_meta("poste_bulle", true)          # pas de réapparition (ennemi.gd)
	ennemi.set_meta("origine", "siège, vague %d" % numero)
	add_child(ennemi)
	_preparer(ennemi, id, fiche, groupe)
	if groupe.has("tombe") and ennemi.has_method("sortir"):
		ennemi.sortir()  # infernal.gd
	_vivants.append(ennemi)
	_dernier_groupe.append(ennemi)


# Un ennemi de pnjs.json ({"pnj": id}), ou un nom de siege.json (« brute », « chef ») fait à
# partir de lui. "sinon" dit qui le remplace s'il n'est pas dans ce jeu ; {} : personne.
func _fiche(id: String) -> Dictionary:
	var fiche: Dictionary = reglages.get(id, {"pnj": id})
	if not Catalogue.obtenir_pnj(fiche["pnj"]).is_empty():
		return fiche
	return _fiche(fiche["sinon"]) if fiche.has("sinon") else {}


## Où ils vont arriver, pour la carte : [x, z] de chaque porte annoncée.
func marques() -> Array[Vector2]:
	var liste: Array[Vector2] = []
	for approche: Dictionary in _en_approche:
		if approche["groupe"].has("par"):
			var porte: Node3D = chateau.portes[reglages["entrees"][approche["groupe"]["par"]]["porte"]]
			liste.append(Vector2(porte.global_position.x, porte.global_position.z))
	return liste


func _preparer(ennemi: CharacterBody3D, id: String, special: Dictionary, groupe: Dictionary) -> void:
	var role: Dictionary = reglages["roles"].get(id, {}).merged(special)
	ennemi.renforcer((1.0 + float(reglages["montee"]["vie"]) * (numero - 1)) * float(special.get("vie", 1.0)),
		(1.0 + float(reglages["montee"]["degats"]) * (numero - 1)) * float(special.get("degats", 1.0)))
	if special.has("nom"):
		ennemi.personnage.definir_nom(special["nom"])
	if special.has("echelle"):
		ennemi.modele_racine.scale = Vector3.ONE * float(special["echelle"])
	ennemi.distance_abandon = 0.0
	ennemi.inebranlable = special.get("inebranlable", ennemi.inebranlable)
	if id in ["brute", "chef"] or ennemi.has_method("sortir"):
		ennemi.set_meta("geant", true)  # les mercenaires le blessent peu (compagnie.gd)
	ennemi.set_meta("chef", special.get("mort", "roche") if id == "chef" else "")  # comment il meurt
	ennemi.set_meta("porte_x", float(role.get("porte_x", 1.0)))  # porte_du_chateau.gd
	ennemi.mort.connect(_sur_mort.bind(ennemi))
	if role.get("vise", "coffre") == "coffre":
		Mission.donner(ennemi, _cible, role).suivante = _retour_au_coffre
		if role.get("ouvre_les_murs", false):
			ennemi.set_meta("ouvre", groupe)
	else:
		ennemi.distance_detection = 10000.0
		ennemi.rejoindre(0.0)


# Le mur ouvert, il revient au coffre ; null une fois le coffre détruit : au héros.
func _retour_au_coffre(_ennemi: Node3D) -> Node3D:
	return _cible if Mission.tient(_cible) else null


func _sur_mort(ennemi: Node) -> void:
	_tues += 1
	_corps.append(ennemi)
	if ennemi.get_meta("chef") != "":
		MortDuChef.jouer(self, ennemi, ennemi.get_meta("chef"))
		compagnie.mourir_avec_le_chef(ennemi)


func _retirer_les_corps() -> void:
	_retirer_les_vieux_corps(_corps)
	_corps.clear()


func _retirer_les_vieux_corps(corps: Array) -> void:
	for un in corps:
		if is_instance_valid(un):
			un.queue_free()


# Arrêté sans raison, il est remis sur la carte des chemins, au plus près de lui.
func _debloquer() -> void:
	for ennemi: Node in _vivants:
		if ennemi.marche != null and ennemi.marche.coince > COINCE_S:
			ennemi.global_position = Navigation.pour(self).au_plus_pres(ennemi.global_position) + Vector3.UP * 0.05
			ennemi.marche.coince = 0.0
			get_node("/root/Debug").noter("château", "siège : %s était coincé, replacé" % get_node("/root/Debug").id_et_lieu(ennemi))


# Un infernal garde le chemin des portes tant qu'il vaut mieux qu'un mur à abattre.
func _ouvrir_des_murs() -> void:
	for ennemi: Node in _vivants:
		if not ennemi.has_meta("ouvre") or ennemi.marche == null or ennemi.marche.cible != _cible \
				or ennemi.marche.en_poursuite():
			continue
		var choix := _ouvreur.choisir(ennemi, _cible.global_position, ennemi.get_meta("ouvre"))
		if choix.is_empty():
			continue
		ennemi.marche.viser(choix["cible"])
		_noter("vague %d, un infernal s'en prend à %s (%s)" % [numero, choix["nom"], choix["pourquoi"]])
		_annoncer("", "Un infernal attaque le mur %s" % _cote_du_mur(choix["nom"]))
		chateau.cloche.sonner()


# « Mur_Nord_1 » : « du nord ». Celui de la grande tour : « Mur_Tour ».
static func _cote_du_mur(nom: String) -> String:
	return {"Nord": "du nord", "Sud": "du sud", "Est": "de l'est", "Ouest": "de l'ouest", "Tour": "de la grande tour"}.get(nom.get_slice("_", 1), "")


func _finir_la_vague() -> void:
	_noter("vague %d battue" % numero)
	if numero >= reglages["vagues"].size():
		_gagner()
		return
	numero += 1
	_changer(Etat.PAUSE, float(reglages["pause_s"]))
	_annoncer("Vague %d battue" % (numero - 1), "%d secondes pour réparer" % roundi(_attente))


# --- La fin ------------------------------------------------------------------------------

func _gagner() -> void:
	_noter("gagné en %d s : %d ennemis battus" % [roundi(_duree), _tues])
	_annoncer("Le château a tenu", "Ta récompense t'attend près de la cloche")
	var chateau_garde: Dictionary = get_node("/root/Sauvegarde").chateau
	if not chateau_garde.has("recompense"):
		chateau_garde["recompense"] = randi()
	_poser_la_recompense()
	_finir(true)


# Un seul coffre à la fois : il reste là jusqu'à ce que le joueur l'ait ouvert.
func _poser_la_recompense() -> void:
	var garde: Dictionary = get_node("/root/Sauvegarde").chateau
	if not garde.has("recompense") or has_node("Recompense"):
		return
	var coffre := CoffreDeCamp.new()
	coffre.name = "Recompense"
	coffre.nom = "coffre du siège"
	coffre.reglages = reglages["recompense"]
	var place: Array = reglages["recompense"]["place"]
	coffre.position = Vector3(place[0], chateau.cloche.global_position.y, place[1])
	coffre.rotation_degrees.y = 90.0
	add_child(coffre)
	coffre.graine = int(garde["recompense"])
	coffre.etat = CoffreDeCamp.Etat.OUVRABLE
	coffre.vide.connect(func() -> void:
		get_node("/root/Sauvegarde").chateau.erase("recompense")
		get_node("/root/Sauvegarde").demander_sauvegarde()
		coffre.name = "RecompensePrise"
		get_tree().create_timer(CORPS_S, false).timeout.connect(coffre.queue_free))


## [param pourquoi] : "coffre" ou "mort" (siege.json, "defaite"). Coffre détruit, ceux qui
## restent s'en prennent au héros.
func perdre(pourquoi: String) -> void:
	if not en_cours():
		return
	_noter("perdu à la vague %d (%s)" % [numero, pourquoi])
	_annoncer("Le château est tombé", _suite_d_une_defaite(pourquoi))
	_finir(false, pourquoi == "coffre")


func _finir(gagne: bool, ils_restent := false) -> void:
	_changer(Etat.CALME)
	_en_approche.clear()
	_a_venir.clear()
	if gagne:
		pass  # morts avec le chef
	elif ils_restent or not get_node("/root/Joueur").personnage.est_vivant():
		compagnie.mourir_avec_le_coffre()
	else:
		compagnie.renvoyer()
	if ils_restent:
		for ennemi: Node in _vivants:
			if is_instance_valid(ennemi) and ennemi.marche != null:
				ennemi.marche.viser(null)
	else:
		for ennemi: Node in _vivants:
			if is_instance_valid(ennemi):
				ennemi.queue_free()
		_vivants.clear()
	_barre.visible = false
	if is_instance_valid(_cible):
		_cible.get_parent().remove_child(_cible)
		_cible.queue_free()
	_ecrire(false)
	get_tree().create_timer(CORPS_S, false).timeout.connect(_retirer_les_vieux_corps.bind(_corps.duplicate()))
	fini.emit(gagne)


# Ce que la défaite prend. Rend la phrase à montrer.
func _suite_d_une_defaite(pourquoi: String) -> String:
	if not reglages["defaite"][pourquoi]:
		return "Ton coffre est intact"
	var sauvegarde := get_node("/root/Sauvegarde")
	if sauvegarde.coffre.cases().is_empty():
		return "Ton coffre était vide"
	sauvegarde.coffre.vider()
	return "Tout ce que contenait ton coffre est perdu"


func _sur_pv_du_heros(pv: int, _pv_max: int) -> void:
	if pv <= 0 and en_cours():
		RetourAuSpawn.quand_sombre(self, perdre.bind("mort"))


# --- La partie ------------------------------------------------------------------------------

func _ecrire(ouvert: bool) -> void:
	chateau.enregistrer()
	var sauvegarde := get_node("/root/Sauvegarde")
	if ouvert:
		sauvegarde.chateau["siege"] = numero
	else:
		sauvegarde.chateau.erase("siege")
	sauvegarde.demander_sauvegarde()


## Ce que le menu Échap dit avant de laisser partir.
func avis_de_depart() -> String:
	return "Le siège n'est pas fini.\nSi tu pars maintenant, il est perdu%s." % (
		",\net ton coffre personnel est vidé" if reglages["defaite"]["quitter"] else "")


func _perdre_s_il_a_ete_quitte() -> void:
	var sauvegarde := get_node("/root/Sauvegarde")
	if not sauvegarde.chateau.has("siege"):
		return
	numero = int(sauvegarde.chateau["siege"])
	_noter("perdu à la vague %d (quitter)" % numero)
	_annoncer("Tu as quitté le siège : il est perdu", _suite_d_une_defaite("quitter"))
	_ecrire(false)


# --- À l'écran et au journal -------------------------------------------------------------------

func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("château", "siège : " + texte)


func _dire(texte: String) -> void:
	var butin := ToucheFouiller.butin_joueur(self)
	if butin != null:
		butin.message(texte, Color.WHITE)


func _nouveau_titre() -> Label:
	var couche := CanvasLayer.new()
	couche.layer = 5
	add_child(couche)
	var titre := Label.new()
	titre.set_anchors_preset(Control.PRESET_CENTER_TOP)
	titre.offset_left = -500.0
	titre.offset_right = 500.0
	titre.offset_top = 170.0
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	titre.add_theme_font_size_override("font_size", 28)
	titre.add_theme_constant_override("outline_size", 8)
	titre.add_theme_color_override("font_outline_color", Color.BLACK)
	titre.add_theme_color_override("font_color", OR.lightened(0.3))
	titre.modulate.a = 0.0
	titre.add_to_group(BarreBoss.GROUPE_DESSOUS)
	couche.add_child(titre)
	return titre


func _annoncer(haut: String, bas: String) -> void:
	_titre.text = "\n".join([haut, bas].filter(func(l: String) -> bool: return l != ""))
	if _annonce != null:
		_annonce.kill()
	_annonce = _titre.create_tween()
	_annonce.tween_property(_titre, "modulate:a", 1.0, 0.25)
	_annonce.tween_interval(4.0)
	_annonce.tween_property(_titre, "modulate:a", 0.0, 0.6)


## Réponse à /siege.
func commande(arguments: PackedStringArray) -> String:
	if not arguments.is_empty() and arguments[0].to_lower() == "stop":
		if not en_cours():
			return "Aucun siège en cours."
		_noter("arrêté à la vague %d" % numero)
		_finir(false)
		return "Siège arrêté : rien n'est perdu."
	var depart := 1
	if not arguments.is_empty():
		if not arguments[0].is_valid_int() or int(arguments[0]) < 1 or int(arguments[0]) > reglages["vagues"].size():
			return "Usage : /siege, /siege 5, /siege stop"
		depart = int(arguments[0])
	var non := empechement()
	if non != "":
		return non
	commencer(depart)
	return "Le siège commence à la vague %d." % depart
