extends RefCounted
## =============================================================================
## arret_general.gd — /stop : arrête tout ce qui est en cours
## =============================================================================
## Vagues, essais de boss, gestes, ennemis et infernals appelés, météorites qui tombent.
## Chacun s'arrête par sa propre commande ou sa propre fonction. Le vrai combat contre
## Sauron continue : aucune commande n'en fait sortir. Le gobelin voleur aussi : il a
## peut-être un objet du joueur.

const Lancer := preload("res://scripts/onglet_lancer.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const ActionsEssai := preload("res://scripts/actions_essai.gd")
const APPELES := ["panneau F1", ActionsEssai.ORIGINE, "/infernal"]  # « origine » des ennemis appelés


## Renvoie la phrase à dire.
static func tout(arbre: SceneTree) -> String:
	var dits: PackedStringArray = []
	# Les météorites d'abord : un infernal peut en sortir.
	var pierres := 0
	for ciel: Node in arbre.get_nodes_in_group("meteorites"):
		for chute in ciel.get_children():
			if chute.has_signal("tombee"):
				chute.queue_free()
				pierres += 1
	if pierres > 0:
		dits.append("%d météorite%s" % [pierres, "s" if pierres > 1 else ""])
	for essai: Dictionary in Lancer.en_cours(arbre):
		if essai.has("noeud"):
			essai["noeud"].arreter("/stop")
		else:
			Commandes.executer(essai["ligne"])
		dits.append(essai["nom"])
	var appeles := arbre.get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get_meta("origine", "") in APPELES)
	for ennemi: Node in appeles:
		ennemi.queue_free()
	if not appeles.is_empty():
		dits.append("%d ennemi%s appelé%s" % [appeles.size(), "s" if appeles.size() > 1 else "", "s" if appeles.size() > 1 else ""])
	var dit := "Arrêté : %s." % ", ".join(dits) if not dits.is_empty() else "Rien à arrêter."
	var final := arbre.get_first_node_in_group("boss_final")
	if final != null and final.en_cours():
		dit += " Le vrai combat contre Sauron continue : aucune commande n'en fait sortir."
	arbre.root.get_node("Debug").noter("terminal", "/stop -> %s" % dit)
	return dit
