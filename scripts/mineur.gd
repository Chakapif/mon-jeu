extends "res://scripts/bucheron.gd"
## =============================================================================
## mineur.gd — Miner les gros rochers : la pioche, la fente, la pierre, le retour
## =============================================================================
## Système « pierre » (data/systemes.json). Tout le métier (clic, refus, coups,
## sac plein, chemins, retour) est celui de bucheron.gd ; ici, ce qui diffère.
## Un rocher est un StaticBody3D nommé « Rocher… » (arbres.gd) : ceux de la carte
## d'essai sont posés dans scenes/essais/rochers.tscn.
## Réglages : scripts/bdd/data/pierre.json.

const FENDU := preload("res://scripts/rocher_fendu.gdshader")
const ROCHE := preload("res://scripts/nature_roche.gdshader")
const ROCHE_FENDUE := preload("res://scripts/nature_roche_fendue.gdshader")
## La pierre à vif, dans la cassure.
const GRAIN := preload("res://assets/matieres/roche.webp")
const GRAIN_RELIEF := preload("res://assets/matieres/roche_relief.webp")
## Les cailloux qui restent là où le rocher reviendra.
const GRAVATS := [
	preload("res://assets/kaykit/forest/Assets/gltf/Rock_3_A_Color1.gltf"),
	preload("res://assets/kaykit/forest/Assets/gltf/Rock_3_C_Color1.gltf"),
]
## Les pointes sur le modèle : hauteur sur le manche et écart au manche, en mètres.
const POINTES := Vector3(0.39, 0.5, 0.0)
## La hauteur où elles frappent, au-dessus des pieds du héros.
const HAUTEUR_DU_COUP := 0.6

var _face := Vector3.ZERO  # la surface du rocher, devant le héros
var _largeur := 0.0  # de son centre à cette face
var _moities: Array[Node3D] = []


func _init() -> void:
	name = "Mineur"
	add_to_group("mineur")
	systeme = "pierre"
	outil = "pioche"
	ressource = "pierre"
	debut_du_nom = Arbres.ROCHER
	nom_en_main = "Pioche"
	recolte = "pierre(s)"
	chose = "rocher"
	verbe = "miné"
	origine = "rocher miné"
	bruits = {"coup": "coup_de_pioche", "fin": "rocher_casse"}
	refus = {
		"outil": "Il faut une pioche pour miner un rocher",
		"loin": "Mets-toi tout contre le rocher",
		"sac": "Sac plein : pas de place pour la pierre",
	}
	couleurs = {
		"eclats": Color(0.45, 0.48, 0.51),
		"message": Color(0.75, 0.78, 0.82),
		"fumee": [Color(0.55, 0.56, 0.58, 0.9), Color(0.7, 0.7, 0.72, 0.0)],
	}
	fichiers_animations = [
		"res://assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_Tools.glb"]
	reglages = lire_reglages("pierre")


func configurer(joueur: CharacterBody3D, dialogue: Node, messages: Node) -> void:
	super(joueur, dialogue, messages)
	if not is_queued_for_deletion():
		_preparer_la_cassure.call_deferred()


# Une moitié de rocher cachée, dès l'ouverture de la carte : la carte graphique prépare la
# matière de la cassure là, et pas au premier coup de pioche.
func _preparer_la_cassure() -> void:
	var rochers := _joueur.get_parent().find_children(debut_du_nom + "*", "StaticBody3D", true, false)
	var maillage: Mesh = null if rochers.is_empty() else Arbres.maillage(rochers[0])
	if maillage == null:
		return
	var modele := MeshInstance3D.new()
	modele.name = "PierreAVif"
	modele.mesh = maillage
	modele.material_override = _matiere_fendue(maillage.surface_get_material(0))
	modele.visible = false
	add_child(modele)


# Un rocher n'est pas rond : on mesure sa face du côté du héros. INF en moins :
# le héros n'est pas à côté (il est monté dessus).
func _rayon(rocher: StaticBody3D) -> float:
	if rocher != _arbre:
		var face: Variant = _face_a(rocher, _joueur.global_position.y + HAUTEUR_DU_COUP)
		if face == null:
			return -INF
		_face = face
		var ecart := _face - rocher.global_position
		_largeur = Vector2(ecart.x, ecart.z).length()
	return _largeur


