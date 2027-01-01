extends Node3D
## =============================================================================
## iles_volantes.gd — Îles volantes reliées par des ponts, avec un escalier
## =============================================================================
## Mécanisme commun : il fabrique au lancement ce que décrit la disposition
## réglée dans la scène qui l'emploie (positions, liaisons, tremplin). Les ponts
## et l'escalier suivent les positions tout seuls.
## Exemple : scenes/essais/iles_volantes.tscn (autour du lac).
##
## Les collisions sont ajoutées APRÈS le calcul de la carte des chemins : les
## squelettes, qui marchent sur une carte à plat, ne montent pas.
##
## Le dragon lit le groupe "obstacles_volants" (métas "rayon" et "sommet"), et
## le repère "PiedEscalier" (groupe "pied_escalier_iles").

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Cascades := preload("res://scripts/cascades.gd")
const Gardiens := preload("res://scripts/gardiens_iles.gd")
const Decor := preload("res://scripts/iles_decor.gd")
const Orage := preload("res://scripts/orage_des_iles.gd")
const ObstaclesVisibles := preload("res://scripts/obstacles_visibles.gd")

## Les îles sont entièrement là.
signal surgies

var presentes := false
var _lance := false
var _modeles := {}  # nom -> maillage
var _sommet_nu := false  # ni arbre ni rocher sur la dernière île

## Faux : les îles n'apparaissent qu'à l'appel de faire_surgir().
@export var au_chargement := true
## Une île par ligne : (centre x, centre z, hauteur du sol, rayon).
## La dernière est le sommet. Le dessous d'une île descend jusqu'à 7 m plus bas.
@export var positions: Array[Vector4] = []
## Ponts entre deux îles (rangs dans "positions"). Vide : de l'une à la suivante.
@export var liaisons: Array[Vector2i] = []
## Île où mène l'unique escalier (il arrive par l'ouest). -1 : pas d'escalier.
@export var ile_escalier: int = 0
## Le tremplin posé au sommet (facultatif) et le point qu'il regarde.
@export var tremplin: PackedScene
@export var vue := Vector3.ZERO
## Une cascade par ligne : (île, angle en degrés — 0 vers l'est, 90 vers le sud —,
## largeur, avancée de la chute). Elle tombe jusqu'à "niveau_eau".
@export var cascades: Array[Vector4] = []
@export var niveau_eau := -0.6

const PENTE_ESCALIER := 24.0  # degrés
const BAS_ESCALIER := -2.0    # l'escalier s'enfonce jusque-là : pas de marche au pied
const LARGEUR := 4.0          # largeur des ponts et de l'escalier (m)
const HAUTEUR_GARDE_CORPS := 1.2
const HAUTEUR_PERCHE := 0.8     # au-dessus : on a quitté le sol
const SOUS_PLANCHER := 2.0      # plus bas que ça sous le plancher : on est dessous
const COTES := 16             # côtés du contour d'une île

const HERBE := Color(0.33, 0.6, 0.3)
const ROCHE := Color(0.62, 0.54, 0.46)
const ROCHE_SOMBRE := Color(0.49, 0.42, 0.38)
const BOIS := Color(0.55, 0.38, 0.22)
const BOIS_SOMBRE := Color(0.36, 0.24, 0.15)
const PIERRE := Color(0.66, 0.63, 0.57)
const ROUGE := Color(0.8, 0.18, 0.15)

const DOSSIER := "res://assets/kaykit/forest/Assets/gltf/"
const ARBRES := ["Tree_1_A", "Tree_2_A", "Tree_3_A", "Tree_4_A"]
const ROCHERS := ["Rock_1_A", "Rock_3_A"]
## Buissons : décor seul, on les traverse.
const BUISSONS := ["Bush_1_A", "Bush_2_A"]
## Les trajets à pied : [départ, bord de départ, bord d'arrivée, arrivée], au
## niveau du plancher. Le premier est l'escalier. Lu aussi par les tests.
var trajets: Array = []
## Végétation posée : nom du modèle -> transformations.
var plantations := {}

var _matiere := StandardMaterial3D.new()
var _decor: RefCounted  # iles_decor.gd, ou null : l'ancien dessin
var _corps: Array[StaticBody3D] = []  # ajoutés après la carte des chemins


