extends RefCounted
## =============================================================================
## lieu_salle.gd — La salle des colonnes et la grande porte du tombeau
## =============================================================================
## 100 mètres sur 70 : x de -50 à 50, z de -70 à 0. L'allée du milieu (x de -14 à 14) reste
## libre pour le démon. Deux tribunes de part et d'autre de la porte : on y monte par le
## côté, et on saute de là dans la foule qui frappe la herse.

const Macon := preload("res://scripts/mines/lieu_macon.gd")
const GRAVATS := preload("res://assets/kaykit/dungeon/Assets/gltf/rubble_large.gltf.glb")
const NOM := "Salle"
const HAUT := 26.0
const BORD := Vector2(49.4, -69.4)  # la face des murs, à l'est (et à l'ouest) et au nord
const COLONNES_X := [-36.0, -16.0, 16.0, 36.0]
const COLONNES_Z := [-14.0, -34.0, -54.0]
const COLONNE_M := 3.0
const BOUCHE_M := 10.0             # la hauteur d'une bouche de galerie
## Les ouvertures des murs, en z à l'est et à l'ouest, en x au nord.
const GALERIE := Vector2(-32.0, -16.0)
const BOYAU := Vector2(-61.5, -52.5)
const TRIBUNE_M := 3.5             # sa hauteur
const TRIBUNE_X := Vector2(15.0, 27.0)
const TRIBUNE_Z := Vector2(-8.0, -1.5)
const ESCALIER_LONG := 9.0
const STATUE_X := 9.6              # de part et d'autre de la porte


static func batir(lieu: Node3D, macon: Macon) -> void:
	var taille: Material = lieu.matieres["taille"]
	_les_murs(lieu, macon)
	_la_porte(lieu, macon)
	for x: float in COLONNES_X:
		for z: float in COLONNES_Z:
			_une_colonne(macon, taille, Vector3(x, 0.0, z))
			lieu.torche(Vector3(x - signf(x) * COLONNE_M / 2.0, 3.6, z), Vector3(-signf(x), 0, 0))
	# Là-haut, ce qui portait la voûte. Rien n'y bloque : c'est au-dessus des routes.
	for z: float in COLONNES_Z:
		macon.mur(taille, Vector2(-50, z), Vector2(50, z), 2.2, 2.5, HAUT - 5.0, false)
	for x: float in COLONNES_X:
		macon.mur(taille, Vector2(x, -70), Vector2(x, 0), 2.2, 2.5, HAUT - 5.0, false)
	for cote: float in [-1.0, 1.0]:
		_une_tribune(macon, taille, cote)
		macon.modele(GRAVATS, Vector3(cote * 45.0, 0.0, -67.0), cote * -0.35, 1.2)
		macon.pave(taille, Vector3(cote * 45.5, 0.0, -67.5), Vector3(8.0, 1.6, 2.6), true, cote * -0.35)


