extends Node3D
## =============================================================================
## nef.gd — La salle de l'église : plancher, murs, charpente, poteaux, bancs
## =============================================================================
## Bâtie d'après « nef » de data/lieux_vivants/eglise_noire.json, dans le repère du lieu :
## la porte est sur le mur du devant (+Z), la lampe au bout de droite (+X). Tout le bois
## est réuni en un seul dessin, le plancher à part : ce qui passe entre la caméra et le héros
## s'efface (fondu_arbres.gd), le sol jamais. Les poteaux en un autre, pour leurs ombres.
## Les poteaux sont dans le calque des arbres : la caméra les traverse, le regard non.

const Calques := preload("res://scripts/calques.gd")
const BOIS := preload("res://assets/chateau_nord/bois_sans_uv.tres")
const EPAIS := 0.3  # m : murs et plancher
const ARRONDI_M := 0.15  # m : le rayon des coins du passage, côté salle

var _reuni := SurfaceTool.new()
var _plancher := SurfaceTool.new()
var _corps := StaticBody3D.new()
var _poteaux := StaticBody3D.new()


func batir(f: Dictionary) -> void:
	name = "Nef"
	var long: float = f["longueur_m"]
	var large: float = f["largeur_m"]
	var haut: float = f["mur_m"]
	_corps.name = "Murs"
	_poteaux.name = "Poteaux"
	_poteaux.collision_layer = Calques.ARBRES
	add_child(_corps)
	add_child(_poteaux)
	_boite(Vector3(0.0, -EPAIS / 2.0, 0.0), Vector3(long + EPAIS * 2.0, EPAIS, large + EPAIS * 2.0), Basis.IDENTITY, true, _plancher)
	_boite(Vector3(0.0, haut / 2.0, -large / 2.0 - EPAIS / 2.0), Vector3(long + EPAIS * 2.0, haut, EPAIS))
	for bout: float in [-1.0, 1.0]:
		_boite(Vector3(bout * (long / 2.0 + EPAIS / 2.0), haut / 2.0, 0.0), Vector3(EPAIS, haut, large))
	_mur_de_la_porte(f, long, large, haut)
	_charpente(f, long, large, haut)
	_porche(f, large)
	for banc: Array in f["bancs"]:
		_banc(Vector3(banc[0], 0.0, banc[1]), deg_to_rad(banc[2]), f["banc_m"])
	_poser(_reuni, "Bois", false)
	_poser(_plancher, "Plancher", false)
	_piliers(f, haut)


# Deux pans de part et d'autre du passage, un linteau au-dessus. Le passage qu'on touche
# (« choc_largeur_m ») est plus large que celui qu'on voit : rien n'y accroche l'épaule.
func _mur_de_la_porte(f: Dictionary, long: float, large: float, haut: float) -> void:
	var x: float = f["porte"]["x"]
	var h: float = f["porte"]["hauteur_m"]
	var z := large / 2.0 + EPAIS / 2.0
	var gauche := -long / 2.0 - EPAIS
	var droite := long / 2.0 + EPAIS
	var vue: float = f["porte"]["largeur_m"]
	var largeurs := [vue] if is_equal_approx(vue, largeur_du_passage(f)) else [vue, largeur_du_passage(f)]
	for i in largeurs.size():
		var l: float = largeurs[i]
		var vu := i == 0
		var touche := i == largeurs.size() - 1
		if vu:
			_boite(Vector3((gauche + x - l / 2.0) / 2.0, haut / 2.0, z), Vector3(x - l / 2.0 - gauche, haut, EPAIS), Basis.IDENTITY, touche and not vu)
			_boite(Vector3((droite + x + l / 2.0) / 2.0, haut / 2.0, z), Vector3(droite - x - l / 2.0, haut, EPAIS), Basis.IDENTITY, touche and not vu)
		if touche:
			_pans_arrondis(x, l, large / 2.0, gauche, droite, haut)
		_boite(Vector3(x, (haut + h) / 2.0, z), Vector3(l, haut - h, EPAIS), Basis.IDENTITY, touche, null, vu)


# Les deux pans qu'on touche, leurs coins côté salle arrondis : arrivé droit sur un coin vif,
# le héros s'y arrêtait net au lieu de glisser.
func _pans_arrondis(x: float, l: float, dedans: float, gauche: float, droite: float, haut: float) -> void:
	var r := ARRONDI_M
	for cote: float in [-1.0, 1.0]:
		var bord := x + cote * l / 2.0                 # le bord du passage
		var bout := gauche if cote < 0.0 else droite   # le bout du mur
		var plein_de := bord + cote * r
		_boite(Vector3((plein_de + bout) / 2.0, haut / 2.0, dedans + EPAIS / 2.0), Vector3(absf(bout - plein_de), haut, EPAIS), Basis.IDENTITY, true, null, false)
		_boite(Vector3(bord + cote * r / 2.0, haut / 2.0, dedans + (r + EPAIS) / 2.0), Vector3(r, haut, EPAIS - r), Basis.IDENTITY, true, null, false)
		var forme := CollisionShape3D.new()
		var cylindre := CylinderShape3D.new()
		cylindre.radius = r
		cylindre.height = haut
		forme.shape = cylindre
		forme.position = Vector3(plein_de, haut / 2.0, dedans + r)
		_corps.add_child(forme)


## La largeur du passage qu'on touche, porte et porche.
static func largeur_du_passage(f: Dictionary) -> float:
	return maxf(float(f["porte"].get("choc_largeur_m", 0.0)), float(f["porte"]["largeur_m"]))