func _ready() -> void:
	add_to_group("iles_volantes")
	_matiere.vertex_color_use_as_albedo = true
	_matiere.roughness = 0.9
	# Sur la carte d'essai, l'ambiance leur donne la pierre du décor (ambiance.gd).
	get_tree().call_group(&"pierre_des_iles", "adoucir_les_iles", self)
	_agrandir_le_sommet()
	# Les modèles sont lus tout de suite, pour ne rien charger à l'apparition.
	for nom: String in ARBRES + ROCHERS + BUISSONS:
		_modeles[nom] = _lire_mesh(nom)
	if Catalogue.systeme_actif("iles_realistes"):
		_decor = Decor.pour(self)
	if au_chargement:
		_lance = true
		_construire(false)
	else:
		_prechauffer()


# Une carte peut se battre au sommet (« ile_du_sommet_rayon_m ») : plus large, et nu. Sur
# une copie : la scène et ses valeurs servent aux autres cartes.
func _agrandir_le_sommet() -> void:
	var rayon := Catalogue.reglage("ile_du_sommet_rayon_m")
	if rayon <= 0.0 or positions.is_empty():
		return
	positions = positions.duplicate()
	positions[-1].w = rayon
	_sommet_nu = true


## Affiche un instant des témoins minuscules près du départ : leurs matériaux
## se compilent pendant le chargement (scripts/prechauffage.gd), pas à
## l'apparition des îles.
func _prechauffer() -> void:
	var temoins := Node3D.new()
	temoins.name = "Temoins"
	temoins.position = Vector3(0, 1, 0)
	if _decor != null:
		_decor.temoins(temoins)
	if not cascades.is_empty():
		(Cascades if _decor == null else Decor.Cascades).temoins(temoins)
	var carre := MeshInstance3D.new()
	carre.mesh = QuadMesh.new()
	carre.material_override = _matiere
	carre.scale = Vector3.ONE * 0.001
	temoins.add_child(carre)
	if tremplin != null:
		var modele: Node3D = tremplin.instantiate()
		modele.scale = Vector3.ONE * 0.001
		if modele is Area3D:
			modele.monitoring = false
		temoins.add_child(modele)
	if Catalogue.systeme_actif("gardiens_iles"):
		Gardiens.temoins(temoins)
	add_child(temoins)
	for i in 30:
		await get_tree().process_frame
	temoins.queue_free()


## Fait apparaître les îles pendant la partie (scène réglée avec
## "au_chargement" à faux) : une étape par image, pour ne pas figer le jeu.
## Le signal "surgies" annonce la fin. Sans effet si elles sont déjà là.
func faire_surgir() -> void:
	if _lance:
		return
	_lance = true
	_construire(true)


func _construire(par_etapes: bool) -> void:
	# La carte des chemins doit avoir lu la scène avant les collisions.
	Navigation.pour(self)
	trajets = _calculer_trajets()
	for i in positions.size():
		if par_etapes:
			_ajouter_collisions()
			await get_tree().process_frame
		_construire_ile(i)
	if not cascades.is_empty():
		(Cascades if _decor == null else Decor.Cascades).construire(self, cascades, niveau_eau)
	if par_etapes:
		_ajouter_collisions()
		await get_tree().process_frame
	@warning_ignore("redundant_await")  # sans étapes, tout se fait d'un trait
	await _construire_ponts(par_etapes)
	if par_etapes:
		_ajouter_collisions()
		await get_tree().process_frame
	@warning_ignore("redundant_await")
	await _placer_vegetation(par_etapes)
	if not positions.is_empty():
		_placer_repere()
	if par_etapes:
		_ajouter_collisions()
		await get_tree().process_frame
		_terminer()
	else:
		_terminer.call_deferred()


func _terminer() -> void:
	_ajouter_collisions()
	if tremplin != null:
		var noeud: Node3D = tremplin.instantiate()
		noeud.transform = get_node("EmplacementTremplin").transform
		noeud.set("nom", "îles volantes")  # fichier de partie
		add_child(noeud)
	if _decor != null:
		_decor.animer()
	elif not cascades.is_empty():
		Cascades.animer(self, cascades, niveau_eau)
	if Catalogue.systeme_actif("gardiens_iles"):
		add_child(Gardiens.new())
	presentes = true
	if Catalogue.systeme_actif("orage_des_iles"):
		add_child(Orage.new())
	surgies.emit()


