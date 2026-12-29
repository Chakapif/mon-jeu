extends "res://scripts/metier_adresse.gd"
## =============================================================================
## equarrisseur.gd — Dépecer les corps : la dernière frappe décide de la matière
## =============================================================================
## Créé par metiers.gd. Un corps déjà fouillé (ou qui n'avait rien) se dépèce d'un
## clic droit bref, tout près. Achevé par le feu, il donne des os calcinés ; par la
## foudre, des os foudroyés ; à l'arme pendant qu'il est étourdi, des crânes intacts.
## Un boss, un gardien ou un dragon : de la moelle noire en plus.
##
## Un objet ou une porte sous la souris, un ennemi vivant, un corps à fouiller, un
## arbre ou un rocher tout proche passent avant. Réglages : data/metiers.json.

const GesteCoupe := preload("res://scripts/geste_coupe.gd")
const PanneauCoupe := preload("res://scripts/panneau_coupe.gd")
const SigneButin := preload("res://scripts/signe_butin.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const ControlesEnnemi := preload("res://scripts/controles_ennemi.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const FACON := &"facon_de_mort"
const DEPECE := &"depece"
const RECENSEMENT := 0.2  # s entre deux recherches de corps

var _corps_proches: Array = []  # à dépecer, à moins de « vue_m »
var _corps: Node3D              # celui qu'on dépèce
var _matiere := ""
var _acquis := {}
var _lieu := ""
var _attente := 0.0
var _tirage := RandomNumberGenerator.new()


func _init() -> void:
	name = "Equarrisseur"
	metier = "equarrisseur"


func configurer(joueur: CharacterBody3D, dialogue: Node, messages: Node) -> void:
	super(joueur, dialogue, messages)
	_tirage.randomize()
	_donnees.coup_donne.connect(_sur_coup)
	if dialogue != null:
		dialogue.clic_dans_le_vide.connect(_sur_clic)


# --- Comment il est mort ------------------------------------------------------------

func _sur_coup(cible: Node3D, sort: String, _voulu: int, _pris: int, evite: String, _critique: bool) -> void:
	if evite == CoupDonne.DEJA_MORT or not is_instance_valid(cible) or not cible.has_method("est_vivant"):
		return
	if cible.est_vivant():
		return
	cible.set_meta(FACON, facon_du_coup(sort, cible.has_meta(ControlesEnnemi.MORT_ETOURDI)))


## "feu", "foudre", "etourdi" ou "normal" (« facons » de metiers.json).
func facon_du_coup(sort: String, etourdi: bool) -> String:
	var element := str(Catalogue.obtenir_capacite(sort).get("element", ""))
	for facon: String in reglages["facons"]:
		if facon == element or sort in reglages["facons"][facon]["coups"]:
			return facon
	return "etourdi" if etourdi else "normal"


# Un ennemi tombé sans un coup du héros (chute, allié) : comme à l'arme.
func _fiche_de(corps: Node3D) -> Dictionary:
	return reglages["facons"][corps.get_meta(FACON, "normal")]


## Ce qu'on a d'office, avant toute coupe : {matière: quantité}.
func acquis_de(corps: Node3D) -> Dictionary:
	var fiche: Dictionary = reglages["unique"] if est_unique(corps) else reglages["acquis"]
	return {fiche["matiere"]: int(fiche["quantite"])}


func est_unique(corps: Node3D) -> bool:
	var regle: Dictionary = reglages["unique"]
	return corps.donnees.get("famille", "") in regle["familles"] or corps.donnees.get("rang", "") in regle["rangs"] \
		or regle["groupes"].any(func(groupe: String) -> bool: return corps.is_in_group(groupe))


# --- Les corps à dépecer ------------------------------------------------------------

# Sans type : le corps a pu être effacé depuis le dernier recensement. Pas ceux du combat
# final (« hors_carte ») : un sbire tombé n'est pas une carcasse, et le combat continue.
func a_depecer(corps) -> bool:
	return is_instance_valid(corps) and corps.is_inside_tree() and not corps.is_queued_for_deletion() \
		and corps.has_method("est_vivant") and not corps.est_vivant() and corps.get("butin") is Dictionary \
		and corps.butin.is_empty() and corps.get("donnees") is Dictionary and not corps.has_meta(DEPECE) \
		and corps.donnees.get("famille", "") not in reglages["sans_os"] and not corps.is_in_group("hors_carte")


func a_portee(corps: Node3D) -> bool:
	return corps.distance_bord(_joueur.global_position) <= float(reglages["portee_m"])


func _process(delta: float) -> void:
	if _joueur == null:
		return
	_attente -= delta
	if _attente <= 0.0:
		_attente = RECENSEMENT
		_corps_proches = get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
			return a_depecer(e) and e.distance_bord(_joueur.global_position) <= float(reglages["vue_m"]))
	_montrer_les_signes()


# Le même signe que pour fouiller ; un seul dit quoi faire, le plus proche.
func _montrer_les_signes() -> void:
	var proche: Node3D = null
	_corps_proches = _corps_proches.filter(a_depecer)
	for corps: Node3D in _corps_proches:
		if a_portee(corps) and (proche == null
				or corps.distance_bord(_joueur.global_position) < proche.distance_bord(_joueur.global_position)):
			proche = corps
	for corps: Node3D in _corps_proches:
		if corps == _corps:
			continue
		if not corps.has_node("SigneButin"):
			var fiche := _fiche_de(corps)
			var matiere: String = acquis_de(corps).keys()[0] if est_unique(corps) else fiche["matiere"]
			SigneButin.poser(corps, Catalogue.obtenir_objet(matiere)["rarete"],
				ToucheFouiller.invite("dépecer (%s)" % fiche["dit"]), 2.0 if corps.rayon_corps > 1.5 else 0.9)
		SigneButin.montrer_portee(corps, corps == proche and not au_travail())


