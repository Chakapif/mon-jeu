extends RefCounted
## =============================================================================
## arret_general.gd — /stop : arrête tout ce qui est en cours
## =============================================================================
## Vagues, dragons, essais de boss, gestes, ennemis et infernals appelés, météorites.
## Chacun s'arrête par sa propre fonction, qui sait rendre au héros sa place et ses
## affaires ; un héros en vol est posé au sol, à l'abri. Rien n'est perdu ni gagné : un
## ennemi retiré ne meurt pas, il ne laisse ni butin ni expérience.
## Deux choses continuent, et la réponse le dit : le vrai combat contre Sauron, sauf avec
## /immortel, et le gobelin voleur, qui a peut-être un objet du joueur.

const EmmeneMoi := preload("res://scripts/emmene_moi.gd")
const ActionsEssai := preload("res://scripts/actions_essai.gd")
const SAURON := "C'est le vrai combat contre le Sorcier : il ne s'arrête pas. On en sort en gagnant ou en mourant."
const APPELES := ["panneau F1", ActionsEssai.ORIGINE, "/infernal"]  # « origine » des ennemis appelés


## Renvoie la phrase à dire.
static func tout(arbre: SceneTree) -> String:
	var dit := _arreter(arbre)
	arbre.root.get_node("Debug").noter("terminal", "/stop -> %s" % dit)
	return dit


static func _arreter(arbre: SceneTree) -> String:
	# Avant d'arrêter : après, on ne sait plus ce qui tournait.
	var tournait: PackedStringArray = []
	var final := arbre.get_first_node_in_group("boss_final")
	if final != null and final.en_cours():
		if not final.essai.peut_sortir():
			return SAURON
		tournait.append("le combat contre le Sorcier")
	var gestes := arbre.get_first_node_in_group("gestes_boss")
	if gestes != null and gestes.en_cours():
		tournait.append("le geste")
	if not arbre.get_nodes_in_group("essai_en_cours").is_empty():
		tournait.append("l'essai des dragons" if arbre.get_first_node_in_group("duel_dragons") in arbre.get_nodes_in_group("essai_en_cours")
			else "l'essai")
	var refus := EmmeneMoi.avant(arbre, {"hors_essai": true, "au_sol": true, "depuis_un_monde": true})
	if refus != "":
		return refus

	# Les météorites d'abord : un infernal peut en sortir.
	var pierres := 0
	for ciel: Node in arbre.get_nodes_in_group("meteorites"):
		for chute in ciel.get_children():
			if chute.has_signal("tombee") and not chute.is_queued_for_deletion():
				chute.queue_free()
				pierres += 1
	if pierres > 0:
		tournait.append("%d météorite%s" % [pierres, "s" if pierres > 1 else ""])
	var vagues := arbre.get_first_node_in_group("vagues")
	if vagues != null and vagues.en_cours():
		tournait.append("la vague %d" % vagues.numero)
		var duel := arbre.get_first_node_in_group("duel_dragons")
		if duel != null:
			duel._tout_lacher()  # leurs murs de feu brûleraient encore
		vagues.arreter()  # l'évènement de la vague 10 se range de lui-même
	for evenement: Node in arbre.get_nodes_in_group("evenement_manche"):
		if evenement.arreter_la_venue():
			tournait.append("les dragons")
	# Les autres événements du monde : leur nœud se range en entendant « fini ».
	for horloge: Node in arbre.get_nodes_in_group("horloge_du_monde"):
		var venu: String = horloge.arreter()
		if venu != "":
			tournait.append("l'événement « %s »" % venu)
	var appeles := arbre.get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.get_meta("origine", "") in APPELES and not e.is_queued_for_deletion())
	for ennemi: Node in appeles:
		ennemi.queue_free()  # les corps aussi
	if not appeles.is_empty():
		var s := "s" if appeles.size() > 1 else ""
		tournait.append("%d ennemi%s appelé%s" % [appeles.size(), s, s])
	if not tournait.is_empty():
		for tir in arbre.get_nodes_in_group("projectiles_ennemis"):
			tir.queue_free()
	var dit := "Arrêté : %s." % ", ".join(tournait) if not tournait.is_empty() else "Rien à arrêter."
	var ruse := arbre.get_first_node_in_group("gobelin_voleur")
	if ruse != null and is_instance_valid(ruse.voleur):
		dit += " Le gobelin voleur continue : " + ("il n'a rien à toi." if arbre.root.get_node("Joueur").larcin.est_vide()
			else "il a encore un objet à toi, rattrape-le.")
	return dit