func _ajouter_collisions() -> void:
	for corps in _corps:
		add_child(corps)
	_corps.clear()


func _exit_tree() -> void:
	for corps in _corps:
		corps.free()


## Distance à plat d'un point au tracé de l'escalier, pied compris (INF : pas
## d'escalier). Connue même avant que les îles soient sorties.
func distance_escalier(point: Vector3) -> float:
	if ile_escalier < 0 or positions.is_empty():
		return INF
	var escalier: Array = _calculer_trajets()[0]
	var ici := to_local(point) * Vector3(1, 0, 1)
	return ici.distance_to(Geometry3D.get_closest_point_to_segment(
		ici, escalier[0] * Vector3(1, 0, 1), escalier[2] * Vector3(1, 0, 1)))


## Direction à plat pour sortir de l'escalier par son pied, dans son axe
## (Vector3.ZERO : le point n'est ni sur les marches ni contre les premières).
## [param contourne] : il sait passer à côté (route_ennemi.gd), on ne le ramène
## que de là où il ne peut pas descendre d'un pas.
func redescente(point: Vector3, contourne := false) -> Vector3:
	if ile_escalier < 0 or not presentes or not is_visible_in_tree():
		return Vector3.ZERO
	var bas: Vector3 = trajets[0][0]
	var haut: Vector3 = trajets[0][2]
	var axe := ((haut - bas) * Vector3(1, 0, 1)).normalized()
	var pied := Vector3(bas.x - BAS_ESCALIER / tan(deg_to_rad(PENTE_ESCALIER)) - 2.5, 0.0, bas.z)
	var p := to_local(point)
	var ecart := (p - pied) * Vector3(1, 0, 1)
	var avance := ecart.dot(axe)
	var travers := ecart - axe * avance
	if avance <= 0.0:
		return Vector3.ZERO
	var entre_les_rampes := travers.length() <= LARGEUR * 0.5 and sur_l_escalier(point)
	var sur_les_marches := p.y > 0.15 and entre_les_rampes
	var contre_le_cote := travers.length() <= LARGEUR * 0.5 + 1.0 and avance < 10.0
	# Lâché avant le bout des rampes, il se cognerait à elles sans fin (#290).
	if contourne and not entre_les_rampes:
		return Vector3.ZERO
	if not sur_les_marches and not contre_le_cote:
		return Vector3.ZERO
	# Entre les rampes, il revient au milieu ; à côté, il s'en écarte un peu.
	var vers := -axe + (-travers * 0.5 if sur_les_marches or contourne else travers.normalized() * 0.3)
	return global_basis * vers.normalized()


## Vrai sur les marches de l'escalier, ses rampes, ou juste au-dessus (un saut).
func sur_l_escalier(point: Vector3) -> bool:
	if ile_escalier < 0 or not presentes or not is_visible_in_tree():
		return false
	var bas: Vector3 = trajets[0][0]
	var montee: Vector3 = trajets[0][2] - bas
	var p := to_local(point)
	var part := (p - bas).dot(montee * Vector3(1, 0, 1)) / (montee * Vector3(1, 0, 1)).length_squared()
	var marche := bas + montee * part
	return part >= 0.0 and part <= 1.0 and absf(p.y - marche.y - 1.0) < 2.0 \
		and Vector2(p.x - marche.x, p.z - marche.z).length() < LARGEUR * 0.5 + 0.6


## Vrai si ce point est perché sur l'escalier, un pont ou une île présente. Au sol
## dessous, non : la berge y est plus haute que HAUTEUR_PERCHE.
func porte(point: Vector3) -> bool:
	var p := to_local(point)
	if not presentes or not is_visible_in_tree() or p.y < HAUTEUR_PERCHE:
		return false
	var a_plat := p * Vector3(1, 0, 1)
	for i in positions.size():
		if a_plat.distance_to(centre(i) * Vector3(1, 0, 1)) <= positions[i].w and p.y > positions[i].z - SOUS_PLANCHER:
			return true
	return trajets.any(func(t: Array) -> bool:
		var trace: Vector3 = Geometry3D.get_closest_point_to_segment(a_plat, t[0] * Vector3(1, 0, 1), t[3] * Vector3(1, 0, 1))
		var pente: Vector3 = (t[2] - t[1]) * Vector3(1, 0, 1)
		var part := clampf((trace - t[1] * Vector3(1, 0, 1)).dot(pente) / pente.length_squared(), 0.0, 1.0)
		return a_plat.distance_to(trace) <= LARGEUR * 0.5 + 0.5 and p.y > lerpf(t[1].y, t[2].y, part) - SOUS_PLANCHER)


