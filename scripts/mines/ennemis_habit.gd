extends Node
## =============================================================================
## ennemis_habit.gd — L'allure des gobelins et des trolls des mines
## =============================================================================
## Enfant d'un ennemi ordinaire (ennemi.gd), qui garde tout son comportement : la herse et
## les vagues ne reconnaissent que lui. Ici, seulement ce qu'on voit : taille, couleur de
## peau, armes en main, rythme des gestes, corps qui s'envole, danse autour du héros tombé.
## Réglages : bdd/data/mondes/mines/assauts_ennemis.json, clé « habits », par identifiant.
##
## Armes et corps ne font qu'un seul maillage, partagé par tous ceux qui se ressemblent :
## une foule ne coûte ni attache ni morceau de plus.

const Assaut := preload("res://scripts/assaut.gd")
const Calques := preload("res://scripts/calques.gd")
const SecousseCamera := preload("res://scripts/secousse_camera.gd")
const SOMMET := "Head_end"
const BARRE_M := 0.35
const DUREE_ENVOL := 0.5
const SECOUSSE_MORT := 0.05     # comme un squelette qui éclate (effets_os.gd)
const PORTEE_SECOUSSE := 12.0

static var _corps := {}     # « identifiant variante » -> le corps et ses armes
static var _gestes := {}    # identifiant -> ses gestes, à son rythme
static var _matieres := {}  # [matière, couleur] -> la matière teintée

var _fiche := {}
var _danse := ""

@onready var _ennemi: CharacterBody3D = get_parent()


func _ready() -> void:
	_ennemi.ready.connect(_habiller, CONNECT_ONE_SHOT)


func _habiller() -> void:
	_fiche = Assaut.reglages().get("habits", {}).get(_ennemi.id_pnj, {})
	var mailles: Array = _ennemi.modele_racine.find_children("*", "MeshInstance3D", true, false)
	if _fiche.is_empty() or mailles.is_empty():
		return
	var maille: MeshInstance3D = mailles[0]
	# Le modèle vient avec cinq attaches vides, replacées à chaque image pour rien.
	for attache: BoneAttachment3D in _ennemi.modele_racine.find_children("*", "BoneAttachment3D", true, false):
		if attache.bone_name.ends_with("_end"):
			attache.free()
	_donner_sa_taille(maille)
	var peau := maille.get_active_material(0)
	if not _fiche["porte"].is_empty():  # sinon, il est sculpté avec ses armes
		var variante: int = randi() % _fiche["porte"].size()
		var cle := "%s %d" % [_ennemi.id_pnj, variante]
		if not _corps.has(cle):
			_corps[cle] = _armer(maille, _fiche["porte"][variante])
		maille.mesh = _corps[cle]
	maille.set_surface_override_material(0, _teinter(peau, Color(_fiche["teintes"].pick_random()) * float(_fiche["eclat"])))
	_regler_les_gestes()
	_ennemi.mort.connect(_s_envoler)
	get_node("/root/Joueur").personnage.pv_change.connect(_sur_pv_du_heros)


# Le modèle, pas son support : un grand troll redresse le sien à chaque image (elephant.gd).
# Mesuré debout, du sol au sommet du crâne : sculpté bras ouverts, son maillage est plus bas.
func _donner_sa_taille(maille: MeshInstance3D) -> void:
	var modele: Node3D = _ennemi.modele_racine.get_child(0)
	var os: Skeleton3D = maille.get_node(maille.skeleton)
	var crane := os.get_bone_global_rest(os.find_bone(SOMMET)).origin
	var taille := randf_range(_fiche["taille_m"][0], _fiche["taille_m"][1])
	modele.scale = Vector3.ONE * taille / (modele.global_transform.affine_inverse() * os.global_transform * crane).y
	_ennemi.get_node("BarreVie").position.y = taille + BARRE_M


static func _teinter(matiere: Material, couleur: Color) -> Material:
	var cle := [matiere, couleur]
	if not _matieres.has(cle):
		var teintee: BaseMaterial3D = matiere.duplicate()
		teintee.albedo_color = Color(couleur, 1.0)
		_matieres[cle] = teintee
	return _matieres[cle]


# --- Le corps et ses armes, en un seul maillage -------------------------------------

