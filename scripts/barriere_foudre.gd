extends Node3D
## Barrière de foudre : un rideau d'éclairs qui ferme un passage.
## Son axe +Z regarde dehors. Fermée, elle arrête (sans dégâts) tout le monde,
## sauf qui est déjà dans le passage : il peut toujours en ressortir.
## Appeler fermer() et ouvrir().

const Calques := preload("res://scripts/calques.gd")
const Realiste := preload("res://scripts/foudre_realiste.gd")
const EPAISSEUR := 0.6
const EPAISSEUR_RAMPE := 0.3
const RAYON_JOUEUR := 0.35
const POITRINE_M := 1.2         # où l'éclair touche le joueur, au-dessus de ses pieds
const DECOLLE_S := 0.25         # sans contact pendant ce temps : il a lâché le mur

@export var couleur := Color(0.45, 0.65, 1.0)
@export var largeur := 10.0
@export var hauteur := 12.0
@export var sons_ouverture: Array[String] = ["foudre", "foudre_echo"]
@export var sons_fermeture: Array[String] = ["foudre"]
## Vrai : solide des deux côtés tant qu'elle est fermée.
@export var etanche := false
## Largeur du mur invisible s'il dépasse le rideau (0 : celle du rideau).
@export var largeur_mur := 0.0
## Largeur du passage entre ses rampes (0 : celle du rideau).
@export var largeur_passage := 0.0
## Longueur des murs invisibles posés sur les rampes, derrière le rideau : on
## n'entre pas en sautant par le côté (0 : pas de murs).
@export var profondeur := 0.0
## Vrai : dessinée entre les deux piliers d'un pont des îles, dans leur forme (foudre_realiste.gd).
## Le mur invisible garde sa taille.
@export var entre_piliers := false
## Ce qu'elle arrête : Calques.DECOR (tout) ou Calques.FEU (le joueur seul).
@export_flags_3d_physics var calque := Calques.DECOR

var fermee := false
## Combien de fois un éclair a claqué sur un joueur qui sautait contre elle.
var claques := 0
var _corps: StaticBody3D
var _dessin: Node3D       # foudre_realiste.gd, s'il la dessine
var _decolle_s := INF     # depuis quand le joueur ne la touche plus
var _a_claque := false    # déjà fait pour ce contact
var _murs: Array[CollisionShape3D] = []
var _dedans := false  # le joueur est dans le passage : rien ne le retient
var _passe := false   # il est allé plus loin que le rideau, et pas encore ressorti
var _eclairs := ImmediateMesh.new()
var _lumiere := OmniLight3D.new()
var _realiste := false  # dessinée par foudre_realiste.gd, et non par _eclairs
var _attente := 0.0
var _crepite := 0  # son crépitement (sons.gd, repeter) : quelques secondes vraies, puis silence


func _ready() -> void:
	var corps := StaticBody3D.new()
	corps.collision_layer = calque
	_murer(corps, Vector3(maxf(largeur, largeur_mur), hauteur, EPAISSEUR), Vector3.ZERO)
	if profondeur > 0.0:
		for cote: float in [-1.0, 1.0]:
			_murer(corps, Vector3(EPAISSEUR_RAMPE, hauteur, profondeur),
				Vector3(cote * (_demi_passage() + EPAISSEUR_RAMPE / 2.0), 0.0, -profondeur / 2.0))
	add_child(corps)
	_corps = corps
	var trait_eclairs := MeshInstance3D.new()
	trait_eclairs.mesh = _eclairs
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.albedo_color = couleur.lightened(0.3)
	trait_eclairs.material_override = matiere
	trait_eclairs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trait_eclairs)
	_lumiere.light_color = couleur
	_lumiere.light_energy = 2.0
	_lumiere.omni_range = largeur * 1.5
	_lumiere.position = Vector3(0.0, 3.0, 1.0)
	add_child(_lumiere)
	_realiste = Catalogue.systeme_actif("iles_realistes")
	if _realiste:
		_dessin = Realiste.pour(self, _lumiere)
		add_child(_dessin)
	visible = false


func _murer(corps: StaticBody3D, taille: Vector3, place: Vector3) -> void:
	var mur := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	mur.shape = boite
	mur.position = place + Vector3.UP * (hauteur / 2.0 - 1.0)
	mur.disabled = true
	corps.add_child(mur)
	_murs.append(mur)


