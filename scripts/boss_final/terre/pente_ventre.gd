extends Node3D
## =============================================================================
## pente_ventre.gd — Le ventre du Ver : une pente lisse autour de sa colonne
## =============================================================================
## Une place y est comptée comme sur une route : « avance », en mètres depuis le bas
## au milieu de la pente, et « ecart », en mètres vers la peau (+) ou vers la colonne
## (-). En haut, la salle du cœur : un sol plein, dont la trappe se referme quand les
## héros sont entrés. Réglages : terre.json, « ventre ».

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Chairs := preload("res://scripts/boss_final/terre/chairs_ver.gd")
const PhaseVer := preload("res://scripts/boss_final/terre/phase_ver.gd")
const Calques := preload("res://scripts/calques.gd")
## La pente commence plus bas que l'acide : on ne la voit jamais finir dans le vide.
const DESSOUS := 50.0
const FOND := -9.0
const EPAISSEUR := 0.5
const CORPS := 0.35  # rayon d'un héros
## Un bourrelet de chair borde la pente au pied de la colonne : elle est plus loin, et
## la caméra a la place de tourner derrière un héros qui la longe.
const BOURRELET := 1.6
## La peau se voit un peu derrière le mur qui arrête la caméra, sinon elle passe à travers.
const PEAU_RECUL := 0.45
## Longueur de pente laissée ouverte sous la salle, pour arriver sans se cogner.
const TRAPPE := 40.0

var rayon_milieu := 0.0
var demi_largeur := 0.0
var longueur := 0.0
## Mètres montés par mètre de pente, au milieu.
var raideur := 0.0
var peau: StandardMaterial3D

var _colonne := 0.0
var _interieur := 0.0
var _exterieur := 0.0
var _plafond := 0.0
var _solides: Array = []
var _trappe: StaticBody3D


func construire(reglages: Dictionary) -> void:
	_interieur = float(reglages["rayon_colonne"])
	_colonne = _interieur - BOURRELET
	_exterieur = float(reglages["rayon"])
	_plafond = float(reglages["salle_hauteur"])
	rayon_milieu = (_interieur + _exterieur) / 2.0
	demi_largeur = (_exterieur - _interieur) / 2.0
	longueur = float(reglages["longueur"])
	raideur = tan(deg_to_rad(float(reglages["pente_degres"])))
	_creer_la_pente()
	_creer_le_bourrelet()
	_creer_la_salle()
	_creer_les_parois()
	rendre_solide(false)


func rendre_solide(solide: bool) -> void:
	for corps: StaticBody3D in _solides:
		corps.collision_layer = Calques.DECOR if solide else 0
	fermer_la_trappe(false)


# --- Se repérer -----------------------------------------------------------------------

func hauteur_a(avance: float) -> float:
	return minf(avance, longueur) * raideur


## La hauteur du sol de la salle.
func haut() -> float:
	return longueur * raideur


func un_tour() -> float:
	return TAU * rayon_milieu


## Le sol à cet endroit : +X vers le haut de la pente, +Z vers la peau. Dans le
## repère du ventre.
func repere_a(avance: float, ecart := 0.0) -> Transform3D:
	var tourne := Basis(Vector3.UP, avance / rayon_milieu)
	return Transform3D(tourne, tourne * Vector3(0.0, 0.0, rayon_milieu + ecart) + Vector3.UP * hauteur_a(avance))


func place(avance: float, ecart := 0.0) -> Vector3:
	return to_global(repere_a(avance, ecart).origin + Vector3.UP * 0.05)


## Mètres depuis le bas ; dans la salle, la longueur de la pente.
func avance_de(point: Vector3) -> float:
	var ici := to_local(point)
	if ici.y >= haut() - 0.05:
		return longueur
	var avance := atan2(ici.x, ici.z) * rayon_milieu
	while avance > -DESSOUS:
		avance -= un_tour()
	avance += un_tour()
	while avance + un_tour() < longueur and hauteur_a(avance + un_tour()) <= ici.y + 1.0:
		avance += un_tour()
	return avance


func ecart_de(point: Vector3) -> float:
	var ici := to_local(point)
	return Vector2(ici.x, ici.z).length() - rayon_milieu


func dans_la_salle(point: Vector3) -> bool:
	return to_local(point).y >= haut() - 0.05


## Un héros glisse le long de la peau et de la colonne sans les traverser. De vrais murs
## ronds ne conviennent pas : move_and_slide() s'arrête net dès qu'il en touche deux
## faces à la fois. Ceux-là sont plus loin et n'arrêtent que la caméra et les flèches.
func retenir(joueur: Node3D) -> void:
	var ici := to_local(joueur.global_position)
	var loin := Vector2(ici.x, ici.z).length()
	var pres := 0.0 if ici.y > haut() - 0.05 else _interieur + CORPS
	var ecart := loin - clampf(loin, pres, _exterieur - CORPS)
	if ecart != 0.0:
		joueur.global_position -= global_basis * Vector3(ici.x, 0.0, ici.z).normalized() * ecart


