extends Node3D
## =============================================================================
## coups.gd — Les coups du Kraken : rouge pour esquiver, jaune pour parer
## =============================================================================
## BALAYAGE (rouge) : une tentacule se dresse sur la route du joueur, là où il
## sera dans 2,5 s s'il ne change rien. Changer de courant, ou dasher à travers.
## ÉTREINTE (jaune) : un anneau se resserre autour du joueur et le suit. Lever le
## bouclier au moment où il se ferme.
## CRISPATION (rouge) : pendant les silences, là où se tient le joueur. Un pas de
## côté suffit.
## Ce script dit qui est touché ; plateforme.gd décide du prix.

signal touche(joueur: Node3D, coup: String)
signal pare(joueur: Node3D)
## Une tentacule vient de partir vers ce point (monde).
signal lance(point: Vector3)

const Kraken := preload("res://scripts/boss_final/eau/kraken.gd")


class Coup:
	var sorte: String      # "balayage", "etreinte" ou "crispation"
	var conduite: Node3D
	var restant := 0.0
	var duree := 1.0
	var rayon := 1.0
	var visuel: Node3D
	var bras: Node3D


var fiche: Dictionary
var en_cours: Array[Coup] = []

var _depuis_jaune := INF


func preparer(valeurs: Dictionary) -> void:
	fiche = valeurs


## Vrai si un coup jaune est permis : jamais deux à moins de 5 s l'un de l'autre.
func jaune_permis() -> bool:
	return _depuis_jaune >= float(fiche["entre_deux_jaunes_s"])


func balayer(conduite: Node3D) -> void:
	_lancer("balayage", conduite, float(fiche["rayon_rouge_m"]),
		conduite.reseau.to_global(point_devant(conduite, float(fiche["annonce_s"]))))


func crisper(conduite: Node3D, rayon: float) -> void:
	_lancer("crispation", conduite, rayon, conduite.joueur.global_position + Vector3.UP * 0.9)


## À n'appeler que si jaune_permis().
func etreindre(conduite: Node3D) -> void:
	_depuis_jaune = 0.0
	_lancer("etreinte", conduite, 4.0, conduite.joueur.global_position + Vector3.UP * 0.9)


## Là où sera ce joueur dans [param secondes] s'il ne touche à rien (repère du
## réseau).
static func point_devant(conduite: Node3D, secondes: float) -> Vector3:
	var reseau: Node3D = conduite.reseau
	if conduite.branche < 0:
		return reseau.to_local(conduite.joueur.global_position + Vector3.UP * 0.9)
	var branche: int = conduite.branche
	var loin: float = conduite.distance + float(conduite.reglages["vitesse_courant"]) * secondes
	while loin > reseau.longueur(branche):
		var choix: Array = reseau.suivantes(branche)
		if choix.is_empty():
			return reseau.point(branche, reseau.longueur(branche))
		loin -= reseau.longueur(branche)
		branche = choix[0]
	return reseau.point(branche, loin)


func tout_effacer() -> void:
	for coup in en_cours:
		coup.visuel.queue_free()
	en_cours.clear()


func avancer(delta: float) -> void:
	_depuis_jaune += delta
	for coup in en_cours.duplicate():
		if not is_instance_valid(coup.conduite) or not is_instance_valid(coup.conduite.joueur):
			coup.visuel.queue_free()
			en_cours.erase(coup)
			continue
		coup.restant -= delta
		_montrer(coup)
		if coup.restant <= 0.0:
			_frapper(coup)
			en_cours.erase(coup)
			coup.visuel.queue_free()


func _lancer(sorte: String, conduite: Node3D, rayon: float, point: Vector3) -> void:
	var coup := Coup.new()
	coup.sorte = sorte
	coup.conduite = conduite
	coup.duree = float(fiche["annonce_s"])
	coup.restant = coup.duree
	coup.rayon = rayon
	coup.visuel = _dessiner(coup)
	add_child(coup.visuel)
	coup.visuel.global_position = point
	coup.visuel.reset_physics_interpolation()
	en_cours.append(coup)
	if sorte == "balayage":
		lance.emit(point)


func _frapper(coup: Coup) -> void:
	var joueur: Node3D = coup.conduite.joueur
	if coup.sorte == "etreinte":
		if joueur.get_node("CombatJoueur").bloque_le_coup():
			pare.emit(joueur)
		else:
			touche.emit(joueur, coup.sorte)
		return
	# Un coup rouge prend tous ceux qui sont dedans, pas seulement celui qu'il vise.
	for autre in coup.conduite.get_parent().get_children():
		if not autre.has_method("fonce") or not is_instance_valid(autre.joueur) or autre.fonce():
			continue
		var centre: Vector3 = autre.joueur.global_position + Vector3.UP * 0.9
		if centre.distance_to(coup.visuel.global_position) <= coup.rayon:
			touche.emit(autre.joueur, coup.sorte)


# --- Ce qu'on voit ------------------------------------------------------------

func _dessiner(coup: Coup) -> Node3D:
	var racine := Node3D.new()
	var jaune := coup.sorte == "etreinte"
	var teinte := Color(fiche["couleur_jaune"] if jaune else fiche["couleur_rouge"])
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.albedo_color = Color(teinte, 0.85 if jaune else 0.22)
	matiere.disable_fog = true
	if not jaune:  # de tout près, le rouge s'efface : traversé au dash, il ne remplit pas l'écran
		matiere.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		matiere.distance_fade_min_distance = 5.0
		matiere.distance_fade_max_distance = 16.0
	var forme: PrimitiveMesh
	if jaune:
		var tore := TorusMesh.new()
		tore.inner_radius = 0.92
		tore.outer_radius = 1.08
		forme = tore
	else:
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.radial_segments = 24
		sphere.rings = 12
		forme = sphere
	forme.material = matiere
	var zone := MeshInstance3D.new()
	zone.name = "Zone"
	zone.mesh = forme
	zone.scale = Vector3.ONE * coup.rayon
	zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(zone)
	if coup.sorte == "balayage":
		coup.bras = Kraken.modele(Kraken.TENTACULE, 18.0)
		coup.bras.position.y = -20.0
		racine.add_child(coup.bras)
	return racine


func _montrer(coup: Coup) -> void:
	var part := clampf(1.0 - coup.restant / coup.duree, 0.0, 1.0)
	var zone: MeshInstance3D = coup.visuel.get_node("Zone")
	if coup.sorte == "etreinte":
		coup.visuel.global_position = coup.conduite.joueur.global_position + Vector3.UP * 0.9
		zone.scale = Vector3.ONE * lerpf(coup.rayon * 1.6, 1.8, part)
		zone.rotation = Vector3(part * 3.0, part * 5.0, 0.0)
		return
	# Le rouge se remplit jusqu'au coup.
	((zone.mesh as PrimitiveMesh).material as StandardMaterial3D).albedo_color.a = lerpf(0.1, 0.55, part)
	if coup.bras != null:
		# Elle monte, se balance, puis s'abat dans les deux derniers dixièmes.
		coup.bras.position.y = lerpf(-22.0, -9.0, clampf(part * 2.0, 0.0, 1.0))
		coup.bras.rotation.z = sin(part * 14.0) * 0.15 if coup.restant > 0.2 \
			else lerpf(PI * 0.6, 0.0, maxf(coup.restant, 0.0) / 0.2)
