extends RefCounted
## =============================================================================
## lieu_salle.gd — La salle des colonnes et la grande porte du tombeau
## =============================================================================
## 100 mètres sur 70 : x de -50 à 50, z de -70 à 0. L'allée du milieu (x de -14 à 14) reste
## libre pour le démon. Deux tribunes de part et d'autre de la porte : on y monte par le
## côté, et on saute de là dans la foule qui frappe la herse.

const Macon := preload("res://scripts/mines/lieu_macon.gd")
const PILIER := preload("res://scenes/mines/decor/pilier_bleu_haut.tscn")
const COLONNE := preload("res://scenes/mines/decor/colonne_antique_haute.tscn")
const GARDIEN := preload("res://scenes/mines/decor/gardien.tscn")
const PORTE := preload("res://assets/mines/decor/porte_naine.glb")
const ARCHE := preload("res://scenes/mines/decor/arche_de_galerie.tscn")
const ARCHE_SEULE := preload("res://assets/mines/decor/arche_de_galerie.glb")
const ARCHE_DE_BOYAU := preload("res://scenes/mines/decor/arche_de_boyau.tscn")
const VASQUE := preload("res://scenes/mines/decor/vasque.tscn")
const PIERRE_A_RUNES := preload("res://scenes/mines/decor/pierre_dressee.tscn")
const ROCHERS := preload("res://assets/mines/decor/rochers.glb")
const ROCHERS_HAUTS := preload("res://assets/mines/decor/rochers_hauts.glb")
const GRAVATS := preload("res://assets/mines/decor/gravats.glb")
const OSSEMENTS := preload("res://assets/mines/decor/tas_d_os.glb")
const NOM := "Salle"
const HAUT := 26.0
const BORD := Vector2(49.4, -69.4)  # la face des murs, à l'est (et à l'ouest) et au nord
const COLONNES_X := [-36.0, -16.0, 16.0, 36.0]  # l'allée du démon, entre les deux du milieu : piliers bleu et or
const COLONNES_Z := [-14.0, -34.0, -54.0]
const PILIER_FACE_M := 1.37        # du milieu à la face, à hauteur de torche
const COLONNE_FACE_M := 1.0
const BOUCHE_M := 10.0             # la hauteur d'une bouche de galerie
## Celle du nord : le démon y passe, les ailes à 14,1 m. Son arche est posée sur deux piles.
const BOUCHE_NORD_M := 17.0
const PILE_M := 7.0
const ARCHE_PIED_M := 9.55         # du milieu d'une arche au milieu d'un pied
## Les ouvertures des murs, en z à l'est et à l'ouest, en x au nord.
const GALERIE := Vector2(-32.0, -16.0)
const BOYAU := Vector2(-61.5, -52.5)
const TRIBUNE_M := 3.5             # sa hauteur
const TRIBUNE_X := Vector2(15.0, 27.0)
const TRIBUNE_Z := Vector2(-8.0, -1.5)
const ESCALIER_LONG := 9.0
const STATUE := Vector2(9.6, -2.1)  # de part et d'autre de la porte, le dos dans le mur


static func batir(lieu: Node3D, macon: Macon) -> void:
	var taille: Material = lieu.matieres["taille"]
	_les_murs(lieu, macon)
	_la_porte(lieu, macon)
	for x: float in COLONNES_X:
		for z: float in COLONNES_Z:
			var allee := absf(x) < 20.0
			macon.modele(PILIER if allee else COLONNE, Vector3(x, 0.0, z))
			lieu.torche(Vector3(x - signf(x) * (PILIER_FACE_M if allee else COLONNE_FACE_M), 3.6, z), Vector3(-signf(x), 0, 0))
	# Là-haut, ce qui portait la voûte. Rien n'y bloque : c'est au-dessus des routes.
	for z: float in COLONNES_Z:
		macon.mur(taille, Vector2(-50, z), Vector2(50, z), 2.2, 2.5, HAUT - 5.0, false)
	for x: float in COLONNES_X:
		macon.mur(taille, Vector2(x, -70), Vector2(x, 0), 2.2, 2.5, HAUT - 5.0, false)
	for cote: float in [-1.0, 1.0]:
		_une_tribune(macon, taille, cote)
		# L'éboulis d'un coin : un seul bloc qui arrête, des rochers par-dessus.
		var coin := Transform3D(Basis(Vector3.UP, cote * -0.35), Vector3(cote * 45.5, 0.0, -67.5))
		macon.bloquer(coin.translated_local(Vector3.UP * 0.8), Vector3(8.0, 1.6, 2.6))
		for i in 4:
			macon.modele([ROCHERS_HAUTS, ROCHERS][i % 2], coin * Vector3(i * 2.1 - 3.1, 0.0, -0.1), i * 1.9 + cote, [1.6, 1.9][i % 2])
		macon.modele(GRAVATS, coin * Vector3(1.6, 0.0, 2.0), cote * 0.7, 1.5)
		macon.modele(OSSEMENTS, Vector3(cote * 45.6, 0.0, -64.4), cote * -0.5)
		macon.modele(GARDIEN, Vector3(cote * STATUE.x, 0.0, STATUE.y), PI)
		lieu.brasero(VASQUE, Vector3(cote * 13.3, 0.0, -2.4))
		macon.modele(PIERRE_A_RUNES, Vector3(cote * 14.6, 0.0, -67.8), 0.0)
		macon.modele(PIERRE_A_RUNES, Vector3(cote * 47.8, 0.0, -38.5), -cote * PI / 2.0)


