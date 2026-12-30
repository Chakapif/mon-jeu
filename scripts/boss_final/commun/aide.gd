extends RefCounted
## =============================================================================
## aide.gd — Au premier échec, une phrase courte dit quoi faire
## =============================================================================
## Règle des cinq plateformes et des duels (choix provisoire) : une fois par combat et
## par mécanisme. Elle dit ce qu'on cherche, pas la solution exacte ; elle n'adoucit
## rien et ne prévient jamais de la mort. Elle s'écrit au milieu de l'écran (les
## messages de butin_joueur.gd), et au journal, montrée ou déjà dite.
##   Aide.dire(plateforme, joueur, "foudre/mur", "Attire-le sur le mur.")

const COULEUR := Color("f2d28a")   # vieil or : ce qu'on lit, pas une menace
const CLE := "aides_dites"


## Vrai si la phrase vient d'être montrée ; faux si elle l'a déjà été dans ce combat.
## [param combat] : le nœud qui vit le temps du combat (sa plateforme).
static func dire(combat: Node, joueur: Node, mecanisme: String, texte: String) -> bool:
	var dites: Dictionary = combat.get_meta(CLE, {})
	var debug := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Debug")
	if dites.has(mecanisme):
		if debug != null:
			debug.noter("aide", "déjà dite dans ce combat (%s) : « %s »" % [mecanisme, texte])
		return false
	dites[mecanisme] = texte
	combat.set_meta(CLE, dites)
	var ecran: Node = joueur.get_node_or_null("ButinJoueur") if is_instance_valid(joueur) else null
	if ecran != null:
		ecran.message(texte, COULEUR)
	if debug != null:
		debug.noter("aide", "montrée (%s) : « %s », à %s%s" % [mecanisme, texte,
			joueur.global_position.snappedf(0.1) if joueur is Node3D else "?", "" if ecran != null else ", sans écran"])
	return true


## Ce qui a déjà été dit dans ce combat : mécanisme -> phrase.
static func dites(combat: Node) -> Dictionary:
	return combat.get_meta(CLE, {})
