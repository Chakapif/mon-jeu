extends "res://scripts/porte_battante.gd"
## =============================================================================
## porte_du_chateau.gd — Une porte du château : elle se ferme, elle s'enfonce
## =============================================================================
## La grande porte et les deux portes de côté : le même code, une ligne chacune dans
## data/chateau_cassable.json (« portes »). Une porte battante (F ou clic droit) ; fermée,
## elle arrête les ennemis ; ils viennent quand même et la frappent (forcer()), sauf si
## une brèche est ouverte pas trop loin. Elle répond comme un mur cassable
## (mur_cassable.gd) : est_perce(), encaisser(), change. Enfoncée, ses battants tombent
## dans la cour et tout le monde passe.
##
## Une porte abîmée mais debout se remet seule un moment après le dernier coup.

signal perce
## Ouverte, refermée, abîmée ou réparée.
signal change

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const MODELE_BATTANTS := preload("res://assets/quaternius/chateau/grande_porte.glb")
const BOIS := preload("res://assets/quaternius/chateau/bois_sombre.webp")
const TAILLE_DU_MODELE := Vector2(0.99, 2.96)  # m : un battant, ses gonds à l'origine
const FER := Color(0.12, 0.12, 0.13)
const PENCHE := 2.5           # degrés de travers par coup reçu
const A_TERRE := 87.0         # degrés : couché dans la cour
const DUREE_CHUTE := 0.7
const DEVANT := 0.7           # m : collé au bois, un ennemi passerait la tête à travers en frappant
const GROUPE_PORTES := &"portes_du_chateau"
const BarreDeSolidite := preload("res://scripts/barre_de_solidite.gd")

## Sa ligne dans "portes". "ouverture_m" : largeur et hauteur du passage ; "gond_m" : du
## milieu à un gond ; "battant_m" : hauteur d'un battant ; "recul_m" : du milieu du mur
## aux battants, vers la cour ; "demi_passage_m" : du milieu du mur au bord des pierres.
## "battant" : son modèle, à sa vraie taille (outils/chateau_nord/vantaux.py). Sans cette
## clé, celui de Quaternius, étiré.
var reglages: Dictionary

## Une porte de côté : le mur cassable où son arche est percée. L'éléphant s'en prend à lui.
var mur_autour: Node3D

## Le mur qu'un gros ouvre plutôt que de passer ici : le même, ou le plus proche.
var mur_a_ouvrir: Node3D

## De son milieu au bout de ce qui ne se casse pas autour : le pan de la grande porte.
var demi_pan := 0.0

var _coups := 0
var _depuis_le_coup := 0.0
var _pousse := 0.0  # secondes de frappe des ennemis depuis le dernier coup


func _ready() -> void:
	# Ici et pas dans _init() : la scène rend ensuite aux propriétés exportées la valeur
	# qu'elles ont dans porte_battante.tscn, donc une porte fermée.
	deux_battants = true
	ouverte = true
	prefixe_son = "porte_chateau"  # la grande porte : lourde, entendue de loin
	ouverture = Vector2(reglages["ouverture_m"][0], reglages["ouverture_m"][1])
	portee += _recul()  # comptée du milieu du mur
	super()
	(_forme.shape as BoxShape3D).size.z += DEVANT
	_forme.position.z = -_recul() + DEVANT / 2.0
	add_to_group(GROUPE_PORTES)
	add_to_group(BarreDeSolidite.GROUPE)
	add_to_group(Navigation.OUVERTURES)
	_boucher_la_carte_des_chemins()
	ouvrir_les_chemins()


func _recul() -> float:
	return float(reglages["recul_m"])


# Les deux battants du modèle, chacun sur son gond.
func _construire() -> void:
	var gond_m := float(reglages["gond_m"])
	if reglages.has("battant"):
		_construire_sur_mesure(gond_m)
		return
	var modele := MODELE_BATTANTS.instantiate()
	for nom: String in ["Doors_RoundArch_L", "Doors_RoundArch_R"]:
		var piece: MeshInstance3D = modele.find_child(nom, true, false)
		var cote := signf(piece.position.x)
		var gond := Node3D.new()
		gond.position = Vector3(cote * gond_m, 0.0, -_recul())
		var vue := MeshInstance3D.new()
		vue.mesh = piece.mesh
		var echelle := Vector3(gond_m / TAILLE_DU_MODELE.x, float(reglages["battant_m"]) / TAILLE_DU_MODELE.y, 1.0)
		vue.transform = Transform3D(Basis.from_scale(echelle) * piece.basis, Vector3.ZERO)
		_vieillir(vue)
		_accrocher(gond, vue)
	modele.free()


# Le dehors du modèle est vers +z, comme celui de la porte ; l'autre battant est son reflet.
func _construire_sur_mesure(gond_m: float) -> void:
	var modele := (load(reglages["battant"]) as PackedScene).instantiate()
	var piece := modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	for cote: float in [-1.0, 1.0]:
		var gond := Node3D.new()
		gond.position = Vector3(cote * gond_m, 0.0, -_recul())
		var vue := MeshInstance3D.new()
		vue.mesh = piece.mesh
		vue.scale.x = -cote
		_accrocher(gond, vue)
	modele.free()