## Vrai si on tient sur le dessus d'une île ou d'un pont, sans compter l'escalier :
## porte() le compte. [param marge] élargit ce dessus, et [param hauteur] le
## limite : pour savoir si un vol le frôle.
func pose_dessus(point: Vector3, marge := 0.0, hauteur := INF) -> bool:
	if not presentes or not is_visible_in_tree():
		return false
	var p := to_local(point)
	for i in positions.size():
		var ile := centre(i)
		if p.y > ile.y - 1.0 - marge and p.y < ile.y + hauteur \
				and Vector2(p.x - ile.x, p.z - ile.z).length() <= positions[i].w + marge:
			return true
	for t: Array in trajets.slice(1 if ile_escalier >= 0 else 0):
		var pres := Geometry3D.get_closest_point_to_segment(p, t[0], t[3])
		if absf(p.y - pres.y) < 2.0 + marge and Vector2(p.x - pres.x, p.z - pres.z).length() <= LARGEUR * 0.5 + 0.5 + marge:
			return true
	return false


func centre(i: int) -> Vector3:
	return Vector3(positions[i].x, positions[i].z, positions[i].y)


## Point du contour (un polygone) de l'île i dans la direction donnée.
func bord(i: int, direction: Vector3) -> Vector3:
	var secteur := TAU / COTES
	var angle := fposmod(atan2(direction.z, direction.x), secteur)
	var distance: float = positions[i].w * cos(secteur / 2.0) / cos(angle - secteur / 2.0)
	return centre(i) + Vector3(direction.x, 0.0, direction.z).normalized() * distance


func _calculer_trajets() -> Array:
	var liste := []
	if ile_escalier >= 0:
		var haut := bord(ile_escalier, Vector3.LEFT)
		var longueur := (haut.y - BAS_ESCALIER) / tan(deg_to_rad(PENTE_ESCALIER))
		var bas := Vector3(haut.x - longueur, BAS_ESCALIER, haut.z)
		liste.append([bas, bas, haut, haut + Vector3.RIGHT * 1.5])
	var ponts := liaisons.duplicate()
	if ponts.is_empty():
		for i in positions.size() - 1:
			ponts.append(Vector2i(i, i + 1))
	for pont in ponts:
		var direction := (centre(pont.y) - centre(pont.x)) * Vector3(1, 0, 1)
		direction = direction.normalized()
		var a := bord(pont.x, direction)
		var b := bord(pont.y, -direction)
		liste.append([a - direction * 1.5, a, b, b + direction * 1.5])
	return liste


# --- Fabrication des maillages ------------------------------------------------

## Triangle dont la face visible regarde vers "dehors".
func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, dehors: Vector3, couleur: Color) -> void:
	var normale := (a - c).cross(a - b)
	if normale.dot(dehors) < 0.0:
		var echange := b
		b = c
		c = echange
		normale = -normale
	st.set_color(couleur)
	st.set_normal(normale.normalized())
	for p: Vector3 in [a, b, c]:
		st.add_vertex(p)


func _boite(st: SurfaceTool, place: Transform3D, taille: Vector3, couleur: Color) -> void:
	for axe in 3:
		for sens in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axe] = sens
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			u[(axe + 1) % 3] = 1.0
			v[(axe + 2) % 3] = 1.0
			var coins: Array[Vector3] = []
			for c in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				coins.append(place * ((n + u * c[0] + v * c[1]) * taille * 0.5))
			var dehors := place.basis * n
			_triangle(st, coins[0], coins[1], coins[2], dehors, couleur)
			_triangle(st, coins[0], coins[2], coins[3], dehors, couleur)


func _maillage(nom: String, st: SurfaceTool) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.name = nom
	noeud.mesh = st.commit()
	noeud.material_override = _matiere
	add_child(noeud)
	return noeud


