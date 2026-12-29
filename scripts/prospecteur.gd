extends "res://scripts/metier_adresse.gd"
## =============================================================================
## prospecteur.gd — Ouvrir un filon de cristal, trois coups de pioche bien placés
## =============================================================================
## Créé par metiers.gd. Une lueur court dans la roche : la frapper d'un clic droit
## (geste_veine.gd). Au dernier coup, lâcher donne la récolte ; garder le clic fait
## éclater le filon (eclatement.gd) : le double de cristaux si on est sorti à temps.
##
## Les filons sont des scènes posées dans le décor (scenes/essais/filon.tscn). S'il n'y
## en a aucun, ce métier pose ceux de data/metiers.json, « filons ».

const GesteVeine := preload("res://scripts/geste_veine.gd")
const PanneauVeine := preload("res://scripts/panneau_veine.gd")
const Eclatement := preload("res://scripts/eclatement.gd")
const Filon := preload("res://scripts/filon.gd")
const Outils := preload("res://scripts/outils.gd")
const Calques := preload("res://scripts/calques.gd")
const SigneButin := preload("res://scripts/signe_butin.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const SCENE := "res://scenes/essais/filon.tscn"
const PORTEE_DU_CLIC := 100.0
const PROFONDEUR := 3.0      # m : on cherche la surface de part et d'autre du centre
const RECENSEMENT := 0.25
## Où poser un filon : assez de place autour pour tourner, et un sol presque plat (m).
const LIBRE := 2.6
const PENTE_MAX := 0.8
const ECART_MAX := 16
const POUSSIERE := Color(0.62, 0.72, 0.78)
## La silhouette du héros à l'écran, qui cache la roche : demi-largeur et hauteur (m).
const HEROS := Vector2(0.55, 2.0)

var _filon: StaticBody3D
var _vers := Vector3.FORWARD    # du héros au filon, à plat
var _pointe := Vector3.ZERO     # dans le monde
var _fissure := PackedVector3Array()
var _impact := 0.0
var _voulu := false             # ce coup vient d'un clic, pas de la lueur qui s'est éteinte
var _attente := 0.0
var _tirage := RandomNumberGenerator.new()


func _init() -> void:
	name = "Prospecteur"
	metier = "prospecteur"


func configurer(joueur: CharacterBody3D, dialogue: Node, messages: Node) -> void:
	super(joueur, dialogue, messages)
	_tirage.randomize()
	if dialogue != null:
		dialogue.clic_dans_le_vide.connect(_sur_clic)
	_poser_les_filons.call_deferred()


func filons() -> Array:
	return get_tree().get_nodes_in_group(Filon.GROUPE)


# Le décor d'abord : la carte qui a ses propres filons n'en reçoit pas d'autres.
func _poser_les_filons() -> void:
	await get_tree().physics_frame
	if not is_inside_tree() or not filons().is_empty():
		return
	for place: Array in reglages["filons"]:
		var filon := (load(SCENE) as PackedScene).instantiate() as Node3D
		filon.position = _bonne_place(float(place[0]), float(place[1]))
		filon.rotation_degrees.y = float(place[2])
		get_parent().add_child(filon, true)


# La place voulue, sinon la plus proche où le sol est plat et rien ne gêne : le décor
# (arbres, rochers) change plus souvent que data/metiers.json.
func _bonne_place(x: float, z: float) -> Vector3:
	for ecart in range(0, ECART_MAX + 1, 2):
		for i in (1 if ecart == 0 else 12):
			var vers := Vector2.from_angle(i * TAU / 12.0) * ecart
			var ici := _au_sol(x + vers.x, z + vers.y)
			if _plat_et_libre(ici):
				return ici
	push_warning("Filon : aucune place libre près de (%.0f, %.0f)" % [x, z])
	return _au_sol(x, z)


func _plat_et_libre(ici: Vector3) -> bool:
	var bas := ici.y
	var haut := ici.y
	for i in 8:
		var bord := _au_sol(ici.x + cos(i * TAU / 8.0) * LIBRE, ici.z + sin(i * TAU / 8.0) * LIBRE)
		bas = minf(bas, bord.y)
		haut = maxf(haut, bord.y)
	if haut - bas > PENTE_MAX:
		return false
	var place := CylinderShape3D.new()
	place.radius = LIBRE
	place.height = 1.6
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = place
	requete.transform.origin = Vector3(ici.x, haut + 1.0, ici.z)
	requete.collision_mask = Calques.OBSTACLES
	requete.exclude = [_joueur.get_rid()]
	return _joueur.get_world_3d().direct_space_state.intersect_shape(requete, 1).is_empty()


func _au_sol(x: float, z: float) -> Vector3:
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(x, 60.0, z), Vector3(x, -20.0, z), Calques.DECOR))
	return touche.get("position", Vector3(x, 0.0, z))