# Où une ligne droite du héros vers le centre du rocher touche sa surface, à
# cette hauteur du monde. null : elle ne le touche pas.
func _face_a(rocher: StaticBody3D, hauteur: float) -> Variant:
	var de := _joueur.global_position
	var vers := rocher.global_position
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(de.x, hauteur, de.z),
		Vector3(vers.x, hauteur, vers.z), rocher.collision_layer)
	var exclus: Array[RID] = [_joueur.get_rid()]
	for essai in 4:  # un autre joueur peut être devant
		rayon.exclude = exclus
		var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
		if touche.is_empty():
			return null
		if touche.collider == rocher:
			return touche.position
		exclus.append(touche.rid)
	return null


# Où les pointes entrent dans la pierre.
func _entaille(_vers: Vector3) -> Vector3:
	if _hache == null:
		return _face
	var pointes := _hache.global_transform * (_hache.get_child(0) as Node3D).transform \
		* POINTES
	var face: Variant = _face_a(_arbre, pointes.y)
	return _face if face == null else face


# La fente part du coup et s'élargit à chaque fois.
func _ebranler(vers: Vector3) -> void:
	if _coups == 1:  # si un seul coup suffit, _abattre() le fend
		_fendre(vers)
	var travers := vers.cross(Vector3.UP)
	var ouverture := float(reglages["fente"]) * _coups / (_coups_prevus - 1) / 2.0
	for i in 2:
		var choc := _moities[i].create_tween()
		var place := _arbre.global_position + travers * _cote(i) * _largeur
		choc.tween_property(_moities[i], "global_position",
			place + travers * _cote(i) * ouverture * 1.6, 0.05)
		choc.tween_property(_moities[i], "global_position",
			place + travers * _cote(i) * ouverture, 0.12)


func _abattre(vers: Vector3) -> void:
	if _coups == 1:
		_fendre(vers)
	super(vers)


# Chaque moitié rapetisse vers le pied de la face que frappe le héros : la pioche touche encore
# la pierre, la fente garde sa largeur et les moitiés leur place.
func _montrer(part: float, pivot: Node3D) -> void:
	_montre = part
	for moitie: Node3D in pivot.get_children():
		var dessin := moitie.get_child(0) as Node3D
		var pied: Vector3 = dessin.get_meta("pied")
		dessin.transform = Transform3D(Basis.from_scale(Vector3.ONE * part), pied - pied * part) * dessin.get_meta("entier")


## Un choc le brise (Cethiel, duel_dragons.gd), sans pioche et sans donner de pierre.
func renverser(rocher: StaticBody3D, vers: Vector3, repousse := true, chemin := true) -> bool:
	var largeur := _largeur
	_largeur = Arbres.rayon_tronc(rocher)
	var fait := super(rocher, vers, repousse, chemin)
	_largeur = largeur
	return fait


func _ouvrir_chemin(rocher: StaticBody3D, rayon: float) -> void:
	if not rocher.has_meta(&"sorti_de_terre"):
		super(rocher, rayon)


## Un rocher brisé revient, dès que personne n'est dessus.
func remettre(rocher: StaticBody3D) -> void:
	if _coupes.has(rocher):
		_coupes[rocher]["reste"] = 0.0


## Ce rocher va disparaître pour de bon : ni gravats, ni retour.
func oublier(rocher: StaticBody3D) -> void:
	if rocher == _arbre:
		interrompre()
	if not _coupes.has(rocher):
		return
	var coupe: Dictionary = _coupes[rocher]
	_coupes.erase(rocher)
	for reste: Variant in [coupe["pivot"], coupe["souche"]]:
		if is_instance_valid(reste):
			reste.queue_free()
	Navigation.pour(self).refermer(rocher)


# Deux fois le même dessin, coupé de part et d'autre de la cassure. Chaque moitié
# pivote sur son bord extérieur.
func _fendre(vers: Vector3) -> void:
	_moities = []
	var travers := vers.cross(Vector3.UP)
	var entier := _pivot.get_child(0) as MeshInstance3D
	var place := entier.global_transform
	var peinture := entier.mesh.surface_get_material(0)
	for i in 2:
		var moitie := Node3D.new()
		_pivot.add_child(moitie)
		moitie.global_position = _arbre.global_position + travers * _cote(i) * _largeur
		var dessin := entier if i == 0 else entier.duplicate() as MeshInstance3D
		if i == 0:
			_pivot.remove_child(entier)
		moitie.add_child(dessin)
		dessin.global_transform = place
		# Pour le rapetisser plus tard (_montrer) : sa place entière, et le pied de la face frappée,
		# vus de la moitié.
		dessin.set_meta("entier", dessin.transform)
		dessin.set_meta("pied", moitie.to_local(Vector3(_face.x, _arbre.global_position.y, _face.z)))
		var matiere := _matiere_fendue(peinture)
		matiere.set_shader_parameter("travers", (place.basis.inverse() * travers).normalized())
		matiere.set_shader_parameter("cote", _cote(i))
		dessin.material_override = matiere
		_moities.append(moitie)


