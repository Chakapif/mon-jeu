extends "res://scripts/boss_final/sorcier/magie.gd"
## =============================================================================
## ombre.gd — La magie de l'ombre : il te copie
## =============================================================================
## Rouges : les LANCES sortent du sol en lignes, devant lui ; la CROIX sort sous toi,
## puis en diagonale là où tu viens d'aller ; le CERCLE de lances basses se referme sur
## toi, à sauter. Jaunes : la GRIFFE te suit et s'abat, à parer ; les DEUX GRIFFES, avec
## le même bouclier tenu jusqu'à la seconde. Grand sort, TON OMBRE : ton_ombre.gd.

const TonOmbre := preload("res://scripts/boss_final/sorcier/ton_ombre.gd")

var ton_ombre: TonOmbre

var _lignes: Array = []    # celles des lances : [d'où elle part, son sens, sa longueur]
var _de_travers := false   # la croix est tournée d'un huitième de tour
var _marque: MeshInstance3D
var _griffes: Array = []   # une liste d'ongles par coup
var _basses: Array = []    # les lances du cercle
var _rayon := 0.0          # celui du cercle, qui se referme
var _touches: Array = []   # ceux que le cercle a déjà touchés


func interrompre() -> void:
	super()
	_griffes.clear()
	_basses.clear()


func couper() -> void:
	super()
	_retirer_ton_ombre()


func _retirer_ton_ombre() -> void:
	if ton_ombre != null:
		ton_ombre.queue_free()
		ton_ombre = null


# --- Rouge : les lances ---------------------------------------------------------

func _zones_lances(ici: Vector3) -> Array:
	var fiche: Dictionary = reglages["lances"]
	var depart: Vector3 = sorcier.global_position
	var sens := vers(ici)
	_lignes = []
	for i in int(fiche["nombre"]):
		var rang: float = i - (int(fiche["nombre"]) - 1) / 2.0
		_lignes.append([depart, sens.rotated(Vector3.UP, deg_to_rad(float(fiche["ecart_deg"])) * rang), a_sa_taille(fiche, "longueur")])
	return _en_zones(fiche)


func _annoncer_lances() -> void:
	annoncer_la_zone("lances")
	sorcier.jouer("frappe")


func _frapper_lances() -> void:
	_sortir_les_lances(reglages["lances"])


func _en_zones(fiche: Dictionary) -> Array:
	return _lignes.map(func(ligne: Array) -> Array[Plane]:
		return zone_droite(ligne[0], ligne[1], a_sa_taille(fiche, "largeur"), ligne[2]))


# Elles sortent là où c'est rouge, et le sol part avec elles.
func _sortir_les_lances(fiche: Dictionary) -> void:
	var plan := plan_annonce()
	if plan == null:
		return
	sonner("lances", _lignes[0][0])
	var pointe := _lance(fiche["hauteur"], 0.22)
	var foret := Node3D.new()
	get_parent().get_parent().add_child(foret)
	for ligne: Array in _lignes:
		var pas := float(fiche["pas"])
		for i in int(ligne[2] / pas):
			var lieu: Vector3 = ligne[0] + ligne[1] * (i + 1) * pas
			if not sorcier.terrain.porte(lieu) or not plan.touche(lieu):
				continue
			var lance := MeshInstance3D.new()
			lance.mesh = pointe
			lance.material_override = Annonces.matiere(couleur("ombre"))
			foret.add_child(lance)
			lance.global_position = lieu
	var montee := foret.create_tween()
	foret.position.y -= float(fiche["hauteur"])
	montee.tween_property(foret, "position:y", float(fiche["hauteur"]) * 1.4, 0.08).as_relative()
	montee.tween_interval(0.35)
	montee.tween_property(foret, "position:y", -float(fiche["hauteur"]) * 1.6, 0.25).as_relative()
	montee.tween_callback(foret.queue_free)
	frapper_la_zone(fiche)


static func _lance(hauteur: float, rayon: float) -> CylinderMesh:
	var pointe := CylinderMesh.new()
	pointe.top_radius = 0.0
	pointe.bottom_radius = rayon
	pointe.height = hauteur
	return pointe


# --- Rouge : la croix, puis la diagonale ---------------------------------------------

# Sous le joueur, une branche tournée vers le Sorcier ; la seconde fois, de travers.
func _zones_croix(ici: Vector3) -> Array:
	var fiche: Dictionary = reglages["croix"]
	ici.y = sorcier.terrain.hauteur_du_sol(ici)
	var face := -vers(ici)
	var branche := a_sa_taille(fiche, "longueur")
	_lignes = []
	for i in 2:
		var sens := face.rotated(Vector3.UP, PI / 2.0 * i + (PI / 4.0 if _de_travers else 0.0))
		_lignes.append([ici - sens * branche, sens, branche * 2.0])
	return _en_zones(fiche)


func _annoncer_croix() -> void:
	annoncer_la_zone("croix")
	sorcier.jouer("frappe")


func _frapper_croix() -> void:
	_sortir_les_lances(reglages["croix"])
	if sorcier.coup > 0:
		return
	# La diagonale vient là où il est maintenant.
	_de_travers = true
	var possible := OutilsJoueur.vivant(_visee) and annoncer_la_zone("croix")
	_de_travers = false
	if possible:
		sorcier.jouer("frappe")
	else:
		sorcier.finir_l_attaque()


