extends RefCounted
## outils_joueur.gd — Déplacer un joueur d'un lieu à l'autre du combat final.


## Pose [param joueur] à [param place], tourné vers l'avant (-Z) du repère, caméra
## derrière lui. Ce qu'il faisait est coupé.
static func poser(joueur: CharacterBody3D, place: Transform3D) -> void:
	var vol := joueur.get_node_or_null("VolPlane")
	if vol != null and vol.actif():
		vol.arreter()
	combat(joueur).interrompre()
	joueur.global_position = place.origin
	joueur.velocity = Vector3.ZERO
	var devant := -place.basis.z
	joueur.cap = atan2(devant.x, devant.z)
	joueur.knight.rotation.y = joueur.cap
	joueur.camera_rig.rotation.y = joueur.cap + PI
	joueur.reset_physics_interpolation()


## Fin de l'étourdissement, s'il l'est.
static func relever(joueur: Node) -> void:
	var etat := joueur.get_node_or_null("Etourdissement")
	if etat != null and etat.restant > 0.0:
		etat.restant = 0.0
		etat._finir()


static func combat(joueur: Node) -> Node:
	return joueur.get_node("CombatJoueur")


## Ce que le dash de ce joueur gagne sur la course, en mètres, s'il est prêt dans ces
## [param secondes] ; 0 sinon.
static func elan_du_dash(joueur: Node, secondes: float) -> float:
	var fiche: Dictionary = joueur.get_node("/root/Joueur").capacite("dash")
	if combat(joueur).recharge_restante("dash") > secondes - float(fiche["duree"]) \
			or joueur.get_node("/root/Joueur").personnage.obtenir_mana() < int(fiche["cout_mana"]):
		return 0.0
	return maxf(0.0, float(fiche["distance"]) - joueur.vitesse * float(fiche["duree"]))


## Le plus large trou que ce joueur peut passer, au mieux : un saut plein élan, un double saut s'il
## l'a, son dash dépensé en l'air. Qu'il soit prêt ou non : il a le temps de l'attendre.
static func plus_long_saut(joueur: Node) -> float:
	var fiche: Dictionary = joueur.get_node("/root/Joueur").capacite("dash")
	var sauts := maxf(1.0, Styles.valeur(joueur.get_node("/root/Joueur"), "nombre_sauts", 1.0))
	var en_l_air: float = sauts * 2.0 * joueur._vitesse_de_saut() / joueur.gravite
	return joueur.vitesse * en_l_air + maxf(0.0, float(fiche["distance"]) - joueur.vitesse * float(fiche["duree"]))


static func vivant(joueur) -> bool:
	return is_instance_valid(joueur) and joueur.is_inside_tree() and combat(joueur).est_vivant()


## Celui de [param joueurs] qui est vivant et le plus près de [param point], ou null.
static func plus_proche(joueurs: Array, point: Vector3) -> CharacterBody3D:
	var choisi: CharacterBody3D = null
	for joueur in joueurs:
		if vivant(joueur) and (choisi == null or joueur.global_position.distance_to(point)
				< choisi.global_position.distance_to(point)):
			choisi = joueur
	return choisi
