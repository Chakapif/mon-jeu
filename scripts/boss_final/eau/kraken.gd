extends Node3D
## =============================================================================
## kraken.gd — Le corps du Kraken : ce qu'on voit, et sa vie
## =============================================================================
## Une tête de pieuvre, huit tentacules et une gueule à crocs (auteurs et licences :
## assets/boss_final/kraken/License.txt). Il ne décide rien : plateforme.gd lui dit
## d'ouvrir la gueule, d'avaler, de frapper, de se taire ou de mourir. Ses coups sont
## ceux de ses propres tentacules : attaquer() choisit laquelle (ossature/tentacule.gd).
## Système « vieux_poulpe » : le corps et les bras d'un vrai poulpe (corps_poulpe.gd). Rien
## d'autre ne change : mêmes gestes, mêmes coups.

const Cible := preload("res://scripts/boss_final/eau/cible_kraken.gd")
const Tentacule := preload("res://scripts/boss_final/ossature/tentacule.gd")
const CorpsPoulpe := preload("res://scripts/boss_final/eau/corps_poulpe.gd")
const MODELE := "res://assets/boss_final/kraken/tete.glb"
const TENTACULE := "res://assets/boss_final/kraken/tentacule.glb"
const GUEULE := "res://assets/boss_final/kraken/gueule.glb"
const CHUTE_DES_BRAS_S := 1.8
const DOULEUR_S := 1.2  # il ne sursaute pas à chaque coup
const COULE := 5.0  # m/s, une fois mort : en trois secondes, l'autel est dégagé

var fiche: Dictionary
var cible: Cible
var gueule_ouverte := false
var yeux_allumes := false
## Le silence : tout pend, il ne bouge plus.
var assomme := false
## Là où ses tentacules se dressent ; à changer si la gravité se retourne.
var haut := Vector3.UP:
	set(valeur):
		haut = valeur
		for tentacule in _tentacules:
			tentacule.haut = valeur

var _corps: Node3D
var _lecteur: AnimationPlayer
var _tentacules: Array[Tentacule] = []
var _bouche: Node3D
var _poulpe: CorpsPoulpe   # null : l'ancien modèle
var _douleur := 0.0
var _yeux: StandardMaterial3D
var _eclat := 4.0          # la force de ses yeux allumés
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
	cible.blesse.connect(_souffrir)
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


# Blessé pendant son silence, il se contracte.
func _souffrir(_degats: int) -> void:
	if _poulpe == null or _mort or not assomme or _douleur > 0.0:
		return
	_douleur = DOULEUR_S
	_jouer("Blessure")


func se_taire(oui: bool) -> void:
	assomme = oui
	cible.touchable = oui
	for tentacule in _tentacules:
		tentacule.renoncer()
		tentacule.animer(0.15 if oui else 1.0)


## Il coule. Son corps ne repousse plus personne : l'autel est à sa place.
func mourir() -> void:
	_mort = true
	yeux_allumes = false
	cible.collision_layer = 0
	cible.collision_mask = 0
	_jouer("Death", false)
	for tentacule in _tentacules:
		if _poulpe != null:
			tentacule.tomber(CHUTE_DES_BRAS_S)
			continue
		tentacule.renoncer()
		tentacule.animer(0.0)


## Où est sa gueule, dans le monde : c'est de là qu'il aspire.
func gueule() -> Vector3:
	return _bouche.global_position


## Se tourne vers [param point] (monde).
func regarder(point: Vector3) -> void:
	var vers := point - global_position
	if Vector2(vers.x, vers.z).length() > 1.0:
		_regard = atan2(vers.x, vers.z)


## Une de ses tentacules frappe [param point] (monde, ou un Callable qui le donne) dans
## [param dans] secondes. Formes et options : tentacule.gd. Renvoie la tentacule, ou null
## si aucune n'est libre ou ne s'allonge jusque-là : il n'y a alors pas d'attaque.
func attaquer(point: Variant, dans: float, forme: String, options := {}) -> Tentacule:
	var tentacule := tentacule_pour(point.call() if point is Callable else point)
	if tentacule != null:
		tentacule.frapper(point, dans, forme, options)
	return tentacule


## Jusqu'où ses tentacules s'allongent, à partir de maintenant.
func allonger(metres: float) -> void:
	for tentacule in _tentacules:
		tentacule.portee = metres


## La plus proche de ce point, parmi celles qui sont libres et l'atteignent.
func tentacule_pour(point: Vector3) -> Tentacule:
	var choisie: Tentacule = null
	var pres := INF
	for tentacule in _tentacules:
		var loin := tentacule.accroche().distance_to(point)
		if loin < pres and tentacule.libre() and tentacule.atteint(point):
			pres = loin
			choisie = tentacule
	return choisie