# --- Trouver un filon ---------------------------------------------------------------

func a_portee(filon: Node3D) -> bool:
	return filon.distance_bord(_joueur.global_position) <= float(reglages["portee_m"]) \
		and absf(filon.global_position.y - _joueur.global_position.y) < 1.5


# Un signe de loin quand le rang le permet, l'invite de près.
func _process(delta: float) -> void:
	if _joueur == null:
		return
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = RECENSEMENT
	var ouie := float(Metiers.fiche_du_rang(self, metier)["entend_m"])
	for filon: StaticBody3D in filons():
		var loin := filon.global_position.distance_to(_joueur.global_position)
		var montre: bool = filon.pret and filon != _filon and loin <= ouie
		if montre and not filon.has_node("SigneButin"):
			SigneButin.poser(filon, Catalogue.obtenir_objet(reglages["matiere"])["rarete"],
				ToucheFouiller.invite("ouvrir le filon"), filon.hauteur() + 0.5)
		elif not montre:
			SigneButin.retirer(filon)
		SigneButin.montrer_portee(filon, montre and a_portee(filon) and not au_travail())


## Le filon à portée sous ce point de l'écran, ou null.
func filon_sous(point: Vector2) -> StaticBody3D:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var depart := camera.project_ray_origin(point)
	var touche := camera.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		depart, depart + camera.project_ray_normal(point) * PORTEE_DU_CLIC, Calques.OBSTACLES, [_joueur.get_rid()]))
	var corps: Object = touche.get("collider")
	return corps if corps is StaticBody3D and corps.is_in_group(Filon.GROUPE) and corps.pret else null


func clic_pour_un_arbre(point: Vector2) -> bool:
	var filon := filon_sous(point)
	return filon != null and a_portee(filon)


func _sur_clic(point: Vector2) -> void:
	if au_travail() or _ciblage != null and _ciblage.ennemi_sous(point) != null or _messages.clic_pour_un_corps(point):
		return
	var filon := filon_sous(point)
	if filon != null:
		ouvrir(filon)


# --- Le geste ------------------------------------------------------------------------

## Ce qu'il donne au mieux : sert à refuser avant, plutôt que de perdre à la fin.
func au_mieux() -> Dictionary:
	return _recolte(["parfaite", "parfaite", "parfaite"].slice(0, int(reglages["veine"]["coups"])), true)


func _recolte(notes: Array, double: bool) -> Dictionary:
	var acquis: Dictionary = reglages["acquis"]
	var gain := {acquis["matiere"]: int(acquis["quantite"])}
	var cristaux := 0
	for note: String in notes:
		cristaux += int(reglages["par_coup"][note])
	if double:
		cristaux *= int(reglages["eclat"]["multiplie"])
	gain[reglages["matiere"]] = int(gain.get(reglages["matiere"], 0)) + cristaux
	return gain


