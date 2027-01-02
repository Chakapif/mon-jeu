extends Node3D
## =============================================================================
## vieille_bete_lance.gd — Une des lances plantées dans le dos de la vieille bête
## =============================================================================
## Clic droit à côté : le héros l'empoigne, et la secousse ne le jette plus. Il choisit :
##  - clic droit encore : un coup d'arme l'enfonce d'un cran ;
##  - reculer, tenu : il l'arrache peu à peu (plus long si elle est déjà enfoncée).
## Frapper ou tirer pendant que la bête se secoue fait lâcher prise. Sauter aussi, ou
## être blessé. Posée et comptée par vieille_bete.gd. Origine : où le bois entre dans la peau.

enum Etat { PLANTEE, ENFONCEE, SORTIE }

const Calques := preload("res://scripts/calques.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const ROCHE := preload("res://assets/matieres/roche.webp")
const GESTE := "2H_Melee_Attack_Chop"
const LONGUEUR := 3.4
const DANS_LA_PEAU := 0.7
const PRISE := Vector3(0.0, 0.35, -0.75)  # où se tient le héros

var bete: Node3D
var etat := Etat.PLANTEE
var tenue_par: CharacterBody3D
var enfonce := 0.0  # 0 à 1
var sorti := 0.0    # 0 à 1

var _bois: Node3D
var _invite: Label3D
var _coup := -1.0  # secondes depuis le début du coup, ou -1
var _pv := 0


func _ready() -> void:
	name = "Lance"
	add_to_group(ToucheFouiller.GROUPE)
	_bois = _tailler()
	add_child(_bois)
	var zone := Area3D.new()
	zone.collision_layer = Calques.CLIC_PNJ
	zone.collision_mask = 0
	var forme := CollisionShape3D.new()
	var boite := CylinderShape3D.new()
	boite.radius = 0.6
	boite.height = LONGUEUR
	forme.shape = boite
	forme.position.y = LONGUEUR * 0.5
	zone.add_child(forme)
	add_child(zone)
	_invite = Label3D.new()
	_invite.pixel_size = 0.001
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.no_depth_test = true
	_invite.fixed_size = true
	_invite.font_size = 32
	_invite.outline_size = 8
	_invite.position.y = LONGUEUR * 0.75
	_invite.visible = false
	add_child(_invite)


## La pose telle quelle, sans que la bête réagisse.
func mettre(nouvel_etat: int) -> void:
	lacher()
	etat = nouvel_etat as Etat
	enfonce = 1.0 if etat == Etat.ENFONCEE else 0.0
	sorti = 1.0 if etat == Etat.SORTIE else 0.0
	_placer()


# --- La prise -----------------------------------------------------------------------

func a_portee() -> bool:
	return tenue_par != null or _heros_a_cote() != null


func clic_droit() -> bool:
	if tenue_par != null:
		return _frapper()
	var heros := _heros_a_cote()
	if heros == null:
		return false
	tenue_par = heros
	heros.get_node("CombatJoueur").interrompre()
	heros.set_physics_process(false)
	heros.velocity = Vector3.ZERO
	_pv = get_node("/root/Joueur").personnage.obtenir_pv()
	_coup = -1.0
	bete._noter("le héros tient une lance")
	return true


func lacher() -> void:
	if tenue_par == null:
		return
	tenue_par.set_physics_process(true)
	tenue_par.reprendre_animation()
	tenue_par = null
	_coup = -1.0


func _heros_a_cote() -> CharacterBody3D:
	if etat == Etat.SORTIE or bete.humeur == bete.Humeur.MORTE:
		return null
	for heros: CharacterBody3D in get_tree().get_nodes_in_group("joueur"):
		if heros.global_position.distance_to(global_position) < float(bete.reglages["lance_portee_m"]) \
				and heros.is_physics_processing() and heros.get_node("CombatJoueur").est_vivant() \
				and not heros.get_node("VolPlane").actif() and not Etourdissement.est_etourdi(heros):
			return heros
	return null


# --- L'effort -----------------------------------------------------------------------

func _frapper() -> bool:
	if _coup >= 0.0 or etat != Etat.PLANTEE:
		return false
	_coup = 0.0
	tenue_par.get_node("CombatJoueur")._jouer(GESTE, float(bete.reglages["coup_s"]))
	return true


func _physics_process(delta: float) -> void:
	_montrer_l_invite()
	if tenue_par == null:
		return
	var pv: int = get_node("/root/Joueur").personnage.obtenir_pv()
	if pv < _pv or bete.humeur == bete.Humeur.MORTE or Input.is_action_just_pressed("sauter") or not tenue_par.get_node("CombatJoueur").est_vivant():
		lacher()
		return
	_pv = pv
	tenue_par.global_position = global_transform * PRISE
	tenue_par.cap = atan2(global_basis.z.x, global_basis.z.z)  # face à elle
	tenue_par.knight.rotation.y = lerp_angle(tenue_par.knight.rotation.y, tenue_par.cap, 0.3)
	var tire := Input.is_action_pressed("reculer") and _coup < 0.0
	if bete.humeur == bete.Humeur.SECOUE and (tire or _coup >= 0.0):
		var heros := tenue_par
		lacher()
		bete.jeter(heros)
		return
	if tire:
		sorti = minf(1.0, sorti + delta / (float(bete.reglages["arracher_s"]) * (1.0 + enfonce)))
		if sorti >= 1.0:
			_finir(Etat.SORTIE)
	elif _coup >= 0.0:
		_suivre_le_coup(delta)
	_placer()


func _suivre_le_coup(delta: float) -> void:
	var avant := _coup
	_coup += delta
	var touche := float(bete.reglages["coup_s"]) * 0.55
	if avant < touche and _coup >= touche:
		enfonce = minf(1.0, enfonce + 1.0 / float(bete.reglages["coups_par_lance"]))
		get_node("/root/Sons").jouer("coup_puissant", global_position)
		if enfonce > 0.99:
			_finir(Etat.ENFONCEE)
		else:
			bete.sentir_le_coup()
	elif _coup >= float(bete.reglages["coup_s"]):
		_coup = -1.0


func _finir(nouvel_etat: Etat) -> void:
	etat = nouvel_etat
	if etat == Etat.SORTIE:
		lacher()  # enfoncée, il s'y tient encore pendant qu'elle s'enfuit
	bete.changer_de_lance(self)


# --- Ce qu'on voit ------------------------------------------------------------------

func _placer() -> void:
	_bois.position.y = -DANS_LA_PEAU - enfonce * LONGUEUR * 0.45 + sorti * (DANS_LA_PEAU + 0.4)
	_bois.visible = etat != Etat.SORTIE


func _montrer_l_invite() -> void:
	_invite.visible = a_portee()
	if not _invite.visible:
		return
	_invite.text = ToucheFouiller.invite("tenir") if tenue_par == null \
			else ToucheFouiller.invite("enfoncer") + "\nReculer : arracher" if etat == Etat.PLANTEE else "Reculer : arracher"


# Une hampe de bois gris, fendue par le temps, son talon et deux colliers de fer.
func _tailler() -> Node3D:
	var lance := Node3D.new()
	_ajouter(lance, 0.075, 0.055, LONGUEUR + DANS_LA_PEAU, 0.0, Color(0.33, 0.27, 0.2), 0.0)
	for haut: float in [0.85, LONGUEUR + DANS_LA_PEAU - 0.12]:
		_ajouter(lance, 0.095, 0.09, 0.16, haut, Color(0.3, 0.28, 0.27), 0.7)
	return lance


func _ajouter(lance: Node3D, bas: float, haut: float, longueur: float, depuis: float, teinte: Color, metal: float) -> void:
	var forme := CylinderMesh.new()
	forme.bottom_radius = bas
	forme.top_radius = haut
	forme.height = longueur
	forme.radial_segments = 10
	forme.rings = 1
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = ROCHE
	matiere.albedo_color = teinte
	matiere.uv1_scale = Vector3(1.0, 0.2, 1.0)  # le grain s'étire le long du bois
	matiere.metallic = metal
	matiere.roughness = 0.55 if metal > 0.0 else 0.95
	forme.material = matiere
	var piece := MeshInstance3D.new()
	piece.mesh = forme
	piece.position.y = depuis + longueur * 0.5
	piece.visibility_range_end = 130.0
	lance.add_child(piece)
