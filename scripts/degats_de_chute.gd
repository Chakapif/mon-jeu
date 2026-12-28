extends Node
## =============================================================================
## degats_de_chute.gd — Tomber de haut blesse le héros
## =============================================================================
## « chute_degats_par_m » points de vie par mètre (data/reglages.json), du point le
## plus haut de la chute jusqu'au sol, sans armure. Rien en dessous de
## « chute_sans_danger_m » : un saut normal monte à 1,56 m.
##
## Le vol ne blesse JAMAIS (règle de l'utilisateur) : du décollage au sol, quelles
## que soient la vitesse et la façon de se poser. Le départ d'un tremplin ou d'un
## canon est déjà un vol. Si le vol s'arrête tout seul (mur, eau), la chute qui
## suit en fait partie ; si le joueur ferme sa voile en l'air, on compte de là.
##
## Ne blessent pas non plus : tomber dans l'eau, descendre une pente ou un escalier
## en courant (jamais de vide sous les pieds), être déplacé d'un coup.
##
## La vie passe par Personnage.modifier_pv() : bruit, geste et /immortel suivent.
## Système « degats_de_chute » (data/systemes.json). Posé par main.gd.

## En une image, personne ne tombe d'autant (m) : il a été déplacé.
const SAUT_DE_POSITION := 3.0


## Où en est la chute d'un héros.
class Suivi:
	var haut := 0.0      # le point le plus haut depuis le dernier appui
	var avant := Vector3.ZERO
	var vide := false    # il y a eu du vide sous lui, plus que la hauteur sans danger
	var en_vol := false  # vol, ou chute qui le finit


var _suivis := {}  # héros -> Suivi


func _physics_process(_delta: float) -> void:
	for joueur: CharacterBody3D in get_tree().get_nodes_in_group("joueur"):
		if not _suivis.has(joueur):
			_suivis[joueur] = Suivi.new()
			joueur.get_node("VolPlane").vol_change.connect(_sur_vol.bind(joueur))
		_suivre(joueur, _suivis[joueur])


func _suivre(joueur: CharacterBody3D, suivi: Suivi) -> void:
	var ici := joueur.global_position
	var vol: Node3D = joueur.get_node("VolPlane")
	if suivi.avant.distance_to(ici) > SAUT_DE_POSITION:
		_recommencer(suivi, ici)
	suivi.avant = ici
	if vol.actif():
		_recommencer(suivi, ici)
		suivi.en_vol = true
	elif vol._dans_l_eau():
		_recommencer(suivi, ici)
	elif joueur.is_on_floor():
		if suivi.vide and not suivi.en_vol:
			_blesser(joueur, suivi.haut - ici.y)
		_recommencer(suivi, ici)
	else:
		suivi.haut = maxf(suivi.haut, ici.y)
		suivi.vide = suivi.vide or _vide_sous(joueur)


func _recommencer(suivi: Suivi, ici: Vector3) -> void:
	suivi.haut = ici.y
	suivi.vide = false
	suivi.en_vol = false


# Fermée par le joueur (la touche de saut), la voile ne protège plus.
func _sur_vol(en_vol: bool, joueur: CharacterBody3D) -> void:
	if not en_vol and Input.is_action_just_pressed("sauter"):
		_recommencer(_suivis[joueur], joueur.global_position)


func _vide_sous(joueur: CharacterBody3D) -> bool:
	var pieds := joueur.global_position + Vector3.UP * 0.1
	var requete := PhysicsRayQueryParameters3D.create(pieds,
		pieds + Vector3.DOWN * (Catalogue.reglage("chute_sans_danger_m") + 0.1),
		joueur.collision_mask, [joueur.get_rid()])
	return joueur.get_world_3d().direct_space_state.intersect_ray(requete).is_empty()


func _blesser(joueur: CharacterBody3D, hauteur: float) -> void:
	var stats: StatsVitales = joueur.get_node("StatsVitales")
	if stats.est_mort():
		return
	var debug := get_node("/root/Debug")
	# Le journal de combat (PR 325) : d'où vient cette perte.
	if debug.has_method("annoncer_attaque"):
		debug.annoncer_attaque("chute", "chute")
	var avant := stats.pv_courants
	stats.blesser(maxi(roundi(hauteur * Catalogue.reglage("chute_degats_par_m")), 1))
	debug.noter("chute", "chute de %d m, %d points de vie, reste %d" % [
		roundi(hauteur), avant - stats.pv_courants, stats.pv_courants])
