extends StaticBody3D
## =============================================================================
## herse.gd — La herse en fer de la porte du château
## =============================================================================
## Système « herse » (Jeanzantest). Posée par vagues_chateau.gd. Elle tombe, neuve, au
## début de chaque vague, et remonte dans la tour quand la vague est finie. Seuls les
## ennemis venus du dehors s'y heurtent : le héros, les tirs, la caméra et le calcul des
## chemins l'ignorent. Ce qu'ils font devant : devant_la_herse.gd.
## Réglages : data/herse.json, et ce qu'une carte y change dans son dossier. Dans son propre
## repère, le dehors est vers -x : « cap_deg » la tourne avec sa porte. « script » : celui
## qui la dessine autrement, sans rien changer à ses règles (scripts/mines/lieu_porte.gd).

signal frappee
signal cassee

enum Etat { LEVEE, BAISSEE, CASSEE }

const Ennemi := preload("res://scripts/ennemi.gd")
const ArcherPorte := preload("res://scripts/archer_porte.gd")
const DevantLaHerse := preload("res://scripts/devant_la_herse.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const Calques := preload("res://scripts/calques.gd")
const CHEMIN := "res://scripts/bdd/data/herse.json"
const FER := Color("#4a4f57")
const SURVEILLE_M := 20.0  # plus près, un ennemi apprend qu'elle est là
const ENTRE_SONS_S := 0.3

var reglages: Dictionary
var etat := Etat.LEVEE
## De 1 (neuve) à 0 (cassée).
var reste := 1.0

var _large := 0.0        # l'ouverture de la porte
var _haute := 0.0
var _vagues: Node
var _assaut: Assaut
var _frappeurs := 0      # à cette image
var _entamee := false    # le temps ne compte qu'à partir du premier coup
var _avant_de_chercher := 0.0
var _avant_le_son := 0.0
var _secousse := 0.0
var _grille: Node3D
var _barreaux: Array[Dictionary] = []  # {noeud, droit, tordu, seuil}
var _mouvement: Tween


static func poser(vagues: Node, assaut: Assaut) -> void:
	if Catalogue.systeme_actif("herse"):
		var sien: String = Catalogue.reglages_de_la_carte(CHEMIN).get("script", "res://scripts/herse.gd")
		vagues.add_child((load(sien) as GDScript).new(vagues, assaut))


func _init(vagues: Node, assaut: Assaut) -> void:
	name = "Herse"
	_vagues = vagues
	_assaut = assaut
	reglages = Catalogue.reglages_de_la_carte(CHEMIN)
	_large = float(reglages["ouverture"][0])
	_haute = float(reglages["ouverture"][1])
	collision_layer = 0
	collision_mask = 0


func _ready() -> void:
	global_position = Vector3(reglages["place"][0], reglages["place"][1], reglages["place"][2])
	rotation.y = deg_to_rad(reglages["cap_deg"])
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(0.4, _haute, _large + 0.3)
	forme.position.y = _haute / 2.0
	add_child(forme)
	_construire()
	_grille.position.y = float(reglages["levee_m"])
	_vagues.vague_commencee.connect(func(_numero: int) -> void: _baisser())
	if _vagues.en_cours():  # partie rouverte en pleine vague
		remettre(_assaut.foule)


## Elle barre la porte.
func baissee() -> bool:
	return etat == Etat.BAISSEE


## Du côté d'où viennent les ennemis.
func dehors(point: Vector3) -> bool:
	return to_local(point).x < 0.0


## À plat, jusqu'au point de la grille le plus proche.
func distance(point: Vector3) -> float:
	var ecart := point - devant(point, 0.0)
	return Vector2(ecart.x, ecart.z).length()


## Le point de la grille le plus proche de [param point], [param recul] mètres dehors.
func devant(point: Vector3, recul: float) -> Vector3:
	var bord := _large / 2.0 - 0.3
	return to_global(Vector3(-recul, 0.0, clampf(to_local(point).z, -bord, bord)))


## Dans la cour, ou dans le passage entre elle et la cour.
func dans_la_cour(point: Vector3) -> bool:
	var cour: Array = Assaut.reglages()["chateau"]["cour"]
	var clos := Rect2(cour[0], cour[1], cour[2] - cour[0], cour[3] - cour[1]).expand(Vector2(global_position.x, global_position.z))
	return not dehors(point) and clos.has_point(Vector2(point.x, point.z))


## Un squelette est en train de la frapper. À chaque image.
func compter() -> void:
	_frappeurs += 1


## Une arme vient de la toucher depuis [param point].
func recevoir_un_coup(point: Vector3) -> void:
	if not baissee():
		return
	_entamee = true
	_secousse = 1.0
	if _avant_le_son <= 0.0:
		_avant_le_son = ENTRE_SONS_S
		var ou := devant(point, 0.1) + Vector3.UP * randf_range(1.0, 1.7)
		get_node("/root/Sons").jouer("herse_coup", ou)
		Effets.etincelle(_vagues, ou)
	frappee.emit()


func casser() -> void:
	if not baissee():
		return
	reste = 0.0
	etat = Etat.CASSEE
	collision_layer = 0
	get_node("/root/Sons").jouer("herse_casse", global_position + Vector3.UP * 1.5)
	get_node("/root/Debug").noter("vagues", "la herse a cédé")
	_vagues._dire(reglages["cassee"], Color(1.0, 0.5, 0.4))
	_tomber_en_morceaux()
	cassee.emit()


## L'état écrit avec la foule d'une partie quittée. Rien d'écrit : elle est cassée, pour
## n'enfermer personne.
func remettre(foule: Dictionary) -> void:
	var garde = foule.get("herse")
	_barrer()
	reste = clampf(garde, 0.0, 1.0) if garde is float and is_finite(garde) else 0.0
	_entamee = reste < 1.0
	if reste <= 0.0:
		etat = Etat.CASSEE
		collision_layer = 0
		_grille.visible = false
	_montrer_l_usure()


func _physics_process(delta: float) -> void:
	_avant_le_son -= delta
	if etat != Etat.LEVEE and not _vagues.en_cours():
		_lever()
	if etat == Etat.LEVEE:
		return
	if baissee():
		_prevenir_les_ennemis(delta)
		if _entamee and _frappeurs > 0:
			var foule := int(reglages["foule"])
			reste -= delta * mini(_frappeurs, foule) / (foule * float(reglages["tient_s"]))
			_montrer_l_usure()
			if reste <= 0.0:
				casser()
	_frappeurs = 0
	if not _assaut.foule.is_empty():
		_assaut.foule["herse"] = snappedf(reste, 0.001)


# Ceux de la vague, et ceux de la carte qui suivraient le héros jusque dans la cour.
func _prevenir_les_ennemis(delta: float) -> void:
	_avant_de_chercher -= delta
	if _avant_de_chercher > 0.0:
		return
	_avant_de_chercher = 0.25
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if _s_y_heurte(ennemi) and not ennemi.has_node(DevantLaHerse.NOM) \
				and distance(ennemi.global_position) < SURVEILLE_M:
			ennemi.add_child(DevantLaHerse.new(ennemi, self))


# Les autres sortes d'ennemis ont leurs propres règles. Un archer d'éléphant, seulement
# une fois descendu : dans la nacelle, il suit sa monture.
func _s_y_heurte(ennemi: Node) -> bool:
	return ennemi.get_script() == Ennemi or ennemi.get_script() == ArcherPorte and ennemi.monture == null


# --- Ce qu'on voit ----------------------------------------------------------------

func _process(delta: float) -> void:
	if _secousse <= 0.0:
		return
	_secousse = maxf(_secousse - delta * 5.0, 0.0)
	_grille.position.x = sin(_secousse * 25.0) * 0.06 * _secousse


func _construire() -> void:
	_grille = Node3D.new()
	_grille.name = "Grille"
	_grille.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_grille)
	var fer := StandardMaterial3D.new()
	fer.albedo_color = FER
	fer.metallic = 0.55
	fer.roughness = 0.5
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7
	# Deux moitiés par barreau : c'est le bas qui plie d'abord.
	var barreaux := roundi(_large / 0.44)
	for i in barreaux:
		var z := (i - (barreaux - 1) / 2.0) * 0.44
		for moitie in 2:
			var barreau := _barre(Vector3(0.13, _haute / 2.0, 0.13), Vector3(0.0, _haute * (0.25 + 0.5 * moitie) + 0.25, z), fer, hasard, 0.35 * moitie)
			if moitie == 0:
				var pointe := MeshInstance3D.new()
				pointe.mesh = CylinderMesh.new()
				pointe.mesh.top_radius = 0.1
				pointe.mesh.bottom_radius = 0.0
				pointe.mesh.height = 0.25
				pointe.mesh.radial_segments = 4
				pointe.material_override = fer
				pointe.position.y = -_haute / 4.0 - 0.125
				barreau.add_child(pointe)
	for i in roundi(_haute / 0.95):
		_barre(Vector3(0.09, 0.13, _large), Vector3(-0.09, 0.7 + i * 0.95, 0.0), fer, hasard, 0.12 * i)