## Renvoie false (avec un message) si ce n'est pas possible.
func ouvrir(filon: StaticBody3D) -> bool:
	if au_travail() or not filon.pret or not _donnees.personnage.est_vivant():
		return false
	var raison := ""
	if Outils.meilleur(_donnees.inventaire, "pioche") == "":
		raison = "Il faut une pioche pour ouvrir un filon"
	elif not a_portee(filon):
		raison = "Mets-toi tout contre le filon"
	else:
		var tout := au_mieux()
		for id: String in tout:
			if not _donnees.inventaire.peut_recevoir(id, tout[id]):
				raison = "Sac plein : pas de place pour les cristaux"
	if raison != "":
		_messages.message(raison, RATE)
		return false
	_filon = filon
	_vers = filon.centre() - _joueur.global_position
	_vers.y = 0.0
	_vers = _vers.normalized()
	_fissure = PackedVector3Array()
	_impact = 0.0
	var part: Array = reglages["veine"]["face"]
	var demi := Vector2(filon.demi_largeur(_droite()) * float(part[0]), filon.hauteur() / 2.0 * float(part[1]))
	var veine := GesteVeine.new(reglages["veine"], demi, _tirage, _se_voit)
	veine.frappe.connect(_sur_frappe)
	SigneButin.retirer(filon)
	# Devant la roche, pas devant son centre : le pas s'arrête à sa surface.
	var surface: Vector3 = filon.centre() - _vers * filon.demi_largeur(_vers)
	_se_mettre_au_travail(veine, PanneauVeine.new(veine), surface, reglages["pioche"])
	_lever_la_pioche()
	_suivre_la_pointe()
	return true


func _droite() -> Vector3:
	return _vers.cross(Vector3.UP)


# La place dans le monde d'un point de la face, ou null s'il tombe à côté de la roche.
func _sur_la_roche(place: Vector2) -> Variant:
	var milieu: Vector3 = _filon.centre() + _droite() * place.x + Vector3.UP * place.y
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		milieu - _vers * PROFONDEUR, milieu + _vers * PROFONDEUR, Calques.DECOR, [_joueur.get_rid()]))
	return touche["position"] if touche.get("collider") == _filon else null


# Le héros est entre la caméra et la roche : la lueur ne va jamais derrière lui.
func _se_voit(place: Vector2) -> bool:
	var ici: Variant = _sur_la_roche(place)
	var camera := get_viewport().get_camera_3d()
	if ici == null or camera == null:
		return ici != null
	var pieds := camera.unproject_position(_joueur.global_position)
	var tete := camera.unproject_position(_joueur.global_position + Vector3.UP * HEROS.y)
	var large := camera.unproject_position(_joueur.global_position + camera.global_basis.x * HEROS.x).distance_to(pieds)
	return not Rect2(tete.x - large, tete.y, large * 2.0, maxf(pieds.y - tete.y, 1.0)).has_point(camera.unproject_position(ici))


func _suivre_la_pointe() -> void:
	var ici: Variant = _sur_la_roche(geste.pointe)
	if ici != null:
		_pointe = ici


# De la souris à la pointe, en mètres.
func _ecart_de_la_souris() -> float:
	var camera := get_viewport().get_camera_3d()
	var depart := camera.project_ray_origin(_souris)
	return Geometry3D.get_closest_point_to_segment(_pointe, depart,
		depart + camera.project_ray_normal(_souris) * PORTEE_DU_CLIC).distance_to(_pointe)


func _clic_droit(enfonce: bool) -> void:
	if enfonce:
		_voulu = true
		geste.frapper(_ecart_de_la_souris())
		_voulu = false
	else:
		geste.lacher()


func _physics_process(delta: float) -> void:
	if not au_travail():
		return
	var pourquoi := _derange()
	if not is_instance_valid(_filon):
		pourquoi = "le filon n'est plus là"
	if pourquoi != "":
		get_node("/root/Debug").noter("metier", "filon laissé : %s" % pourquoi)
		interrompre()
		return
	_faire_un_pas(delta)
	if _impact > 0.0:
		_impact -= delta
		if _impact <= 0.0:
			_toucher(geste.notes[-1])
	var frappait: bool = geste.en_pause()
	geste.avancer(delta)
	if frappait and not geste.en_pause() and not geste.fini() and not geste.en_levier:
		_lever_la_pioche()
	if not geste.en_pause() and not geste.en_levier:
		_suivre_la_pointe()
	var brille: float = 0.0 if geste.en_pause() or geste.en_levier or geste.notes.size() >= geste.coups() else 0.35 + 0.65 * geste.eclat()
	_filon.fissurer(_fissure, _pointe, brille, geste.tension * 0.5, float(reglages["veine"]["bonne_m"]) * 0.6)
	if geste.fini() and _impact <= 0.0:
		_finir()


func _lever_la_pioche() -> void:
	_animer(0.0, 0.2, float(reglages["pose_levee_s"]))


