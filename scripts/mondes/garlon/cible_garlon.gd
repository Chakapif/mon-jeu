extends "res://scripts/boss_final/air/cible_griffon.gd"
## cible_garlon.gd — Ce qu'on frappe sur Garlon. Tant qu'on ne le voit pas, il ne se vise
## pas : ni Tab, ni sort à distance. Mais qui frappe au ras de ses traces le touche.

const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")

## On le voit : il se vise comme n'importe qui.
var vu := false
## Invisible, on ne le touche que de si près (m, depuis son bord).
var contact_m := 2.6


func hors_d_atteinte() -> bool:
	if not touchable:
		return true
	if vu:
		return false
	var proche := OutilsJoueur.plus_proche(get_tree().get_nodes_in_group("joueur"), global_position)
	return proche == null or distance_bord(proche.global_position) > contact_m


## Il vient de disparaître : plus personne ne le tient en cible.
func echapper() -> void:
	for joueur in get_tree().get_nodes_in_group("joueur"):
		var ciblage: Node = joueur.get_node_or_null("Ciblage")
		if ciblage != null and ciblage.cible_actuelle() == self:
			ciblage.perdre()
