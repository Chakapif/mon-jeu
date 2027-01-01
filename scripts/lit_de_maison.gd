extends StaticBody3D
## =============================================================================
## lit_de_maison.gd — Un lit : s'y reposer entre deux combats, en repartir après une mort
## =============================================================================
## Système « lit_de_repos », carte d'essai ; réglages : data/lit.json. Se pose n'importe où
## (scenes/lit_de_maison.tscn). Un clic droit : le héros s'allonge et retrouve sa vie et sa
## mana, une part à chaque seconde. Un coup reçu, un sort ou une touche de déplacement le
## relève aussitôt. Impossible près d'un ennemi, ou juste après un coup.
##
## Seul le modèle du héros va sur le lit : son corps reste à côté, là où il se relèvera.
## Une partie enregistrée pendant le repos reprend donc debout.
##
## Là où une mort ramène au départ, on repart du dernier lit où l'on a dormi (retour_au_spawn.gd).
## Avec « quete_refaite_a_la_mort », c'est toujours du château.

const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Refus := preload("res://scripts/refus.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const SYSTEME := "lit_de_repos"
const REGLAGES := "res://scripts/bdd/data/lit.json"
const GROUPE := &"lit_de_maison"
## Dans Sauvegarde.compte : la place du dernier lit où l'on a dormi.
const CLE_COMPTE := "dernier_lit"
const MODELE := "res://assets/maison/lit.glb"
## Une couverture de laine à plis, posée sur le matelas (outils/maison/literie.py).
const COUVERTURE := "res://assets/maison/couverture.glb"
const LAINES := "res://assets/objets/matieres/"
## Un grand lit, resserré : il tient contre un mur en laissant la place de se lever.
const ECHELLE := Vector3(0.78, 0.9, 0.97)
const TAILLE := Vector3(1.17, 0.62, 1.98)
## Du milieu de la case au milieu du lit, et à l'endroit où l'on se lève.
const PLACE := Vector3(-0.42, 0.0, 0.0)
const COTE_LIBRE := Vector3(0.52, 0.05, 0.0)
const BIBLIOTHEQUE := "lit"  # animation_chevalier.gd s'efface devant elle
const GESTES := ["Lie_Down", "Lie_Idle", "Lie_StandUp"]
const FICHIER_GESTES := "res://assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_Simulation.glb"
const ENTRE_DEUX_EXAMENS := 0.5  # s
const LOIN := 40.0               # m : au-delà, il ne regarde pas les ennemis

enum Etat { LIBRE, REPOS, LEVER }

static var _bordee: ArrayMesh  # la couverture, avec la forme d'un dormeur

var etat := Etat.LIBRE
var reglages: Dictionary

var _personnage: Personnage
var _heros: CharacterBody3D
var _lecteur: AnimationPlayer
var _invite: Label3D
var _debout: Transform3D    # le modèle du héros, dans le repère de son corps
var _depart: Transform3D    # le même au moment de bouger, dans le monde
var _temps := 0.0
var _parts := 0             # déjà rendues
var _rendu := Vector2i.ZERO  # vie et mana
var _sans_danger := INF     # s depuis le dernier coup reçu ou l'ennemi trop près
var _examen_dans := 0.0
var _pv_vus := 0
var _pv_max_vus := 0
var _f_a_servi := false
var _couverture: MeshInstance3D
var _forme: Tween


func _ready() -> void:
	add_to_group(GROUPE)
	_habiller()
	set_physics_process(Catalogue.systeme_actif(SYSTEME))
	if not Catalogue.systeme_actif(SYSTEME):
		return
	reglages = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	add_to_group(ToucheFouiller.GROUPE)
	_invite = Label3D.new()
	_invite.name = "Invite"
	_invite.text = ToucheFouiller.invite("te reposer")
	_invite.position = PLACE + Vector3.UP * 1.5
	_invite.pixel_size = 0.001
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.no_depth_test = true
	_invite.fixed_size = true
	_invite.outline_size = 8
	_invite.visible = false
	add_child(_invite)
	Signes.ecrire(_invite)
	_personnage = get_node("/root/Joueur").personnage
	_pv_vus = _personnage.obtenir_pv()
	_pv_max_vus = _personnage.obtenir_pv_max()
	_personnage.pv_change.connect(_sur_pv)


func _exit_tree() -> void:
	if etat != Etat.LIBRE:
		_liberer("le lit n'est plus là")


func _habiller() -> void:
	for chemin: String in [MODELE, COUVERTURE]:
		var modele: Node3D = load(chemin).instantiate()
		modele.scale = ECHELLE
		modele.position = PLACE
		add_child(modele)
		if chemin == COUVERTURE:
			_couverture = modele.find_children("*", "MeshInstance3D", true, false)[0]
			_tisser(_couverture)
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = TAILLE
	forme.position = PLACE + Vector3.UP * TAILLE.y / 2.0
	add_child(forme)


# Le modèle ne porte que le nom de ses laines : ce sont celles des objets du jeu.
static func _tisser(couverture: MeshInstance3D) -> void:
	for i in couverture.mesh.get_surface_count():
		var laine := StandardMaterial3D.new()
		var image := LAINES + couverture.mesh.surface_get_material(i).resource_name
		laine.albedo_texture = load(image + "_c.jpg")
		laine.normal_enabled = true
		laine.normal_texture = load(image + "_n.jpg")
		laine.vertex_color_use_as_albedo = true  # l'ombre au creux des plis
		laine.roughness = 0.96
		laine.metallic_specular = 0.2
		couverture.set_surface_override_material(i, laine)


# --- Sous la couverture -------------------------------------------------------------------

# Elle se soulève en longueur, à la forme de celui qui dort (« dormeur » de lit.json), et
# retombe quand il se lève.
func _border(oui: bool) -> void:
	if _couverture.mesh.get_blend_shape_count() == 0:
		_couverture.mesh = _avec_un_dormeur(_couverture.mesh, reglages["dormeur"])
		_tisser(_couverture)
	if _forme != null:
		_forme.kill()
	_forme = create_tween()
	_forme.tween_property(_couverture, "blend_shapes/dormeur", 1.0 if oui else 0.0, _duree("Lie_Down") * 0.7 if oui else 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# Le même tissu, avec une seconde forme. Commun à tous les lits.
static func _avec_un_dormeur(plat: Mesh, dormeur: Array) -> ArrayMesh:
	if _bordee != null:
		return _bordee
	_bordee = ArrayMesh.new()
	_bordee.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	_bordee.add_blend_shape("dormeur")
	for i in plat.get_surface_count():
		var tissu := plat.surface_get_arrays(i)
		var points: PackedVector3Array = tissu[Mesh.ARRAY_VERTEX].duplicate()
		var normales: PackedVector3Array = tissu[Mesh.ARRAY_NORMAL].duplicate()
		for k in points.size():
			var ici := points[k] * ECHELLE
			var haut := _bosse(ici, dormeur)
			var pente := Vector2(_bosse(ici + Vector3(0.01, 0.0, 0.0), dormeur) - haut, _bosse(ici + Vector3(0.0, 0.0, 0.01), dormeur) - haut) / 0.01
			var n := normales[k] / ECHELLE
			points[k].y += haut / ECHELLE.y
			normales[k] = (Vector3(n.x - pente.x * n.y, n.y, n.z - pente.y * n.y) * ECHELLE).normalized()
		var forme := []
		forme.resize(Mesh.ARRAY_MAX)
		forme[Mesh.ARRAY_VERTEX] = points
		forme[Mesh.ARRAY_NORMAL] = normales
		if tissu[Mesh.ARRAY_TANGENT] != null:
			forme[Mesh.ARRAY_TANGENT] = tissu[Mesh.ARRAY_TANGENT]
		_bordee.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tissu, [forme])
		_bordee.surface_set_material(i, plat.surface_get_material(i))
	return _bordee


# De combien le tissu se soulève ici (m) : [param dormeur], de la tête aux pieds, des
# [z, milieu en x, demi-largeur, hauteur].
static func _bosse(ici: Vector3, dormeur: Array) -> float:
	var suivant := dormeur.find_custom(func(t: Array) -> bool: return float(t[0]) > ici.z)
	var a: Array = dormeur[maxi(suivant - 1, 0)] if suivant >= 0 else dormeur.back()
	var b: Array = dormeur[suivant]
	var part := 0.0 if a == b else clampf((ici.z - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
	part = smoothstep(0.0, 1.0, part)
	var ecart := absf(ici.x - lerpf(a[1], b[1], part)) / lerpf(a[2], b[2], part)
	return lerpf(a[3], b[3], part) * (1.0 - smoothstep(0.35, 1.0, ecart))


# --- Repartir d'ici ---------------------------------------------------------------------

## Où l'on se lève : du côté libre, à droite ou à gauche.
func lever() -> Vector3:
	var corps := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	var autre := Vector3(2.0 * PLACE.x - COTE_LIBRE.x, COTE_LIBRE.y, COTE_LIBRE.z)
	if corps != null and not get_node("/root/Sauvegarde").position_valide(corps, to_global(COTE_LIBRE)) \
			and get_node("/root/Sauvegarde").position_valide(corps, to_global(autre)):
		return to_global(autre)
	return to_global(COTE_LIBRE)


## À côté du dernier lit où [param corps] a dormi, sinon de celui de la maison qu'il a bâtie.
## INF : aucun, il n'est plus là, ou la place est prise.
static func pour_repartir(corps: CharacterBody3D) -> Vector3:
	if not Catalogue.systeme_actif(SYSTEME):
		return Vector3.INF
	var sauvegarde := corps.get_node("/root/Sauvegarde")
	var dernier: Variant = sauvegarde.compte.get(CLE_COMPTE)
	var su: bool = dernier is Array and dernier.size() == 3 \
		and dernier.all(func(n: Variant) -> bool: return n is float or n is int)
	var choisi: Node3D = null
	for lit: Node3D in corps.get_tree().get_nodes_in_group(GROUPE):
		if su and lit.global_position.distance_to(Vector3(dernier[0], dernier[1], dernier[2])) < 1.5:
			choisi = lit
			break
		if choisi == null and lit.has_meta("place"):
			choisi = lit
	if choisi == null:
		return Vector3.INF
	var ou: Vector3 = choisi.lever()
	return ou if sauvegarde.position_valide(corps, ou) else Vector3.INF


# --- S'allonger ---------------------------------------------------------------------------

func a_portee() -> bool:
	var corps := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	return corps != null and _personnage.est_vivant() and corps.is_on_floor() and not corps.get_node("VolPlane").actif() \
		and corps.global_position.distance_to(to_global(PLACE)) <= float(reglages["portee_m"])


## Pourquoi il ne peut pas se reposer ; "" s'il peut.
func refus() -> String:
	var corps := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if _ennemi(corps.global_position) < float(reglages["ennemi_m"]):
		return "Un ennemi est trop près pour dormir"
	if _sans_danger < float(reglages["danger_s"]):
		return "Trop tôt pour dormir : encore %d s au calme" % ceili(float(reglages["danger_s"]) - _sans_danger)
	return "Tu es en plein combat" if corps.get_node("Regeneration").en_combat() else ""


## Le clic, puis la touche F, comme pour un coffre (touche_fouiller.gd).
func clic_droit() -> bool:
	if etat != Etat.LIBRE:
		_liberer("par le joueur")
		return true
	var raison := refus()
	if raison != "":
		_noter("refusé : " + raison.left(1).to_lower() + raison.substr(1))
		Refus.dire(self, "le lit", raison)
		return true
	_s_allonger.call_deferred()
	return true


func _shortcut_input(evenement: InputEvent) -> void:
	if is_physics_processing() and evenement.is_action_pressed("fouiller") and (etat != Etat.LIBRE or a_portee()):
		_f_a_servi = true
		clic_droit()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)


func _s_allonger() -> void:
	if etat != Etat.LIBRE or not a_portee():
		return
	_heros = get_tree().get_first_node_in_group("joueur")
	_lecteur = _heros.get_node("AnimationPlayer")
	if not _lecteur.has_animation_library(BIBLIOTHEQUE):
		AnimationsKayKit.charger(_lecteur, _heros.knight, BIBLIOTHEQUE, GESTES, ["Lie_Idle"], [FICHIER_GESTES])
	etat = Etat.REPOS
	_temps = 0.0
	_parts = 0
	_rendu = Vector2i.ZERO
	var combat: Node = _heros.get_node("CombatJoueur")
	combat.interrompre()
	combat.capacite_lancee.connect(_sur_capacite)
	_heros.velocity = Vector3.ZERO
	_heros.set_physics_process(false)
	_debout = _heros.knight.transform
	_depart = _heros.knight.global_transform
	_jouer("Lie_Down")
	_border(true)
	_lecteur.queue(BIBLIOTHEQUE + "/Lie_Idle")
	var ici := global_position
	var sauvegarde := get_node("/root/Sauvegarde")
	sauvegarde.compte[CLE_COMPTE] = [snappedf(ici.x, 0.01), snappedf(ici.y, 0.01), snappedf(ici.z, 0.01)]
	sauvegarde.demander_sauvegarde()
	_noter("s'allonge en %s, vie %d sur %d, mana %d sur %d" % [get_node("/root/Debug").lieu(ici), _personnage.obtenir_pv(),
		_personnage.obtenir_pv_max(), _personnage.obtenir_mana(), _personnage.obtenir_mana_max()])


func _physics_process(delta: float) -> void:
	_sans_danger += delta
	_examen_dans -= delta
	if _examen_dans <= 0.0:
		_examen_dans = ENTRE_DEUX_EXAMENS
		_regarder_autour()
	_invite.visible = etat == Etat.LIBRE and a_portee()
	if etat == Etat.LIBRE:
		return
	_temps += delta
	if not is_instance_valid(_heros) or not _personnage.est_vivant():
		_liberer("mort")
	elif _heros.global_position.distance_to(to_global(PLACE)) > float(reglages["portee_m"]) + 1.0:
		_liberer("emmené ailleurs")
	elif _heros.direction_demandee() != Vector3.ZERO or Input.is_action_just_pressed("sauter"):
		_liberer("par le joueur")
	elif etat == Etat.REPOS:
		_se_reposer()
	else:
		var part := clampf(_temps / _duree("Lie_StandUp"), 0.0, 1.0)
		_heros.knight.global_transform = _depart.interpolate_with(_heros.global_transform * _debout, smoothstep(0.0, 1.0, part))
		if part >= 1.0:
			_liberer("reposé")


func _se_reposer() -> void:
	var part := clampf(_temps / _duree("Lie_Down"), 0.0, 1.0)
	_heros.knight.global_transform = _depart.interpolate_with(_couche(), smoothstep(0.0, 1.0, part))
	var nombre := int(reglages["parts"])
	while _parts < nombre and _temps >= float(reglages["duree_s"]) * (_parts + 1) / nombre:
		_parts += 1
		_rendre(nombre)
	if _parts >= nombre:
		etat = Etat.LEVER
		_temps = 0.0
		_depart = _heros.knight.global_transform
		_jouer("Lie_StandUp")
		_border(false)


# Une part sur [param nombre] ; arrondie au-dessus, la somme fait toujours le plein.
func _rendre(nombre: int) -> void:
	var vie := mini(ceili(float(_personnage.obtenir_pv_max()) / nombre), _personnage.obtenir_pv_max() - _personnage.obtenir_pv())
	var mana := mini(ceili(float(_personnage.obtenir_mana_max()) / nombre), _personnage.obtenir_mana_max() - _personnage.obtenir_mana())
	_rendu += Vector2i(vie, mana)
	if vie > 0:
		get_node("/root/Debug").annoncer_soin(_personnage, "lit")
		_personnage.modifier_pv(vie)
	if mana > 0:
		_personnage.modifier_mana(mana)


# Le corps allongé sur le côté, sous la couverture, tête sur l'oreiller, à la taille du modèle.
func _couche() -> Transform3D:
	var pose: Dictionary = reglages["pose"]
	var sens := global_basis.orthonormalized() * Basis(Vector3.UP, deg_to_rad(float(pose["angle"])))
	return Transform3D(sens.scaled_local(_debout.basis.get_scale()),
		to_global(PLACE + Vector3(0.0, float(pose["hauteur_m"]), float(pose["vers_les_pieds_m"]))))


func _liberer(pourquoi: String) -> void:
	if etat == Etat.LIBRE:
		return
	etat = Etat.LIBRE
	_noter("relevé, %s : %d de vie et %d de mana rendus en %d part(s)" % [pourquoi, _rendu.x, _rendu.y, _parts])
	if not is_instance_valid(_heros):
		return
	var combat: Node = _heros.get_node("CombatJoueur")
	if combat.capacite_lancee.is_connected(_sur_capacite):
		combat.capacite_lancee.disconnect(_sur_capacite)
	_heros.knight.transform = _debout
	_border(false)
	_heros.set_physics_process(true)
	if pourquoi != "mort":  # la chute a déjà commencé (retour_au_spawn.gd)
		_lecteur.stop()
		_heros.reprendre_animation()


func _jouer(geste: String) -> void:
	_lecteur.play(BIBLIOTHEQUE + "/" + geste, 0.15, float(reglages["geste"]))


func _duree(geste: String) -> float:
	return _lecteur.get_animation(BIBLIOTHEQUE + "/" + geste).length / float(reglages["geste"])


# --- Le danger --------------------------------------------------------------------------------

func _sur_pv(pv: int, pv_max: int) -> void:
	# Un objet retiré baisse aussi la vie, avec son maximum : ce n'est pas un coup.
	if pv < _pv_vus and pv_max == _pv_max_vus:
		_sans_danger = 0.0
		if etat != Etat.LIBRE:
			_liberer.call_deferred("un coup" if pv > 0 else "mort")
	_pv_vus = pv
	_pv_max_vus = pv_max


func _sur_capacite(_capacite: Dictionary) -> void:
	_liberer("une attaque")


func _regarder_autour() -> void:
	var corps := get_tree().get_first_node_in_group("joueur") as Node3D
	if corps != null and corps.global_position.distance_to(global_position) < LOIN \
			and _ennemi(corps.global_position) < float(reglages["ennemi_m"]):
		_sans_danger = 0.0


# À quelle distance est le plus proche, mannequins à part.
func _ennemi(point: Vector3) -> float:
	var abri := get_tree().get_first_node_in_group(&"retour_sur")  # retour_sur.gd
	if abri != null:
		return abri.ennemi_le_plus_proche(point)
	var distance := INF
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		if ennemi is Node3D and ennemi.has_method("est_vivant") and ennemi.est_vivant():
			distance = minf(distance, ennemi.global_position.distance_to(point))
	return distance


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("lit", texte)
