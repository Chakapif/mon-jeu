extends RefCounted
## =============================================================================
## prechauffage_effets.gd — Derrière l'écran « Chargement… », tout se dessine une fois
## =============================================================================
## Système « effets_prepares ». Une matière se prépare à son premier dessin, et tout le jeu
## l'attend : jusqu'à plusieurs secondes en plein combat. Ici, chacune est dessinée une fois
## pendant le chargement, par petits lots (premiere_vue.gd) pour que la barre avance :
##   - le décor, comme on le voit au départ et derrière soi ;
##   - les acteurs, les portails et le feu de la vague 10 (prechauffage_evenement.gd) ;
##   - les zones des gardiens des îles, de l'annonce au coup (effets_zone/choc.gd) ;
##   - le décor sans brouillard, comme le montre la longue-vue : ses matières ont alors une
##     autre version.
## Les deux derniers une seule fois par lancement du jeu : à la carte suivante, ils sont prêts.

const SYSTEME := "effets_prepares"
const CHOC := preload("res://scenes/effets_zone/choc.tscn")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const Gardien := preload("res://scripts/gardien.gd")
const PremiereVue := preload("res://scripts/premiere_vue.gd")
const GARDIENS := "res://scripts/bdd/data/gardiens_iles.json"
const ANNONCE := 12   # images : le sol se découpe dans un fil à part, il faut lui laisser le temps
const COUP := 8
const DEVANT_M := 10.0
const PARTS := [0.0, 0.5, 0.75, 0.8, 1.0]  # où en est la barre au début de chaque étape

static var deja_fait := false


## [param dire] reçoit la part faite, de 0 à 1. Rend la main quand tout a été dessiné.
static func preparer(du_jeu: Camera3D, dire := Callable()) -> void:
	if du_jeu == null:
		return
	var arbre := du_jeu.get_tree()
	var debut := Time.get_ticks_msec()
	var vue := PremiereVue.new(du_jeu)
	arbre.current_scene.add_child(vue)
	var etape := func(n: int) -> Callable:
		return func(part: float) -> void:
			if dire.is_valid():
				dire.call(lerpf(PARTS[n], PARTS[n + 1], part))
	await vue.montrer(PremiereVue.dessins(arbre.current_scene), etape.call(0))
	for evenement in arbre.get_nodes_in_group("evenement_manche"):
		await evenement.preparer_d_avance(func(temoins: Node) -> void:
			await vue.montrer(PremiereVue.dessins(temoins), etape.call(1)))
	if not deja_fait:
		await _zones(arbre, du_jeu)
		etape.call(2).call(1.0)
		if Catalogue.systeme_actif("longue_vue"):
			await _sans_brouillard(arbre, vue, etape.call(3))
		deja_fait = true
	vue.finir()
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
	for i in ANNONCE + COUP:
		for effet in effets:
			if not is_instance_valid(effet):
				continue
			if i < ANNONCE:
				effet.suivre(float(i) / ANNONCE)
			elif i == ANNONCE:
				effet.frapper()
			for dessin: GeometryInstance3D in effet.find_children("*", "GeometryInstance3D", true, false):
				dessin.layers |= PremiereVue.LOT
		await arbre.process_frame
	for effet in effets:
		if is_instance_valid(effet):
			effet.queue_free()


static func _sans_brouillard(arbre: SceneTree, vue: SubViewport, dire: Callable) -> void:
	var monde := arbre.current_scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if monde == null or not monde.environment.fog_enabled:
		return
	var avant: Environment = vue.camera.environment
	vue.camera.environment = monde.environment.duplicate()
	vue.camera.environment.fog_enabled = false
	await vue.montrer(PremiereVue.dessins(arbre.current_scene), dire)
	vue.camera.environment = avant