func _barre(taille: Vector3, ou: Vector3, fer: Material, hasard: RandomNumberGenerator, tard: float) -> MeshInstance3D:
	var barre := MeshInstance3D.new()
	barre.mesh = BoxMesh.new()
	barre.mesh.size = taille
	barre.material_override = fer
	barre.position = ou
	_grille.add_child(barre)
	# Enfoncée vers la cour, et de travers.
	var pli := Basis.from_euler(Vector3(hasard.randf_range(-0.2, 0.2), hasard.randf_range(-0.2, 0.2), hasard.randf_range(-0.25, -0.1)))
	_barreaux.append({"noeud": barre, "droit": barre.transform, "seuil": tard + hasard.randf_range(0.05, 0.3),
		"tordu": Transform3D(pli, ou + Vector3(hasard.randf_range(0.1, 0.35), 0.0, hasard.randf_range(-0.08, 0.08)))})
	return barre


func _montrer_l_usure() -> void:
	for barreau in _barreaux:
		var part := clampf((1.0 - reste - barreau["seuil"]) / 0.3, 0.0, 1.0)
		barreau["noeud"].transform = barreau["droit"].interpolate_with(barreau["tordu"], part)


func _bouger() -> Tween:
	if _mouvement != null:
		_mouvement.kill()
	_mouvement = create_tween()
	return _mouvement


