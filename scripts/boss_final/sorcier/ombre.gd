extends "res://scripts/boss_final/sorcier/magie.gd"
## =============================================================================
## ombre.gd — La magie de l'ombre : il te copie
## =============================================================================
## Rouge, les LANCES : elles sortent du sol en lignes, devant lui. Jaune, la GRIFFE :
## elle te suit et s'abat, à parer. Grand sort, TON OMBRE : ton_ombre.gd.

const TonOmbre := preload("res://scripts/boss_final/sorcier/ton_ombre.gd")

var ton_ombre: TonOmbre

var _zones: Array = []     # les lignes de lances
var _depart: Vector3
var _sens: Array = []
var _visee: CharacterBody3D
var _marque: MeshInstance3D
var _griffes: Array = []


func annoncer(sorte: String) -> void:
	_visee = cible()
	if sorte == "rouge":
		_annoncer_les_lances()
	else:
		_annoncer_la_griffe()


func suivre(sorte: String, part: float, _delta: float) -> void:
	if sorte != "jaune" or not OutilsJoueur.vivant(_visee):
		return
	_marque.global_position = sous(_visee)
	for i in _griffes.size():
		# Elle plane au-dessus de lui, puis tombe d'un coup.
		var haut := 3.2 if part < 0.9 else lerpf(3.2, 0.8, (part - 0.9) / 0.1)
		_griffes[i].global_position = _visee.global_position + Vector3((i - 1) * 0.55, haut, 0.0)


func frapper(sorte: String) -> void:
	effacer_les_dessins()
	if sorte == "rouge":
		_sortir_les_lances()
	else:
		_abattre_la_griffe()


func couper() -> void:
	super()
	_griffes.clear()
	_retirer_ton_ombre()


func _retirer_ton_ombre() -> void:
	if ton_ombre != null:
		ton_ombre.queue_free()
		ton_ombre = null


# --- Rouge : les lances ---------------------------------------------------------

func _annoncer_les_lances() -> void:
	var fiche: Dictionary = reglages["lances"]
	var terrain: Node3D = sorcier.terrain
	var longueur: float = float(fiche["longueur"]) + float(fiche["longueur_par_metre"]) * sorcier.taille
	_depart = sorcier.global_position
	var vers: Vector3 = ((_visee.global_position - _depart) * Vector3(1, 0, 1)).normalized()
	_zones.clear()
	_sens.clear()
	for i in int(fiche["nombre"]):
		var rang: float = i - (int(fiche["nombre"]) - 1) / 2.0
		var sens := vers.rotated(Vector3.UP, deg_to_rad(float(fiche["ecart_deg"])) * rang)
		var zone := Dalle.rectangle(terrain.bas.to_local(_depart + sens * longueur / 2.0) * Vector3(1, 0, 1),
			terrain.bas.global_basis.inverse() * sens, fiche["largeur"], longueur)
		_zones.append(zone)
		_sens.append(sens)
		peindre(zone, Color(couleur("rouge"), 0.45))
	sorcier.jouer("Staff_Attack")


func _sortir_les_lances() -> void:
	var fiche: Dictionary = reglages["lances"]
	var bas: Dalle = sorcier.terrain.bas
	sonner("lances", _depart)
	for joueur in vivants():
		var ici: Vector3 = bas.to_local(joueur.global_position)
		if ici.y < float(fiche["hauteur"]) and _zones.any(func(zone: Array[Plane]) -> bool:
				return zone.all(func(bord: Plane) -> bool: return not bord.is_point_over(ici))):
			punir(joueur, fiche["erreur"])
	var pointe := CylinderMesh.new()
	pointe.top_radius = 0.0
	pointe.bottom_radius = 0.22
	pointe.height = fiche["hauteur"]
	var foret := Node3D.new()
	get_parent().get_parent().add_child(foret)
	var longueur: float = float(fiche["longueur"]) + float(fiche["longueur_par_metre"]) * sorcier.taille
	for sens: Vector3 in _sens:
		var pas := float(fiche["pas"])
		for i in int(longueur / pas):
			var lieu := _depart + sens * (i + 1) * pas
			if not sorcier.terrain.porte(lieu):
				continue
			var lance := MeshInstance3D.new()
			lance.mesh = pointe
			lance.material_override = lueur(couleur("ombre"))
			foret.add_child(lance)
			lance.global_position = lieu
	var montee := foret.create_tween()
	foret.position.y -= float(fiche["hauteur"])
	montee.tween_property(foret, "position:y", float(fiche["hauteur"]) * 1.4, 0.08).as_relative()
	montee.tween_interval(0.35)
	montee.tween_property(foret, "position:y", -float(fiche["hauteur"]) * 1.6, 0.25).as_relative()
	montee.tween_callback(foret.queue_free)


# --- Jaune : la griffe -----------------------------------------------------------

func _annoncer_la_griffe() -> void:
	_marque = rond(reglages["griffe"]["rayon"], Color(couleur("jaune"), 0.5))
	_griffes.clear()
	for i in 3:
		var ongle := CylinderMesh.new()
		ongle.top_radius = 0.16
		ongle.bottom_radius = 0.0
		ongle.height = 1.6
		_griffes.append(dessiner(ongle, couleur("jaune")))
	suivre("jaune", 0.0, 0.0)
	sorcier.jouer("Spell2")


func _abattre_la_griffe() -> void:
	_griffes.clear()
	if not OutilsJoueur.vivant(_visee):
		return
	sonner("griffe", _visee.global_position)
	var fiche: Dictionary = reglages["griffe"]
	var portee: float = float(fiche["portee"]) + float(fiche["portee_par_metre"]) * sorcier.taille
	if sorcier.distance_bord(_visee.global_position) <= portee and not pare(_visee):
		punir(_visee, fiche["erreur"])


# --- Grand sort : ton ombre --------------------------------------------------------

func duree_du_grand() -> float:
	return float(reglages["ton_ombre"]["duree_s"])


func lancer_le_grand() -> bool:
	var joueur := cible()
	if joueur == null:
		return false
	_retirer_ton_ombre()
	ton_ombre = TonOmbre.new(self, joueur, reglages["ton_ombre"])
	ton_ombre.finie.connect(_retirer_ton_ombre)
	sorcier.terrain.add_child(ton_ombre)
	sorcier.jouer("Spell1")
	return true
