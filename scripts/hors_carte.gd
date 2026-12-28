extends Node
## =============================================================================
## hors_carte.gd — Qui passe sous la carte y est ramené
## =============================================================================
## Sortir de la carte est un défaut du jeu, pas une défaite. Sous « hors_carte_y »
## (data/reglages.json), bien plus bas que tout le terrain :
##   - le héros revient sans rien perdre : au point de départ, ou au dernier sol
##     touché si la carte le demande (« hors_carte_dernier_sol », data/reglages.json).
##     S'il retombe aussitôt au même endroit, c'est le départ ;
##   - un ennemi revient à son poste ; à la troisième chute il meurt : son poste
##     est au-dessus d'un trou, et une vague ne finirait jamais. Pas un boss.
##     Si la carte blesse les ennemis qui tombent (« chute_ennemis »), il meurt dès
##     la première : le joueur l'a poussé dans le vide. Son corps est ramené aussi,
##     pour que son butin soit à portée.
## Aucun vol n'est surveillé : on ne regarde que la hauteur, pour que ni un vol
## plané, ni un tremplin, ni un passage sous les îles ne compte. Seule la
## longue-vue de MJ (vol_mj.gd) peut aller sous la carte : elle en revient seule.
##
## Une ligne par chute dans le journal de partie, pour retrouver le trou :
##   [chute] hors de la carte : joueur, dernier sol (x, y, z), repris en (x, y, z), retour au départ
##
## Système « hors_carte » (data/systemes.json). Éteint, seul un héros protégé par
## /immortel est ramené. Posé par main.gd.

const Ennemi := preload("res://scripts/ennemi.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const VolMJ := preload("res://scripts/vol_mj.gd")
const MESSAGE := "Sorti de la carte : %s"
const DUREE_MESSAGE := 4.0
const RONDE_ENNEMIS := 0.5  # secondes entre deux regards sur les ennemis
const CHUTES_MAX := 3       # pour un même ennemi
## « Aussitôt au même endroit », pour le retour au dernier sol touché.
const AUSSITOT := 10.0      # secondes, le temps de la chute compris
const MEME_ENDROIT := 5.0   # mètres

var _avant_ronde := 0.0


func _physics_process(delta: float) -> void:
	var allume := Catalogue.systeme_actif("hors_carte")
	for joueur: CharacterBody3D in get_tree().get_nodes_in_group("joueur"):
		# Mort, c'est la scène de la mort qui le ramène.
		if _est_sorti(joueur) and not _observe(joueur) and joueur.get_node("CombatJoueur").est_vivant() \
				and (allume or get_node("/root/Joueur").personnage.immortel):
			_ramener_le_heros(joueur)
	_avant_ronde -= delta
	if not allume or _avant_ronde > 0.0:
		return
	_avant_ronde = RONDE_ENNEMIS
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if ennemi is Ennemi and ennemi.est_vivant() and not Coulisses.y_est(ennemi) and _est_sorti(ennemi):
			_ramener_l_ennemi(ennemi)


# En vol avec la longue-vue. Rangée, il retombe : là, il est ramené comme un autre.
func _observe(joueur: CharacterBody3D) -> bool:
	var vol := joueur.get_node_or_null("VolMJ") as VolMJ
	return vol != null and vol.etat == VolMJ.Etat.VOL


# Retient au passage le dernier sol où il a posé les pieds.
func _est_sorti(corps: CharacterBody3D) -> bool:
	if corps.is_on_floor():
		corps.set_meta("dernier_sol", corps.global_position)
	return corps.global_position.y < Catalogue.reglage("hors_carte_y")


func _ramener_le_heros(joueur: CharacterBody3D) -> void:
	var vol: Node3D = joueur.get_node("VolPlane")
	var au_sol := _reprendre_au_dernier_sol(joueur)
	var retour := "retour au dernier sol touché" if au_sol else "retour au départ"
	_noter("joueur", joueur, "%s, %s" % [" en vol" if vol.actif() else "", retour])
	vol.arreter()
	_poser(joueur, joueur.get_meta("dernier_sol") if au_sol else joueur.get_node("RetourAuSpawn")._point_de_depart())
	joueur.get_node("Ciblage").message(MESSAGE % retour, DUREE_MESSAGE)


# Au dernier sol touché plutôt qu'au départ ? Pas deux fois de suite au même
# endroit : il y a sans doute un trou.
func _reprendre_au_dernier_sol(joueur: CharacterBody3D) -> bool:
	if Catalogue.reglage("hors_carte_dernier_sol") <= 0.0 or not joueur.has_meta("dernier_sol"):
		return false
	var sol: Vector3 = joueur.get_meta("dernier_sol")
	var image := Engine.get_physics_frames()
	var avant: Dictionary = joueur.get_meta("repris", {})
	if not avant.is_empty() and sol.distance_to(avant["sol"]) < MEME_ENDROIT \
			and image - int(avant["image"]) < AUSSITOT * Engine.physics_ticks_per_second:
		joueur.remove_meta("repris")
		return false
	joueur.set_meta("repris", {"sol": sol, "image": image})
	return true


func _ramener_l_ennemi(ennemi: CharacterBody3D) -> void:
	var chutes: int = ennemi.get_meta("chutes", 0) + 1
	ennemi.set_meta("chutes", chutes)
	var pousse := Catalogue.reglage("chute_ennemis") > 0.0
	var condamne := (pousse or chutes >= CHUTES_MAX) and not ennemi.is_in_group("boss")
	_noter(get_node("/root/Debug").id_de(ennemi), ennemi, ", chute n° %d%s" % [chutes, " : il meurt" if condamne else ""])
	_poser(ennemi, ennemi.get_meta("dernier_sol", ennemi.poste) if pousse and condamne else ennemi.poste)
	if condamne:
		get_node("/root/Debug").annoncer_coup("chute")
		ennemi.subir_degats(ennemi.personnage.obtenir_pv())


func _poser(corps: CharacterBody3D, ou: Vector3) -> void:
	corps.global_position = ou
	corps.velocity = Vector3.ZERO
	corps.reset_physics_interpolation()  # saut, pas glissade


func _noter(qui: String, corps: CharacterBody3D, suite: String) -> void:
	var debug := get_node("/root/Debug")
	var sol: String = debug.lieu(corps.get_meta("dernier_sol")) if corps.has_meta("dernier_sol") else "inconnu"
	debug.noter("chute", "hors de la carte : %s, dernier sol %s, repris en %s%s" % [
		qui, sol, debug.lieu(corps.global_position), suite])
