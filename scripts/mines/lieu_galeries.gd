extends RefCounted
## =============================================================================
## lieu_galeries.gd — Le grand escalier, le pont au-dessus du vide et les tunnels
## =============================================================================
## Par là viennent les ennemis (routes d'assauts_lieu.json) :
##   à l'ouest, un grand escalier qui descend vers la salle, en deux volées ;
##   au nord, un pont de pierre au-dessus d'un vide ;
##   à l'est, des tunnels de mine, avec un boyau qui rejoint la salle par le côté.
## Le milieu reste libre sur 11 mètres : la foule marche sur 9 mètres de large.

const Macon := preload("res://scripts/mines/lieu_macon.gd")
const PONT := preload("res://scenes/mines/decor/pont_du_vide.tscn")
const VASQUE := preload("res://scenes/mines/decor/vasque.tscn")
const BRASERO := preload("res://scenes/mines/decor/brasero_coupe.tscn")
const CADRE := preload("res://scenes/mines/decor/cadre_de_mine.tscn")
const WAGONNETS := [preload("res://scenes/mines/decor/wagonnet_mine.tscn"), preload("res://scenes/mines/decor/wagonnet_rouille.tscn")]
const RAILS := [preload("res://assets/mines/decor/rail_droit.glb"), preload("res://assets/mines/decor/rail_abime.glb")]
const RAIL_M := 6.67
const DESSUS_DU_RAIL_M := 0.15
## Ce qui traîne au bord des tunnels : quoi, et où autour du premier. Solide, comme avant les caisses.
const RESERVE := [
	[preload("res://scenes/mines/decor/tonneau.tscn"), Vector3(-0.45, 0.0, -0.4)],
	[preload("res://scenes/mines/decor/tonneau.tscn"), Vector3(0.5, 0.0, -0.3)],
	[preload("res://scenes/mines/decor/jarre_ronde.tscn"), Vector3(-0.5, 0.0, 0.55)],
	[preload("res://scenes/mines/decor/jarre_haute.tscn"), Vector3(0.35, 0.0, 0.6)],
]
## Ce qu'on traverse : quoi, où, vers où.
const DEBRIS := [
	[preload("res://assets/mines/decor/seau.glb"), Vector3(58.6, 0.0, -34.4), 0.4],
	[preload("res://assets/mines/decor/gravats_de_bois.glb"), Vector3(70.4, 0.0, -26.6), 1.2],
	[preload("res://assets/mines/decor/gravats.glb"), Vector3(73.6, 0.0, -41.0), 2.3],
	[preload("res://assets/mines/decor/gravats.glb"), Vector3(90.0, 0.0, -48.6), 0.3],
	[preload("res://assets/mines/decor/tas_d_os.glb"), Vector3(64.0, 0.0, -38.0), 0.8],
	[preload("res://assets/mines/decor/tas_d_os.glb"), Vector3(79.0, 0.0, -58.0), -1.4],
	[preload("res://assets/mines/decor/tas_d_os.glb"), Vector3(6.6, 0.0, -112.0), -0.7],
	[preload("res://assets/mines/decor/gravats.glb"), Vector3(-6.8, 0.0, -115.0), 1.9],
	[preload("res://assets/mines/decor/tas_d_os.glb"), Vector3(-65.6, 1.9, -31.4), 0.6],
]
## Laissés contre les wagonnets par ceux qui les poussaient.
const OUTILS := [preload("res://assets/mines/decor/pioche.glb"), preload("res://assets/mines/decor/pelle.glb")]
const OUTIL_M := 1.0       # du milieu d'un wagonnet au pied de l'outil
const CRISTAL := preload("res://assets/quaternius/cristal/cristal.glb")
const NOM := "Galeries"
## Le vide sous le pont, en x et z : les mêmes bords que VIDE dans outils/mines/relief.py.
const LIEU_VIDE := Rect2(-46.0, -104.0, 92.0, 28.0)
const CHEMIN_DU_PONT := 9.8  # entre ses murets
const PARAPET := Vector2(5.96, 2.48)  # au milieu du pont, x et hauteur du dessus d'un muret
const OUEST_Z := -24.0
const PALIER_M := 1.9      # la première volée. La carte des chemins l'arrondit à 2,5, où naissent les ennemis : au-dessus de 3 m, ils passeraient pour montés sur la roche
const HAUT_M := 10.4       # la deuxième, plus loin que tous les départs
const LARGE := 24.0        # plus large que la galerie : les marches entrent dans la roche
const LIBRE := 6.88        # du milieu d'un tunnel à ses poteaux
const EST := [Vector2(50, -24), Vector2(82, -38), Vector2(116, -52), Vector2(150, -44)]


