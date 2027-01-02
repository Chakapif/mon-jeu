extends RefCounted
## =============================================================================
## pierres_experience.gd — Les pierres d'expérience (carte d'essai)
## =============================================================================
## Trois tailles dans objets.json (« experience_contenue ») : on les ramasse, on les
## empile (99 par case), on les range au coffre. S'en servir donne au héros
## l'expérience qu'elles contiennent, à tout niveau, jusqu'au niveau maximum.
## Au niveau maximum, l'expérience qui serait perdue devient des pierres, si
## "pierres_au_niveau_max" est vrai dans "sans_hasard" (butin.json) : d'abord les plus
## grosses, le reste attend la prochaine (Joueur.reste_pierres, sauvegardé).
##
##     const PierresExperience := preload("res://scripts/pierres_experience.gd")

const PIERRES := ["pierre_xp_grande", "pierre_xp_moyenne", "pierre_xp_petite"]  # de la plus grosse


## Vrai pour une pierre d'expérience.
static func est_une_pierre(objet: Dictionary) -> bool:
	return int(objet.get("experience_contenue", 0)) > 0


## S'en servir : [param joueur] (l'autoload Joueur) perd une pierre [param cle] et gagne
## ce qu'elle contient. Au niveau maximum, elle reste dans le sac. [param dire] :
## func(texte: String, couleur: Color), pour le message à l'écran. Rend vrai si elle a servi.
static func utiliser(joueur: Node, cle: String, dire: Callable) -> bool:
	var objet := Catalogue.obtenir_objet(cle)
	var personnage = joueur.personnage
	var debug := joueur.get_node_or_null("/root/Debug")
	if personnage.obtenir_niveau() >= Catalogue.niveau_max():
		dire.call("Niveau %d : garde-la au coffre pour un autre héros" % Catalogue.niveau_max(), Color(1.0, 0.5, 0.4))
		if debug != null:
			debug.noter("objet", "pierre refusée : %s, niveau maximum" % cle)
		return false
	if not joueur.inventaire.retirer(cle):
		return false
	var niveau_avant: int = personnage.obtenir_niveau()
	personnage.ajouter_experience(int(objet["experience_contenue"]))
	dire.call("+ %d expérience" % int(objet["experience_contenue"]), Color(0.45, 0.8, 1.0))
	if debug != null:
		debug.noter("objet", "pierre utilisée : %s, + %d expérience, niveau %d → %d" % [cle,
			int(objet["experience_contenue"]), niveau_avant, personnage.obtenir_niveau()])
	return true


## Appelé par Personnage.ajouter_experience() au niveau maximum : [param montant] points
## qui seraient perdus. Seulement pour le héros du joueur, et là où c'est réglé.
static func en_trop(personnage: Object, montant: int) -> void:
	var boucle := Engine.get_main_loop() as SceneTree
	var joueur: Node = boucle.root.get_node_or_null("Joueur") if boucle != null else null
	if joueur == null or joueur.personnage != personnage or montant <= 0 \
			or not Catalogue.reglages_butin().get("sans_hasard", {}).get("pierres_au_niveau_max", false):
		return
	joueur.reste_pierres += montant
	var donnees := {}
	for id: String in PIERRES:
		var valeur := int(Catalogue.obtenir_objet(id).get("experience_contenue", 0))
		if valeur <= 0:
			continue
		var combien: int = joueur.reste_pierres / valeur
		if combien > 0 and joueur.inventaire.ramasser(id, combien):
			joueur.reste_pierres -= combien * valeur
			donnees[id] = combien
	var debug := joueur.get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("progression", "niveau maximum : %d expérience en trop → pierres %s, %d en attente" % [
			montant, donnees, joueur.reste_pierres])
