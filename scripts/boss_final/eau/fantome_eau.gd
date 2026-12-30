extends Fantome
## =============================================================================
## fantome_eau.gd — Le fantôme du Kraken, avec le Sorcier : la tentacule
## =============================================================================
## La seule attaque apprise sur sa plateforme : une tentacule se dresse, le sol givre et
## se fend dans la bande où elle va s'abattre, avec un liseré de braise au bord exact
## (matière « kraken » de scripts/effets_zone/). La bande suit le joueur, puis se fixe
## « verrou_s » avant le coup. On en sort au dash, ou d'un pas de côté.

const Kraken := preload("res://scripts/boss_final/eau/kraken.gd")
const Annonce := preload("res://scripts/effets_zone/annonce.gd")
const ANNONCE := preload("res://scenes/effets_zone/annonce.tscn")
const HAUTEUR_TOUCHEE := 3.0  # un saut n'évite rien

var _fiche: Dictionary
var _bras: Node3D
var _bande := Transform3D.IDENTITY  # au milieu de la zone, la longueur le long de Z
var _zone: Annonce
var _coup: Tween  # la tentacule qui s'abat


func _ready() -> void:
	super()
	_fiche = ReglagesBossFinal.lire("eau")["fantome"]
	_bras = Kraken.modele(Kraken.tentacule(), float(_fiche["hauteur_m"]))
	_bras.top_level = true
	var spectre := StandardMaterial3D.new()
	# Une chair d'eau noire, éclairée, et sa lueur sur les bords : un aplat bleu n'a pas de relief.
	spectre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spectre.albedo_color = Color(0.10, 0.22, 0.26, 0.72)
	spectre.roughness = 0.25
	spectre.rim_enabled = true
	spectre.rim = 1.0
	spectre.rim_tint = 0.2
	spectre.emission_enabled = true
	spectre.emission = Color(0.05, 0.16, 0.20)
	for maille: MeshInstance3D in _bras.find_children("*", "MeshInstance3D", true, false):
		maille.material_override = spectre
	add_child(_bras)
	_bras.visible = false


## Vrai si [param point] (monde) est sous la tentacule.
func sous_la_tentacule(point: Vector3) -> bool:
	var ici := _bande.affine_inverse() * point
	return absf(ici.x) <= float(_fiche["largeur_m"]) / 2.0 \
		and absf(ici.z) <= float(_fiche["longueur_m"]) / 2.0 and absf(ici.y) <= HAUTEUR_TOUCHEE


func _annoncer(joueur: Node3D) -> void:
	_bras.visible = true
	_viser(joueur)
	_bras.reset_physics_interpolation()
	_zone = ANNONCE.instantiate()
	_zone.boss = "kraken"
	_zone.geste = "esquiver"
	_zone.top_level = true
	add_child(_zone)
	var long := float(_fiche["longueur_m"])
	var zone := Annonce.bande(Vector3.BACK * -long / 2.0, Vector3.BACK, float(_fiche["largeur_m"]), long)
	_zone.annoncer(_bande, zone[0], zone[1], _bras.global_position)
	get_node("/root/Debug").noter_attaque(self, "tentacule", _duree_annonce() + float(_fiche["balayage_s"]))


# La même qu'attaquer(), qui ne la fixe qu'après l'annonce.
func _duree_annonce() -> float:
	return annonce_s if annonce_s > 0.0 else float(ReglagesBossFinal.lire("commun")["fantome"]["annonce_s"])


# La bande est centrée sur le joueur, la tentacule plantée à son bout, du côté du
# fantôme.
func _viser(joueur: Node3D) -> void:
	var vers := joueur.global_position - global_position
	vers.y = 0.0
	vers = vers.normalized() if vers.length() > 0.5 else Vector3.FORWARD
	_bande = Transform3D(Basis.looking_at(-vers), joueur.global_position)
	_bras.global_transform = Transform3D(Basis.looking_at(-vers),
		joueur.global_position - vers * float(_fiche["longueur_m"]) / 2.0)


func _physics_process(delta: float) -> void:
	if _attente > 0.0 and is_instance_valid(cible):
		var verrou := float(_fiche["verrou_s"])
		if _attente > verrou:
			_viser(cible)
			_bras.rotate_object_local(Vector3.BACK, sin(_attente * 5.0) * 0.12)
		if is_instance_valid(_zone):
			_zone.global_transform = _bande
			_zone.suivre(clampf(1.0 - _attente / _duree_annonce(), 0.0, 1.0))
	super(delta)


func _frapper(_joueur: Node3D) -> void:
	var duree := float(_fiche["balayage_s"])
	_coup = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_coup.tween_property(_bras, "rotation:x", _bras.rotation.x + PI / 2.0, 0.15)
	if is_instance_valid(_zone):
		_zone.frapper()
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		if sous_la_tentacule(joueur.global_position):
			get_node("/root/Debug").noter_touche(self, "tentacule")
			Punitions.pour(self).appliquer(joueur, "eau", "fantome_kraken")
	await get_tree().create_timer(duree, false, true).timeout


func _effacer() -> void:
	_bras.visible = false
	if is_instance_valid(_zone) and _zone.age < 0.0:
		_zone.annuler()


# Une tentacule de 5 m, debout.
func _silhouette() -> Node3D:
	if _coup != null:
		_coup.kill()
	_bras.scale = Vector3.ONE * 5.0 / float(_fiche["hauteur_m"])
	return _bras