func _armer(maille: MeshInstance3D, pieces: Array) -> Mesh:
	var importe := ImporterMesh.new()
	for surface in maille.mesh.get_surface_count():
		importe.add_surface(Mesh.PRIMITIVE_TRIANGLES, maille.mesh.surface_get_arrays(surface), [], {},
			maille.mesh.surface_get_material(surface))
	for piece: Dictionary in pieces:
		_ajouter(importe, maille, piece)
	importe.generate_lods(25.0, 60.0, [])
	return importe.get_mesh()


# Une pièce suit un os comme si elle avait été sculptée avec lui. Place et taille en mètres,
# pour un modèle à sa taille d'origine.
func _ajouter(importe: ImporterMesh, maille: MeshInstance3D, piece: Dictionary) -> void:
	var os: Skeleton3D = maille.get_node(maille.skeleton)
	var lien := _lien(maille.skin, os, piece["os"])
	if lien < 0:
		push_warning("ennemis_habit.gd : os inconnu « %s »" % piece["os"])
		return
	var modele: Node3D = _ennemi.modele_racine.get_child(0)
	var unite := 1.0 / (modele.global_transform.affine_inverse() * os.global_transform).basis.get_scale().x
	var angles: Array = piece["rotation_degres"]
	var ou: Array = piece["position"]
	var pose := Transform3D(Basis.from_euler(Vector3(angles[0], angles[1], angles[2]) * PI / 180.0)
		.scaled(Vector3.ONE * unite * float(piece["echelle"])), Vector3(ou[0], ou[1], ou[2]) * unite)
	var place := maille.skin.get_bind_pose(lien).affine_inverse() * pose
	var objet: Node3D = (load(piece["modele"]) as PackedScene).instantiate()
	for morceau: MeshInstance3D in objet.find_children("*", "MeshInstance3D", true, false):
		var ici := place * _dans(objet, morceau)
		for surface in morceau.mesh.get_surface_count():
			importe.add_surface(Mesh.PRIMITIVE_TRIANGLES, _attacher(morceau.mesh.surface_get_arrays(surface), ici, lien),
				[], {}, morceau.mesh.surface_get_material(surface))
	objet.free()


static func _lien(peau: Skin, os: Skeleton3D, nom: String) -> int:
	for i in peau.get_bind_count():
		if peau.get_bind_name(i) == nom or peau.get_bind_bone(i) == os.find_bone(nom) and peau.get_bind_name(i) == "":
			return i
	return -1


static func _dans(racine: Node3D, noeud: Node3D) -> Transform3D:
	var place := Transform3D.IDENTITY
	while noeud != racine:
		place = noeud.transform * place
		noeud = noeud.get_parent()
	return racine.transform * place