func fermer() -> void:
	if fermee:
		return
	fermee = true
	_passe = false
	visible = true
	# Elle ne se referme jamais sur quelqu'un : dans le rideau, il compte dedans.
	var joueur := _joueur()
	_dedans = joueur != null and not _est_sorti(to_local(joueur.global_position))
	if joueur != null:
		joueur.collision_mask |= calque
	_jouer(sons_fermeture)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		_crepite = sons.repeter("barriere_boucle", self, 0.9, float(sons.reglages.get("barriere_crepite_s", 4.0)))


func ouvrir(en_silence := false) -> void:
	if not fermee:
		return
	fermee = false
	visible = false
	if has_node("/root/Sons"):
		get_node("/root/Sons").cesser(_crepite, "la barrière s'ouvre")
	for mur in _murs:
		mur.set_deferred("disabled", true)
	if not en_silence:
		_jouer(sons_ouverture)


## Vrai si le joueur est passé derrière elle, puis jusqu'à ce qu'il soit ressorti.
## Faux s'il était seulement dans le rideau quand elle s'est fermée.
func derriere(joueur: Node3D) -> bool:
	return _passe or to_local(joueur.global_position).z < -EPAISSEUR


func _physics_process(delta: float) -> void:
	if not fermee:
		return
	var joueur := _joueur()
	if joueur != null:
		var ici := to_local(joueur.global_position)
		if _est_sorti(ici):
			_dedans = false
			_passe = false
		elif ici.z < 0.0 and absf(ici.x) < _demi_passage() - 0.3:
			_dedans = true
			_passe = _passe or ici.z < -EPAISSEUR
		# Entre les deux, contre un mur, rien ne change : le toucher ne l'ouvre pas.
	for mur in _murs:
		mur.disabled = _dedans and not etanche
	if entre_piliers and _dessin != null and joueur is CharacterBody3D:
		_claquer_au_contact(joueur, delta)


# Le mur invisible monte plus haut que les piliers. Qui s'y cogne en sautant reçoit un éclair,
# sans dégâts : il voit ce qui l'arrête. Un seul par contact.
func _claquer_au_contact(joueur: CharacterBody3D, delta: float) -> void:
	if not _touche_le_mur(joueur):
		_decolle_s += delta
		if _decolle_s >= DECOLLE_S:
			_a_claque = false
		return
	_decolle_s = 0.0
	var pieds := to_local(joueur.global_position)
	if _a_claque or not _dessin.claquer(Vector3(pieds.x, pieds.y + POITRINE_M, EPAISSEUR / 2.0), pieds.y):
		return
	_a_claque = true
	claques += 1
	_jouer(["foudre_effet"] as Array[String])
	get_node("/root/Debug").noter("barriere", "éclair : le joueur saute contre le mur invisible du pont, à %.1f m de haut" % pieds.y)


func _touche_le_mur(joueur: CharacterBody3D) -> bool:
	if absf(to_local(joueur.global_position).z) > EPAISSEUR / 2.0 + RAYON_JOUEUR + 0.2:
		return false
	for i in joueur.get_slide_collision_count():
		if joueur.get_slide_collision(i).get_collider() == _corps:
			return true
	return false


# Dehors sans plus toucher aucun mur, même allumé.
func _est_sorti(ici: Vector3) -> bool:
	return ici.z > EPAISSEUR / 2.0 + RAYON_JOUEUR + 0.05 \
		or absf(ici.x) > _demi_passage() + EPAISSEUR_RAMPE + RAYON_JOUEUR - 0.05


func _demi_passage() -> float:
	return (largeur_passage if largeur_passage > 0.0 else largeur) / 2.0


func _joueur() -> CollisionObject3D:
	return get_tree().get_first_node_in_group("joueur") as CollisionObject3D


func _process(delta: float) -> void:
	if not fermee:
		return
	_attente -= delta
	if _attente > 0.0 or _realiste:
		return
	_attente = 0.08
	_eclairs.clear_surfaces()
	for i in 9:
		var x := -largeur / 2.0 + largeur * i / 8.0
		_eclairs.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for j in 11:
			var point := Vector3(x + randf_range(-0.45, 0.45), hauteur * j / 10.0 - 1.0, randf_range(-0.15, 0.15))
			_eclairs.surface_add_vertex(point)
			_eclairs.surface_add_vertex(point + Vector3(0.12, 0.0, 0.0))
		_eclairs.surface_end()


func _jouer(evenements: Array[String]) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		for evenement in evenements:
			sons.jouer(evenement, global_position)