static func _les_murs(lieu: Node3D, macon: Macon) -> void:
	var mur: Material = lieu.matieres["mur"]
	var taille: Material = lieu.matieres["taille"]
	for cote: float in [-1.0, 1.0]:
		var x := cote * (BORD.x + 1.2)
		var pans: Array[Vector2] = [Vector2(-70, GALERIE.x), Vector2(GALERIE.y, 0)]
		if cote > 0.0:
			pans = [Vector2(-70, BOYAU.x), Vector2(BOYAU.y, GALERIE.x), Vector2(GALERIE.y, 0)]
			macon.mur(mur, Vector2(x, BOYAU.x), Vector2(x, BOYAU.y), 2.4, HAUT - 6.0, 6.0, false)
		for pan in pans:
			macon.mur(mur, Vector2(x, pan.x), Vector2(x, pan.y), 2.4, HAUT)
		macon.mur(mur, Vector2(x, GALERIE.x), Vector2(x, GALERIE.y), 2.4, HAUT - BOUCHE_M, BOUCHE_M, false)
		macon.mur(taille, Vector2(cote * BORD.x, -70), Vector2(cote * BORD.x, 0), 0.6, 1.2, BOUCHE_M, false)
		macon.mur(mur, Vector2(cote * 8.0, BORD.y - 1.2), Vector2(cote * 52.0, BORD.y - 1.2), 2.4, HAUT)
		for z: float in [GALERIE.x - 1.0, GALERIE.y + 1.0]:
			macon.pave(taille, Vector3(cote * BORD.x, 0.0, z), Vector3(2.0, BOUCHE_M + 1.2, 2.0))
			lieu.torche(Vector3(cote * (BORD.x - 1.0), 4.0, z), Vector3(-cote, 0, 0))
		macon.pave(taille, Vector3(cote * 9.0, 0.0, BORD.y), Vector3(2.0, BOUCHE_M + 1.2, 2.0))
		lieu.torche(Vector3(cote * 9.0, 4.0, BORD.y + 1.0), Vector3(0, 0, 1))
		for autre: float in [20.0, 30.0]:
			macon.pave(taille, Vector3(cote * autre, 0.0, BORD.y), Vector3(2.0, HAUT, 1.2))
	macon.mur(mur, Vector2(-8, BORD.y - 1.2), Vector2(8, BORD.y - 1.2), 2.4, HAUT - BOUCHE_M, BOUCHE_M, false)
	macon.mur(taille, Vector2(-50, BORD.y), Vector2(50, BORD.y), 0.6, 1.2, BOUCHE_M, false)


# Le mur de la porte, le même vu du tombeau et vu de la salle. L'ouverture est celle de la herse.
static func _la_porte(lieu: Node3D, macon: Macon) -> void:
	var mur: Material = lieu.matieres["mur"]
	var taille: Material = lieu.matieres["taille"]
	var bord: float = lieu.PORTE.x / 2.0
	var haute: float = lieu.PORTE.y
	for cote: float in [-1.0, 1.0]:
		macon.mur(mur, Vector2(cote * bord, 0), Vector2(cote * 52.0, 0), 3.0, HAUT)
		# Un cadre de plus en plus large : elle se voit du fond de la salle.
		for face: float in [-1.0, 1.0]:
			macon.pave(taille, Vector3(cote * (bord + 0.75), 0.0, face * 1.7), Vector3(1.5, haute + 0.6, 0.8))
			macon.pave(taille, Vector3(cote * (bord + 2.6), 0.0, face * 1.8), Vector3(2.2, 12.0, 1.4))
			lieu.torche(Vector3(cote * (bord + 2.6), 3.8, face * 2.5), Vector3(0, 0, face), face < 0.0)
	macon.bloc(mur, Vector3(0.0, (HAUT + haute) / 2.0, 0.0), Vector3(lieu.PORTE.x, HAUT - haute, 3.0), false)
	macon.runes(lieu.matieres["runes"], Vector3(3.2, 8.2, -1.55), Vector3(-3.2, 8.2, -1.55), 1.3, 3)
	macon.runes(lieu.matieres["runes"], Vector3(-2.8, haute + 0.9, 2.12), Vector3(2.8, haute + 0.9, 2.12), 0.6, 4)
	for cote: float in [-1.0, 1.0]:
		_un_gardien(macon, lieu.matieres["pale"], taille, Vector3(cote * STATUE_X, 0.0, -2.75))
	for face: float in [-1.0, 1.0]:
		macon.bloc(taille, Vector3(0.0, haute + 1.2, face * 1.7), Vector3(lieu.PORTE.x + 3.0, 1.2, 0.8), false)
		macon.bloc(taille, Vector3(0.0, 12.8, face * 1.8), Vector3(lieu.PORTE.x + 9.0, 1.6, 1.6), false)


