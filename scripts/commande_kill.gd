extends RefCounted
## =============================================================================
## commande_kill.gd — /kill : tuer d'un coup, pour tester plus vite
## =============================================================================
## La cible choisie, sinon tous les ennemis à « kill_rayon_m » du joueur
## (data/reglages.json ; 0, comme sur la carte de jeu : commande éteinte).
## Ils meurent du premier coup : ni palier, ni moment intouchable, ni relevé ne les sauve.
## Un combat à étapes finit alors comme s'il était gagné, jamais à moitié :
##   « fin_gagnee » d'une cible (boss final) : la fonction qui gagne son combat ;
##   evenement_manche.gd : Cethiel et le dragon volant ;
##   tous les autres : achever(), qui lève ce qui les protège puis frappe une fois.
## Animation, butin, expérience, quêtes et vagues suivent. Un mannequin ne meurt jamais.

const Coulisses := preload("res://scripts/coulisses.gd")
const Mannequin := preload("res://scripts/mannequin.gd")


static func executer(arbre: SceneTree) -> String:
	if Catalogue.reglage("kill_rayon_m") <= 0.0:
		return "/kill est éteint sur cette carte"
	var ciblage := arbre.get_first_node_in_group("ciblage")
	var cible: Node3D = ciblage.cible_actuelle() if ciblage != null else null
	var vises: Array = [cible] if cible != null else _ennemis_autour(arbre)
	var evenement := arbre.get_first_node_in_group("evenement_manche")
	if vises.is_empty() and evenement != null:
		vises = evenement.dragons_du_combat()  # l'un des deux peut s'être retiré au loin
	var tues := 0
	arbre.root.get_node("Joueur").assaut.essai = true
	var debout := {}  # « nom (raison) », une fois chacun
	if cible == null:  # la foule du grand siège n'est pas faite de nœuds (flot.gd)
		for foule in arbre.get_nodes_in_group("foule_simple"):
			var ici: Vector3 = arbre.get_first_node_in_group("joueur").global_position
			tues += foule.faucher(func(ou: Vector3) -> bool: return ou.distance_to(ici) <= Catalogue.reglage("kill_rayon_m"), "/kill")
	# Un combat final à portée : le gagner emporte tout ce qu'il a posé autour (œufs, oursins).
	var gagne := vises.filter(func(e: Node) -> bool: return "fin_gagnee" in e and e.fin_gagnee.is_valid())
	if not gagne.is_empty():
		vises = gagne.slice(0, 1)
	for ennemi in vises:
		var nom: String = ennemi.personnage.obtenir_nom()
		if ennemi is Mannequin:
			debout["%s (un mannequin ne meurt jamais)" % nom] = true
			continue
		arbre.root.get_node("Debug").annoncer_coup("/kill")
		arbre.root.get_node("Debug").noter("kill", nom)
		if "fin_gagnee" in ennemi and ennemi.fin_gagnee.is_valid():
			ennemi.fin_gagnee.call()
		elif evenement != null and evenement.tient(ennemi):
			evenement.tuer_par_commande(ennemi)
		else:
			achever(ennemi)
		tues += 1
	var phrases := []
	if tues > 0:
		phrases.append("1 ennemi tué" if tues == 1 else "%d ennemis tués" % tues)
	if not debout.is_empty():
		phrases.append("Ne peut pas mourir maintenant : " + ", ".join(debout.keys()))
	return ". ".join(phrases) if not phrases.is_empty() else "Aucun ennemi autour"


## Le groupe « ennemis » ne contient ni PNJ amical, ni joueur. Le boss au repos,
## qui n'a rien demandé, ne meurt que si on l'a pris pour cible.
static func _ennemis_autour(arbre: SceneTree) -> Array:
	var ici: Vector3 = arbre.get_first_node_in_group("joueur").global_position
	var rayon := Catalogue.reglage("kill_rayon_m")
	return arbre.get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.est_vivant() and not e is Mannequin and not Coulisses.y_est(e) \
			and not (e.has_method("est_neutre") and e.est_neutre()) \
			and ici.distance_to(e.global_position) <= rayon)


## Lève tout ce qui protège [param ennemi], puis un seul coup, comme une arme.
static func achever(ennemi: Node) -> void:
	var a_nu := {"coup_subi": Callable(), "plancher": 0, "touchable": true, "facteur": 1.0, "par_coup": false}
	for reglage: String in a_nu:
		if reglage in ennemi:
			ennemi.set(reglage, a_nu[reglage])
	ennemi.subir_degats(ennemi.personnage.obtenir_pv())
	# Il sortait de terre, se relevait, ou une roche a pris le coup : il meurt quand même.
	if ennemi.est_vivant() and ennemi.has_method("_mourir"):
		ennemi.personnage.definir_pv(0)
		ennemi._mourir()