func _accrocher(gond: Node3D, vue: MeshInstance3D) -> void:
	gond.add_child(vue)
	gond.add_child(_zone_de_clic(vue))
	add_child(gond)
	_battants.append(gond)


# Du bois sombre et du fer noir : le modèle n'a que des couleurs unies.
func _vieillir(vue: MeshInstance3D) -> void:
	for i in vue.mesh.get_surface_count():
		var modele := vue.mesh.surface_get_material(i)
		var matiere := StandardMaterial3D.new()
		if modele.resource_name.contains("Wood"):
			matiere.albedo_texture = BOIS
			matiere.uv1_triplanar = true
			matiere.uv1_scale = Vector3(0.9, 0.45, 0.9)
			matiere.roughness = 0.9
		else:
			matiere.albedo_color = FER if modele.resource_name == "Metal" else FER.lightened(0.12)
			matiere.metallic = 0.5
			matiere.roughness = 0.6
		vue.set_surface_override_material(i, matiere)


func _zone_de_clic(vue: MeshInstance3D) -> Area3D:
	var ici := vue.transform * vue.get_aabb()
	var boite := BoxShape3D.new()
	boite.size = ici.size
	var forme := CollisionShape3D.new()
	forme.shape = boite
	var zone := Area3D.new()
	zone.collision_layer = Calques.CLIC_PNJ
	zone.collision_mask = 0
	zone.monitoring = false
	zone.position = ici.get_center()
	zone.add_child(forme)
	return zone


# --- Se casser, comme un mur ---------------------------------------------------------

func est_perce() -> bool:
	return _coups >= int(reglages["coups"])


## Un gros n'y passe pas : il ne la charge pas, il s'ouvre un mur.
func assez_large_pour_un_gros() -> bool:
	return false


## Où l'on arrive sur elle en allant tout droit de [param a] à [param b], même ouverte ou
## tombée ; null si on passe à côté.
func sur_le_trajet(a: Vector3, b: Vector3) -> Variant:
	var ici := to_local(a)
	var la := to_local(b)
	if ici.z * la.z >= 0.0:
		return null
	var part := ici.z / (ici.z - la.z)
	return a.lerp(b, part) if absf(lerpf(ici.x, la.x, part)) < maxf(ouverture.x / 2.0, demi_pan) else null


## Vrai si elle vient de tomber. Ouverte, elle ne reçoit rien.
func encaisser(force: int, _point: Vector3, _direction: Vector3) -> bool:
	if force <= 0 or ouverte or est_perce():
		return false
	_coups = mini(_coups + force, int(reglages["coups"]))
	_depuis_le_coup = 0.0
	get_node("/root/Debug").noter("combat", "%s : %s" % [reglages["nom"],
		"enfoncée" if est_perce() else "abîmée, encore %d coup(s)" % (int(reglages["coups"]) - _coups)])
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("arbre_tombe" if est_perce() else "coupe_bois", global_position)
	_montrer(true)
	if est_perce():
		# Au premier rebond de la chute (TRANS_BOUNCE), les battants claquent au sol.
		create_tween().tween_callback(_soulever_la_poussiere).set_delay(DUREE_CHUTE * 0.36)
		ouvrir_les_chemins()
		perce.emit()
	change.emit()
	return est_perce()


## Un ennemi arrêté par la porte la frappe (ennemi.gd). Seul, il met "tient_s" secondes
## à l'enfoncer ; à deux, deux fois moins.
func forcer(delta: float, ennemi: Node3D) -> bool:
	if ouverte or est_perce():
		return false
	_depuis_le_coup = 0.0
	_pousse += delta
	var par_coup := float(reglages["tient_s"]) / int(reglages["coups"])
	if _pousse >= par_coup:
		_pousse -= par_coup
		encaisser(1, global_position, global_position - ennemi.global_position)
	return true


## Ce que montre sa barre (barre_de_solidite.gd), lu dans ses coups.
func solidite(_point: Vector3) -> Dictionary:
	var maximum := int(reglages["coups"])
	return {"nom": String(reglages["nom"]), "vie": maximum - _coups, "max": maximum,
		"etat": BarreDeSolidite.etat(maximum - _coups, maximum),
		"solidite": "un ennemi seul l'enfonce en %d s" % roundi(float(reglages["tient_s"])),
		"texte": _invite.text if _invite.visible else ""}


## Secondes depuis le dernier coup ou la dernière poussée d'un ennemi ; INF sinon.
func frappee_il_y_a() -> float:
	return _depuis_le_coup if (_coups > 0 or _pousse > 0.0) and not est_perce() else INF


## Où sa barre se tient quand on la frappe : au-dessus du passage.
func milieu_de_la_vie() -> Vector3:
	return global_position + Vector3.UP * ouverture.y


## Elle se relève, ouverte : personne ne se retrouve pris dedans.
func reparer() -> void:
	ouverte = ouverte or est_perce()
	_coups = 0
	_pousse = 0.0
	_montrer(false)
	ouvrir_les_chemins()
	change.emit()


