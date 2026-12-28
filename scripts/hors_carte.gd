extends Node
## =============================================================================
## hors_carte.gd — Qui passe sous la carte y est ramené
## =============================================================================
## Sortir de la carte est un défaut du jeu, pas une défaite. Sous « hors_carte_y »
## (data/reglages.json), bien plus bas que tout le terrain :
##   - le héros revient au point de départ, sans rien perdre ;
##   - un ennemi revient à son poste ; à la troisième chute il meurt : son poste
##     est au-dessus d'un trou, et une vague ne finirait jamais. Pas un boss.
## Aucun vol n'est surveillé : on ne regarde que la hauteur, pour que ni un vol
## plané, ni un tremplin, ni un passage sous les îles ne compte.
##
## Une ligne par chute dans le journal de partie, pour retrouver le trou :
##   [chute] hors de la carte : joueur, dernier sol (x, y, z), repris en (x, y, z)
##
## Système « hors_carte » (data/systemes.json). Éteint, seul un héros protégé par
## /immortel est ramené. Posé par main.gd.

const Ennemi := preload("res://scripts/ennemi.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const MESSAGE := "Sorti de la carte : retour au départ"
const DUREE_MESSAGE := 4.0
const RONDE_ENNEMIS := 0.5  # secondes entre deux regards sur les ennemis
const CHUTES_MAX := 3       # pour un même ennemi

var _avant_ronde := 0.0


func _physics_process(delta: float) -> void:
	var allume := Catalogue.systeme_actif("hors_carte")
	for joueur: CharacterBody3D in get_tree().get_nodes_in_group("joueur"):
		# Mort, c'est la scène de la mort qui le ramène.
		if _est_sorti(joueur) and joueur.get_node("CombatJoueur").est_vivant() \
				and (allume or get_node("/root/Joueur").personnage.immortel):
			_ramener_le_heros(joueur)
	_avant_ronde -= delta
	if not allume or _avant_ronde > 0.0:
		return
	_avant_ronde = RONDE_ENNEMIS
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if ennemi is Ennemi and ennemi.est_vivant() and not Coulisses.y_est(ennemi) and _est_sorti(ennemi):
			_ramener_l_ennemi(ennemi)


# Retient au passage le dernier sol où il a posé les pieds.
func _est_sorti(corps: CharacterBody3D) -> bool:
	if corps.is_on_floor():
		corps.set_meta("dernier_sol", corps.global_position)
	return corps.global_position.y < Catalogue.reglage("hors_carte_y")


func _ramener_le_heros(joueur: CharacterBody3D) -> void:
	var vol: Node3D = joueur.get_node("VolPlane")
	_noter("joueur", joueur, " en vol" if vol.actif() else "")
	vol.arreter()
	_poser(joueur, joueur.get_node("RetourAuSpawn")._point_de_depart())
	joueur.get_node("Ciblage").message(MESSAGE, DUREE_MESSAGE)


func _ramener_l_ennemi(ennemi: CharacterBody3D) -> void:
	var chutes: int = ennemi.get_meta("chutes", 0) + 1
	ennemi.set_meta("chutes", chutes)
	var condamne := chutes >= CHUTES_MAX and not ennemi.is_in_group("boss")
	_noter(get_node("/root/Debug").id_de(ennemi), ennemi, ", chute n° %d%s" % [chutes, " : il meurt" if condamne else ""])
	if condamne:
		ennemi.subir_degats(ennemi.personnage.obtenir_pv())
	else:
		_poser(ennemi, ennemi.poste)


func _poser(corps: CharacterBody3D, ou: Vector3) -> void:
	corps.global_position = ou
	corps.velocity = Vector3.ZERO
	corps.reset_physics_interpolation()  # saut, pas glissade


func _noter(qui: String, corps: CharacterBody3D, suite: String) -> void:
	var debug := get_node("/root/Debug")
	var sol: String = debug.lieu(corps.get_meta("dernier_sol")) if corps.has_meta("dernier_sol") else "inconnu"
	debug.noter("chute", "hors de la carte : %s, dernier sol %s, repris en %s%s" % [
		qui, sol, debug.lieu(corps.global_position), suite])
