extends Node
## =============================================================================
## monde_hostile.gd — Le monde essaie d'éliminer le Soldat du futur
## =============================================================================
## Tant que son malus agit (soldat_du_futur.gd, malus_actif()), le temps passé au même endroit
## monte en paliers (« monde_hostile.paliers_s », soldat_du_futur.json). Sortir de la zone fait
## redescendre d'un palier ; reposer le fusil remet tout à zéro. Rien ne vise une autre façon
## de jouer. Tout ce que tente le monde se voit venir et s'esquive.
##
## Palier 1 : les ennemis des environs se tournent vers lui, même ceux qui dormaient.
## Les paliers 2 et 3 viendront ensuite ; ils sont déjà comptés et écrits au journal.

var palier := 0
var _soldat: Node
var _joueur: Node3D
var _temps := 0.0        # secondes de malus dans la zone
var _ancre := Vector3.ZERO
var _avant_tentative := 0.0
var _actif := false


func _init(soldat: Node) -> void:
	name = "MondeHostile"
	_soldat = soldat


func _fiche() -> Dictionary:
	return _soldat.reglages["monde_hostile"]


func _physics_process(delta: float) -> void:
	if _joueur == null:
		_joueur = _soldat.get("_joueur")
		if _joueur == null:
			return
	var actif: bool = _soldat.malus_actif()
	if actif != _actif:
		_actif = actif
		if not actif:
			_remettre_a_zero("le fusil est reposé")
		else:
			_ancre = _joueur.global_position
	if not actif:
		return
	_temps += delta
	if _ancre.distance_to(_joueur.global_position) > float(_fiche()["zone_m"]):
		_changer_de_zone()
	var voulu := _palier_du_temps(_temps)
	if voulu != palier:
		_monter(voulu, "%d s au même endroit" % roundi(_temps))
	if palier >= 1:
		_avant_tentative -= delta
		if _avant_tentative <= 0.0:
			_avant_tentative = float(_fiche()["palier_1"]["entre_s"])
			_tourner_les_ennemis()


func _palier_du_temps(secondes: float) -> int:
	var n := 0
	for seuil: float in _fiche()["paliers_s"]:
		if secondes >= seuil:
			n += 1
	return n


# Une autre zone : un palier de moins, et le temps repart du début de ce palier.
func _changer_de_zone() -> void:
	_ancre = _joueur.global_position
	var seuils: Array = _fiche()["paliers_s"]
	var nouveau := maxi(palier - 1, 0)
	_temps = 0.0 if nouveau == 0 else float(seuils[nouveau - 1])
	if nouveau != palier:
		_monter(nouveau, "changement de zone")


func _monter(nouveau: int, cause: String) -> void:
	_noter("palier %d (avant %d) : %s" % [nouveau, palier, cause])
	palier = nouveau
	_avant_tentative = 0.0


func _remettre_a_zero(cause: String) -> void:
	if palier > 0 or _temps > 0.0:
		_noter("palier 0 (avant %d) : %s" % [palier, cause])
	palier = 0
	_temps = 0.0


## Pour aller droit à un palier (commande de la liste privée) : le temps y est posé.
func aller_au_palier(n: int) -> String:
	if not _soldat.malus_actif():
		return "Le monde ne s'en prend qu'au Soldat, fusil en main."
	var seuils: Array = _fiche()["paliers_s"]
	n = clampi(n, 0, seuils.size())
	_temps = 0.0 if n == 0 else float(seuils[n - 1])
	_ancre = _joueur.global_position
	_monter(n, "commande")
	return "Palier %d." % n


# Palier 1 : ceux qui sont là se tournent vers lui, même endormis.
func _tourner_les_ennemis() -> void:
	var fiche: Dictionary = _fiche()["palier_1"]
	var venus := 0
	var proches := 0
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		if not ennemi is Node3D or not ennemi.has_method("rejoindre"):
			continue
		if (ennemi as Node3D).global_position.distance_to(_joueur.global_position) > float(fiche["rayon_m"]):
			continue
		proches += 1
		if ennemi.rejoindre(float(fiche["acharnement_s"])):
			venus += 1
	if venus > 0:
		_noter("palier 1, tentative : %d ennemi(s) sur %d à moins de %.0f m se tournent vers lui" % [venus, proches, fiche["rayon_m"]])


func _noter(message: String) -> void:
	if is_inside_tree():
		get_node("/root/Debug").noter("monde_hostile", message)
