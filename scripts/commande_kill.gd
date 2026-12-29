extends RefCounted
## =============================================================================
## commande_kill.gd — /kill : tuer d'un coup, pour tester plus vite
## =============================================================================
## La cible choisie, sinon tous les ennemis à « kill_rayon_m » du joueur
## (data/reglages.json ; 0, comme sur la carte de jeu : commande éteinte).
## Chacun reçoit un coup assez fort pour sa vie par subir_degats(), comme une arme :
## animation, butin, expérience, quêtes et vagues suivent. Ce qui arrête un vrai
## coup arrête aussi /kill (paliers du dragon volant, boss qui se relève), pour ne
## jamais sauter une étape d'un combat. La réponse dit alors pourquoi, et quand recommencer.

const Coulisses := preload("res://scripts/coulisses.gd")
const Mannequin := preload("res://scripts/mannequin.gd")


static func executer(arbre: SceneTree) -> String:
	if Catalogue.reglage("kill_rayon_m") <= 0.0:
		return "/kill est éteint sur cette carte"
	var ciblage := arbre.get_first_node_in_group("ciblage")
	var cible: Node3D = ciblage.cible_actuelle() if ciblage != null else null
	var vises: Array = [cible] if cible != null else _ennemis_autour(arbre)
	var tues := 0
	arbre.root.get_node("Joueur").assaut.essai = true
	var debout := {}  # « nom (raison) », une fois chacun
	for ennemi in vises:
		if not _scene_du_boss(ennemi):
			if "coup_subi" in ennemi:
				ennemi.coup_subi = Callable()  # os ensorcelés : un coup ne suffirait pas
			arbre.root.get_node("Debug").annoncer_coup("/kill")
			ennemi.subir_degats(_coup_fatal(ennemi))
		if ennemi.est_vivant():
			debout["%s (%s)" % [ennemi.personnage.obtenir_nom(), _raison(ennemi)]] = true
		else:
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


# Certains n'encaissent qu'une part des coups (« facteur » : le Griffon ou le Phénix en vol).
# Rien ne les protège pour autant : le coup est grossi d'autant.
static func _coup_fatal(ennemi: Node) -> int:
	var pv: int = ennemi.personnage.obtenir_pv()
	var facteur: float = ennemi.facteur if "facteur" in ennemi else 1.0
	return ceili(pv / facteur) + 1 if facteur > 0.0 and facteur < 1.0 else pv


# Pourquoi il est encore debout, et quand recommencer. Un ennemi intouchable un moment le
# dit lui-même : pourquoi_intouchable(), "" le reste du temps.
static func _raison(ennemi: Node) -> String:
	if _scene_du_boss(ennemi):
		return "scène du sorcier, à refaire quand elle est finie"
	if ennemi is Mannequin:
		return "un mannequin ne meurt jamais"
	var raison: String = ennemi.pourquoi_intouchable() if ennemi.has_method("pourquoi_intouchable") else ""
	if raison != "":
		return raison
	var vie: Personnage = ennemi.personnage
	if "plancher" in ennemi and ennemi.plancher > 0 and vie.obtenir_pv() <= ennemi.plancher:
		var quand: String = ennemi.prochaine_etape if "prochaine_etape" in ennemi else "à la prochaine étape du combat"
		return "palier : sa vie s'arrête à %d sur %d, à refaire %s" % [vie.obtenir_pv(), vie.obtenir_pv_max(), quand]
	return "à refaire dans un instant"


# Pendant la scène du sorcier, la mort du boss couperait la mise en scène.
static func _scene_du_boss(ennemi: Node) -> bool:
	var evenement := ennemi.get_tree().get_first_node_in_group("evenement_manche")
	return ennemi.is_in_group("boss") and evenement != null and evenement.scene_en_cours()
