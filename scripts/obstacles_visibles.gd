extends RefCounted
## =============================================================================
## obstacles_visibles.gd — Rien n'arrête le joueur sans se voir
## =============================================================================
## Appliqué au chargement aux cartes où le réglage « obstacles_visibles » vaut
## plus que 0, sans toucher aux scènes du décor :
##  - la collision d'un tronc prend le rayon du tronc affiché ;
##  - un objet de moins de HAUTEUR_FRANCHIE ne bloque plus : on passe dessus ;
##  - le héros glisse le long d'un obstacle au lieu de s'y figer.

const HAUTEUR_FRANCHIE := 0.6
## Hauteur à laquelle on mesure un tronc, dans le repère du modèle.
const HAUTEUR_MESURE := 0.4
const DECORS := ["Decors", "DecorsForest"]


static func ajuster(carte: Node) -> void:
	# Godot, par défaut, fige un corps au sol qui bute de biais sur une arête ou
	# une pente raide : le héros restait cloué sur le terrain nu. Il glisse.
	carte.get_node("Player").floor_block_on_wall = false
	var troncs := {}  # maillage -> forme
	for nom: String in DECORS:
		if not carte.has_node(nom):  # un monde a ses propres arbres (decor_monde.gd)
			continue
		for corps in carte.get_node(nom).get_children():
			var collision := corps.get_node_or_null("Collision") as CollisionShape3D
			var modele := corps.get_node_or_null("Mesh") as Node3D
			if collision == null or modele == null:
				continue
			if haut_visible(corps) < HAUTEUR_FRANCHIE:
				collision.disabled = true
			elif collision.shape is CapsuleShape3D:
				for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false) + [modele]:
					if maille is MeshInstance3D:
						collision.shape = _forme(troncs, maille.mesh, collision.shape)
						break
	# La forêt lointaine : le k-ième corps va avec la k-ième instance dessinée.
	var lointaine := carte.get_node_or_null("ForestFar")
	if lointaine == null:
		return
	var dessins := lointaine.find_children("*", "MultiMeshInstance3D", false, false)
	var corps := lointaine.find_children("TreeFar_*", "StaticBody3D", false, false)
	if dessins.is_empty():
		return
	var par_dessin := corps.size() / dessins.size()
	for k in corps.size():
		var collision := corps[k].get_node("Collision") as CollisionShape3D
		var maillage: Mesh = dessins[k / par_dessin].multimesh.mesh
		collision.shape = _forme(troncs, maillage, collision.shape)


## Hauteur de ce qu'on voit d'un corps de décor, au-dessus de son pied (m).
static func haut_visible(corps: Node3D) -> float:
	var haut := 0.0
	for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		var boite := maille.global_transform * maille.get_aabb()
		haut = maxf(haut, boite.end.y - corps.global_position.y)
	return haut


## Rayon du tronc d'un modèle d'arbre, à HAUTEUR_MESURE de son pied.
static func rayon_tronc(maillage: Mesh) -> float:
	var points := maillage.get_faces()
	var rayon := 0.0
	for i in range(0, points.size(), 3):
		for k in 3:
			var a := points[i + k]
			var b := points[i + (k + 1) % 3]
			if (a.y - HAUTEUR_MESURE) * (b.y - HAUTEUR_MESURE) >= 0.0:
				continue
			var p := a.lerp(b, (HAUTEUR_MESURE - a.y) / (b.y - a.y))
			rayon = maxf(rayon, Vector2(p.x, p.z).length())
	return rayon


static func _forme(troncs: Dictionary, maillage: Mesh, ancienne: CapsuleShape3D) -> CapsuleShape3D:
	if not troncs.has(maillage):
		var forme := ancienne.duplicate() as CapsuleShape3D
		var rayon := rayon_tronc(maillage)
		if rayon > 0.0:
			forme.radius = rayon
		troncs[maillage] = forme
	return troncs[maillage]