func _physics_process(delta: float) -> void:
	if _corps == null:
		return
	_douleur = maxf(_douleur - delta, 0.0)
	if cible != null:
		cible.suivre(global_position, float(fiche["hauteur_m"]) * 0.5,
			get_tree().get_nodes_in_group("joueur"))
	_yeux.emission_energy_multiplier = move_toward(_yeux.emission_energy_multiplier,
		_eclat if yeux_allumes else 0.1, 8.0 * delta)
	if _mort:
		position.y -= COULE * delta
		return
	_corps.rotation.y = lerp_angle(_corps.rotation.y, _regard, clampf(2.5 * delta, 0.0, 1.0))
	_corps.scale = _corps.scale.lerp(Vector3.ONE * _gonfle, clampf(3.0 * delta, 0.0, 1.0))
	var ouverte := 1.0 if gueule_ouverte and not assomme else 0.12
	# Fermée, elle est écrasée et rentrée dans la peau : deux lèvres serrées.
	var forme := Vector3(lerpf(0.55, 1.0, ouverte), ouverte, lerpf(0.05, 1.0, ouverte))
	_bouche.scale = _bouche.scale.lerp(forme, clampf(8.0 * delta, 0.0, 1.0))
	if _poulpe != null:
		_poulpe.ouvrir(inverse_lerp(0.12, 1.0, _bouche.scale.y))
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

## Les réglages du vieux poulpe, ou {} s'il n'est pas là.
static func vieux_poulpe() -> Dictionary:
	return ReglagesBossFinal.lire("eau")["vieux_poulpe"] if Catalogue.systeme_actif("vieux_poulpe") else {}


## Le modèle d'un de ses bras, pour qui en veut un ailleurs (son fantôme).
static func tentacule() -> String:
	return vieux_poulpe().get("bras", TENTACULE)


func _batir() -> void:
	_corps = Node3D.new()
	add_child(_corps)
	if not vieux_poulpe().is_empty():
		_batir_le_poulpe(vieux_poulpe())
		return
	var grandeur := float(fiche["hauteur_m"])
	var tete := modele(MODELE, grandeur)
	tete.position.y = -grandeur * 0.5
	_corps.add_child(tete)
	_lecteur = tete.find_children("*", "AnimationPlayer", true, false)[0]
	_animer(_lecteur, "Flying_Idle", true)
	var nombre := int(fiche["tentacules"])
	for i in nombre:
		var angle := TAU * (i + 0.5) / nombre
		var tentacule := Tentacule.new()
		# Elles partent du bas du corps, vers l'extérieur et un peu vers le bas.
		tentacule.position = Vector3(sin(angle), 0.0, cos(angle)) * float(fiche["rayon_m"]) * 0.6 \
			+ Vector3.DOWN * grandeur * 0.3
		tentacule.rotation = Vector3(deg_to_rad(110.0), angle, 0.0)
		_corps.add_child(tentacule)
		tentacule.preparer(modele(TENTACULE, float(fiche["longueur_tentacule_m"])),
			ReglagesBossFinal.lire("ossature")["tentacules"])
		_tentacules.append(tentacule)
	_bouche = (load(GUEULE) as PackedScene).instantiate()
	_bouche.position = _point(fiche["gueule"])
	_corps.add_child(_bouche)
	_yeux = StandardMaterial3D.new()
	_yeux.albedo_color = Color(str(fiche["couleur_yeux"]))
	_yeux.emission_enabled = true
	_yeux.emission = Color(0.75, 0.95, 1.0)
	_yeux.emission_energy_multiplier = 0.1
	_yeux.disable_fog = true  # dans l'encre, on ne voit qu'eux
	for place: Array in fiche["yeux"]:
		var oeil := SphereMesh.new()
		oeil.radius = 1.0
		oeil.height = 2.0
		oeil.material = _yeux
		var visuel := MeshInstance3D.new()
		visuel.mesh = oeil
		visuel.position = _point(place)
		_corps.add_child(visuel)


func _batir_le_poulpe(reglages: Dictionary) -> void:
	_poulpe = CorpsPoulpe.new()
	_corps.add_child(_poulpe)
	_poulpe.preparer(reglages)
	_lecteur = _poulpe.lecteur
	_yeux = _poulpe.oeil
	_eclat = float(reglages["eclat_yeux"])
	_animer(_lecteur, "Flying_Idle", true)
	for racine: Dictionary in reglages["racines"]:
		var bras := Tentacule.new()
		bras.geste_repos = racine["geste"]
		bras.transform = CorpsPoulpe.racine(racine)
		_poulpe.attache.add_child(bras)
		bras.preparer(modele(reglages["bras"], float(fiche["longueur_tentacule_m"])),
			ReglagesBossFinal.lire("ossature")["tentacules"])
		_tentacules.append(bras)
	# Son bec est dans le modèle : ici, seulement l'endroit d'où il aspire.
	_bouche = Node3D.new()
	_bouche.position = _point(reglages["gueule"])
	_bouche.scale = Vector3.ONE * 0.12
	_corps.add_child(_bouche)


static func _point(liste: Array) -> Vector3:
	return Vector3(liste[0], liste[1], liste[2])


## Charge un modèle et le met à [param hauteur] mètres. On mesure ses os : la
## boîte d'un maillage animé ne tient pas compte de l'échelle de son squelette.
static func modele(chemin: String, hauteur: float) -> Node3D:
	var racine := Node3D.new()
	var scene: Node3D = (load(chemin) as PackedScene).instantiate()
	racine.add_child(scene)
	var bas := INF
	var sommet := -INF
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
			sommet = maxf(sommet, y)
	if sommet - bas > 0.0001:
		scene.scale *= hauteur / (sommet - bas)
		scene.position.y = -bas * hauteur / (sommet - bas)
	return racine
