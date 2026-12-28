extends Node3D
## =============================================================================
## kraken.gd — Le corps du Kraken : ce qu'on voit, et sa vie
## =============================================================================
## Une grosse pieuvre et ses tentacules (modèles de Quaternius, à remplacer un
## jour par un vrai Kraken). Il ne décide rien : plateforme.gd lui dit d'ouvrir la
## gueule, d'avaler, de se taire ou de mourir.

const Cible := preload("res://scripts/boss_final/eau/cible_kraken.gd")
const MODELE := "res://assets/quaternius/creatures/squidle.glb"
const TENTACULE := "res://assets/quaternius/creatures/tentacule.glb"
const COULE := 5.0  # m/s, une fois mort : en trois secondes, l'autel est dégagé

var fiche: Dictionary
var cible: Cible
var gueule_ouverte := false
var yeux_allumes := false
## Le silence : tout pend, il ne bouge plus.
var assomme := false

var _corps: Node3D
var _lecteur: AnimationPlayer
var _tentacules: Array[Node3D] = []
var _lecteurs: Array[AnimationPlayer] = []
var _bouche: MeshInstance3D
var _yeux: StandardMaterial3D
var _gonfle := 1.0
var _regard := 0.0
var _mort := false


func preparer(valeurs: Dictionary) -> void:
	fiche = valeurs
	_batir()


## Le combat commence : il a une vie, et on peut le viser.
func reveiller(points_de_vie: int, niveau: int) -> void:
	cible = Cible.new({"nom": fiche["nom"], "niveau": niveau, "points_de_vie": points_de_vie,
		"rayon_corps": float(fiche["rayon_m"])})
	add_child(cible)
	cible.apparence = _corps
	cible.global_position = global_position


func ouvrir_gueule(oui: bool) -> void:
	gueule_ouverte = oui


## Retire [param part] de sa vie entière, quoi que vaille le plancher.
func perdre(part: float) -> void:
	var p: Personnage = cible.personnage
	p.modifier_pv(-mini(roundi(p.obtenir_pv_max() * part), p.obtenir_pv() - 1))


func avaler() -> void:
	_gonfle += float(fiche["gonfle_par_oursin"])
	_jouer("HitReact")


func crier() -> void:
	_jouer("Headbutt")


func se_taire(oui: bool) -> void:
	assomme = oui
	cible.touchable = oui
	for lecteur in _lecteurs:
		lecteur.speed_scale = 0.15 if oui else 1.0


## Il coule. Son corps ne repousse plus personne : l'autel est à sa place.
func mourir() -> void:
	_mort = true
	cible.collision_layer = 0
	cible.collision_mask = 0
	_jouer("Death", false)
	for lecteur in _lecteurs:
		lecteur.speed_scale = 0.0


## Se tourne vers [param point] (monde).
func regarder(point: Vector3) -> void:
	var vers := point - global_position
	if Vector2(vers.x, vers.z).length() > 1.0:
		_regard = atan2(vers.x, vers.z)


## Un coup de tentacule parti de son côté, vers [param point] (monde).
func frapper_vers(point: Vector3) -> void:
	var rang := -1
	var pres := INF
	for i in _tentacules.size():
		var loin := _tentacules[i].global_position.distance_to(point)
		if loin < pres:
			pres = loin
			rang = i
	if rang >= 0:
		_animer(_lecteurs[rang], "Attack", false)


func _physics_process(delta: float) -> void:
	if _corps == null:
		return
	if cible != null:
		cible.suivre(global_position, float(fiche["hauteur_m"]) * 0.5,
			get_tree().get_nodes_in_group("joueur"))
	if _mort:
		position.y -= COULE * delta
		return
	_corps.rotation.y = lerp_angle(_corps.rotation.y, _regard, clampf(2.5 * delta, 0.0, 1.0))
	_corps.scale = _corps.scale.lerp(Vector3.ONE * _gonfle, clampf(3.0 * delta, 0.0, 1.0))
	var ouverte := 1.0 if gueule_ouverte and not assomme else 0.12
	_bouche.scale = _bouche.scale.lerp(Vector3(1.0, ouverte, 1.0), clampf(8.0 * delta, 0.0, 1.0))
	_yeux.emission_energy_multiplier = move_toward(_yeux.emission_energy_multiplier,
		4.0 if yeux_allumes else 0.1, 8.0 * delta)
	for i in _lecteurs.size():
		if not _lecteurs[i].is_playing():
			_animer(_lecteurs[i], "Idle", true)
	if not _lecteur.is_playing():
		_animer(_lecteur, "Flying_Idle", true)


