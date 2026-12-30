extends Node
## =============================================================================
## talents_communs.gd — La branche « Pour tous » : poignards et survie
## =============================================================================
## Posé par sorts_talents.gd. Le soin, la mana et les trois poignards ne sont que des
## nombres de data/talents.json ; ici, ce qui demande un geste de plus :
##   poignard_fidele   il revient dans la main et frappe au retour
##   elan              une esquive réussie fait courir plus vite un instant
##   garde_vive        un coup paré rend un peu de mana
##
## Tout ce qui rend de la mana, dans toutes les branches, passe par rendre_mana() : une
## réserve qui se remplit lentement (« mana_rendue » de talents.json). Quoi qu'il choisisse,
## un héros qui enchaîne ses sorts finit donc par vider sa barre.

const CoupEvite := preload("res://scripts/coup_evite.gd")
const Projectile := preload("res://scripts/projectile.gd")

const POIGNARD := "lancer_poignards"

var _combat: Node
var _joueur: CharacterBody3D
var _donnees: Node
var _talents: RefCounted
var _elan := 0.0          # s
var _avant_la_mana := 0.0
var _reserve := 0.0       # part de la barre qui peut encore être rendue
var _miettes := 0.0       # moins d'un point, gardé pour la fois suivante


func _ready() -> void:
	_combat = get_parent().get_parent()
	_joueur = _combat.get_parent()
	_donnees = get_node("/root/Joueur")
	_talents = _donnees.talents
	var evite := CoupEvite.de(_joueur)
	if evite != null:
		evite.evite.connect(_sur_esquive)


func _physics_process(delta: float) -> void:
	_elan = maxf(_elan - delta, 0.0)
	_avant_la_mana = maxf(_avant_la_mana - delta, 0.0)
	var regle: Dictionary = Catalogue.arbre_talents().get("mana_rendue", {})
	_reserve = minf(_reserve + float(regle.get("par_s", 0.0)) * delta, float(regle.get("au_plus", 0.0)))


## Ce que devient son allure en ce moment.
func allure() -> float:
	return _talents.reglage("elan", "vitesse") if _elan > 0.0 else 1.0


func _sur_esquive(_par: Node, _attaque: String, _sort: String) -> void:
	if _talents.permet("elan"):
		_elan = _talents.reglage("elan", "duree_s")
		_noter("élan : il court")


## Le bouclier vient d'arrêter un coup.
func a_pare() -> void:
	if not _talents.permet("garde_vive") or _avant_la_mana > 0.0:
		return
	_avant_la_mana = _talents.reglage("garde_vive", "entre_deux_s")
	rendre_mana(_talents.reglage("garde_vive", "part"), "garde vive")


## Rend [param part] de la barre de mana, dans la limite de la réserve. [param raison], au
## journal ; "" : rien n'y est écrit. Renvoie les points rendus.
func rendre_mana(part: float, raison: String) -> int:
	part = minf(part, _reserve)
	_reserve -= part
	var voulue: float = part * _combat.stats.mana_max + _miettes
	var rendue := floori(voulue)
	_miettes = voulue - rendue
	if rendue > 0:
		_combat.stats.restaurer_mana(rendue)
	if raison != "":
		_noter("%s : %d de mana" % [raison, rendue])
	return rendue


## Le poignard [param lame] part : fidèle, il reviendra de ce qu'il touche.
func armer(lame: Projectile, capacite: Dictionary) -> void:
	if capacite.get("id", "") == POIGNARD and _talents.permet("poignard_fidele"):
		lame.coup_porte.connect(_revenir.bind(lame.degats, capacite), CONNECT_ONE_SHOT)


# Il repart de derrière l'ennemi vers la main : lui, puis ceux qui sont sur le chemin.
func _revenir(ennemi: Node3D, _degats: int, force: int, capacite: Dictionary) -> void:
	var main := _joueur.global_position + Vector3.UP * 1.2
	var ici := ennemi.global_position + Vector3.UP * 1.2
	var vers := (main - ici) * Vector3(1.0, 0.0, 1.0)
	if vers.length() < 1.0:
		return
	var retour := Projectile.new()
	var rayon: float = ennemi.rayon_corps if "rayon_corps" in ennemi else 0.5
	retour.position = ici - vers.normalized() * (rayon + 0.8)
	retour.direction = (main - retour.position).normalized()
	retour.vitesse = float(capacite["vitesse_projectile"]) * 1.4
	retour.portee = retour.position.distance_to(main)
	retour.degats = maxi(roundi(force * _talents.reglage("poignard_fidele", "part")), 1)
	retour.perce = true
	retour.chemin_modele = capacite.get("modele", "")
	retour.sort = POIGNARD
	retour.tireur = _joueur.get_rid()
	retour.coup_porte.connect(_combat.coup_porte.emit)
	retour.add_to_group("projectiles_joueur")
	_joueur.get_parent().add_child.call_deferred(retour)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("talents", message)