static func batir(lieu: Node3D, macon: Macon) -> void:
	_le_grand_escalier(lieu, macon)
	_le_pont(lieu, macon)
	_les_tunnels(lieu, macon)


static func _le_grand_escalier(lieu: Node3D, macon: Macon) -> void:
	var taille: Material = lieu.matieres["taille"]
	var ouest := Vector3(-1, 0, 0)
	macon.escalier(taille, Vector3(-56, 0, OUEST_Z), ouest, 10.0, PALIER_M, LARGE, 10)
	macon.pave(taille, Vector3(-81, 0, OUEST_Z), Vector3(30, PALIER_M, LARGE))
	macon.escalier(taille, Vector3(-96, PALIER_M, OUEST_Z), ouest, 24.0, HAUT_M - PALIER_M, LARGE, 42)
	macon.pave(taille, Vector3(-142, 0, -34), Vector3(44, HAUT_M, 48))
	for cote: float in [-1.0, 1.0]:
		var z := OUEST_Z + cote * 8.4
		for x: float in [-55.0, -67.0, -80.0, -95.0]:
			var sol := 0.0 if x > -60.0 else PALIER_M
			macon.pave(taille, Vector3(x, 0.0, z), Vector3(1.8, sol + 12.0, 1.8))
			if x != -80.0:
				lieu.torche(Vector3(x + 0.9, sol + 3.6, z), Vector3(1, 0, 0))


static func _le_pont(lieu: Node3D, macon: Macon) -> void:
	var taille: Material = lieu.matieres["taille"]
	var nord := LIEU_VIDE.position.y
	var sud := LIEU_VIDE.end.y
	macon.modele(PONT, Vector3(0.0, 0.0, (nord + sud) / 2.0))
	for cote: float in [-1.0, 1.0]:
		lieu.brasero(BRASERO, Vector3(cote * PARAPET.x, PARAPET.y, (nord + sud) / 2.0))
		for z: float in [sud + 1.0, nord - 1.0]:
			macon.pave(taille, Vector3(cote * 8.4, 0.0, z), Vector3(2.8, 2.4, 2.0))
			lieu.brasero(VASQUE, Vector3(cote * 8.0, 2.4, z))
	# Le fond se perd dans le noir : trois voiles, qu'on traverse en tombant.
	var noir := StandardMaterial3D.new()
	noir.albedo_color = Color(0.0, 0.0, 0.004, 0.6)
	noir.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	noir.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for y: float in [-9.0, -15.0, -21.0]:
		var voile := MeshInstance3D.new()
		voile.mesh = PlaneMesh.new()
		voile.mesh.size = LIEU_VIDE.size + Vector2.ONE * 6.0
		voile.material_override = noir
		voile.position = Vector3(LIEU_VIDE.get_center().x, y, LIEU_VIDE.get_center().y)
		macon.add_child(voile)