func _construire_ile(i: int) -> void:
	var alea := RandomNumberGenerator.new()
	alea.seed = 100 + i
	var haut := centre(i)
	var rayon: float = positions[i].w
	var fond := minf(rayon * 0.7, 7.0)
	# [part du rayon, profondeur] : la roche s'amincit vers le bas.
	var niveaux := [[1.0, 0.0], [0.93, 1.0], [0.62, fond * 0.5], [0.3, fond * 0.8]]
	var anneaux: Array = []
	for n in niveaux.size():
		var anneau: Array[Vector3] = []
		for k in COTES:
			var angle := TAU * k / COTES
			# Le contour du haut reste exact : les ponts s'y raccordent.
			var bruit := 1.0 if n == 0 else alea.randf_range(0.82, 1.08)
			anneau.append(haut + Vector3(cos(angle) * rayon * niveaux[n][0] * bruit,
				-niveaux[n][1] * bruit, sin(angle) * rayon * niveaux[n][0] * bruit))
		anneaux.append(anneau)
	var pointe := haut + Vector3.DOWN * fond

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in COTES:
		var s := (k + 1) % COTES
		_triangle(st, haut, anneaux[0][k], anneaux[0][s], Vector3.UP, HERBE)
		for n in niveaux.size() - 1:
			var dehors: Vector3 = (anneaux[n][k] + anneaux[n][s]) * 0.5 - haut
			dehors.y = -1.0 * n
			var couleur := HERBE.darkened(0.3) if n == 0 else (ROCHE if (k + n) % 3 else ROCHE_SOMBRE)
			_triangle(st, anneaux[n][k], anneaux[n][s], anneaux[n + 1][s], dehors, couleur)
			_triangle(st, anneaux[n][k], anneaux[n + 1][s], anneaux[n + 1][k], dehors, couleur)
		var dernier: Array = anneaux[-1]
		_triangle(st, dernier[k], dernier[s], pointe,
			(dernier[k] + dernier[s]) * 0.5 - haut, ROCHE_SOMBRE)

	var noeud := _maillage("Ile%d" % (i + 1), st)
	# Ce que l'on voit est ce que l'on touche, dessus comme dessous (le décor réaliste suit cette forme).
	var forme := ConcavePolygonShape3D.new()
	forme.set_faces(noeud.mesh.get_faces())
	_corps_fixe(forme, Transform3D.IDENTITY)
	if _decor != null:
		_decor.habiller_ile(noeud, i)

	var repere := Node3D.new()
	repere.name = "Obstacle%d" % (i + 1)
	repere.position = Vector3(haut.x, 0.0, haut.z)
	repere.set_meta("rayon", rayon * 1.1)
	repere.set_meta("sommet", haut.y + 12.0)  # arbres compris
	repere.add_to_group("obstacles_volants")
	add_child(repere)


func _corps_fixe(forme: Shape3D, place: Transform3D) -> void:
	var corps := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape = forme
	corps.add_child(collision)
	corps.transform = place
	_corps.append(corps)


