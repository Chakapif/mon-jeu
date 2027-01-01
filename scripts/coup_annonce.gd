extends Node
## =============================================================================
## coup_annonce.gd — Le gros coup d'un ennemi ordinaire, annoncé au sol
## =============================================================================
## Pour tout ennemi qui a un « geste_annonce » dans pnjs.json : au contact, il
## lève son arme, un cercle se dessine, et le coup s'abat sur ce qui y est resté.
## Jaune, le bouclier l'arrête ; non paré, ce coup doré étourdit (coup_dore.gd) ;
## rouge, il faut s'écarter. Un contrôle
## (controles_ennemi.gd) l'arrête avant, un coup simple non.
##
## Un chef enchaîne : « suite » est la liste de ses coups, joués l'un après l'autre ;
## chacun ne dit que ce qu'il change à la fiche. « puis_s » : secondes avant le suivant.
## « geste » : son animation, sinon celle de ses coups simples. « nom » : son nom au journal.
##
## Ici, ce qui décide ; le cercle, le geste et les sons sont dans
## signes_coup_annonce.gd. Système « controles ».

signal commence
## [param abattu] : faux s'il a été arrêté.
signal fini(abattu: bool)
## Son gros coup n'a touché personne : il est ouvert pendant [param duree] secondes.
signal ouvert(duree: float)

