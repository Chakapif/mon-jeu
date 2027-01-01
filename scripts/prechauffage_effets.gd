extends RefCounted
## =============================================================================
## prechauffage_effets.gd — Derrière l'écran « Chargement… », ce qui paraîtra plus tard
## =============================================================================
## Système « effets_prepares ». Complète prechauffage.gd, qui ne dessine que ce qu'on voit du
## départ. Une matière se prépare à son premier dessin, et tout le jeu l'attend : jusqu'à
## plusieurs secondes en plein combat. Ici, chacune est dessinée une fois pendant le chargement :
##   - les acteurs, les portails et le feu de la vague 10 (prechauffage_evenement.gd) ;
##   - les zones des gardiens des îles, de l'annonce au coup (effets_zone/choc.gd) ;
##   - le décor sans brouillard, comme le montre la longue-vue : ses matières ont alors une
##     autre version.

const SYSTEME := "effets_prepares"
const CHOC := preload("res://scenes/effets_zone/choc.tscn")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const Gardien := preload("res://scripts/gardien.gd")
const ProgrammesGardes := preload("res://scripts/matieres/programmes_gardes.gd")
const GARDIENS := "res://scripts/bdd/data/gardiens_iles.json"
const ANNONCE := 12   # images : le sol se découpe dans un fil à part, il faut lui laisser le temps
const COUP := 8
const DEVANT_M := 10.0
const DIRECTIONS := 4


## [param pivot] : celui de la caméra. Rend la main quand tout a été dessiné.
static func preparer(pivot: Node3D) -> void:
	var arbre := pivot.get_tree()
	var camera := pivot.get_viewport().get_camera_3d()
	if camera == null:
		return
	var debut := Time.get_ticks_msec()
	for evenement in arbre.get_nodes_in_group("evenement_manche"):
		evenement.preparer_d_avance()
	await _zones(arbre, camera)
	if Catalogue.systeme_actif("longue_vue"):
		await _sans_brouillard(arbre, pivot, camera)
	arbre.root.get_node("Debug").noter("carte", "effets préparés d'avance en %d ms" % (Time.get_ticks_msec() - debut))


# Les mêmes formes et les mêmes matières que gardien.gd, « _dessiner ».
static func _zones(arbre: SceneTree, camera: Camera3D) -> void:
	if not Catalogue.systeme_actif("gardiens_iles") or not Catalogue.systeme_actif("zones_en_relief"):
		return
	var effets: Array[Node3D] = []
	var monstres: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GARDIENS))["monstres"]
	var ici := camera.global_position - camera.global_basis.z * DEVANT_M
	var sol := EffetZone.rond(1.0)
	for id: String in monstres:
		var effet: Node3D = CHOC.instantiate()
		effet.boss = str(monstres[id].get("matiere", "pierre"))
		effet.forme = Gardien.FORMES[monstres[id]["attaque"]]
		effet.geste = "esquiver"
		effet.teinte_du_sol = Color("57534c")
		arbre.current_scene.add_child(effet)
		effet.annoncer(Transform3D(Basis.IDENTITY, ici), sol[0], sol[1], ici + Vector3.RIGHT * 2.0)
		effets.append(effet)
	for i in ANNONCE:
		await arbre.process_frame
		for effet in effets:
			effet.suivre(float(i) / ANNONCE)
	for effet in effets:
		effet.frapper()
	for i in COUP:
		await arbre.process_frame
	for effet in effets:
		if is_instance_valid(effet):
			ProgrammesGardes.retenir(effet)  # elles s'en vont avant la fin du chargement
			effet.queue_free()


static func _sans_brouillard(arbre: SceneTree, pivot: Node3D, camera: Camera3D) -> void:
	var monde := arbre.current_scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if monde == null or not monde.environment.fog_enabled:
		return
	var avant := camera.environment
	var depart := pivot.rotation.y
	camera.environment = monde.environment.duplicate()
	camera.environment.fog_enabled = false
	for i in DIRECTIONS:
		pivot.rotation.y = depart + i * TAU / DIRECTIONS
		for j in 2:
			await arbre.process_frame
	pivot.rotation.y = depart
	camera.environment = avant