## Un seul maillage pour tous les ponts et l'escalier.
func _construire_ponts(par_etapes: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in trajets.size():
		if par_etapes:
			_ajouter_collisions()
			await get_tree().process_frame
		var escalier := t == 0 and ile_escalier >= 0
		var points: Array = trajets[t]
		for s in 3:
			var a: Vector3 = points[s]
			var b: Vector3 = points[s + 1]
			if a.is_equal_approx(b):
				continue
			var avant := (b - a).normalized()
			var cote := avant.cross(Vector3.UP).normalized()
			var dessus := cote.cross(avant).normalized()
			_plancher(a, b, cote)
			# Les extrémités posées sur une île n'ont ni planches ni garde-corps.
			if s != 1:
				continue
			var base := Basis(cote, dessus, -avant)
			var longueur := a.distance_to(b)
			var pas := 0.6 if escalier else 0.7
			for k in int(longueur / pas):
				var milieu := a + avant * (k + 0.5) * pas
				if escalier:
					# Marches de pierre à plat, posées sur la rampe.
					_boite(st, Transform3D(Basis.IDENTITY, milieu - Vector3(0, 0.2, 0)),
						Vector3(pas * cos(deg_to_rad(PENTE_ESCALIER)), 0.45, LARGEUR), PIERRE)
				else:
					_boite(st, Transform3D(base, milieu - dessus * 0.08),
						Vector3(LARGEUR, 0.2, pas * 0.85), BOIS if k % 2 else BOIS.lightened(0.1))
			for signe in [-1.0, 1.0]:
				var decalage: Vector3 = cote * signe * (LARGEUR * 0.5 + 0.15)
				var milieu := (a + b) * 0.5 + decalage
				# Main courante, poutre du bas et poteaux.
				_boite(st, Transform3D(base, milieu + Vector3.UP * HAUTEUR_GARDE_CORPS),
					Vector3(0.2, 0.2, longueur), BOIS_SOMBRE)
				_boite(st, Transform3D(base, milieu - dessus * 0.35),
					Vector3(0.35, 0.4, longueur), BOIS_SOMBRE)
				for k in int(longueur / 3.0) + 1:
					var pied := a + avant * minf(k * 3.0, longueur) + decalage
					_boite(st, Transform3D(Basis.IDENTITY, pied + Vector3.UP * HAUTEUR_GARDE_CORPS * 0.5),
						Vector3(0.25, HAUTEUR_GARDE_CORPS, 0.25), BOIS_SOMBRE)
				var garde := BoxShape3D.new()
				garde.size = Vector3(0.3, HAUTEUR_GARDE_CORPS, longueur)
				_corps_fixe(garde, Transform3D(base, milieu + Vector3.UP * HAUTEUR_GARDE_CORPS * 0.5))
	if ile_escalier >= 0:
		_mats(st, trajets[0][0])
		_placer_pied(trajets[0][0])
	var ponts := _maillage("Ponts", st)
	if _decor != null:
		_decor.habiller_ponts(ponts)


## Repère au sol, devant la première marche.
func _placer_pied(bas: Vector3) -> void:
	var repere := Marker3D.new()
	repere.name = "PiedEscalier"
	repere.position = Vector3(bas.x - BAS_ESCALIER / tan(deg_to_rad(PENTE_ESCALIER)) - 2.5, 0.0, bas.z)
	repere.add_to_group("pied_escalier_iles")
	add_child(repere)


## Deux grands mâts à fanion au pied de l'escalier : on le trouve de loin.
func _mats(st: SurfaceTool, bas: Vector3) -> void:
	var x := bas.x - BAS_ESCALIER / tan(deg_to_rad(PENTE_ESCALIER))
	for signe in [-1.0, 1.0]:
		var pied := Vector3(x, 0.0, bas.z + signe * (LARGEUR * 0.5 + 0.8))
		_boite(st, Transform3D(Basis.IDENTITY, pied + Vector3.UP * 4.0), Vector3(0.4, 10.0, 0.4), BOIS_SOMBRE)
		_boite(st, Transform3D(Basis.IDENTITY, pied + Vector3(1.3, 8.0, 0)), Vector3(2.4, 1.6, 0.1), ROUGE)


## Sol d'un tronçon : une dalle dont le dessus va de a à b.
func _plancher(a: Vector3, b: Vector3, cote: Vector3) -> void:
	var points := PackedVector3Array()
	for p: Vector3 in [a, b]:
		for signe in [-1.0, 1.0]:
			var bordure: Vector3 = p + cote * signe * LARGEUR * 0.5
			points.append(bordure)
			points.append(bordure + Vector3.DOWN * 0.5)
	var forme := ConvexPolygonShape3D.new()
	forme.points = points
	_corps_fixe(forme, Transform3D.IDENTITY)


# --- Arbres et rochers ----------------------------------------------------------

func _lire_mesh(nom: String) -> Mesh:
	var modele := (load(DOSSIER + nom + "_Color1.gltf") as PackedScene).instantiate()
	var trouves := modele.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = (modele as MeshInstance3D).mesh if trouves.is_empty() else (trouves[0] as MeshInstance3D).mesh
	modele.free()
	return mesh


## Vrai si l'on peut poser quelque chose en p sans gêner un passage.
func _place_libre(i: int, p: Vector3, poses: Array) -> bool:
	var milieu := centre(i)
	for trajet in trajets:
		for entree: Vector3 in [trajet[1], trajet[2]]:
			if Vector2(entree.x - milieu.x, entree.z - milieu.z).length() > positions[i].w + 0.1:
				continue
			var proche := Geometry3D.get_closest_point_to_segment(p, milieu, Vector3(entree.x, milieu.y, entree.z))
			if p.distance_to(proche) < 4.0:
				return false
	for c in cascades:
		if int(c.x) != i:
			continue
		var eau := Cascades.ruisseau(self, c)
		if p.distance_to(Geometry3D.get_closest_point_to_segment(p, eau[0], eau[1])) < c.z * 0.75 + 1.2:
			return false
	if i == positions.size() - 1 and p.distance_to(_point_tremplin()) < 7.0:
		return false
	return poses.all(func(autre: Vector3): return p.distance_to(autre) > 3.5)


func _placer_vegetation(par_etapes: bool) -> void:
	var alea := RandomNumberGenerator.new()
	alea.seed = 7
	plantations.clear()
	for i in positions.size():
		var rayon: float = positions[i].w
		var poses: Array = []
		var voulus := 0 if _sommet_nu and i == positions.size() - 1 else int(rayon * 0.8)
		# Au sommet, le milieu reste nu : on y atterrit en planant.
		var debut := 0.65 if i == positions.size() - 1 else 0.3
		for essai in 200:
			if poses.size() >= voulus:
				break
			var angle := alea.randf() * TAU
			var p := centre(i) + Vector3(cos(angle), 0, sin(angle)) * alea.randf_range(rayon * debut, rayon - 1.5)
			if not _place_libre(i, p, poses):
				continue
			var rocher := poses.size() % 3 == 2
			var noms: Array = ROCHERS if rocher else ARBRES
			var nom: String = noms[alea.randi() % noms.size()]
			var taille := alea.randf_range(2.0, 3.5) if rocher else alea.randf_range(1.4, 2.0)
			var place := Transform3D(Basis(Vector3.UP, alea.randf() * TAU).scaled(Vector3.ONE * taille), p)
			_planter(nom, place)
			poses.append(p)
			if rocher:
				var bloc := SphereShape3D.new()
				bloc.radius = 0.3 * taille
				_corps_fixe(bloc, Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.15 * taille))
			else:
				var tronc := CapsuleShape3D.new()
				# Le rayon du tronc affiché : on ne bute pas dans le vide.
				tronc.radius = ObstaclesVisibles.rayon_tronc(_modeles[nom]) * taille
				tronc.height = 3.5 * taille
				_corps_fixe(tronc, Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.75 * taille))
		# Des buissons sur le pourtour, hors des passages.
		for k in int(rayon * 2.0):
			var angle := alea.randf() * TAU
			var p := centre(i) + Vector3(cos(angle), 0, sin(angle)) * alea.randf_range(rayon * maxf(debut, 0.6), rayon - 0.8)
			if _place_libre(i, p, []):
				var taille := alea.randf_range(1.0, 2.2)
				_planter(BUISSONS[k % BUISSONS.size()],
					Transform3D(Basis(Vector3.UP, alea.randf() * TAU).scaled(Vector3.ONE * taille), p))

	if _decor != null:
		_decor.planter(plantations)
		return
	for nom: String in plantations:
		if par_etapes:
			await get_tree().process_frame
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = _modeles[nom]
		multimesh.instance_count = plantations[nom].size()
		for k in plantations[nom].size():
			multimesh.set_instance_transform(k, plantations[nom][k])
		var noeud := MultiMeshInstance3D.new()
		noeud.name = "Iles_" + nom
		noeud.multimesh = multimesh
		add_child(noeud)


func _planter(nom: String, place: Transform3D) -> void:
	if not plantations.has(nom):
		plantations[nom] = []
	plantations[nom].append(place)


# --- Sommet ----------------------------------------------------------------------

func _point_tremplin() -> Vector3:
	var i := positions.size() - 1
	var vers := ((vue - centre(i)) * Vector3(1, 0, 1)).normalized()
	return centre(i) + vers * (positions[i].w - 5.0)


## Repère où le tremplin sera posé ; son avant (-Z) regarde la vue.
func _placer_repere() -> void:
	var repere := Marker3D.new()
	repere.name = "EmplacementTremplin"
	var p := _point_tremplin()
	repere.transform = Transform3D(Basis.looking_at((Vector3(vue.x, p.y, vue.z) - p).normalized()), p)
	repere.add_to_group("emplacement_tremplin")
	add_child(repere)