# Un nain de pierre de neuf mètres, les deux mains sur son marteau. Il regarde la salle, au
# nord. Deux pierres : la plus sombre pour la barbe, le casque et le marteau.
static func _un_gardien(macon: Macon, pale: Material, sombre: Material, pied: Vector3) -> void:
	macon.pave(sombre, pied, Vector3(3.6, 1.3, 2.5))
	macon.bloquer(Transform3D(Basis(), pied + Vector3.UP * 4.6), Vector3(3.0, 9.2, 2.2))
	pied.z += 0.4  # son dos entre dans le mur : l'allée du démon reste libre
	macon.fut(pale, pied + Vector3(0, 1.9, 0.2), 1.3, 3.0, 12, 1.2)
	macon.fut(pale, pied + Vector3(0, 4.7, 0.2), 1.35, 1.1, 12, 0.9)
	macon.pave(sombre, pied + Vector3(0, 3.0, 0.2), Vector3(2.75, 0.4, 2.75), false)
	for cote: float in [-1.0, 1.0]:
		macon.pave(sombre, pied + Vector3(cote * 0.7, 1.3, -0.4), Vector3(1.1, 0.9, 1.9), false)
		macon.fut(sombre, pied + Vector3(cote * 1.45, 4.75, 0.1), 0.8, 0.9, 8, 0.5)
		macon.fut(pale, pied + Vector3(cote * 1.5, 3.5, 0.0), 0.45, 1.5, 8)
		macon.pave(pale, pied + Vector3(cote * 0.95, 3.35, -0.85), Vector3(0.7, 0.7, 1.5), false, cote * 0.75)
	macon.pave(pale, pied + Vector3(0, 5.6, 0.0), Vector3(1.4, 1.2, 1.4), false)
	macon.fut(sombre, pied + Vector3(0, 3.6, -0.75), 0.25, 2.3, 6, 0.85)
	macon.pave(pale, pied + Vector3(0, 6.0, -0.85), Vector3(0.36, 0.45, 0.4), false)
	macon.fut(sombre, pied + Vector3(0, 6.6, 0.0), 1.2, 0.35, 12)
	macon.fut(sombre, pied + Vector3(0, 6.95, 0.0), 1.0, 1.3, 12, 0.2)
	macon.fut(sombre, pied + Vector3(0, 1.3, -1.55), 0.17, 2.9, 8)
	macon.pave(sombre, pied + Vector3(0, 1.3, -1.55), Vector3(1.9, 1.0, 0.9), false)


static func _une_colonne(macon: Macon, taille: Material, pied: Vector3) -> void:
	macon.fut(taille, pied, COLONNE_M / 2.0 * 1.08, HAUT)
	macon.bloquer(Transform3D(Basis(), pied + Vector3.UP * HAUT / 2.0), Vector3(COLONNE_M - 0.2, HAUT, COLONNE_M - 0.2))
	macon.pave(taille, pied, Vector3(COLONNE_M + 0.6, 1.1, COLONNE_M + 0.6))
	macon.fut(taille, pied + Vector3.UP * 1.1, COLONNE_M / 2.0 + 0.45, 0.5, 8, COLONNE_M / 2.0)
	macon.fut(taille, pied + Vector3.UP * (HAUT - 9.0), COLONNE_M / 2.0, 3.0, 8, COLONNE_M)
	macon.pave(taille, pied + Vector3.UP * (HAUT - 6.0), Vector3(COLONNE_M * 2.0, 1.0, COLONNE_M * 2.0), false)


static func _une_tribune(macon: Macon, taille: Material, cote: float) -> void:
	var z := (TRIBUNE_Z.x + TRIBUNE_Z.y) / 2.0
	var profonde := TRIBUNE_Z.y - TRIBUNE_Z.x
	macon.pave(taille, Vector3(cote * (TRIBUNE_X.x + TRIBUNE_X.y) / 2.0, 0.0, z), Vector3(TRIBUNE_X.y - TRIBUNE_X.x, TRIBUNE_M, profonde))
	macon.escalier(taille, Vector3(cote * (TRIBUNE_X.y + ESCALIER_LONG), 0.0, z), Vector3(-cote, 0, 0), ESCALIER_LONG, TRIBUNE_M, profonde, 14)