## Vrai si ce point est entre la colonne et la peau telles qu'on les voit : une caméra
## posée ailleurs regarderait à travers.
func se_voit(point: Vector3) -> bool:
	var ici := to_local(point)
	var loin := Vector2(ici.x, ici.z).length()
	return loin < (_exterieur + PEAU_RECUL) * cos(PI / 40.0) and (loin > _colonne or ici.y > haut())


## Mètres de vide au-dessus de la pente, à cet endroit.
func plafond_a(avance: float) -> float:
	if avance > longueur - TRAPPE:
		return haut() + _plafond - hauteur_a(avance)
	return minf(un_tour() * raideur, haut() - hauteur_a(avance)) - EPAISSEUR


# --- Construire -------------------------------------------------------------------------

func _creer_la_pente() -> void:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)
	var pas := 1.0
	var nombre := int((longueur + DESSOUS) / pas)
	var os := Color("d8c9a6")
	for i in nombre:
		var a := -DESSOUS + i * pas
		# Ses côtes, sous la chair : des bandes, pour sentir qu'on avance.
		outil.set_color(os.darkened(0.45) if posmod(i, 5) == 0 else os)
		_tranche(outil, a, minf(a + pas, longueur))
	outil.generate_normals()
	_ajouter(outil.commit(), true, Chairs.sol(func(avance: float, ecart: float) -> Vector3: return repere_a(avance, ecart).origin,
		-DESSOUS, longueur, _colonne - 0.2 - rayon_milieu, _exterieur + 0.6 - rayon_milieu))


# Un bout de sol entre deux avances : dessus, dessous, et ses bords.
func _tranche(outil: SurfaceTool, a: float, b: float) -> void:
	var dedans := _colonne - 0.2 - rayon_milieu
	var dehors := _exterieur + 0.6 - rayon_milieu
	var bas := Vector3.DOWN * EPAISSEUR
	var coins: Array[Vector3] = [repere_a(a, dedans).origin, repere_a(b, dedans).origin,
		repere_a(b, dehors).origin, repere_a(a, dehors).origin]
	_carre(outil, coins[0], coins[1], coins[2], coins[3])
	_carre(outil, coins[3] + bas, coins[2] + bas, coins[1] + bas, coins[0] + bas)
	_carre(outil, coins[1], coins[1] + bas, coins[2] + bas, coins[2])
	_carre(outil, coins[0] + bas, coins[0], coins[3], coins[3] + bas)


# Il monte le long de la pente, et s'efface avant la salle. retenir() s'arrête à son pied.
func _creer_le_bourrelet() -> void:
	var profil: Array[Vector2] = [Vector2(_interieur, 0.0), Vector2(_interieur - 0.12, 0.35),
		Vector2(_interieur - 0.6, 0.6), Vector2(_colonne - 0.1, 0.65)]
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in int(longueur + DESSOUS):
		var a := -DESSOUS + i
		for j in profil.size() - 1:
			var coins: Array[Vector3] = []
			for coin: Array in [[a, j], [a, j + 1], [a + 1.0, j + 1], [a + 1.0, j]]:
				var point: Vector2 = profil[coin[1]]
				coins.append(repere_a(coin[0], point.x - rayon_milieu).origin
					+ Vector3.UP * point.y * clampf((longueur - float(coin[0])) / 8.0, 0.0, 1.0))
			_carre(outil, coins[0], coins[1], coins[2], coins[3])
	outil.index()
	outil.generate_normals()
	add_child(Formes.maille(outil.commit(), Chairs.a_plat("chair", true)))