## Le corps à dépecer le plus proche du curseur, à portée, ou null.
func corps_sous(point: Vector2) -> Node3D:
	var camera := get_viewport().get_camera_3d()
	var meilleur: Node3D = null
	var ecart := float(reglages["rayon_clic_pixels"])
	for corps: Node3D in _corps_proches.filter(a_depecer):
		var milieu := corps.global_position + Vector3.UP * 0.5
		if camera == null or not a_portee(corps) or camera.is_position_behind(milieu):
			continue
		var rayon := camera.unproject_position(milieu).distance_to(
			camera.unproject_position(milieu + camera.global_basis.x * corps.rayon_corps))
		var loin := maxf(point.distance_to(camera.unproject_position(milieu)) - rayon, 0.0)
		if loin < ecart:
			ecart = loin
			meilleur = corps
	return meilleur


# Avec le système « clic_ce_qui_est_vise », butin_joueur.gd dit à qui revient le clic.
func _sur_clic(point: Vector2) -> void:
	if au_travail() or _pris_par_un_autre(point):
		return
	var corps := corps_sous(point)
	if corps != null:
		depecer(corps)


func _pris_par_un_autre(point: Vector2) -> bool:
	if Catalogue.systeme_actif(_messages.SYSTEME_VISE):
		return _messages.premier_sous(point) != _messages.Vise.DEPOUILLE
	var arbre := get_tree().get_nodes_in_group(Bucheron.GROUPE).any(func(autre: Node) -> bool:
		return autre._joueur == _joueur and autre.clic_pour_un_arbre(point))
	return arbre or _ciblage != null and _ciblage.ennemi_sous(point) != null \
		or _messages.clic_pour_un_corps(point) or ToucheFouiller.sous(self, point) != null


# --- Le geste ------------------------------------------------------------------------

## Renvoie false (avec un message) si ce n'est pas possible.
func depecer(corps: Node3D) -> bool:
	if au_travail() or not a_depecer(corps) or not a_portee(corps) or not _donnees.personnage.est_vivant():
		return false
	var rang := Metiers.fiche_du_rang(self, metier)
	_matiere = _fiche_de(corps)["matiere"]
	_acquis = acquis_de(corps)
	var au_mieux := _acquis.duplicate()
	au_mieux[_matiere] = int(au_mieux.get(_matiere, 0)) + int(rang["coupes"]) * int(reglages["par_coupe"]["parfaite"])
	for id: String in au_mieux:
		if not _donnees.inventaire.peut_recevoir(id, au_mieux[id]):
			_messages.message("Sac plein : pas de place pour les os", RATE)
			return false
	var coupe := GesteCoupe.new(reglages["coupe"], int(rang["coupes"]), float(rang["jointure"]), _tirage)
	coupe.tranche.connect(_sur_tranche)
	SigneButin.retirer(corps)
	_corps = corps
	_lieu = get_node("/root/Debug").id_et_lieu(corps)
	_se_mettre_au_travail(coupe, PanneauCoupe.new(coupe, _matiere), corps.global_position, reglages["couteau"])
	_animer()
	return true


func _clic_droit(enfonce: bool) -> void:
	if enfonce:
		geste.trancher()


func _physics_process(delta: float) -> void:
	if not au_travail():
		return
	var pourquoi := _derange()
	if pourquoi != "":
		interrompre(pourquoi)
		return
	_faire_un_pas(delta)
	geste.avancer(delta)
	if geste.fini():
		_recolter()


func _dire_l_arret(pourquoi: String) -> String:
	return "dépeçage arrêté : %s, %s" % [_lieu, pourquoi]


func _sur_tranche(note: String) -> void:
	_son("coup_dague" if note != "ratee" else "encaisse", _joueur.global_position)


func _ranger() -> void:
	super()
	_corps = null


func _recolter() -> void:
	var notes: Array = geste.notes
	var gain := _acquis.duplicate()
	var points := 0
	for note: String in notes:
		gain[_matiere] = int(gain.get(_matiere, 0)) + int(reglages["par_coupe"][note])
		points += int(reglages["points_par_coupe"][note])
	var debug := get_node("/root/Debug")
	debug.noter("metier", "dépecé %s : %s, coupes %s" % [_lieu,
		_fiche_de(_corps)["dit"] if is_instance_valid(_corps) else "corps parti", ", ".join(notes)])
	if is_instance_valid(_corps):
		_corps.set_meta(DEPECE, true)
		debug.raconter(_corps, "dépecé", {"objet": _matiere, "quantite": gain.get(_matiere, 0)})
	_ranger()
	for id: String in gain:
		if gain[id] <= 0:
			continue
		var fiche := Catalogue.obtenir_objet(id)
		if not _donnees.inventaire.ramasser(id, gain[id]):
			debug.noter_objet("perdu", id, gain[id], "sac plein")
			_messages.message("Sac plein : %s perdu" % fiche["nom"], RATE)
			continue
		debug.noter_objet("dépecé", id, gain[id])
		_messages.message("+%d %s" % [gain[id], fiche["nom"]], Color(Catalogue.obtenir_rarete(fiche["rarete"])["couleur"]))
	JournalObjets.noter(gain, "corps dépecé")
	_son("butin", _joueur.global_position)
	_annoncer_le_rang(Metiers.gagner(self, metier, points))
	get_node("/root/Sauvegarde").demander_sauvegarde()
