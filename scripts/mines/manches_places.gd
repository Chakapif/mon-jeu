extends RefCounted
## =============================================================================
## manches_places.gd — Les places autour du tombeau, où la foule s'entasse
## =============================================================================
## Des rangs serrés tout autour, le premier contre la pierre. Le bord du tombeau est cherché
## par des rayons : il peut changer de forme ou de taille sans rien dire ici.
## Réglages : assauts_manches.json, « entassement ».

const Calques := preload("res://scripts/calques.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const HAUT := Vector3.UP
const ANGLES := 96
const LOIN_M := 6.0
const SANS_BORD_M := 1.5  # rien de solide trouvé : le tombeau est à peu près grand comme ça

var centre: Vector3

var _places: Array[Dictionary] = []  # {"ou", "rang", "qui"}


## [param heros] : son corps, que les rayons ignorent.
func _init(centre_: Vector3, heros: CollisionObject3D, fiche: Dictionary) -> void:
	centre = centre_
	var bords := _chercher_les_bords(heros)
	var navigation: Node = Navigation.pour(heros)
	for rang in int(fiche["rangs"]):
		var recul := float(fiche["au_bord_m"]) + rang * float(fiche["entre_rangs_m"])
		var dernier := Vector3.INF
		for i in ANGLES:
			var ou := centre + Vector3.BACK.rotated(HAUT, TAU * i / ANGLES) * (bords[i] + recul)
			if ou.distance_to(dernier) < float(fiche["entre_voisins_m"]):
				continue
			dernier = ou
			var libre: Vector3 = navigation.au_plus_pres(ou)
			if Vector2(libre.x - ou.x, libre.z - ou.z).length() < 1.0:  # sinon, un mur ou un meuble
				_places.append({"ou": ou, "rang": rang, "qui": null})


func combien() -> int:
	return _places.size()


## La sienne : le rang le plus proche de la pierre, puis la moins loin de lui. Tout est
## pris : il se serre contre un autre.
func prendre(ennemi: Node3D) -> Vector3:
	var choisie := {}
	var mieux := INF
	for place in _places:
		if _occupee(place["qui"], ennemi):
			continue
		var cout: float = place["rang"] * 4.0 + ennemi.global_position.distance_to(place["ou"])
		if cout < mieux:
			mieux = cout
			choisie = place
	if choisie.is_empty():
		return _places.pick_random()["ou"] if not _places.is_empty() else centre
	choisie["qui"] = ennemi
	return choisie["ou"]


# Celui qui est mort, ou parti après le héros, laisse la sienne.
func _occupee(qui: Variant, demandeur: Node3D) -> bool:
	return is_instance_valid(qui) and qui != demandeur and qui.est_vivant() \
		and qui.marche != null and not qui.marche.en_poursuite()


func _chercher_les_bords(heros: CollisionObject3D) -> PackedFloat32Array:
	var espace := heros.get_world_3d().direct_space_state
	var bords := PackedFloat32Array()
	for i in ANGLES:
		var sens := Vector3.BACK.rotated(HAUT, TAU * i / ANGLES)
		var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
			centre + sens * LOIN_M + HAUT * 0.5, centre + HAUT * 0.5, Calques.DECOR, [heros.get_rid()]))
		bords.append(SANS_BORD_M if touche.is_empty() else Vector2(touche.position.x - centre.x, touche.position.z - centre.z).length())
	return bords