static func _carre(outil: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for sommet in [a, b, c, a, c, d]:
		outil.add_vertex(sommet)


# Le sol de la salle, et la trappe au-dessus du dernier bout de pente.
func _creer_la_salle() -> void:
	var trappe := TRAPPE / rayon_milieu
	var bout := longueur / rayon_milieu
	_ajouter(_plancher(bout, bout + TAU - trappe), true)
	_trappe = _ajouter(_plancher(bout - trappe, bout), false)


func _plancher(de: float, jusqu_a: float) -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)
	var nombre := ceili((jusqu_a - de) / 0.1)
	var bas := Vector3.DOWN * EPAISSEUR
	for i in nombre:
		outil.set_color(Color("a5523f") if posmod(i, 4) != 0 else Color("8a4334"))
		var coins: Array[Vector3] = []
		for coin: Array in [[i, _colonne - 0.2], [i + 1, _colonne - 0.2], [i + 1, _exterieur + 0.6], [i, _exterieur + 0.6]]:
			var angle := lerpf(de, jusqu_a, float(coin[0]) / nombre)
			coins.append(Vector3(sin(angle), 0.0, cos(angle)) * float(coin[1]) + Vector3.UP * haut())
		_carre(outil, coins[0], coins[1], coins[2], coins[3])
		_carre(outil, coins[3] + bas, coins[2] + bas, coins[1] + bas, coins[0] + bas)
		if i == 0:
			_carre(outil, coins[0] + bas, coins[0], coins[3], coins[3] + bas)
		if i == nombre - 1:
			_carre(outil, coins[1], coins[1] + bas, coins[2] + bas, coins[2])
	outil.generate_normals()
	return outil.commit()


func _creer_les_parois() -> void:
	var sommet := haut() + _plafond
	var total := sommet - FOND
	# Sa colonne, au milieu : personne ne tombe par là. Le cœur bat dessus.
	var fut := CylinderShape3D.new()
	fut.radius = _colonne
	fut.height = haut() - FOND
	var collision := CollisionShape3D.new()
	collision.shape = fut
	var colonne := StaticBody3D.new()
	colonne.collision_mask = 0
	colonne.add_child(collision)
	colonne.position.y = (haut() + FOND) / 2.0
	add_child(Formes.maille(Chairs.paroi(_colonne - 0.7, FOND, haut(), -0.8, 5), Chairs.matiere("chair", true)))
	_solides.append(colonne)
	add_child(colonne)
	# Pour les flèches et la caméra ; les héros sont tenus par retenir().
	var pans := 36
	for i in pans:
		var angle := i * TAU / pans
		var mur := PhaseVer.boite(Vector3(TAU * _exterieur / pans + 0.9, total, 1.0))
		mur.position = Vector3(sin(angle), 0.0, cos(angle)) * (_exterieur + 0.9) + Vector3.UP * (FOND + total / 2.0)
		mur.rotation.y = angle
		_solides.append(mur)
		add_child(mur)
	peau = Chairs.matiere("chair", true).duplicate()
	# Les plis avancent vers nous, jamais plus près que le mur qui arrête la caméra.
	var paroi := Formes.maille(Chairs.paroi(_exterieur + PEAU_RECUL + 1.35, FOND, sommet, 1.35, 7), peau)
	_planter_les_cotes(sommet)
	add_child(paroi)
	var voute := Formes.maille(Chairs.voute(_exterieur + PEAU_RECUL + 1.6, sommet - 0.6), Chairs.matiere("chair", true))
	add_child(voute)
	# Noir dedans : un étui invisible, bien plus large que les plis, arrête le soleil.
	var etui := CylinderMesh.new()
	etui.top_radius = _exterieur + 5.0
	etui.bottom_radius = etui.top_radius
	etui.height = total + 14.0
	etui.radial_segments = 48
	etui.rings = 0
	var ombre := Formes.maille(etui, Chairs.matiere("chair", true))
	ombre.position.y = FOND + total / 2.0
	ombre.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(ombre)


# Ses côtes : des arcs d'os à moitié pris dans la paroi, que la chair recouvre par endroits.
func _planter_les_cotes(sommet: float) -> void:
	var y := FOND + 2.0
	var rang := 0
	while y < sommet - 2.0:
		for k in 2:
			var de := rang * 0.9 + k * PI + 0.2
			for chair: bool in [false, true]:
				var forme := Chairs.cote(_exterieur + PEAU_RECUL + 0.3, de, de + 2.3, y, 4.0, 0.95, chair)
				add_child(Formes.maille(forme, Chairs.matiere("chair", true) if chair else Chairs.os_rond()))
		y += 4.6
		rang += 1


func _ajouter(forme: ArrayMesh, ferme: bool, vue: ArrayMesh = null) -> StaticBody3D:
	var solide := forme.create_trimesh_shape()
	solide.backface_collision = true
	var collision := CollisionShape3D.new()
	collision.shape = solide
	var corps := StaticBody3D.new()
	corps.collision_mask = 0
	corps.add_child(collision)
	corps.add_child(Formes.maille(forme, Chairs.a_plat("chair", true)) if vue == null else Formes.maille(vue, Chairs.matiere("chair", true)))
	add_child(corps)
	if ferme:
		_solides.append(corps)
	return corps


## Entrés, les héros ont toute la salle : plus rien où retomber.
func fermer_la_trappe(fermee: bool) -> void:
	_trappe.collision_layer = Calques.DECOR if fermee else 0
	_trappe.visible = fermee