const NOM := "CoupAnnonce"
const GROUPE := "coups_annonces"  # ceux qui lèvent leur arme en ce moment
const HAUTEUR_TOUCHEE := 2.0
const Etourdissement := preload("res://scripts/etourdissement.gd")
const CoupDore := preload("res://scripts/coup_dore.gd")
const Signes := preload("res://scripts/signes_coup_annonce.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const MurEntre := preload("res://scripts/mur_entre.gd")
const Cibles := preload("res://scripts/cibles_des_ennemis.gd")

var fiche: Dictionary       ## « geste_annonce » de pnjs.json, ou le coup de la suite
var annonce := 0.0          ## secondes avant que le coup s'abatte
var centre := Vector3.ZERO  ## le milieu du cercle

var _ennemi: CharacterBody3D
var _repos := 0.0    # il reprend son souffle : c'est le moment de frapper
var _attente := 0.0  # secondes avant le prochain gros coup
var _suite: Array = []
var _rang := 0       # dans la suite, du coup à venir


## Appelé par ennemi.gd. Sans gros coup dans sa fiche : rien.
static func poser(ennemi: Node) -> void:
	if ennemi.donnees["geste_annonce"].is_empty() or not Catalogue.systeme_actif("controles"):
		return
	var geste: Node = (load("res://scripts/coup_annonce.gd") as GDScript).new()
	geste.name = NOM
	ennemi.add_child(geste)


func _ready() -> void:
	_ennemi = get_parent()
	fiche = _ennemi.donnees["geste_annonce"]
	_suite = fiche.get("suite", [])
	_ennemi.gestes.append(self)
	_ennemi.mort.connect(annuler)
	add_child(Signes.new())


## Appelé par ennemi.gd au début de chaque image. Vrai : l'ennemi ne décide de
## rien cette fois.
func tenir(delta: float) -> bool:
	_attente = maxf(_attente - delta, 0.0)
	if _repos > 0.0:
		_repos = maxf(_repos - delta, 0.0)
		if _repos <= 0.0:
			_ennemi.fragilite = 1.0
		_rester_sur_place(delta)
		return true
	if annonce <= 0.0:
		if _attente > 0.0 or not _peut_commencer():
			return false
		_annoncer()
		return true
	if _ennemi.etat != _ennemi.Etat.ATTAQUE:  # le héros est mort
		annuler()
		return false
	annonce = maxf(annonce - delta, 0.0)
	_rester_sur_place(delta)
	if annonce <= 0.0:
		_abattre()
	return true


## Les animations que demande un « geste_annonce », suite comprise, pour que l'ennemi les charge.
static func clips(geste_annonce: Dictionary) -> Array:
	var clips := []
	for coup: Dictionary in [geste_annonce] + geste_annonce.get("suite", []):
		if coup.has("geste") and not coup["geste"] in clips:
			clips.append(coup["geste"])
	return clips


func tient() -> bool:
	return annonce > 0.0 or _repos > 0.0


## Vrai s'il levait son arme. Le prochain gros coup se fait attendre autant que
## si celui-ci était parti.
func annuler() -> bool:
	_repos = 0.0
	_ennemi.fragilite = 1.0
	if annonce <= 0.0:
		return false
	annonce = 0.0
	_attente = fiche["recharge_s"]
	remove_from_group(GROUPE)
	fini.emit(false)
	return true


## Un tir arrivé dans ses dernières [param fenetre_s] sur un coup qui se pare : il éclate
## avant de s'abattre, et l'ennemi reste ouvert comme après une parade. Vrai si c'est fait.
func detourner(fenetre_s: float) -> bool:
	if not fiche["parable"] or annonce <= 0.0 or annonce > fenetre_s:
		return false
	annonce = 0.0
	_attente = fiche["recharge_s"]
	_repos = float(fiche.get("repos_selon", {}).get("pare", fiche.get("repos_s", 0.0)))
	_ennemi._recharge = _ennemi.cadence_attaque
	remove_from_group(GROUPE)
	fini.emit(false)
	if fiche.get("ouvert_x", 1.0) > 1.0:
		_ennemi.fragilite = fiche["ouvert_x"]
		ouvert.emit(_repos)
	_noter("détourné d'un tir")
	return true


## Vrai si [param point] est dans le cercle dessiné.
func touche(point: Vector3) -> bool:
	var ecart := point - centre
	return Vector2(ecart.x, ecart.z).length() <= fiche["rayon_m"] and absf(ecart.y) <= HAUTEUR_TOUCHEE


# À la place d'un coup ordinaire, quand il en porterait un ; ou d'un peu plus loin, en
# poursuivant, si sa fiche dit « debut_m ».
func _peut_commencer() -> bool:
	if not _ennemi.etat in [_ennemi.Etat.ATTAQUE, _ennemi.Etat.POURSUITE] or _ennemi._impact_dans >= 0.0 or _ennemi._recharge > 0.0 \
			or not is_instance_valid(_ennemi._joueur) or not _ennemi._joueur_vivant():
		return false
	var ecart: Vector3 = _ennemi._joueur.global_position - _ennemi.global_position
	var distance := Vector2(ecart.x, ecart.z).length()
	var au_contact: bool = _ennemi.etat == _ennemi.Etat.ATTAQUE and distance <= _ennemi.portee_attaque
	if not au_contact and (distance > fiche.get("debut_m", 0.0) or not _ennemi._voit_joueur()):
		return false
	if au_contact and MurEntre.arrete(_ennemi, _ennemi._joueur):
		return false
	# Son tour en dernier : demandé et obtenu, il est pris.
	return absf(ecart.y) < HAUTEUR_TOUCHEE \
		and get_tree().get_node_count_in_group(GROUPE) < int(Catalogue.reglages_controles()["annonces"]["a_la_fois"]) \
		and _ennemi._son_tour(true, fiche["parable"])


func _annoncer() -> void:
	if not _suite.is_empty():
		fiche = _ennemi.donnees["geste_annonce"].merged(_suite[_rang], true)
		_rang = (_rang + 1) % _suite.size()
	var vers: Vector3 = _ennemi._joueur.global_position - _ennemi.global_position
	vers.y = 0.0
	centre = _ennemi.global_position + vers.normalized() * float(fiche["devant_m"])
	annonce = fiche["annonce_s"]
	add_to_group(GROUPE)
	_ennemi._changer_etat(_ennemi.Etat.ATTAQUE)
	_ennemi._regarder(vers)
	_noter("annoncé")
	if fiche.has("nom"):
		get_node("/root/Debug").noter_attaque(_ennemi, _nom(), annonce)
	commence.emit()


func _abattre() -> void:
	remove_from_group(GROUPE)
	_attente = fiche["recharge_s"]
	_repos = float(fiche.get("repos_s", 0.0))
	_ennemi._recharge = fiche.get("puis_s", _ennemi.cadence_attaque)
	_ennemi.coup_donne.emit()
	var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
	var rarete: String = _ennemi.rarete_de_reference()
	var suites := PackedStringArray()
	var blesse := false
	var arrete := false  # un bouclier l'a paré
	for joueur: Node3D in Cibles.touchables(_ennemi):
		var combat := joueur.get_node_or_null("CombatJoueur")
		if combat == null or not combat.est_vivant() or not touche(joueur.global_position):
			continue
		if MurEntre.arrete(_ennemi, joueur):
			suites.append("arrêté par un mur")
			continue
		# La part écrite est celle que perd le héros de référence, son armure comptée ;
		# elle suit la force de la vague. Sans référence sur cette carte : la part écrite.
		var part: float = fiche["degats_part"] if rarete == "" \
			else _ennemi.force * RegleDegats.avant_armure(fiche["degats_part"], rarete)
		var degats := roundi(maximum * _ennemi.part_du_gros_coup * part)
		var pare: bool = fiche["parable"] and combat.pare()
		suites.append("paré" if pare else "touché")
		blesse = blesse or not pare
		arrete = arrete or pare
		get_node("/root/Debug").annoncer_attaque(_ennemi, _nom())
		combat.recevoir_degats(degats, not fiche["parable"], _ennemi.personnage.obtenir_nom())
		if not is_instance_valid(joueur) or Cibles.est_un_allie(joueur):  # ni étourdi, ni signe à l'écran
			continue
		if fiche["parable"]:
			CoupDore.toucher(joueur, _nom(), _ennemi, pare)
		Etourdissement.sonner(joueur, fiche["etourdi_s"])
	# « repos_selon » : touché, il enchaîne ; esquivé, il s'ouvre un peu ; paré, longtemps, et
	# lui seul le rend fragile. Sans cette ligne, « repos_s » pour tous, fragile s'il a manqué.
	var selon: Dictionary = fiche.get("repos_selon", {})
	if not selon.is_empty():
		_repos = float(selon["touche" if blesse else "pare" if arrete else "esquive"])
	if not blesse and fiche.get("ouvert_x", 1.0) > 1.0:
		if arrete or selon.is_empty():
			_ennemi.fragilite = fiche["ouvert_x"]
		ouvert.emit(_repos)
	_noter("esquivé" if suites.is_empty() else ", ".join(suites))
	CoupEvite.juger(get_tree(), touche, _ennemi, _nom())
	fini.emit(true)


# Au journal de partie : annoncé, puis touché, paré ou esquivé. Arrêté, c'est
# controles_ennemi.gd qui l'écrit.
func _noter(suite: String) -> void:
	var debug := get_node("/root/Debug")
	debug.noter("combat", "%s de %s : %s" % [_nom(), debug.id_de(_ennemi), suite])


func _nom() -> String:
	return fiche.get("nom", "gros coup")


func _rester_sur_place(delta: float) -> void:
	_ennemi.velocity = Vector3(0.0,
		0.0 if _ennemi.is_on_floor() else _ennemi.velocity.y - _ennemi.gravite * delta, 0.0)
	_ennemi.move_and_slide()