# --- Rouge : le cercle de lances basses ------------------------------------------------

# Il reste centré sur le joueur : on ne le fuit pas, on le saute quand il arrive.
func _annoncer_cercle() -> void:
	var fiche: Dictionary = reglages["cercle"]
	_touches.clear()
	_basses.clear()
	var anneau := TorusMesh.new()
	anneau.inner_radius = 0.94
	anneau.outer_radius = 1.0
	_marque = dessiner(anneau, couleur("rouge"))
	var pointe := _lance(fiche["hauteur"], 0.14)
	for i in int(fiche["nombre"]):
		_basses.append(dessiner(pointe, couleur("rouge")))
	_rayon = float(fiche["rayon"])
	_suivre_cercle(0.0, 0.0)
	sorcier.jouer("grand_sort")


func _suivre_cercle(part: float, _delta: float) -> void:
	if not OutilsJoueur.vivant(_visee):
		return
	var fiche: Dictionary = reglages["cercle"]
	var avant := _rayon
	_rayon = float(fiche["rayon"]) * (1.0 - part)
	var centre := sous(_visee)
	_marque.global_position = centre
	_marque.scale = Vector3(maxf(_rayon, 0.05), 1.0, maxf(_rayon, 0.05))
	for i in _basses.size():
		_basses[i].global_position = centre + Vector3(0.0, float(fiche["hauteur"]) / 2.0, 0.0) \
			+ Vector3.RIGHT.rotated(Vector3.UP, TAU * i / _basses.size()) * _rayon
	for joueur in vivants():
		var loin: float = ((joueur.global_position - centre) * Vector3(1, 0, 1)).length()
		var passe: bool = loin <= avant + float(fiche["epaisseur"]) and loin >= _rayon - float(fiche["epaisseur"])
		if passe and not joueur in _touches \
				and joueur.global_position.y - sorcier.terrain.hauteur_du_sol(joueur.global_position) < float(fiche["hauteur"]):
			_touches.append(joueur)
			punir(joueur, fiche["erreur"])


func _frapper_cercle() -> void:
	effacer_les_dessins()
	_basses.clear()
	if OutilsJoueur.vivant(_visee):
		sonner("cercle", _visee.global_position)
		if not _visee in _touches:
			sorcier.noter("cercle sauté")


# --- Jaunes : la griffe, et les deux griffes de suite ------------------------------------

func _annoncer_griffe() -> void:
	_lever_les_griffes(1)


func _annoncer_deux_griffes() -> void:
	_lever_les_griffes(2)


func _lever_les_griffes(nombre: int) -> void:
	_marque = rond(reglages[sorcier.attaque_en_cours()]["rayon"], Color(couleur("jaune"), 0.5))
	_griffes.clear()
	for coup in nombre:
		var ongles := []
		for i in 3:
			var ongle := CylinderMesh.new()
			ongle.top_radius = 0.16
			ongle.bottom_radius = 0.0
			ongle.height = 1.6
			ongles.append(dessiner(ongle, couleur("jaune")))
		_griffes.append(ongles)
	_suivre_griffe(0.0, 0.0)
	sorcier.jouer("grand_sort")


# Elles planent au-dessus de lui, puis tombent d'un coup, l'une après l'autre. La
# seconde attend plus haut, tournée d'un quart de tour.
func _suivre_griffe(part: float, _delta: float) -> void:
	if not OutilsJoueur.vivant(_visee):
		return
	_marque.global_position = sous(_visee)
	for rang in range(sorcier.coup, _griffes.size()):
		var haut: float = 3.2 + 1.8 * (rang - sorcier.coup)
		if rang == sorcier.coup and part >= 0.9:
			haut = lerpf(3.2, 0.8, (part - 0.9) / 0.1)
		for i in 3:
			_griffes[rang][i].global_position = _visee.global_position + Vector3.UP * haut \
				+ Vector3((i - 1) * 0.55, 0.0, 0.0).rotated(Vector3.UP, PI / 2.0 * rang)


func _suivre_deux_griffes(part: float, delta: float) -> void:
	_suivre_griffe(part, delta)


func _frapper_griffe() -> void:
	_abattre_une_griffe(reglages["griffe"])


func _frapper_deux_griffes() -> void:
	_abattre_une_griffe(reglages["deux_griffes"])


func _abattre_une_griffe(fiche: Dictionary) -> void:
	var derniere: bool = sorcier.coup == _griffes.size() - 1
	for ongle: MeshInstance3D in _griffes[sorcier.coup]:
		ongle.visible = false
	if derniere:
		effacer_les_dessins()
	if OutilsJoueur.vivant(_visee):
		sonner("griffe", _visee.global_position)
		if sorcier.distance_bord(_visee.global_position) <= a_sa_taille(fiche, "portee") and not pare(_visee):
			punir(_visee, fiche["erreur"])
	if derniere:
		_griffes.clear()


# --- Grand sort : ton ombre --------------------------------------------------------

func lancer_le_grand() -> bool:
	var joueur := cible()
	if joueur == null:
		return false
	_retirer_ton_ombre()
	ton_ombre = TonOmbre.new(self, joueur, reglages["ton_ombre"])
	ton_ombre.finie.connect(_retirer_ton_ombre)
	sorcier.terrain.add_child(ton_ombre)
	sorcier.jouer("sort")
	return true