func etat() -> Dictionary:
	return {"coups": _coups, "ouverte": ouverte}


## Comme si c'était déjà arrivé : sans bruit ni mouvement.
func remettre(lu: Dictionary) -> void:
	ouverte = lu["ouverte"]
	_coups = clampi(int(lu["coups"]), 0, int(reglages["coups"]))
	_montrer(false)
	ouvrir_les_chemins()


# Debout et de travers, ou couchée. [param en_tombant] : avec le mouvement.
func _montrer(en_tombant: bool) -> void:
	if _mouvement != null:
		_mouvement.kill()
	if en_tombant:
		_mouvement = create_tween().set_parallel().set_ease(Tween.EASE_OUT) \
			.set_trans(Tween.TRANS_BOUNCE if est_perce() else Tween.TRANS_ELASTIC)
	_forme.disabled = ouverte or est_perce()
	for battant in _battants:
		# Couché, il ne se clique plus : la réparation se demande sous l'arche.
		(battant.get_child(1) as Area3D).collision_layer = 0 if est_perce() else Calques.CLIC_PNJ
		var cote := signf(battant.position.x)
		var voulu := Vector3(0.0, _angle(battant), deg_to_rad(PENCHE) * _coups * cote)
		if est_perce():
			voulu = Vector3(-deg_to_rad(A_TERRE), cote * 0.12, 0.0)
		if en_tombant:
			_mouvement.tween_property(battant, "rotation", voulu, DUREE_CHUTE)
		else:
			battant.rotation = voulu


# Elle s'échappe de sous les battants, tout autour.
func _soulever_la_poussiere() -> void:
	var long := float(reglages["battant_m"])
	var large := float(reglages["gond_m"])
	Poussiere.souffler(self, Vector3(0.0, 0.35, -_recul() - long / 2.0),
		Vector3(large + 0.4, 0.15, long / 2.0 + 0.4), 22, 1.7, Vector3.ZERO, 2.6, Poussiere.TERRE)


func _process(delta: float) -> void:
	super(delta)
	if est_perce():
		_invite.visible = false  # a_reparer.gd prend la suite
	if _coups == 0 and _pousse == 0.0 or est_perce():
		return
	_depuis_le_coup += delta
	if _depuis_le_coup >= float(reglages["se_refait_s"]):
		reparer()


# --- S'ouvrir, se fermer ----------------------------------------------------------------

func a_portee() -> bool:
	return not est_perce() and super()


func basculer() -> bool:
	if est_perce() or not super():
		return false
	if not ouverte:
		ouvrir_les_chemins()  # tout de suite : une brèche passe avant
	change.emit()
	return true


func _finir() -> void:
	super()
	ouvrir_les_chemins()
	change.emit()


# Ni sur le héros, ni sur un ennemi ou un habitant.
func _sur_le_seuil() -> bool:
	var joueur := _joueur()
	if joueur != null:
		var ici := to_local(joueur.global_position) + Vector3(0.0, 0.0, _recul())
		if absf(ici.x) < ouverture.x * 0.5 + 0.5 and ici.z > -0.6 and ici.z < 0.6 + DEVANT and absf(ici.y) < ouverture.y:
			return true
	var boite := BoxShape3D.new()
	boite.size = Vector3(ouverture.x, ouverture.y, 1.2 + DEVANT)
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boite
	demande.transform = global_transform.translated_local(Vector3(0.0, ouverture.y / 2.0 + 0.1, -_recul() + DEVANT / 2.0))
	demande.collision_mask = Calques.PERSONNAGES
	return not get_world_3d().direct_space_state.intersect_shape(demande, 1).is_empty()


# --- Les chemins des ennemis ----------------------------------------------------------------

# Pour la carte, le passage est toujours bouché : seul un raccourci y mène, qu'on pose et
# qu'on change sans rien recalculer.
func _boucher_la_carte_des_chemins() -> void:
	var bouchon := NavigationObstacle3D.new()
	bouchon.name = "Bouchon"
	bouchon.radius = 0.0
	bouchon.height = 2.0
	var x := ouverture.x / 2.0 + 0.1
	var z := float(reglages["demi_passage_m"])
	bouchon.vertices = PackedVector3Array([Vector3(-x, 0, -z), Vector3(x, 0, -z), Vector3(x, 0, z), Vector3(-x, 0, z)])
	bouchon.affect_navigation_mesh = true
	bouchon.avoidance_enabled = false
	add_child(bouchon)


## Fermée, le chemin y mène encore, mais une brèche passe avant : "detour_m". Une carte
## des chemins qui vient de naître l'appelle aussi (navigation_ennemis.gd).
func ouvrir_les_chemins() -> void:
	var detour := 0.0 if ouverte or est_perce() else float(reglages["detour_m"])
	for navigation: Node in get_tree().get_nodes_in_group(Navigation.GROUPE):
		navigation.ouvrir_passage(String(name), global_position, global_basis.z * float(reglages["demi_passage_m"]),
			global_basis.x * ouverture.x / 2.0, detour, -_recul())
