extends Node3D
## =============================================================================
## mur_des_noms.gd — Le mur des héros, dans la cour : cent ans de noms, puis les tiens
## =============================================================================
## Enfant de acte1a.gd. Une dalle de pierre, gravée de haut en bas :
##   les anciens   ceux qu'a envoyés Maëlle avant le joueur, usés par la pluie ;
##   les tombés    les héros morts du joueur, et ceux que l'histoire grave (le compte de
##                 la sauvegarde, histoire_du_compte.gd) : ils survivent à la partie ;
##   le vivant     le héros en cours, une fois que Roland l'a gravé (fait:nom_grave).
## Il ne reste plus beaucoup de place : au-delà des « places » de la face, l'écriture se
## serre. Relu toutes les deux secondes : un nom de plus, il est regravé, lettre à lettre.
## Réglages : data/essai/histoire/acte1a.json, clé « mur ».

const Compte := preload("res://scripts/histoire/histoire_du_compte.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Matieres := preload("res://scripts/lieux/matieres_pierre.gd")
const Calques := preload("res://scripts/calques.gd")
const POLICE := "res://assets/polices/cinzel/Cinzel[wght].ttf"
const TAILLE_POLICE := 64
const RELIRE_S := 2.0
const HAUT_M := 60.0

var acte: Node  # acte1a.gd
var reglages: Dictionary
## Ce qui est gravé, de haut en bas : [{"nom", "genre": "ancien" | "tombe" | "vivant"}].
var noms: Array[Dictionary] = []
var lignes: Array[Label3D] = []
var _face: Node3D
var _lu := ""
var _relire := 0.0
var _gravure: Label3D
var _a_graver := ""
var _grave := 0.0


func _ready() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame  # le sol n'a sa collision qu'après une image de physique
	if not is_inside_tree():
		return
	_se_placer()
	_tailler()
	rafraichir()


func _process(delta: float) -> void:
	if _gravure != null:
		_grave += delta
		var part := clampf(_grave / float(reglages["grave_s"]), 0.0, 1.0)
		_gravure.text = _a_graver.substr(0, ceili(part * _a_graver.length()))
		if part >= 1.0:
			_gravure = null
	_relire -= delta
	if _relire > 0.0:
		return
	_relire = RELIRE_S
	if _signature() != _lu:
		rafraichir()


## Ce qui doit être gravé maintenant.
func lire_les_noms() -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	for nom: String in reglages["anciens"]:
		liste.append({"nom": nom, "genre": "ancien"})
	var sauvegarde := get_node_or_null("/root/Sauvegarde")
	if sauvegarde != null:
		for ligne: Dictionary in Compte.mur(sauvegarde.compte):
			liste.append({"nom": str(ligne["nom"]), "genre": "tombe"})
	var joueur := get_node("/root/Joueur")
	if joueur.histoire.sait("fait:nom_grave"):
		liste.append({"nom": joueur.personnage.obtenir_nom(), "genre": "vivant"})
	return liste


## Regrave la face. Un nom qui n'y était pas encore apparaît lettre à lettre.
func rafraichir() -> void:
	if _face == null:
		return
	var avant := noms.map(func(n: Dictionary) -> String: return n["genre"] + ":" + n["nom"])
	noms = lire_les_noms()
	_lu = _signature()
	for ligne in lignes:
		ligne.queue_free()
	lignes.clear()
	_gravure = null
	var places := int(reglages["colonnes"]) * int(reglages["rangees"])
	var colonnes := int(reglages["colonnes"])
	var rangees := int(reglages["rangees"])
	while colonnes * rangees < noms.size():  # plus de place : on serre
		colonnes += 1
		rangees += 1
	var largeur := float(reglages["largeur_m"]) - 2.0 * float(reglages["marge_m"])
	var hauteur := float(reglages["hauteur_m"]) - 2.0 * float(reglages["marge_m"])
	var serre := float(int(reglages["colonnes"])) / colonnes
	var nouveau := ""
	for i in noms.size():
		var nom: Dictionary = noms[i]
		var ligne := _graver(nom, i, serre)
		ligne.position = Vector3(-largeur / 2.0 + (i % colonnes + 0.5) * largeur / colonnes,
			float(reglages["hauteur_m"]) - float(reglages["marge_m"]) - (int(i / colonnes) + 0.5) * hauteur / rangees,
			float(reglages["epaisseur_m"]) / 2.0 + 0.004)
		_face.add_child(ligne)
		lignes.append(ligne)
		if not avant.is_empty() and not (nom["genre"] + ":" + nom["nom"]) in avant:
			_gravure = ligne
			_a_graver = str(nom["nom"]).to_upper()
			_grave = 0.0
			ligne.text = ""
			nouveau = nom["nom"]
	var tombes := noms.filter(func(n: Dictionary) -> bool: return n["genre"] == "tombe").size()
	var vivant := noms.filter(func(n: Dictionary) -> bool: return n["genre"] == "vivant").size()
	acte.noter("mur des noms : %d noms, %d anciens, %d tombés, %s, %d places sur %d%s" % [noms.size(),
		noms.size() - tombes - vivant, tombes, "le tien gravé" if vivant > 0 else "pas le tien",
		maxi(places - noms.size(), 0), places, ", %s gravé maintenant" % nouveau if nouveau != "" else ""])


## Les textes gravés, pour les tests.
func textes() -> PackedStringArray:
	var dits: PackedStringArray = []
	for ligne in lignes:
		dits.append(ligne.text if ligne != _gravure else _a_graver)
	return dits


func _signature() -> String:
	return "|".join(lire_les_noms().map(func(n: Dictionary) -> String: return n["genre"] + ":" + n["nom"]))


func _se_placer() -> void:
	var place: Array = reglages["place"]
	var y: Variant = PlaceDeCombat.terrain(self, Vector3(float(place[0]), HAUT_M, float(place[2])))
	global_position = Vector3(float(place[0]), (y if y != null else float(place[1])), float(place[2]))
	rotation_degrees.y = float(reglages["tour_deg"])


# La dalle, son socle et son chapeau ; la face gravée regarde vers +z.
func _tailler() -> void:
	var largeur := float(reglages["largeur_m"])
	var hauteur := float(reglages["hauteur_m"])
	var epaisseur := float(reglages["epaisseur_m"])
	var pierre := Matieres.pierre("mur").duplicate() as StandardMaterial3D
	pierre.vertex_color_use_as_albedo = false
	var corps := StaticBody3D.new()
	corps.name = "Dalle"
	corps.collision_layer = Calques.DECOR
	corps.collision_mask = 0
	add_child(corps)
	for morceau: Array in [  # taille, milieu
			[Vector3(largeur, hauteur, epaisseur), Vector3(0.0, hauteur / 2.0 - 0.15, 0.0)],
			[Vector3(largeur + 0.3, 0.35, epaisseur + 0.35), Vector3(0.0, 0.0, 0.0)],
			[Vector3(largeur + 0.16, 0.18, epaisseur + 0.14), Vector3(0.0, hauteur - 0.06, 0.0)]]:
		var maille := MeshInstance3D.new()
		var boite := BoxMesh.new()
		boite.size = morceau[0]
		maille.mesh = boite
		maille.material_override = pierre
		maille.position = morceau[1]
		corps.add_child(maille)
		var forme := CollisionShape3D.new()
		forme.shape = BoxShape3D.new()
		forme.shape.size = morceau[0]
		forme.position = morceau[1]
		corps.add_child(forme)
	_face = Node3D.new()
	_face.name = "Face"
	_face.position.y = -0.15
	add_child(_face)


func _graver(nom: Dictionary, rang: int, serre: float) -> Label3D:
	var ligne := Label3D.new()
	ligne.text = nom["nom"].to_upper()
	ligne.font = load(POLICE)
	ligne.font_size = TAILLE_POLICE
	ligne.outline_size = 0
	ligne.pixel_size = float(reglages["taille_lettre_m"]) * serre / TAILLE_POLICE * 1.4
	ligne.shaded = true
	ligne.double_sided = false
	ligne.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	ligne.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var grave := Color(str(reglages["couleur_gravure"]))
	var use := Color(str(reglages["couleur_usee"]))
	if nom["genre"] == "ancien":
		# Plus haut, plus vieux : la pluie a presque effacé les premiers.
		var age := 1.0 - float(rang) / maxf(float(reglages["anciens"].size()), 1.0)
		ligne.modulate = grave.lerp(use, 0.25 + 0.6 * age * (0.75 + 0.25 * sin(rang * 2.3)))
	else:
		ligne.modulate = grave
	ligne.name = "Nom%d" % rang
	return ligne
