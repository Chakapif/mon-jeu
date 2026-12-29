extends RefCounted
## =============================================================================
## arme_volee.gd — L'arme du héros dans la main de Benkei, et comment elle revient
## =============================================================================
##     volee.prendre(heros, corps)   vrai s'il y avait une arme à prendre
##     volee.rendre()                elle est de nouveau dans la main du héros
##
## Rien ne quitte l'équipement ni le sac : on cache l'image de l'arme et on en montre une copie.
## Une partie enregistrée ne peut donc pas la perdre, quoi qu'il arrive. rendre() se demande
## autant de fois qu'on veut : victoire, défaite, fuite, carte fermée.

const NOM := "Equipement_arme"   # le nœud posé par butin_joueur.gd

var tenue := false

var _heros: Node3D


func prendre(heros: Node3D, corps: Node3D) -> bool:
	var arme := _arme(heros)
	if tenue or arme == null or not arme.visible:
		return false
	tenue = true
	_heros = heros
	corps.armer("arme du héros", _copie(arme))
	arme.hide()
	return true


func rendre() -> bool:
	if not tenue:
		return false
	tenue = false
	var arme: Node3D = _arme(_heros) if is_instance_valid(_heros) else null
	if arme != null:
		arme.show()
	_heros = null
	return true


static func _arme(heros: Node3D) -> Node3D:
	var squelettes := heros.get_node("Knight").find_children("*", "Skeleton3D", true, false)
	return null if squelettes.is_empty() else squelettes[0].get_node_or_null(NOM) as Node3D


# Ce qui se voit de l'arme, sans son attache.
static func _copie(arme: Node3D) -> Node3D:
	var vue := Node3D.new()
	for morceau in arme.get_children():
		if morceau is Node3D:
			vue.add_child(morceau.duplicate(0))
	return vue
