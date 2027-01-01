extends Node
## =============================================================================
## frappes_talents.gd — Les sorts de l'arbre de talents : frapper au bon moment (#239)
## =============================================================================
## Posé par sorts_talents.gd, avec les mêmes règles : CombatJoueur garde les recharges, la
## mana et les gestes. Quatre sorts, dont tous les nombres sont dans capacites.json :
##   fleche_explosive       se plante, saute au bout de sa mèche ou dès qu'on rappuie
##   tir_en_eventail        plusieurs flèches écartées : de près, elles touchent toutes
##   coup_brutal_chevalier  long à lever ; étourdit plus celui qui prépare un gros coup
##   tourbillon_lames       il tourne, même en avançant, sans bouclier ni dash
##
## Les deux tirs partent de combat_joueur.gd (« projectile »), le coup brutal aussi
## (« frappe », puis controles_ennemi.gd). Ici : le second appui, le tourbillon, et l'arme
## qu'il faut avoir en main (« demande_arme »).
## Ce qu'on voit est dans signes_frappes.gd, qui suit les signaux.

signal tourbillon_commence(rayon: float)
signal tourbillon_fini
signal fleche_sautee(point: Vector3)

const Controles := preload("res://scripts/controles_ennemi.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Projectile := preload("res://scripts/projectile.gd")
const Signes := preload("res://scripts/signes_frappes.gd")
## En réaliste, là où beaux_sorts.gd est en place (comme sorts_talents.gd).
const SIGNES_REELS := "res://scripts/sorts_heros/signes_frapper.gd"

const FLECHE := "fleche_explosive"
const BRUTAL := "coup_brutal_chevalier"
const TOURBILLON := "tourbillon_lames"
const REFUS := {"distance": "Il faut un arc ou une arbalète", "contact": "Il faut une arme de corps à corps"}
const SON_DE_PASSE := "coup_rapide"
const SON_D_EXPLOSION := "bombe_feu_impact"

var _sorts: Node
var _combat: Node
var _joueur: CharacterBody3D
var _fleches: Array = []     # celles du dernier tir
var _fiche := {}             # le tourbillon en cours
var _reste := 0.0
var _avant_passe := 0.0
var _force := 0              # dégâts d'une passe
var _touches: Array = []     # [ennemi, dégâts, distance], pour le journal
var _ralentis: Array = []


func _ready() -> void:
	_sorts = get_parent()
	_combat = _sorts.get_parent()
	_joueur = _combat.get_parent()
	_poser_les_signes.call_deferred()


func _poser_les_signes() -> void:
	if is_inside_tree():
		add_child((load(SIGNES_REELS) if EffetsSorts.beaux_sorts(self) != null else Signes).new())


# --- Ce que CombatJoueur demande ----------------------------------------------

## Pourquoi cette capacité ne peut pas partir ("" : elle peut).
func refus(capacite: Dictionary) -> String:
	var demande: String = capacite.get("demande_arme", "")
	if demande == "":
		return ""
	var arme: Dictionary = Catalogue.obtenir_objet(get_node("/root/Joueur").personnage.equipement.obtenir("arme"))
	return "" if (arme.get("combat", "") == "distance") == (demande == "distance") else REFUS[demande]


## Fait l'effet de [param capacite]. Renvoie false s'il n'est pas d'ici.
func appliquer(capacite: Dictionary) -> bool:
	if capacite["effet"] != TOURBILLON:
		return false
	_tourner(capacite)
	return true


## Une flèche à mèche vient d'être tirée : elle remplace les autres, sauf celles de son éventail.
func suivre(fleche: Node3D) -> void:
	_fleches = _pas_sautees().filter(fleche.du_meme_tir) + [fleche]
	fleche.plantee.connect(_noter.bind("flèche explosive : plantée"))
	fleche.sautee.connect(_sur_explosion)


## Rappuyer sur [param id] fait sauter ce qui est planté du dernier tir. Vrai si c'est fait.
func fait_sauter(id: String) -> bool:
	if id != FLECHE:
		return false
	var plantees := _pas_sautees().filter(func(fleche: Node3D) -> bool: return fleche.est_plantee())
	for fleche: Node3D in plantees:
		_noter("flèche explosive : sautée à la demande")
		fleche.sauter()
	return not plantees.is_empty()


func _pas_sautees() -> Array:
	return _fleches.filter(func(fleche: Variant) -> bool: return is_instance_valid(fleche) and not fleche.is_queued_for_deletion())


## Vrai tant qu'il tourne : ni bouclier, ni dash, ni autre sort.
func tourne() -> bool:
	return not _fiche.is_empty()


## Le tourbillon le freine ; la pluie de flèches en barrage le plante sur place.
func facteur_vitesse() -> float:
	if _sorts.ultimes.en_barrage():
		return 0.0
	var libre: bool = not tourne() or get_node("/root/Joueur").talents.permet("tornade")
	return _sorts.communs.allure() * _sorts.sicaire.allure() * (1.0 if libre else float(_fiche["facteur_vitesse"]))


func _sur_explosion(point: Vector3) -> void:
	_jouer_un_son(SON_D_EXPLOSION, point)
	fleche_sautee.emit(point)


# --- Le tourbillon --------------------------------------------------------------

func _tourner(capacite: Dictionary) -> void:
	_fiche = capacite
	_reste = float(capacite["duree"])
	_avant_passe = _entre_deux() / 2.0
	_force = _combat._degats("degats")
	_touches = []
	_ralentis = []
	tourbillon_commence.emit(float(capacite["rayon"]))


func _entre_deux() -> float:
	return float(_fiche["duree"]) / int(_fiche["nombre"])


## Fini, étourdi ou mort : il s'arrête.
func finir_le_tourbillon() -> void:
	if not tourne():
		return
	_fiche = {}
	_combat._occupe = 0.0
	_joueur.reprendre_animation()
	_noter("tourbillon : %d coup%s" % [_touches.size(), "s" if _touches.size() > 1 else ""])
	Projectile.journaliser(get_tree(), TOURBILLON, null, _touches)
	tourbillon_fini.emit()


func _physics_process(delta: float) -> void:
	if not tourne():
		return
	_reste -= delta
	_avant_passe -= delta
	# Il reste occupé jusqu'au bout, même si CombatJoueur a déjà compté cette image.
	_combat._occupe = maxf(_combat._occupe, _reste)
	if _avant_passe <= 0.0:
		_avant_passe += _entre_deux()
		_passer()
	if _reste <= 0.0:
		finir_le_tourbillon()


# Chacun n'est ralenti qu'une fois : répété, un contrôle prend de moins en moins.
func _passer() -> void:
	_sorts.epee.aspirer()
	_jouer_un_son(SON_DE_PASSE, _joueur.global_position)
	for ennemi: Node3D in _sorts.ennemis_atteignables():
		if not _combat._a_portee(ennemi, float(_fiche["rayon"])) or not _combat._en_vue(ennemi):
			continue
		get_node("/root/Debug").annoncer_coup(TOURBILLON)
		var donnes := CoupDonne.porter(ennemi, _force)
		_touches.append([ennemi, donnes, _combat._distance(ennemi)])
		_combat.coup_porte.emit(ennemi, donnes)
		if ennemi in _ralentis or not ennemi.est_vivant():
			continue
		_ralentis.append(ennemi)
		var controles := Controles.de(ennemi)
		if controles != null:
			controles.ralentir(float(_fiche["ralentit_part"]), float(_fiche["ralentit_s"]))


func _jouer_un_son(nom: String, point: Vector3) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(nom, point)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("combat", message)
