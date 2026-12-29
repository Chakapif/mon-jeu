extends "res://scripts/boss_final/foudre/cible.gd"
## =============================================================================
## elementaire.gd — Le corps de l'Élémentaire de foudre, entier ou en morceau
## =============================================================================
## Un modèle de la banque (Hywirl, Quaternius, CC0) couvert d'une matière
## d'énergie, yeux cachés. Il flotte, bondit en éclair, et reste intouchable sauf
## à terre. Un morceau porte le signe de sa charge. Ce qu'il fait est décidé par les
## phases, pas ici.
## Changer de modèle : « elementaire.modele » dans foudre.json.

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const ENERGIE := preload("res://scripts/boss_final/foudre/energie.gdshader")
const REPOS := "Flying_Idle"
const VOL := "Fast_Flying"
const COUP := "Headbutt"
const A_TERRE := "HitReact"
const SANS_BOUCLE := [COUP, "Punch", "Death"]

## Formes.RIEN pour le corps entier, sinon la charge du morceau.
var charge := Formes.RIEN
var taille := 4.5
var a_terre := false

var _r: Dictionary
var _animations: AnimationPlayer
var _matiere: ShaderMaterial
var _lampe: OmniLight3D
var _temps := 0.0
var _regard := Vector3.INF
var _echelle := 1.0


func _init(la_charge := Formes.RIEN, pv := 0) -> void:
	_r = Formes.reglages()["elementaire"]
	super(_r["nom"], pv if pv > 0 else int(_r["pv"]))
	charge = la_charge
	taille = float(_r["taille_m"] if charge == Formes.RIEN else _r["taille_morceau_m"])
	rayon_corps = float(_r["rayon_corps_m"]) * taille / float(_r["taille_m"])
	hauteur_visee = taille


func _ready() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = rayon_corps
	capsule.height = maxf(taille, rayon_corps * 2.0)
	var forme := CollisionShape3D.new()
	forme.name = "Forme"
	forme.shape = capsule
	forme.position.y = taille / 2.0
	add_child(forme)
	apparence = Node3D.new()
	add_child(apparence)
	_poser_le_modele()
	_lampe = OmniLight3D.new()
	_lampe.omni_range = taille * 4.0
	_lampe.light_energy = 2.0
	_lampe.position.y = taille * 0.6
	add_child(_lampe)
	coup_dans_le_vide.connect(func() -> void:
		EffetsSorts.etincelle(self, global_position + Vector3.UP * taille * 0.5))
	if charge != Formes.RIEN:
		teinter(Formes.teinte(charge), Formes.teinte(charge))
		var signe := Formes.symbole(charge, 0.6, true)
		signe.position.y = taille + 1.3
		add_child(signe)
	else:  # entier : les deux charges à la fois
		teinter(Formes.teinte(Formes.UN), Formes.teinte(Formes.ZERO))
	jouer(REPOS)


func teinter(teinte: Color, seconde: Color) -> void:
	_matiere.set_shader_parameter("teinte", Vector3(teinte.r, teinte.g, teinte.b))
	_matiere.set_shader_parameter("seconde", Vector3(seconde.r, seconde.g, seconde.b))
	_lampe.light_color = teinte.lerp(seconde, 0.5)


## Caché : ni vu, ni visé, ni touché.
func montrer(voulu: bool) -> void:
	visible = voulu
	(get_node("Forme") as CollisionShape3D).set_deferred("disabled", not voulu)
	if voulu:
		remove_from_group(Coulisses.GROUPE)
	else:
		add_to_group(Coulisses.GROUPE)


## Saute en éclair jusqu'à [param point] (ses pieds).
func bondir(point: Vector3) -> void:
	var milieu := Vector3.UP * taille * 0.5
	Formes.eclair(self, global_position + milieu, point + milieu)
	Formes.son(self, "eclair", point)
	placer(point)


func placer(point: Vector3) -> void:
	global_position = point
	reset_physics_interpolation()


## Vidé dans le sol : c'est le moment de le frapper.
func tomber(point: Vector3) -> void:
	placer(point)
	a_terre = true
	touchable = true
	_matiere.set_shader_parameter("energie", 0.25)
	apparence.rotation.x = -0.9
	jouer(A_TERRE)


func se_relever() -> void:
	a_terre = false
	touchable = false
	_matiere.set_shader_parameter("energie", 1.0)
	apparence.rotation.x = 0.0
	jouer(REPOS)


## Pour /kill : pourquoi il ne meurt pas, et quand recommencer.
func pourquoi_intouchable() -> String:
	return "" if touchable else "il n'encaisse qu'à terre, à refaire quand ses deux morceaux se percutent"


## Rapetisse jusqu'à une étincelle (part de 1 à 0).
func rapetisser(part: float) -> void:
	apparence.scale = Vector3.ONE * maxf(part, 0.02)
	_lampe.light_energy = lerpf(0.6, 2.0, part)


func regarder(point: Vector3) -> void:
	_regard = point


func jouer(nom: String) -> void:
	if _animations == null:
		return
	for complet in _animations.get_animation_list():
		if complet == nom or complet.ends_with("|" + nom):
			_animations.get_animation(complet).loop_mode = \
				Animation.LOOP_NONE if nom in SANS_BOUCLE else Animation.LOOP_LINEAR
			_animations.play(complet, 0.2)
			return


func _process(delta: float) -> void:
	_temps += delta
	apparence.position.y = 0.0 if a_terre else (sin(_temps * 2.2) * 0.5 + 0.5) * float(_r["flotte_m"])
	if a_terre or not _regard.is_finite():
		return
	var vers := _regard - global_position
	if Vector2(vers.x, vers.z).length() > 0.2:
		apparence.rotation.y = lerp_angle(apparence.rotation.y, atan2(vers.x, vers.z), minf(delta * 8.0, 1.0))


func _poser_le_modele() -> void:
	_matiere = ShaderMaterial.new()
	_matiere.shader = ENERGIE
	var chemin := str(_r["modele"])
	var scene := load(chemin) as PackedScene if ResourceLoader.exists(chemin) else null
	if scene == null:
		push_warning("elementaire.gd : modèle absent : %s" % chemin)
		var boule := SphereMesh.new()
		boule.radius = rayon_corps
		boule.height = taille
		var simple := Formes.maille(boule, _matiere)
		simple.position.y = taille / 2.0
		apparence.add_child(simple)
		return
	var modele := scene.instantiate() as Node3D
	apparence.add_child(modele)
	_mettre_a_la_taille(modele)
	var invisible := Formes.lumineuse(Color(0, 0, 0, 0))
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in maille.mesh.get_surface_count():
			var nom := str(maille.mesh.surface_get_material(i).resource_name) if maille.mesh.surface_get_material(i) != null else ""
			maille.set_surface_override_material(i, invisible if nom.begins_with("Eye") else _matiere)
	var lecteurs := modele.find_children("*", "AnimationPlayer", true, false)
	if not lecteurs.is_empty():
		_animations = lecteurs[0]


func _mettre_a_la_taille(modele: Node3D) -> void:
	var boite := AABB()
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		var ici: AABB = modele.global_transform.affine_inverse() * maille.global_transform * maille.get_aabb()
		boite = ici if boite.size == Vector3.ZERO else boite.merge(ici)
	if boite.size.y > 0.0001:
		_echelle = taille / boite.size.y
		modele.scale = Vector3.ONE * _echelle
		modele.position.y = -boite.position.y * _echelle