func _barrer() -> void:
	reste = 1.0
	_entamee = false
	_frappeurs = 0
	etat = Etat.BAISSEE
	collision_layer = Calques.HERSE
	if _mouvement != null:
		_mouvement.kill()
	_grille.visible = true
	_grille.position.y = 0.0
	_montrer_l_usure()


func _baisser() -> void:
	_barrer()
	_grille.position.y = float(reglages["levee_m"])
	get_node("/root/Sons").jouer("herse_tombe", global_position + Vector3.UP)
	var chute := _bouger()
	chute.tween_property(_grille, "position:y", 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	chute.tween_callback(func() -> void: _secousse = 1.0)


func _lever() -> void:
	var entiere := baissee()
	etat = Etat.LEVEE
	collision_layer = 0
	if not entiere:
		return
	_bouger().tween_property(_grille, "position:y", float(reglages["levee_m"]), 2.0).set_trans(Tween.TRANS_SINE)


# Les morceaux basculent vers la cour, restent un moment au sol, puis s'enfoncent.
func _tomber_en_morceaux() -> void:
	var chute := _bouger().set_parallel()
	for barreau in _barreaux:
		var noeud: Node3D = barreau["noeud"]
		var duree := 0.35 + noeud.position.y * 0.09
		var ou := Vector3(randf_range(0.6, 2.2) + noeud.position.y * 0.35, 0.1, noeud.position.z + randf_range(-0.3, 0.3))
		chute.tween_property(noeud, "position", ou, duree).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		chute.tween_property(noeud, "rotation", Vector3(randf_range(-0.3, 0.3), randf_range(-0.7, 0.7), -PI / 2.0), duree)
	chute.chain().tween_interval(5.0)
	chute.chain().tween_property(_grille, "position:y", -0.6, 1.5)
	chute.chain().tween_callback(func() -> void: _grille.visible = false)
