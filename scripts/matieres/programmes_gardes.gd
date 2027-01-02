extends RefCounted
## =============================================================================
## programmes_gardes.gd — Une carte déjà préparée dans ce lancement se rouvre sans se préparer de nouveau
## =============================================================================
## L'écran de chargement dessine quatre regards et des effets pour que Godot fabrique les programmes des matières avant le
## jeu (prechauffage.gd). Mais quand la carte s'en va, ses matières aussi, et Godot jette les programmes avec elles : au
## retour du grand siège, il fallait tout redessiner. On garde donc, pour chaque programme, une matière sans image
## (fiche_matiere.gd), ou le .gdshader : presque rien en mémoire, et le programme reste dans la carte graphique.
## Retenu une fois par carte et par lancement. Au journal : « matieres ».

const Fiche := preload("res://scripts/matieres/fiche_matiere.gd")

static var _gardees := {}  # fiche -> la matière ou le shader qui tient son programme
static var _cartes := {}   # scène -> true : ses regards et ses effets ont été dessinés


## Vrai si [param scene] (son chemin) a déjà été préparée depuis le lancement du jeu.
static func prete(scene: String) -> bool:
	return _cartes.has(scene)


## [param carte] vient d'être préparée en entier.
static func noter_prete(carte: Node) -> int:
	_cartes[carte.scene_file_path] = true
	return retenir(carte)


## Tient les programmes de tout ce qui se dessine sous [param racine], caché ou non. Renvoie combien sont nouveaux.
static func retenir(racine: Node) -> int:
	var avant := _gardees.size()
	var vues := {}
	for dessin: GeometryInstance3D in racine.find_children("*", "GeometryInstance3D", true, false):
		for matiere in _matieres_de(dessin):
			while matiere != null and not vues.has(matiere):
				vues[matiere] = true
				if matiere is ShaderMaterial:
					if matiere.shader != null:
						_gardees[matiere.shader.get_instance_id()] = matiere.shader
				else:
					var fiche := Fiche.de(matiere)
					var cle := Fiche.cle(fiche)
					if not fiche.is_empty() and not _gardees.has(cle):
						_gardees[cle] = Fiche.refaire(fiche)
				matiere = matiere.next_pass
	return _gardees.size() - avant


static func combien() -> int:
	return _gardees.size()


static func _matieres_de(dessin: GeometryInstance3D) -> Array[Material]:
	var liste: Array[Material] = [dessin.material_overlay, dessin.material_override]
	var maille: Mesh = null
	if dessin is MeshInstance3D or dessin is CPUParticles3D:
		maille = dessin.mesh
	elif dessin is MultiMeshInstance3D:
		maille = dessin.multimesh.mesh if dessin.multimesh != null else null
	if maille != null and dessin.material_override == null:
		for s in maille.get_surface_count():
			liste.append(dessin.get_active_material(s) if dessin is MeshInstance3D else maille.surface_get_material(s))
	return liste
