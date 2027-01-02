extends RefCounted
## =============================================================================
## pieds_au_sol.gd — Qui flotte, qui s'enfonce : personnages, mannequins et objets posés
## =============================================================================
## Pour les tests et les essais (outils/a_froid/joueur_a_froid.gd), sur une carte ouverte :
##   const PiedsAuSol := preload("res://scripts/pieds_au_sol.gd")
##   var ecarts: Array = await PiedsAuSol.controler(arbre, PiedsAuSol.zones_de_l_essai(heros_au_depart))
## Les pieds : le bas de ses maillages ; le sol : un rayon tiré juste au-dessus des pieds, qui
## passe à travers la chose elle-même. Cas connus : scripts/test_pieds_au_sol.gd. Chaque écart de plus de TOLERANCE_M a sa ligne
## au journal de partie (« [sol] … »), avec son nom, sa place et l'écart, et le bilan aussi.
## Ne change rien à la carte.

const TOLERANCE_M := 0.05
## Les groupes regardés : personnages et ennemis (pnj.gd, mannequins compris), héros,
## et ce qu'on fouille ou ouvre d'un clic droit (touche_fouiller.gd).
const GROUPES: Array[StringName] = [&"pnj", &"pnj_amicaux", &"joueur", &"clic_droit"]
const RAYON_DEPART_M := 30.0
const DESSUS_M := 0.3          # d'où part le rayon, au-dessus des pieds
const DESSUS_ENFONCE_M := 2.5  # le second, pour un corps enfoncé
## La cour du château, comme assauts.json : [x min, z min, x max, z max].
const ASSAUTS := "res://scripts/bdd/data/assauts.json"


## La cour du château (assauts.json) et un cercle autour du départ du héros.
static func zones_de_l_essai(depart: Vector3) -> Array:
	var zones: Array = [{"nom": "départ", "centre": Vector2(depart.x, depart.z), "rayon": RAYON_DEPART_M}]
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(ASSAUTS)) if FileAccess.file_exists(ASSAUTS) else null
	var cour: Variant = lu.get("chateau", {}).get("cour") if lu is Dictionary else null
	if cour is Array and cour.size() == 4:
		zones.append({"nom": "cour", "rect": Rect2(cour[0], cour[1], cour[2] - cour[0], cour[3] - cour[1])})
	return zones


static func _zone_de(p: Vector3, zones: Array) -> String:
	for z: Dictionary in zones:
		var ici := Vector2(p.x, p.z)
		if z.has("rect") and (z["rect"] as Rect2).has_point(ici):
			return z["nom"]
		if z.has("centre") and ici.distance_to(z["centre"]) <= float(z["rayon"]):
			return z["nom"]
	return ""


## Le bas de ce qu'on voit, en coordonnées du monde. INF : rien de visible.
## Seulement les maillages : ni particules (leur boîte est celle de leur nuage), ni décalques, ni
## textes, ni ce qui ne fait que de l'ombre, ni la version « de loin » (visibility_range_begin).
static func bas_visible(noeud: Node3D) -> float:
	var bas := INF
	var pile: Array[Node] = [noeud]
	while not pile.is_empty():
		var n: Node = pile.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).is_visible_in_tree() and (n as MeshInstance3D).mesh != null:
			var m := n as MeshInstance3D
			if m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and m.visibility_range_begin <= 0.0:
				var boite := m.global_transform * m.get_aabb()
				if boite.size.length() > 0.001:
					bas = minf(bas, boite.position.y)
		pile.append_array(n.get_children())
	return bas


## Le sol sous [param pieds] : un rayon parti juste au-dessus des pieds (DESSUS_M), pas de
## haut : un socle, un toit ou un pupitre voisins ne comptent pas (un rayon né dans une forme la
## traverse). S'il n'y a rien sous lui, il s'enfonce peut-être : un second rayon part de plus haut.
## NAN : aucun sol.
static func sol_sous(espace: PhysicsDirectSpaceState3D, pieds: Vector3, exclus: Array[RID]) -> float:
	for dessus: float in [DESSUS_M, DESSUS_ENFONCE_M]:
		var depart := pieds + Vector3.UP * dessus
		var rayon := PhysicsRayQueryParameters3D.create(depart, depart + Vector3.DOWN * (dessus + 3.0))
		rayon.exclude = exclus
		var touche := espace.intersect_ray(rayon)
		if not touche.is_empty():
			return float(touche["position"].y)
	return NAN


static func _corps(noeud: Node) -> Array[RID]:
	var L: Array[RID] = []
	var pile: Array[Node] = [noeud]
	while not pile.is_empty():
		var n: Node = pile.pop_back()
		if n is CollisionObject3D:
			L.append((n as CollisionObject3D).get_rid())
		pile.append_array(n.get_children())
	return L


## Les écarts de plus de TOLERANCE_M dans [param zones] : [{"nom", "zone", "ecart", "position", "chemin"}].
## Écart positif : il flotte ; négatif : il s'enfonce ; NAN : aucun sol sous lui.
static func controler(arbre: SceneTree, zones: Array, tolerance := TOLERANCE_M) -> Array:
	await arbre.physics_frame
	var vus := {}
	var ecarts: Array = []
	var regardes := 0
	var monde: World3D = arbre.root.find_world_3d()
	if arbre.current_scene is Node3D:
		monde = (arbre.current_scene as Node3D).get_world_3d()
	var espace := monde.direct_space_state
	for groupe in GROUPES:
		for n: Node in arbre.get_nodes_in_group(groupe):
			if vus.has(n) or not n is Node3D or not (n as Node3D).is_visible_in_tree():
				continue
			vus[n] = true
			var chose := n as Node3D
			var zone := _zone_de(chose.global_position, zones)
			if zone == "":
				continue
			var pieds := bas_visible(chose)
			if is_inf(pieds):
				continue
			regardes += 1
			var sol := sol_sous(espace, Vector3(chose.global_position.x, pieds, chose.global_position.z), _corps(chose))
			var ecart := pieds - sol if not is_nan(sol) else NAN
			if is_nan(ecart) or absf(ecart) > tolerance:
				ecarts.append({"nom": String(chose.name), "zone": zone, "ecart": ecart,
					"position": chose.global_position, "chemin": str(chose.get_path())})
	var debug := arbre.root.get_node_or_null("Debug")
	for e: Dictionary in ecarts:
		var texte := "%s (%s) : %s, en %.1f, %.1f, %.1f" % [e["nom"], e["zone"],
			"aucun sol dessous" if is_nan(e["ecart"]) else ("flotte de %.2f m" % e["ecart"] if e["ecart"] > 0.0 else "s'enfonce de %.2f m" % -e["ecart"]),
			e["position"].x, e["position"].y, e["position"].z]
		if debug != null:
			debug.noter("sol", texte)
		else:
			print("[sol] ", texte)
	var bilan := "%d regardé(s) dans %s, %d hors du sol de plus de %d cm" % [regardes,
		", ".join(PackedStringArray(zones.map(func(z: Dictionary) -> String: return z["nom"]))), ecarts.size(), roundi(tolerance * 100.0)]
	if debug != null:
		debug.noter("sol", bilan)
	else:
		print("[sol] ", bilan)
	return ecarts