static func _les_tunnels(lieu: Node3D, macon: Macon) -> void:
	var bois: Material = lieu.matieres["bois"]
	var parcouru := 4.0
	for i in EST.size() - 1:
		var de: Vector2 = EST[i]
		var vers: Vector2 = (EST[i + 1] - de).normalized()
		var long: float = de.distance_to(EST[i + 1])
		while parcouru < long:
			var ou := de + vers * parcouru
			macon.modele(CADRE, Vector3(ou.x, 0.0, ou.y), PI / 2.0 - vers.angle())
			if parcouru + 65.0 * i < 75.0:
				_une_lanterne(lieu, ou, vers)
			parcouru += 9.0
		parcouru -= long
		_les_rails(macon, de, EST[i + 1])
	for z: float in [-53.4, -60.6]:
		macon.pave(bois, Vector3(52.5, 0.0, z), Vector3(0.6, 5.4, 0.6))
	macon.bloc(bois, Vector3(52.5, 5.6, -57.0), Vector3(0.7, 0.7, 8.6), false)
	_un_wagonnet(macon, 0, 9.5, -5.4)
	_un_wagonnet(macon, 1, 20.0, 5.6)
	for ou: Vector3 in [Vector3(57.0, 0.0, -34.0), Vector3(76.5, 0.0, -28.4)]:
		for objet: Array in RESERVE:
			macon.modele(objet[0], ou + objet[1], ou.x)
	for objet: Array in DEBRIS:
		macon.modele(objet[0], objet[1], objet[2])
	for ou: Vector3 in [Vector3(72.0, 0.0, -42.0), Vector3(66.0, 0.0, -23.0), Vector3(92.0, 0.0, -50.5), Vector3(76.0, 0.0, -60.0)]:
		_des_cristaux(macon, ou)


# Au poteau du nord, vers le milieu du tunnel.
static func _une_lanterne(lieu: Node3D, ou: Vector2, vers: Vector2) -> void:
	var poteau := ou + vers.orthogonal() * LIBRE
	lieu.torche(Vector3(poteau.x, 3.2, poteau.y), Vector3(-vers.orthogonal().x, 0.0, -vers.orthogonal().y))


static func _les_rails(macon: Macon, de: Vector2, a: Vector2) -> void:
	var combien := ceili(de.distance_to(a) / RAIL_M)
	for i in combien:
		var ou := de.lerp(a, float(i) / combien)
		macon.modele(RAILS[int(i % 4 == 2)], Vector3(ou.x, 0.0, ou.y), PI / 2.0 - (a - de).angle())


# Garé sur son bout de voie, le long du tunnel [param lequel] : à [param loin] mètres de son
# début, à [param cote] mètres de son milieu, hors du chemin de la foule.
static func _un_wagonnet(macon: Macon, lequel: int, loin: float, cote: float) -> void:
	var vers: Vector2 = (EST[lequel + 1] - EST[lequel]).normalized()
	var cap := PI / 2.0 - vers.angle()
	var ou: Vector2 = EST[lequel] + vers * loin + vers.orthogonal() * cote
	var bout := ou - vers * RAIL_M / 2.0
	macon.modele(RAILS[lequel], Vector3(bout.x, 0.0, bout.y), cap)
	macon.modele(WAGONNETS[lequel], Vector3(ou.x, DESSUS_DU_RAIL_M, ou.y), cap)
	var pied := ou - vers.orthogonal() * signf(cote) * OUTIL_M
	macon.modele(OUTILS[lequel], Vector3(pied.x, 0.0, pied.y), cap + PI / 2.0).rotation.x = signf(cote) * 0.3


static func _des_cristaux(macon: Macon, ou: Vector3) -> void:
	for i in 3:
		macon.modele(CRISTAL, ou + Vector3(cos(i * 2.1), 0.0, sin(i * 2.1)) * 0.9, i * 1.7, 1.0 + 0.45 * i)
	var lueur := OmniLight3D.new()
	lueur.position = ou + Vector3.UP * 1.6
	lueur.light_color = Color(0.4, 0.75, 1.0)
	lueur.light_energy = 1.6
	lueur.omni_range = 9.0
	lueur.distance_fade_enabled = true
	lueur.distance_fade_begin = 60.0
	macon.add_child(lueur)