func _jouer(nom: String, reprendre := true) -> void:
	_animer(_lecteur, nom, false)
	if not reprendre:
		_lecteur.clear_queue()


# Les noms d'origine sont à rallonge : on cherche le premier qui contient le mot.
static func _animer(lecteur: AnimationPlayer, mot: String, boucle: bool) -> void:
	for nom in lecteur.get_animation_list():
		if mot in nom:
			lecteur.get_animation(nom).loop_mode = \
				Animation.LOOP_LINEAR if boucle else Animation.LOOP_NONE
			lecteur.play(nom, 0.2)
			return


# --- Le modèle ----------------------------------------------------------------

func _batir() -> void:
	_corps = Node3D.new()
	add_child(_corps)
	var haut := float(fiche["hauteur_m"])
	var tete := modele(MODELE, haut)
	tete.position.y = -haut * 0.5
	_corps.add_child(tete)
	_lecteur = tete.find_children("*", "AnimationPlayer", true, false)[0]
	_animer(_lecteur, "Flying_Idle", true)
	var nombre := int(fiche["tentacules"])
	for i in nombre:
		var angle := TAU * (i + 0.5) / nombre
		var bras := modele(TENTACULE, float(fiche["longueur_tentacule_m"]))
		# Ils partent du bas du corps, vers l'extérieur et un peu vers le bas.
		bras.position = Vector3(sin(angle), 0.0, cos(angle)) * float(fiche["rayon_m"]) * 0.6 \
			+ Vector3.DOWN * haut * 0.3
		bras.rotation = Vector3(deg_to_rad(110.0), angle, 0.0)
		_corps.add_child(bras)
		_tentacules.append(bras)
		var lecteur: AnimationPlayer = bras.find_children("*", "AnimationPlayer", true, false)[0]
		_lecteurs.append(lecteur)
		_animer(lecteur, "Idle", true)
		lecteur.seek(randf() * 2.0)
	var devant := Vector3(0.0, -haut * 0.12, float(fiche["rayon_m"]) * 0.75)
	var trou := SphereMesh.new()
	trou.radius = 2.2
	trou.height = 4.4
	var noir := StandardMaterial3D.new()
	noir.albedo_color = Color(0.02, 0.0, 0.03)
	noir.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trou.material = noir
	_bouche = MeshInstance3D.new()
	_bouche.mesh = trou
	_bouche.position = devant
	_corps.add_child(_bouche)
	_yeux = StandardMaterial3D.new()
	_yeux.albedo_color = Color(0.8, 0.95, 1.0)
	_yeux.emission_enabled = true
	_yeux.emission = Color(0.75, 0.95, 1.0)
	_yeux.emission_energy_multiplier = 0.1
	_yeux.disable_fog = true  # dans l'encre, on ne voit qu'eux
	for cote in [-1.0, 1.0]:
		var oeil := SphereMesh.new()
		oeil.radius = 0.9
		oeil.height = 1.8
		oeil.material = _yeux
		var visuel := MeshInstance3D.new()
		visuel.mesh = oeil
		visuel.position = devant + Vector3(cote * 2.6, haut * 0.2, -0.4)
		_corps.add_child(visuel)


## Charge un modèle et le met à [param hauteur] mètres. On mesure ses os : la
## boîte d'un maillage animé ne tient pas compte de l'échelle de son squelette.
static func modele(chemin: String, hauteur: float) -> Node3D:
	var racine := Node3D.new()
	var scene: Node3D = (load(chemin) as PackedScene).instantiate()
	racine.add_child(scene)
	var bas := INF
	var haut := -INF
	for squelette: Skeleton3D in scene.find_children("*", "Skeleton3D", true, false):
		var repere := Transform3D.IDENTITY
		var noeud: Node = squelette
		while noeud != racine:
			if noeud is Node3D:
				repere = noeud.transform * repere
			noeud = noeud.get_parent()
		for os in squelette.get_bone_count():
			var y := (repere * squelette.get_bone_global_rest(os).origin).y
			bas = minf(bas, y)
			haut = maxf(haut, y)
	if haut - bas > 0.0001:
		scene.scale *= hauteur / (haut - bas)
		scene.position.y = -bas * hauteur / (haut - bas)
	return racine