# La pioche part tout de suite ; la roche se fend quand elle touche.
func _sur_frappe(_note: String) -> void:
	if not _voulu:
		return
	_animer(float(reglages["vitesse_du_coup"]), 0.05, float(reglages["pose_levee_s"]))
	_impact = float(reglages["delai_impact_s"])


func _toucher(note: String) -> void:
	if _lecteur != null and _lecteur.is_playing():  # la pointe reste dans la roche
		_animer(0.0, 0.05, _lecteur.current_animation_position)
	_son("coup_de_pioche" if note != "ratee" else "encaisse", _pointe)
	if note != "ratee":
		_fissure.append(_pointe)
	_eclabousser(_pointe, 26 if note == "parfaite" else 16 if note == "bonne" else 5)


func _eclabousser(ou: Vector3, nombre: int) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = POUSSIERE
	matiere.roughness = 0.35
	var grain := PrismMesh.new()
	grain.size = Vector3(0.05, 0.07, 0.03)
	grain.material = matiere
	var gerbe := CPUParticles3D.new()
	gerbe.mesh = grain
	gerbe.amount = nombre
	gerbe.one_shot = true
	gerbe.explosiveness = 1.0
	gerbe.lifetime = 0.7
	gerbe.direction = -_vers + Vector3.UP * 0.5
	gerbe.spread = 50.0
	gerbe.initial_velocity_min = 1.5
	gerbe.initial_velocity_max = 4.5
	gerbe.angular_velocity_max = 500.0
	gerbe.particle_flag_rotate_y = true
	gerbe.scale_amount_min = 0.4
	gerbe.finished.connect(gerbe.queue_free)
	get_parent().add_child(gerbe)
	gerbe.global_position = ou


## La veine se referme : rien de gagné, le filon reste.
func interrompre() -> void:
	if au_travail() and is_instance_valid(_filon):
		_filon.eteindre()
	super()


func _ranger() -> void:
	super()
	_filon = null


func _finir() -> void:
	var filon := _filon
	var notes: Array = geste.notes.duplicate()
	var eclate: bool = geste.eclate
	var fissure := _fissure.duplicate()
	filon.epuiser(float(reglages["revient_s"]))
	_ranger()
	get_node("/root/Debug").noter("metier", "filon ouvert %s : coups %s%s" % [
		get_node("/root/Debug").lieu(filon.global_position), ", ".join(notes), ", il va éclater" if eclate else ""])
	if not eclate:
		filon.eteindre()
		_donner(notes, false)
		return
	_messages.message("Écarte-toi !", RATE)
	_son("coup_annonce", filon.global_position)
	var eclatement := Eclatement.new()
	eclatement.filon = filon
	eclatement.reglages = reglages["eclat"]
	eclatement.fissure = fissure
	eclatement.rayon = float(reglages["eclat"]["rayon_m"]) * float(Metiers.fiche_du_rang(self, metier)["rayon"])
	eclatement.fini.connect(func(heros_touche: bool) -> void:
		if _donnees.personnage.est_vivant():
			_donner(notes, not heros_touche))
	get_parent().add_child(eclatement)


# [param double] : il a fait éclater le filon et s'en est sorti.
func _donner(notes: Array, double: bool) -> void:
	var gain := _recolte(notes, double)
	var debug := get_node("/root/Debug")
	for id: String in gain:
		if gain[id] <= 0:
			continue
		var fiche := Catalogue.obtenir_objet(id)
		if not _donnees.inventaire.ramasser(id, gain[id]):
			_messages.message("Sac plein : %s perdu" % fiche["nom"], RATE)
			continue
		debug.noter_objet("extrait", id, gain[id])
		_messages.message("+%d %s" % [gain[id], fiche["nom"]], Color(Catalogue.obtenir_rarete(fiche["rarete"])["couleur"]))
	JournalObjets.noter(gain, "filon ouvert")
	_son("butin", _joueur.global_position)
	var points := 0
	for note: String in notes:
		points += int(reglages["points_par_coup"][note])
	_annoncer_le_rang(Metiers.gagner(self, metier, points * (2 if double else 1)))
	get_node("/root/Sauvegarde").demander_sauvegarde()