# La matière d'une moitié : celle du rocher, qui montre en plus sa pierre à vif.
static func _matiere_fendue(peinture: Material) -> ShaderMaterial:
	var matiere: ShaderMaterial
	if peinture is ShaderMaterial:
		matiere = peinture.duplicate()  # ses images et ses réglages restent
		if matiere.shader == ROCHE:
			matiere.shader = ROCHE_FENDUE
	else:
		matiere = ShaderMaterial.new()
		matiere.shader = FENDU
		matiere.set_shader_parameter("dessin", peinture.albedo_texture)
	matiere.set_shader_parameter("grain", GRAIN)
	matiere.set_shader_parameter("grain_relief", GRAIN_RELIEF)
	return matiere


func _cote(i: int) -> float:
	return 1.0 if i == 0 else -1.0


# Les deux moitiés s'ouvrent, puis s'enfoncent dans la poussière.
func _tomber(rocher: StaticBody3D, pivot: Node3D, vers: Vector3, taille: float, pierres: int) -> void:
	if _moities.is_empty():  # renverser() : aucun coup de pioche ne l'a fendu
		var en_cours := [_arbre, _pivot]
		_arbre = rocher
		_pivot = pivot
		_fendre(vers)
		_arbre = en_cours[0]
		_pivot = en_cours[1]
	var duree := float(reglages["duree_chute"])
	var travers := vers.cross(Vector3.UP)
	for i in 2:
		var chute := _moities[i].create_tween().set_parallel()
		var debut := _moities[i].quaternion
		var angle := _cote(i) * deg_to_rad(float(reglages["ouverture_degres"]))
		var moitie := _moities[i]
		chute.tween_method(func(part: float) -> void:
			moitie.quaternion = Quaternion(vers, angle * part) * debut, 0.0, 1.0, duree) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		chute.tween_property(moitie, "global_position",
			moitie.global_position + travers * _cote(i) * _largeur * 0.3, duree)
		chute.chain().tween_property(moitie, "global_position:y",
			rocher.global_position.y - taille * 1.2, float(reglages["duree_au_sol"])) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_moities = []
	var suite := pivot.create_tween()
	suite.tween_interval(duree)
	suite.tween_callback(func() -> void:
		_fumee(rocher.global_position + Vector3.UP * taille * 0.3, travers, taille)
		_au_sol(rocher, pierres))
	suite.tween_interval(float(reglages["duree_au_sol"]))
	suite.tween_callback(pivot.queue_free)


# Ce qui reste au sol, sans rien bloquer, là où le rocher reviendra.
func _souche(rocher: StaticBody3D) -> Node3D:
	var gravats := Node3D.new()
	gravats.name = "Gravats"
	_joueur.get_parent().add_child(gravats)
	gravats.global_position = rocher.global_position
	var espace := rocher.get_world_3d().direct_space_state
	var restes := Arbres.restes(rocher)
	for i in int(reglages["gravats"]):
		var caillou: Node3D
		if restes.is_empty():
			caillou = (GRAVATS[i % GRAVATS.size()] as PackedScene).instantiate()
		else:
			caillou = MeshInstance3D.new()
			caillou.mesh = restes[i % restes.size()]
		gravats.add_child(caillou)
		# L'angle d'or les éparpille sans hasard ni paquet.
		var pas := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4) * _largeur * (0.25 + 0.6 * i / float(reglages["gravats"]))
		var haut := rocher.global_position + pas + Vector3.UP * 3.0
		var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(haut,
			haut + Vector3.DOWN * 8.0, 1, [rocher.get_rid(), _joueur.get_rid()]))
		caillou.global_position = sol.position if not sol.is_empty() else rocher.global_position + pas
		caillou.rotation.y = i * 1.7
		caillou.scale = Vector3.ONE * (0.55 + 0.15 * (i % 3))
	return gravats
