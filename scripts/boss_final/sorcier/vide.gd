extends "res://scripts/boss_final/sorcier/magie.gd"
## =============================================================================
## vide.gd — La magie du vide : il n'y a plus de haut ni de bas
## =============================================================================
## Rouge, l'IMPLOSION (« Effondrement gravitationnel » pour le joueur) : un point aspire, puis
## éclate. Jaune, l'ORBE : elle avale les tirs et vient sur le joueur ; parée, elle repart sur
## le Sorcier. Son grand sort, la BASCULE, revient tout le temps : c'est
## sorcier_neant.gd qui tient son horloge et terrain.gd qui retourne les dalles.

const Orbe := preload("res://scripts/boss_final/sorcier/orbe.gd")

var _centre: Vector3
var _coeur: Orbe
var _lueur: EffetZone  # au sol, sous celui qui doit parer
var _depart: Vector3
var _rendu: Orbe       # l'orbe parée, qui repart sur lui


func _init() -> void:
	allure = "vide"


func interrompre() -> void:
	super()
	if is_instance_valid(_rendu):
		_rendu.queue_free()  # son voyage s'arrête avec lui


# --- Rouge : l'implosion, « Effondrement gravitationnel » ----------------------------

func _zones_implosion(ici: Vector3) -> Array:
	return [zone_ronde(ici, a_sa_taille(reglages["implosion"], "rayon"))]


func _annoncer_implosion() -> void:
	annoncer_la_zone("implosion")
	_centre = _vise
	sorcier.jouer("grand_sort")
	# Son provisoire : Sauron crie « DESTRUCTION » (l'aspect de l'implosion ne change pas).
	if sorcier.sonner("cri_implosion", _centre):
		sorcier.noter("crie DESTRUCTION")


func _suivre_implosion(_part: float, delta: float) -> void:
	_aspirer(delta)


func _aspirer(delta: float) -> void:
	var fiche: Dictionary = reglages["implosion"]
	for joueur in vivants():
		var vers: Vector3 = (_centre - joueur.global_position) * Vector3(1, 0, 1)
		if vers.length() > 0.5 and vers.length() < float(fiche["portee_aspiration"]):
			joueur.move_and_collide(vers.normalized() * float(fiche["aspiration"]) * delta)


func _frapper_implosion() -> void:
	sonner("implosion", _centre)
	frapper_la_zone(reglages["implosion"], "implosion")


# --- Jaune : l'orbe ------------------------------------------------------------------

func _annoncer_orbe() -> void:
	_depart = sorcier.depart_des_sorts()
	_coeur = Orbe.new(reglages["orbe"]["rayon"], couleur("orbe"))
	montrer(_coeur)
	_coeur.global_position = _depart
	_lueur = eclairer_la_visee(float(reglages["orbe"]["lueur"]))
	sorcier.jouer("frappe")


func _suivre_orbe(part: float, _delta: float) -> void:
	if OutilsJoueur.vivant(_visee):
		# Il arrive toujours pile à la fin de l'annonce, où que coure le joueur.
		_coeur.global_position = _depart.lerp(_visee.global_position + Vector3.UP, part * part)
		_coeur.charger(part)
		_lueur.global_position = au_sol(_visee)
		_lueur.suivre(part)
		_avaler_les_tirs()


func _avaler_les_tirs() -> void:
	for tir: Node3D in get_tree().get_nodes_in_group("projectiles_joueur"):
		if tir.global_position.distance_to(_coeur.global_position) <= float(reglages["orbe"]["avale_a"]):
			tir.queue_free()
			_coeur.rayon *= 1.15


func _frapper_orbe() -> void:
	sonner("orbe", _coeur.global_position)
	laisser_finir(_lueur)
	if not OutilsJoueur.vivant(_visee):
		effacer_les_dessins()
	elif pare(_visee, reglages["orbe"]["erreur"]):
		sorcier.noter("orbe paré")
		_rendu = _coeur
		_dessins.erase(_rendu)
		var retour := _rendu.create_tween()
		retour.tween_property(_rendu, "global_position",
			sorcier.global_position + Vector3.UP * sorcier.taille * 0.5, reglages["orbe"]["retour_s"])
		retour.tween_callback(_rendre_l_orbe)
	else:
		effacer_les_dessins()
		punir(_visee, reglages["orbe"]["erreur"])


func _rendre_l_orbe() -> void:
	_rendu.eclater(sorcier.taille * 0.5)
	_rendu = null
	sorcier.jouer("touche")
	sorcier.subir_degats(ceili(sorcier.personnage.obtenir_pv_max() * float(reglages["orbe"]["part_de_vie"])))
