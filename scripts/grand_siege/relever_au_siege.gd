extends RefCounted
## =============================================================================
## relever_au_siege.gd — Mort au grand siège : le héros se relève dans la gorge, la nuit recommence
## =============================================================================
## Décision de l'utilisateur (01/01/2027) : au siège, on ne rentre pas au château et on ne refait pas toute la quête,
## seulement la nuit. La carte ne se recharge pas : mesuré chez un joueur, remettre la nuit en place prend moins d'une
## seconde, la recharger dix-sept. Appelé par histoire/relever_sur_place.gd, qui surveille le temps et les erreurs, et
## recharge la carte si ceci ne finit pas.
##   - la nuit perdue : tout ce qui vit dans la gorge repart de zéro (nuit.gd, recommencer()), ce que l'histoire y a posé s'en
##     va (Gaspard, son fils, Roland) et son étape est relancée ; ce qu'elle a noté est oublié (refaire_la_quete.gd) ;
##   - la nuit gagnée : rien ne se rejoue, il est relevé à l'entrée, et l'aube continue.
## Ce que le héros a gagné est à lui. Ce qui ne se donne qu'une fois reste donné (gains_fixes.gd).

const SurPlace := preload("res://scripts/histoire/relever_sur_place.gd")


static func possible(arbre: SceneTree) -> bool:
	return nuit_de(arbre) != null and arbre.current_scene.has_meta(SurPlace.D_ORIGINE)


static func nuit_de(arbre: SceneTree) -> Node3D:
	var nuit: Variant = arbre.current_scene.get("nuit") if arbre.current_scene != null else null
	return nuit if nuit is Node3D and is_instance_valid(nuit) and nuit.has_method("recommencer") else null


## Vrai : elle se rejoue. Faux : l'aube est là, elle est gagnée.
static func a_refaire(nuit: Node3D) -> bool:
	return nuit.acte != nuit.Acte.AUBE


## L'écran est noir. [param apres] : la partie que sauvegarde.gd vient d'écrire. Vrai quand la gorge est prête à être vue ;
## faux, la carte se recharge. Chaque attente donne signe de vie (relever_sur_place.gd, _trop_tard()).
static func relever(arbre: SceneTree, apres: Dictionary) -> bool:
	var debut := Time.get_ticks_msec()
	var carte := arbre.current_scene
	var nuit := nuit_de(arbre)
	var heros := arbre.get_first_node_in_group("joueur") as CharacterBody3D
	if not SurPlace._poser_le_heros_a_terre(arbre, heros):
		return false
	for groupe: String in ["projectiles_ennemis", "projectiles_joueur"]:
		for tir: Node in arbre.get_nodes_in_group(groupe):
			tir.queue_free()
	for i in 2:  # ce qui attendait le noir, et se fait à la fin de l'image
		await arbre.process_frame
	while SurPlace.muette and not SurPlace.annulee:
		await arbre.process_frame
	if SurPlace._trop_tard(arbre, carte) or not is_instance_valid(nuit):
		return false
	var rejouee := a_refaire(nuit)
	var retires: Array[String] = []
	if rejouee:
		if not _nuit_neuve(arbre, carte, nuit, apres, retires):
			return false
	elif not arbre.root.get_node("Sauvegarde").rendre_le_coup_mortel(apres):
		return false
	_poser_a_l_entree(nuit, heros)
	for i in 3:
		await arbre.physics_frame
		if SurPlace._trop_tard(arbre, carte) or not is_instance_valid(nuit):
			return false
	var histoire := arbre.root.get_node_or_null("Histoire")
	if rejouee and histoire != null:
		histoire.carte_ouverte()
	var bon: bool = not rejouee or nuit.attente() and nuit.heure < 1.0 and nuit.vivants().is_empty() \
		and nuit.defenseurs.all(func(d: Node3D) -> bool: return d.debout())
	arbre.root.get_node("Debug").noter("siege", "relevé dans la gorge sans recharger la carte : %s, %d ms, %d restes retirés (%s)%s" % [
		"la nuit recommence" if rejouee else "la nuit est déjà gagnée", Time.get_ticks_msec() - debut, retires.size(), ", ".join(retires),
		"" if bon else " ; PAS COMME NEUVE, la carte se recharge"])
	return bon


# Vrai si tout est allé au bout : une erreur de script s'arrête en route, et rend faux.
static func _nuit_neuve(arbre: SceneTree, carte: Node, nuit: Node3D, apres: Dictionary, retires: Array[String]) -> bool:
	var histoire := arbre.root.get_node_or_null("Histoire")
	if histoire != null:
		histoire.retirer_de_la_carte()
		histoire._oublier_ce_qui_se_disait()
	if not SurPlace._retirer_les_restes(arbre, carte, retires) or not arbre.root.get_node("Sauvegarde").rendre_le_coup_mortel(apres):
		return false
	arbre.root.get_node("Sons").finir_la_scene()  # le cor et le mur qui tombe ne sonnent pas dans la nuit neuve
	var finie := [false]  # recommencer() le dit à sa dernière ligne
	nuit.nuit_recommencee.connect(func() -> void: finie[0] = true, CONNECT_ONE_SHOT)
	nuit.recommencer()
	return finie[0] and SurPlace._ramener_les_habitants(carte, histoire)


static func _poser_a_l_entree(nuit: Node3D, heros: CharacterBody3D) -> void:
	var ou: Array = nuit.reglages["depart"]
	heros.global_position = Vector3(ou[0], ou[1], ou[2])
	heros.velocity = Vector3.ZERO
	heros.reset_physics_interpolation()
