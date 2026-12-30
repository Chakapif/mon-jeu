extends RefCounted
## La touche F sert à plusieurs choses à la fois : fouiller les corps
## (butin_joueur.gd), ouvrir son coffre, ramasser ce qu'on a jeté. Qui s'en sert
## agit dans _shortcut_input, puis appelle absorber() dans _unhandled_key_input.
## Tous ont alors déjà agi, et butin_joueur.gd ne passe qu'après : sans corps à
## portée, il ne dit plus « Trop loin pour fouiller ».
##
## Ce qui s'ouvre avec F s'ouvre aussi d'un clic droit bref : entrer dans GROUPE et
## avoir a_portee() et clic_droit(), qui renvoie faux si rien ne se passe. Le clic,
## le curseur et « Trop loin » suivent (butin_joueur.gd, curseur.gd). Le texte affiché
## à portée vient toujours d'invite().

const Calques := preload("res://scripts/calques.gd")

const GROUPE := &"clic_droit"
const PORTEE_DU_CLIC := 100.0  # m, comme pour les personnages (dialogue.gd)
## Système (data/systemes.json) : les textes parlent du clic droit au lieu de F.
const SYSTEME_TEXTES := "textes_clic_droit"


## Ce qui s'affiche à portée : invite("ouvrir la porte") donne « Clic droit : ouvrir
## la porte », ou « F : ouvrir la porte » si le système est éteint.
static func invite(action: String) -> String:
	return ("Clic droit : " if Catalogue.systeme_actif(SYSTEME_TEXTES) else "F : ") + action


static func absorber(depuis: Node) -> void:
	var butin := butin_joueur(depuis)
	if butin == null or not butin._corps_marques().any(butin.a_portee):
		depuis.get_viewport().set_input_as_handled()


## Ce qu'un clic droit ouvrirait à ce point de l'écran, ou null. Un mur ou un
## personnage devant l'arrête.
static func sous(depuis: Node, point: Vector2) -> Node3D:
	var camera := depuis.get_viewport().get_camera_3d()
	if camera == null:
		return null
	var ecrite := texte_sous(depuis, point)
	if ecrite != null:
		return ecrite
	var depart := camera.project_ray_origin(point)
	var rayon := PhysicsRayQueryParameters3D.create(depart,
		depart + camera.project_ray_normal(point) * PORTEE_DU_CLIC,
		Calques.OBSTACLES | Calques.PERSONNAGES | Calques.CLIC_PNJ)
	rayon.collide_with_areas = true
	for joueur: CollisionObject3D in depuis.get_tree().get_nodes_in_group("joueur"):
		rayon.exclude += [joueur.get_rid()]
	# Un ennemi épargné (ennemi.gd) ne cache pas ce qu'il a sur lui : la couronne du roi endormi.
	for epargne: Node in depuis.get_tree().get_nodes_in_group(&"ennemis_epargnes"):
		if epargne is CollisionObject3D:
			rayon.exclude += [epargne.get_rid()]
	# Deux zones l'une dans l'autre (le chaudron : remplir, verser) : celle qui n'a rien à faire
	# maintenant laisse passer le rayon. Un ennemi devant une zone « avant_les_ennemis » aussi.
	var espace := camera.get_world_3d().direct_space_state
	var premier: Object = null
	var vide: Node = null      # la première zone sans rien à faire, pour dire pourquoi
	var muette: Node = null    # la première, si aucune ne dit pourquoi
	var devant: Object = null  # le personnage touché d'abord
	for essai in 8:
		var touche: Object = espace.intersect_ray(rayon).get("collider")
		if touche == null:
			break
		if premier == null:
			premier = touche
		var noeud: Node = touche
		while noeud != null and not noeud.is_in_group(GROUPE):
			noeud = noeud.get_parent()
		if noeud == null:
			var personnage: bool = touche is CollisionObject3D and touche.collision_layer & Calques.PERSONNAGES
			if not personnage or devant != null:
				break
			devant = touche  # derrière lui, une échelle peut prendre le clic
		elif devant != null:
			if noeud.has_method("offre") and noeud.offre() and noeud.avant_les_ennemis:
				return noeud as Node3D
			break
		elif not noeud.has_method("offre") or noeud.offre():
			return noeud as Node3D
		else:
			if vide == null and noeud.raison() != "":
				vide = noeud
			if muette == null:
				muette = noeud
		if not touche is CollisionObject3D:
			break
		rayon.exclude += [(touche as CollisionObject3D).get_rid()]
	if devant == null and (vide != null or muette != null):
		return (vide if vide != null else muette) as Node3D
	var noeud: Node = premier
	while noeud != null and not noeud.is_in_group(GROUPE):
		noeud = noeud.get_parent()
	if noeud == null and not (premier is CollisionObject3D and premier.collision_layer & (Calques.PERSONNAGES | Calques.CLIC_PNJ)):
		return _passage_sous(depuis, point, depart, camera.project_ray_normal(point))
	return noeud as Node3D


## La porte dont le texte est affiché à ce point de l'écran, ou null.
static func texte_sous(depuis: Node, point: Vector2) -> Node3D:
	for porte: Node in depuis.get_tree().get_nodes_in_group(GROUPE):
		if porte.has_method("texte_sous") and porte.texte_sous(point):
			return porte as Node3D
	return null


# La porte ouverte dont le clic traverse le passage : son battant, rabattu, ne se voit
# presque pas. L'ennemi, le corps ou l'arbre visé au travers passe avant elle.
static func _passage_sous(depuis: Node, point: Vector2, depart: Vector3, sens: Vector3) -> Node3D:
	var meilleure: Node3D = null
	var pres := INF
	for porte: Node in depuis.get_tree().get_nodes_in_group(GROUPE):
		if porte.has_method("loin_du_passage"):
			var loin: float = porte.loin_du_passage(depart, sens)
			if loin < pres:
				meilleure = porte
				pres = loin
	var butin := butin_joueur(depuis) if meilleure != null else null
	return null if butin != null and butin.vise_autre_chose(point) else meilleure


## Créé par main.gd à côté du joueur, ou null.
static func butin_joueur(depuis: Node) -> Node:
	var joueur := depuis.get_tree().get_first_node_in_group("joueur")
	return joueur.get_parent().get_node_or_null("ButinJoueur") if joueur != null else null