static func _attacher(tableaux: Array, place: Transform3D, lien: int) -> Array:
	var neufs := []
	neufs.resize(Mesh.ARRAY_MAX)
	neufs[Mesh.ARRAY_VERTEX] = place * (tableaux[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var normales: PackedVector3Array = tableaux[Mesh.ARRAY_NORMAL]
	for i in normales.size():
		normales[i] = (place.basis * normales[i]).normalized()
	neufs[Mesh.ARRAY_NORMAL] = normales
	neufs[Mesh.ARRAY_TEX_UV] = tableaux[Mesh.ARRAY_TEX_UV]
	neufs[Mesh.ARRAY_INDEX] = tableaux[Mesh.ARRAY_INDEX]
	var liens := PackedInt32Array()
	var poids := PackedFloat32Array()
	liens.resize(normales.size() * 4)
	poids.resize(normales.size() * 4)
	for i in normales.size():
		liens[i * 4] = lien
		poids[i * 4] = 1.0
	neufs[Mesh.ARRAY_BONES] = liens
	neufs[Mesh.ARRAY_WEIGHTS] = poids
	return neufs


# --- Ses gestes ---------------------------------------------------------------------

# Les petites jambes vont vite, les grosses lentement ; le coup s'abat au moment où il blesse.
func _regler_les_gestes() -> void:
	var lecteur: AnimationPlayer = _ennemi.lecteur
	var nom: String = _ennemi.bibliotheque_animations
	if not _gestes.has(_ennemi.id_pnj):
		var siens := AnimationLibrary.new()
		var communs := lecteur.get_animation_library(nom)
		for geste in communs.get_animation_list():
			siens.add_animation(geste, _au_rythme(geste, communs.get_animation(geste).duplicate(true)))
		_apprendre_a_danser(siens)
		_gestes[_ennemi.id_pnj] = siens
	lecteur.stop()
	lecteur.remove_animation_library(nom)
	lecteur.add_animation_library(nom, _gestes[_ennemi.id_pnj])
	_danse = _nom_entier(_gestes[_ennemi.id_pnj].get_animation_list(), _fiche.get("danse", ""))
	_ennemi._jouer(_ennemi.anim_repos)
	lecteur.seek(randf() * lecteur.current_animation_length)  # chacun à son rythme


func _apprendre_a_danser(gestes: AnimationLibrary) -> void:
	for autre: AnimationPlayer in _ennemi.modele_racine.find_children("*", "AnimationPlayer", true, false):
		var geste := _nom_entier(autre.get_animation_list(), _fiche.get("danse", ""))
		if geste == "" or gestes.has_animation(geste):
			continue
		var danse: Animation = autre.get_animation(geste).duplicate(true)
		danse.loop_mode = Animation.LOOP_LINEAR
		gestes.add_animation(geste, _au_rythme(geste, danse))


static func _nom_entier(noms: Array, court: String) -> String:
	for nom: String in noms:
		if court != "" and nom.get_slice("|", nom.get_slice_count("|") - 1) == court:
			return nom
	return ""


func _au_rythme(nom: String, geste: Animation) -> Animation:
	var court := nom.get_slice("|", nom.get_slice_count("|") - 1)
	var secondes := float(_fiche["durees_s"].get(court, 0.0))
	if secondes <= 0.0 or geste.length <= 0.0:
		return geste
	var facteur := secondes / geste.length
	for piste in geste.get_track_count():
		var cles := range(geste.track_get_key_count(piste))
		if facteur > 1.0:
			cles.reverse()  # sans jamais dépasser la clé voisine
		for cle: int in cles:
			geste.track_set_key_time(piste, cle, geste.track_get_key_time(piste, cle) * facteur)
	geste.length = secondes
	return geste


# --- Sa mort, et celle du héros -----------------------------------------------------

# Il s'envole loin du héros. Un corps à fouiller tombe sur place, sous son signe.
func _s_envoler() -> void:
	var heros: Node3D = _ennemi._joueur
	if heros == null:
		return
	if heros.global_position.distance_to(_ennemi.global_position) <= PORTEE_SECOUSSE:
		SecousseCamera.secouer(get_tree(), SECOUSSE_MORT)
	var loin := float(_fiche["envol_m"]) * randf_range(0.6, 1.2)
	if loin <= 0.0 or not _ennemi.butin.is_empty():
		return
	var vers := (_ennemi.global_position - heros.global_position) * Vector3(1, 0, 1)
	vers = (vers.normalized() if vers.length() > 0.01 else Vector3.FORWARD).rotated(Vector3.UP, randf_range(-0.5, 0.5))
	var buste := _ennemi.global_position + Vector3.UP
	var mur := _ennemi.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(buste, buste + vers * loin, Calques.OBSTACLES))
	if not mur.is_empty():
		loin = maxf(buste.distance_to(mur["position"]) - 0.5, 0.0)
	var corps: Node3D = _ennemi.modele_racine
	var depart := corps.global_position
	var cap := corps.global_rotation.y
	var haut := loin * randf_range(0.35, 0.6)
	var tour := randf_range(-PI, PI)
	var vol := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	vol.tween_method(func(part: float) -> void:
		corps.global_position = depart + vers * loin * part + Vector3.UP * 4.0 * haut * part * (1.0 - part)
		corps.global_rotation.y = cap + tour * part, 0.0, 1.0, DUREE_ENVOL)


func _sur_pv_du_heros(pv: int, _pv_max: int) -> void:
	if pv <= 0:
		_feter.call_deferred()  # après oublier_joueur(), qui le renverrait marcher


# Comme les squelettes de Jeanzantest, et avec les mêmes réglages : ils sautent autour du
# héros tombé jusqu'à l'écran noir.
func _feter() -> void:
	var fiche: Dictionary = Assaut.reglages()["plaisirs"]["danse"]
	if _danse == "" or not fiche["actif"] or not is_inside_tree() or not _ennemi.est_vivant() or _ennemi._joueur == null \
			or _ennemi.global_position.distance_to(_ennemi._joueur.global_position) > float(fiche["rayon_m"]):
		return
	_ennemi._danse = _danse
	_ennemi._changer_etat(_ennemi.Etat.REPOS)
	_ennemi._jouer(_danse, true)
	_ennemi.lecteur.seek(randf() * _ennemi.lecteur.current_animation_length)