static func _les_murs(lieu: Node3D, macon: Macon) -> void:
	var mur: Material = lieu.matieres["mur"]
	var taille: Material = lieu.matieres["taille"]
	for cote: float in [-1.0, 1.0]:
		var x := cote * (BORD.x + 1.2)
		var pans: Array[Vector2] = [Vector2(-70, GALERIE.x), Vector2(GALERIE.y, 0)]
		if cote > 0.0:
			pans = [Vector2(-70, BOYAU.x), Vector2(BOYAU.y, GALERIE.x), Vector2(GALERIE.y, 0)]
			macon.mur(mur, Vector2(x, BOYAU.x), Vector2(x, BOYAU.y), 2.4, HAUT - 6.0, 6.0, false)
			macon.modele(ARCHE_DE_BOYAU, Vector3(BORD.x, 0.0, (BOYAU.x + BOYAU.y) / 2.0), PI / 2.0)
		for pan in pans:
			macon.mur(mur, Vector2(x, pan.x), Vector2(x, pan.y), 2.4, HAUT)
		macon.mur(mur, Vector2(x, GALERIE.x), Vector2(x, GALERIE.y), 2.4, HAUT - BOUCHE_M, BOUCHE_M, false)
		macon.mur(taille, Vector2(cote * BORD.x, -70), Vector2(cote * BORD.x, 0), 0.6, 1.2, BOUCHE_M, false)
		macon.mur(mur, Vector2(cote * 8.0, BORD.y - 1.2), Vector2(cote * 52.0, BORD.y - 1.2), 2.4, HAUT)
		macon.mur(taille, Vector2(cote * 11.0, BORD.y), Vector2(cote * 50.0, BORD.y), 0.6, 1.2, BOUCHE_M, false)
		macon.modele(ARCHE, Vector3(cote * BORD.x, 0.0, (GALERIE.x + GALERIE.y) / 2.0), PI / 2.0)
		for z: float in [GALERIE.x - 1.0, GALERIE.y + 1.0]:
			lieu.torche(Vector3(cote * (BORD.x - 1.05), 4.0, z), Vector3(-cote, 0, 0))
		macon.pave(taille, Vector3(cote * ARCHE_PIED_M, 0.0, BORD.y), Vector3(3.2, PILE_M, 3.7))
		lieu.torche(Vector3(cote * ARCHE_PIED_M, 4.0, BORD.y + 1.85), Vector3(0, 0, 1))
		for autre: float in [20.0, 30.0]:
			macon.pave(taille, Vector3(cote * autre, 0.0, BORD.y), Vector3(2.0, HAUT, 1.2))
	macon.mur(mur, Vector2(-8, BORD.y - 1.2), Vector2(8, BORD.y - 1.2), 2.4, HAUT - BOUCHE_NORD_M, BOUCHE_NORD_M, false)
	macon.modele(ARCHE_SEULE, Vector3(0.0, PILE_M, BORD.y))


# Le mur de la porte, le même vu du tombeau et vu de la salle. L'ouverture est celle de la
# herse, dont lieu_porte.gd fait les deux battants. Ici, leur cadre de pierre, un par face.
static func _la_porte(lieu: Node3D, macon: Macon) -> void:
	var mur: Material = lieu.matieres["mur"]
	var taille: Material = lieu.matieres["taille"]
	var bord: float = lieu.PORTE.x / 2.0
	var haute: float = lieu.PORTE.y
	for cote: float in [-1.0, 1.0]:
		macon.mur(mur, Vector2(cote * bord, 0), Vector2(cote * 52.0, 0), 3.0, HAUT)
		for face: float in [-1.0, 1.0]:
			macon.bloquer(Transform3D(Basis(), Vector3(cote * (bord + 0.75), haute / 2.0, face * 1.7)), Vector3(1.5, haute, 0.8))
			macon.pave(taille, Vector3(cote * (bord + 2.6), 0.0, face * 1.8), Vector3(2.2, 12.0, 1.4))
			lieu.torche(Vector3(cote * (bord + 2.6), 3.8, face * 2.5), Vector3(0, 0, face), face < 0.0)
	macon.bloc(mur, Vector3(0.0, (HAUT + haute) / 2.0, 0.0), Vector3(lieu.PORTE.x, HAUT - haute, 3.0), false)
	for face: float in [-1.0, 1.0]:
		macon.runes(lieu.matieres["runes"], Vector3(-face * 3.2, 9.9, face * 1.55), Vector3(face * 3.2, 9.9, face * 1.55), 1.3, 3)
		macon.bloc(taille, Vector3(0.0, 12.8, face * 1.8), Vector3(lieu.PORTE.x + 9.0, 1.6, 1.6), false)
		var cadre := macon.modele(PORTE, Vector3(0.0, 0.0, face * 1.5), 0.0 if face > 0.0 else PI)
		for battant: String in ["BattantGauche", "BattantDroit"]:
			cadre.get_node(battant).free()


static func _une_tribune(macon: Macon, taille: Material, cote: float) -> void:
	var z := (TRIBUNE_Z.x + TRIBUNE_Z.y) / 2.0
	var profonde := TRIBUNE_Z.y - TRIBUNE_Z.x
	macon.pave(taille, Vector3(cote * (TRIBUNE_X.x + TRIBUNE_X.y) / 2.0, 0.0, z), Vector3(TRIBUNE_X.y - TRIBUNE_X.x, TRIBUNE_M, profonde))
	macon.escalier(taille, Vector3(cote * (TRIBUNE_X.y + ESCALIER_LONG), 0.0, z), Vector3(-cote, 0, 0), ESCALIER_LONG, TRIBUNE_M, profonde, 14)
