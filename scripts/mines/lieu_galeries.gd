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
const WAGONNET := preload("res://assets/mines/lieu/wagonnet.glb")
const CAISSES := preload("res://assets/kaykit/dungeon/Assets/gltf/crates_stacked.gltf.glb")
const CRISTAL := preload("res://assets/quaternius/cristal/cristal.glb")
const NOM := "Galeries"
## Le vide sous le pont, en x et z : les mêmes bords que VIDE dans outils/mines/relief.py.
const LIEU_VIDE := Rect2(-46.0, -104.0, 92.0, 28.0)
const PONT_LARGE := 14.0
const PARAPETS := [Vector2(-81.0, -76.0), Vector2(-89.3, -83.5), Vector2(-96.5, -90.7), Vector2(-104.0, -99.0)]
const OUEST_Z := -24.0
const PALIER_M := 1.9      # la première volée. La carte des chemins l'arrondit à 2,5, où naissent les ennemis : au-dessus de 3 m, ils passeraient pour montés sur la roche
const HAUT_M := 10.4       # la deuxième, plus loin que tous les départs
const LARGE := 24.0        # plus large que la galerie : les marches entrent dans la roche
const LIBRE := 7.2         # du milieu d'un tunnel à ses poteaux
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
	macon.bloc(taille, Vector3(0, -0.7, (nord + sud) / 2.0), Vector3(PONT_LARGE, 1.4, sud - nord))
	for z: float in [-83.0, -97.0]:
		macon.pave(taille, Vector3(0, -41.4, z), Vector3(PONT_LARGE - 3.0, 40.0, 3.0), false)
		macon.pave(taille, Vector3(0, -4.4, z), Vector3(PONT_LARGE - 1.0, 3.0, 5.5), false)
	for cote: float in [-1.0, 1.0]:
		var x := cote * (PONT_LARGE / 2.0 - 0.4)
		for morceau: Vector2 in PARAPETS:
			macon.mur(taille, Vector2(x, morceau.x), Vector2(x, morceau.y), 0.8, 1.0)
		macon.pave(taille, Vector3(x, 0.0, -90.0), Vector3(1.4, 1.7, 1.4))
		lieu.brasero(Vector3(x, 1.7, -90.0))
		for z: float in [sud + 1.0, nord - 1.0]:
			macon.pave(taille, Vector3(cote * 8.4, 0.0, z), Vector3(2.8, 2.4, 2.0))
			lieu.brasero(Vector3(cote * 8.0, 2.4, z))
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
			_un_cadre(macon, bois, de + vers * parcouru, vers, LIBRE, 6.4)
			if parcouru + 65.0 * i < 75.0:
				_une_lanterne(lieu, de + vers * parcouru, vers)
			parcouru += 9.0
		parcouru -= long
		_les_rails(macon, bois, de, EST[i + 1])
	for z: float in [-53.4, -60.6]:
		macon.pave(bois, Vector3(52.5, 0.0, z), Vector3(0.6, 5.4, 0.6))
	macon.bloc(bois, Vector3(52.5, 5.6, -57.0), Vector3(0.7, 0.7, 8.6), false)
	_un_wagonnet(macon, Vector2(62, -29.3), 0.42, 5.4)
	_un_wagonnet(macon, Vector2(96, -43.8), 0.42, -5.6)
	for ou: Vector3 in [Vector3(57.0, 0.0, -34.0), Vector3(76.5, 0.0, -28.4)]:
		macon.modele(CAISSES, ou, 0.6, 1.1)
		macon.pave(bois, ou, Vector3(1.9, 1.9, 1.9), true, 0.6)
	for ou: Vector3 in [Vector3(72.0, 0.0, -42.0), Vector3(66.0, 0.0, -23.0), Vector3(92.0, 0.0, -50.5), Vector3(76.0, 0.0, -60.0)]:
		_des_cristaux(macon, ou)


# Deux poteaux et une poutre. La poutre ne bloque pas : elle passe au-dessus de la route.
static func _un_cadre(macon: Macon, bois: Material, ou: Vector2, vers: Vector2, demi: float, haut: float) -> void:
	var cap := -vers.angle()
	for cote: float in [-1.0, 1.0]:
		var pied := ou + vers.orthogonal() * cote * demi
		macon.pave(bois, Vector3(pied.x, 0.0, pied.y), Vector3(0.7, haut, 0.7), true, cap)
	macon.bloc(bois, Vector3(ou.x, haut + 0.3, ou.y), Vector3(0.8, 0.8, demi * 2.0 + 2.4), false, cap)


# Au poteau du nord, vers le milieu du tunnel.
static func _une_lanterne(lieu: Node3D, ou: Vector2, vers: Vector2) -> void:
	var poteau := ou + vers.orthogonal() * (LIBRE - 0.35)
	lieu.torche(Vector3(poteau.x, 3.2, poteau.y), Vector3(-vers.orthogonal().x, 0.0, -vers.orthogonal().y))


static func _les_rails(macon: Macon, bois: Material, de: Vector2, a: Vector2) -> void:
	var vers := (a - de).normalized()
	for cote: float in [-0.8, 0.8]:
		macon.mur(bois, de + vers.orthogonal() * cote, a + vers.orthogonal() * cote, 0.14, 0.1, 0.04, false)
	for i in int(de.distance_to(a) / 1.4):
		var ou := de + vers * i * 1.4
		macon.bloc(bois, Vector3(ou.x, 0.02, ou.y), Vector3(0.3, 0.06, 2.4), false, -vers.angle())


static func _un_wagonnet(macon: Macon, sur: Vector2, cap: float, cote: float) -> void:
	var ou := Vector3(sur.x, 0.0, sur.y) + Basis(Vector3.UP, -cap) * Vector3(0, 0, cote)
	macon.modele(WAGONNET, ou, -cap + 0.25, 1.4)
	macon.bloquer(Transform3D(Basis(Vector3.UP, -cap + 0.25), ou + Vector3.UP * 0.8), Vector3(2.7, 1.6, 2.4))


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