# Le toit monte vers le milieu ; une ferme tous les trois mètres.
func _charpente(f: Dictionary, long: float, large: float, haut: float) -> void:
	var monte: float = f["faite_m"] - haut
	var pente := atan2(monte, large / 2.0)
	var pan := Vector2(monte, large / 2.0).length() + 0.4
	for cote: float in [-1.0, 1.0]:
		var tour := Basis(Vector3.RIGHT, cote * pente)
		_boite(Vector3(0.0, haut + monte / 2.0, cote * large / 4.0), Vector3(long + EPAIS * 2.0, 0.2, pan), tour)
		var x := -long / 2.0 + 1.5
		while x < long / 2.0:
			_boite(Vector3(x, haut + monte / 2.0 - 0.22, cote * large / 4.0), Vector3(0.22, 0.26, pan), tour, false)
			x += 3.0
	for bout: float in [-1.0, 1.0]:
		_pignon(bout * (long / 2.0 + EPAIS / 2.0), large, haut, monte)
	var ici := -long / 2.0 + 1.5
	while ici < long / 2.0:
		_boite(Vector3(ici, haut, 0.0), Vector3(0.24, 0.3, large), Basis.IDENTITY, false)
		ici += 3.0


# Le triangle entre le mur et le toit, en planches de plus en plus courtes.
func _pignon(x: float, large: float, haut: float, monte: float) -> void:
	for i in 6:
		var part := (i + 0.5) / 6.0
		_boite(Vector3(x, haut + monte * part, 0.0), Vector3(EPAIS, monte / 6.0, large * (1.0 - i / 6.0)), Basis.IDENTITY, false)


# Le sas entre la porte du dehors et la salle.
func _porche(f: Dictionary, large: float) -> void:
	var x: float = f["porte"]["x"]
	var l: float = f["porte"]["largeur_m"]
	var h: float = f["porte"]["hauteur_m"]
	var profond: float = f["porte"]["porche_m"]
	if profond <= 0.0:
		return
	var z := large / 2.0 + EPAIS + profond / 2.0
	var lc := largeur_du_passage(f)
	# Le plancher qu'on touche part de la salle : une seule planche jusqu'au bout du porche.
	_boite(Vector3(x, -EPAIS / 2.0, z), Vector3(l + EPAIS * 2.0, EPAIS, profond), Basis.IDENTITY, false, _plancher)
	_boite(Vector3(x, -EPAIS / 2.0, (large / 2.0 - 1.0 + large / 2.0 + EPAIS + profond) / 2.0),
		Vector3(lc + EPAIS * 2.0, EPAIS, EPAIS + profond + 1.0), Basis.IDENTITY, true, null, false)
	_boite(Vector3(x, h + 0.1, z), Vector3(lc + EPAIS * 2.0, 0.2, profond))
	for cote: float in [-1.0, 1.0]:
		_boite(Vector3(x + cote * (l + EPAIS) / 2.0, h / 2.0, z), Vector3(EPAIS, h, profond), Basis.IDENTITY, false)
		_boite(Vector3(x + cote * (lc + EPAIS) / 2.0, h / 2.0, z), Vector3(EPAIS, h, profond), Basis.IDENTITY, true, null, false)


# Bas exprès : on saute par-dessus, et la caméra ne bute pas dessus.
func _banc(ou: Vector3, cap: float, taille: Array) -> void:
	var tour := Basis(Vector3.UP, cap)
	var l: float = taille[0]
	var h: float = taille[1]
	_boite(ou + Vector3.UP * (h - 0.04), Vector3(l, 0.08, 0.42), tour)
	for cote: float in [-1.0, 1.0]:
		_boite(ou + tour * Vector3(cote * (l / 2.0 - 0.15), (h - 0.08) / 2.0, 0.0), Vector3(0.1, h - 0.08, 0.38), tour, false)


func _piliers(f: Dictionary, haut: float) -> void:
	var outil := SurfaceTool.new()
	var rayon: float = f["poteau_rayon_m"]
	var fut := CylinderMesh.new()
	fut.top_radius = rayon * 0.88
	fut.bottom_radius = rayon
	fut.height = haut
	fut.radial_segments = 14
	fut.rings = 1
	for place: Array in f["poteaux"]:
		var ici := Vector3(place[0], haut / 2.0, place[1])
		outil.append_from(fut, 0, Transform3D(Basis.IDENTITY, ici))
		var forme := CollisionShape3D.new()
		var cylindre := CylinderShape3D.new()
		cylindre.radius = rayon
		cylindre.height = haut
		forme.shape = cylindre
		forme.position = ici
		_poteaux.add_child(forme)
	_poser(outil, "Piliers", true)


func _boite(milieu: Vector3, taille: Vector3, tour := Basis.IDENTITY, arrete := true, outil: SurfaceTool = null, montre := true) -> void:
	var place := Transform3D(tour, milieu)
	if montre:
		var boite := BoxMesh.new()
		boite.size = taille
		(outil if outil != null else _reuni).append_from(boite, 0, place)
	if not arrete:
		return
	var forme := CollisionShape3D.new()
	var bloc := BoxShape3D.new()
	bloc.size = taille
	forme.shape = bloc
	forme.transform = place
	_corps.add_child(forme)


func _poser(outil: SurfaceTool, nom: String, ombre: bool) -> void:
	var image := MeshInstance3D.new()
	image.name = nom
	image.mesh = outil.commit()
	image.material_override = BOIS
	image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if ombre else GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(image)
