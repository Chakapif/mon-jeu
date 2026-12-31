extends Control
## =========================================================================
## vue_carte.gd — Ce que la minimap et la grande carte ont en commun
## =========================================================================
## Affiche une partie (ou tout) de l'image du monde et, par-dessus, les
## repères : joueur, ennemis, PNJ amicaux, château, départ (et le lac, nommé,
## sur la grande carte). Nord fixe en haut : le nord est -z.
##
## Les sous-classes choisissent la zone du monde montrée (_zone_visible).
## Coordonnées « monde » : Vector2(x, z), en mètres.
##
## Groupes lus : "ennemis" (est_vivant()) et "pnj_amicaux" (etat_quete(), qui
## renvoie "a_donner", "a_rendre" ou ""). Les deux méthodes sont facultatives.
## Un personnage peut avoir son icône (icone_carte(), un chemin d'image).
## Un nœud du groupe "fantomes" est un crâne pâle.
##
## Avec le style « Fer et parchemin », le fond est la carte à l'encre
## (carte_parchemin.gd) et les repères sont de cire et d'encre (marques_parchemin.gd).
## Sur la grande carte, les squelettes non chargés viennent en plus du nœud du
## groupe "postes_ennemis" : obtenir_postes() -> [{position, vivant, charge}].

const Coulisses := preload("res://scripts/coulisses.gd")
const CarteParchemin := preload("res://scripts/carte_parchemin.gd")
const Marques := preload("res://scripts/marques_parchemin.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const IMAGE := preload("res://assets/carte/carte_monde.png")
const DEMI_MONDE := 250.0

const COULEUR_ENNEMI := Color(0.95, 0.08, 0.08)
const COULEUR_PNJ := Color(0.10, 1.00, 0.25)
const COULEUR_JOUEUR := Color(1.00, 0.88, 0.15)
const COULEUR_QUETE := Color(1.00, 0.85, 0.10)
const COULEUR_BOSS_NEUTRE := Color(0.95, 0.90, 0.70)
const COULEUR_FANTOME := Color(0.70, 0.82, 0.92)
const COULEUR_PRIS := Color(0.62, 0.62, 0.60)
const COULEUR_SOMBRE := Color(0.05, 0.05, 0.06)
const COULEUR_TERRE := Color(0.55, 0.40, 0.24)
const COULEUR_HORS_MONDE := Color(0.08, 0.10, 0.12)
const ICONE_SAC := "res://assets/icones/interface/sac.svg"
const SYMBOLES_QUETE := {"a_donner": "!", "a_rendre": "?"}
## Côté de l'icône d'un personnage, en pixels ; son rond déborde un peu.
const COTE_ICONE := 15.0
const RAYON_ICONE := 10.0

## Rafraîchissements par seconde des repères (pas besoin de 60).
@export_range(1.0, 60.0) var images_par_seconde: float = 15.0
## Rayon, en pixels, du point d'un ennemi ou d'un PNJ.
@export var rayon_point: float = 4.0

## Ce que montre l'image (x, z). Un monde a la sienne (carte.webp).
var etendue := Rect2(-DEMI_MONDE, -DEMI_MONDE, 2.0 * DEMI_MONDE, 2.0 * DEMI_MONDE)
var image: Texture2D = IMAGE
## Le héros est dans un pays voisin (pays_voisin.gd) : sa feuille à lui, en relief. L'encre du
## parchemin ne connaît que la carte d'essai.
var ailleurs := false
var _chez_soi := []  # [étendue, image] de la carte, le temps du voyage
var joueur: Node3D
var position_depart := Vector2.ZERO
var position_chateau := Vector2.ZERO
var position_lac := Vector2.ZERO
## Écrit le nom des lieux (grande carte).
var noms_des_lieux := false
## Ajoute les ennemis lointains, non chargés (grande carte).
var montrer_postes := false
## Durée du dernier _draw() côté processeur, en microsecondes.
var cout_dessin_us := 0

var _attente := 0.0
var _points := {}  # couleur -> texture d'un point cerclé (dessin groupé)
var _icones := {}  # chemin -> image ; gardée ici, sinon elle est libérée avant l'affichage


func _ready() -> void:
	clip_contents = true
	add_to_group("vues_carte")
	if Monde.ouvert != "":
		etendue = Monde.etendue(etendue)
		var carte := Monde.image(Monde.ouvert, "carte.webp")
		if carte != null:
			carte.generate_mipmaps()
			image = ImageTexture.create_from_image(carte)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Montre la feuille d'un pays voisin, à sa place sur la carte.
func changer_de_pays(zone: Rect2, fond: Texture2D) -> void:
	if not ailleurs:
		_chez_soi = [etendue, image]
	ailleurs = true
	etendue = zone
	image = fond
	queue_redraw()


func revenir_au_pays() -> void:
	if not ailleurs:
		return
	ailleurs = false
	etendue = _chez_soi[0]
	image = _chez_soi[1]
	queue_redraw()


func _en_parchemin() -> bool:
	return not ailleurs and CarteParchemin.voulue()


func configurer(nouveau_joueur: Node3D, depart: Vector2, chateau: Vector2) -> void:
	joueur = nouveau_joueur
	position_depart = depart
	position_chateau = chateau
	queue_redraw()


func _process(delta: float) -> void:
	_attente -= delta
	if _attente <= 0.0 and is_visible_in_tree():
		_attente = 1.0 / images_par_seconde
		queue_redraw()


## --- Conversions ---------------------------------------------------------

## Partie du monde montrée, en mètres.
func _zone_visible() -> Rect2:
	return etendue


func monde_vers_ecran(monde: Vector2) -> Vector2:
	var zone := _zone_visible()
	return (monde - zone.position) * size / zone.size


func monde_vers_image(monde: Vector2, fond: Texture2D = image) -> Vector2:
	return (monde - etendue.position) * fond.get_width() / etendue.size.x


static func au_sol(noeud: Node3D) -> Vector2:
	return Vector2(noeud.global_position.x, noeud.global_position.z)


## Direction dans laquelle regarde le chevalier, vue de dessus. D'après ses épaules : en plein
## piqué, la tête en bas, son buste regarde derrière lui.
func direction_joueur() -> Vector2:
	var modele: Node3D = joueur.get_node_or_null("Knight")
	if modele == null:
		modele = joueur
	var avant := modele.global_basis.x.cross(Vector3.UP)  # les modèles KayKit regardent vers +z
	return Vector2(avant.x, avant.z).normalized()


## --- Repères ---------------------------------------------------------------

## Les repères qui tombent dans la zone montrée, dans l'ordre de dessin.
## Chacun : {genre, monde, ecran, symbole}, et "icone" pour un personnage qui en a une.
func reperes() -> Array[Dictionary]:
	var liste: Array[Dictionary] = []
	var zone := _zone_visible()
	_ajouter(liste, zone, "depart", position_depart)
	_ajouter(liste, zone, "chateau", position_chateau)
	if noms_des_lieux:
		_ajouter(liste, zone, "lac", position_lac)
	if not is_inside_tree():
		return liste
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if ennemi is Node3D and not (ennemi.has_method("est_vivant") and not ennemi.est_vivant()):
			if ennemi.is_in_group("hors_carte") or Coulisses.y_est(ennemi) or ennemi.get("sur_la_carte") == false:
				continue
			if ennemi.is_in_group("voleurs") and ennemi.emporte():
				_ajouter_le_voleur(liste, zone, au_sol(ennemi))
			elif ennemi.is_in_group("boss"):
				_ajouter(liste, zone, "boss", au_sol(ennemi), "neutre" if ennemi.est_neutre() else "")
			else:
				_ajouter(liste, zone, "ennemi", au_sol(ennemi))
	for voleur in get_tree().get_nodes_in_group("voleurs"):  # tué, l'objet volé attend sur lui
		if not voleur.est_vivant() and voleur.garde_l_objet_vole():
			_ajouter_au_bord(liste, zone, "voleur", au_sol(voleur))
	if montrer_postes:
		_ajouter_postes(liste, zone)
	for fantome: Node3D in get_tree().get_nodes_in_group("fantomes"):
		_ajouter(liste, zone, "fantome", au_sol(fantome))
	for points in get_tree().get_nodes_in_group("points_tenus"):
		for point: Dictionary in points.obtenir_points():
			var avant := liste.size()
			_ajouter(liste, zone, "camp", Vector2(point["position"].x, point["position"].z),
				"tenu" if point["tenu"] else "")
			if liste.size() > avant:
				liste[-1]["nom"] = point["nom"]
	for pnj in get_tree().get_nodes_in_group("pnj_amicaux"):
		if pnj is Node3D:
			var etat: String = pnj.etat_quete() if pnj.has_method("etat_quete") else ""
			var genre := "marchand" if pnj.has_method("est_marchand") and pnj.est_marchand() else "pnj"
			var avant := liste.size()
			_ajouter(liste, zone, genre, au_sol(pnj), SYMBOLES_QUETE.get(etat, ""))
			if liste.size() > avant and pnj.has_method("icone_carte") and pnj.icone_carte() != "":
				liste[-1]["icone"] = pnj.icone_carte()
	_ecarter_les_icones(liste)
	for but in get_tree().get_nodes_in_group("but_histoire"):  # où va l'histoire (ecran_histoire.gd)
		if but is Node3D:
			var ou := au_sol(but)
			var avant := liste.size()
			_ajouter_au_bord(liste, zone, "but", ou)
			if liste.size() > avant:  # loin : collé au bord, une flèche vers lui
				liste[-1]["symbole"] = str(but.get_meta("signe", ""))
				liste[-1]["vers"] = Vector2.ZERO if zone.has_point(ou) else (ou - zone.get_center()).normalized()
	if is_instance_valid(joueur):
		_ajouter(liste, zone, "joueur", au_sol(joueur))
	return liste


# Il court avec un objet du joueur : ses terriers se montrent, et lui reste au bord de la
# minimap même plus loin, dans sa direction.
func _ajouter_le_voleur(liste: Array[Dictionary], zone: Rect2, ou: Vector2) -> void:
	for terrier: Node3D in get_tree().get_nodes_in_group("terriers"):
		_ajouter(liste, zone, "terrier", au_sol(terrier))
	_ajouter_au_bord(liste, zone, "voleur", ou)


func _ajouter_au_bord(liste: Array[Dictionary], zone: Rect2, genre: String, ou: Vector2) -> void:
	var bord := zone.grow(-RAYON_ICONE * zone.size.x / maxf(size.x, 1.0))
	_ajouter(liste, zone, genre, ou.clamp(bord.position, bord.end))


# Sur la grande carte, des marchands voisins se couvriraient : celui de droite est
# dessiné un peu plus à droite.
func _ecarter_les_icones(liste: Array[Dictionary]) -> void:
	var avec := liste.filter(func(r: Dictionary) -> bool: return r.has("icone"))
	avec.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["ecran"].x < b["ecran"].x)
	for i in avec.size():
		for j in i:
			if avec[i]["ecran"].distance_to(avec[j]["ecran"]) < 2.0 * RAYON_ICONE:
				avec[i]["ecran"].x = avec[j]["ecran"].x + 2.0 * RAYON_ICONE


## Les postes chargés sont déjà dans le groupe "ennemis" : on ne les double pas.
func _ajouter_postes(liste: Array[Dictionary], zone: Rect2) -> void:
	var gestionnaire := get_tree().get_first_node_in_group("postes_ennemis")
	if gestionnaire == null or not gestionnaire.has_method("obtenir_postes"):
		return
	for poste in gestionnaire.obtenir_postes():
		if not poste.get("vivant", true) or poste.get("charge", poste.get("chargé", false)):
			continue
		var p = poste.get("position")
		if p is Vector3:
			p = Vector2(p.x, p.z)
		if p is Vector2:
			_ajouter(liste, zone, "ennemi", p)


func _ajouter(liste: Array[Dictionary], zone: Rect2, genre: String, monde: Vector2,
		symbole := "") -> void:
	if zone.has_point(monde):
		liste.append({"genre": genre, "monde": monde, "ecran": monde_vers_ecran(monde),
			"symbole": symbole})


## --- Dessin ----------------------------------------------------------------

func _draw() -> void:
	var debut := Time.get_ticks_usec()
	_dessiner_fond()
	if _en_parchemin():
		Marques.poser_tous(self, reperes())
		cout_dessin_us = Time.get_ticks_usec() - debut
		return
	for repere in reperes():
		var p: Vector2 = repere["ecran"]
		match repere["genre"]:
			_ when repere.has("icone"):
				_dessiner_icone(p, repere["icone"])
			"depart":
				_dessiner_depart(p)
				_ecrire_nom(p, "Départ")
			"chateau":
				_dessiner_chateau(p)
				# Sous les remparts (30 m du centre), pour ne pas les couvrir.
				_ecrire_nom(p + Vector2(0.0, 30.0 * size.x / _zone_visible().size.x), "Château")
			"lac":
				_ecrire_nom(p - Vector2(0.0, 18.0), "Lac")
			"ennemi":
				_dessiner_point(p, COULEUR_ENNEMI)
			"terrier":
				draw_circle(p, 6.0, COULEUR_TERRE)
				draw_circle(p, 3.5, COULEUR_SOMBRE)
			"voleur":
				_dessiner_voleur(p)
			"boss":
				_dessiner_crane(p, COULEUR_BOSS_NEUTRE if repere["symbole"] == "neutre" else COULEUR_ENNEMI)
				if noms_des_lieux:
					_ecrire_nom(p, "Dragon")
			"fantome":
				_dessiner_crane(p, COULEUR_FANTOME)
			"camp":
				_dessiner_banniere(p, COULEUR_ENNEMI if repere["symbole"] == "tenu" else COULEUR_PRIS)
				if noms_des_lieux:
					_ecrire_nom(p + Vector2(0.0, 10.0), repere["nom"])
			"pnj":
				_dessiner_point(p, COULEUR_PNJ)
				if repere["symbole"] != "":
					_ecrire(p - Vector2(0.0, rayon_point + 4.0), repere["symbole"], 20, COULEUR_QUETE)
			"marchand":
				_dessiner_point(p, COULEUR_PNJ)
				_ecrire(p - Vector2(0.0, rayon_point + 4.0), "$", 20, COULEUR_QUETE)
				if noms_des_lieux:
					_ecrire_nom(p, "Marchand")
			"but":
				dessiner_but(repere)
			"joueur":
				_dessiner_joueur(p)
	cout_dessin_us = Time.get_ticks_usec() - debut


func _dessiner_fond() -> void:
	var parchemin := _en_parchemin()
	var fond: Texture2D = CarteParchemin.image if parchemin else image
	draw_rect(Rect2(Vector2.ZERO, size), CarteParchemin.couleur("papier") if parchemin else COULEUR_HORS_MONDE)
	if fond == null:
		return  # l'encre n'est pas encore posée
	var monde := _zone_visible().intersection(etendue)
	if not monde.has_area():
		return
	var source := Rect2(monde_vers_image(monde.position, fond),
		monde_vers_image(monde.end, fond) - monde_vers_image(monde.position, fond))
	var cible := Rect2(monde_vers_ecran(monde.position),
		monde_vers_ecran(monde.end) - monde_vers_ecran(monde.position))
	draw_texture_rect_region(fond, cible, source)


## Point de couleur entouré de blanc puis de noir : visible sur l'herbe comme
## sur la forêt. Une seule texture par couleur, même pour cent ennemis.
func _dessiner_point(p: Vector2, couleur: Color) -> void:
	if not _points.has(couleur):
		_points[couleur] = _texture_point(couleur)
	var demi := Vector2.ONE * (rayon_point + 2.5)
	draw_texture_rect(_points[couleur], Rect2(p - demi, demi * 2.0), false)


## L'icône dit déjà ce qu'il fait : pas de nom, trois noms voisins se couvriraient.
func _dessiner_icone(p: Vector2, chemin: String) -> void:
	if not _icones.has(chemin):
		_icones[chemin] = load(chemin)
	draw_circle(p, RAYON_ICONE, COULEUR_PNJ)
	draw_circle(p, RAYON_ICONE - 1.5, COULEUR_SOMBRE)
	draw_texture_rect(_icones[chemin], Rect2(p - Vector2.ONE * COTE_ICONE / 2.0, Vector2.ONE * COTE_ICONE),
		false, COULEUR_QUETE)


## Le sac qu'il emporte, dans un rond rouge.
func _dessiner_voleur(p: Vector2) -> void:
	if not _icones.has(ICONE_SAC):
		_icones[ICONE_SAC] = load(ICONE_SAC)
	draw_circle(p, RAYON_ICONE, COULEUR_ENNEMI)
	draw_circle(p, RAYON_ICONE - 1.5, COULEUR_SOMBRE)
	draw_texture_rect(_icones[ICONE_SAC], Rect2(p - Vector2.ONE * COTE_ICONE / 2.0, Vector2.ONE * COTE_ICONE),
		false, COULEUR_QUETE)


## Un camp : une bannière à deux pointes, rouge tant que des ennemis le tiennent.
func _dessiner_banniere(p: Vector2, couleur: Color) -> void:
	var toile := PackedVector2Array([Vector2(-4, -10), Vector2(8, -10), Vector2(5, -5.5), Vector2(8, -1), Vector2(-4, -1)])
	for i in toile.size():
		toile[i] += p
	draw_line(p + Vector2(-5, -12), p + Vector2(-5, 8), COULEUR_SOMBRE, 4.0)
	draw_line(p + Vector2(-5, -11), p + Vector2(-5, 7), Color.WHITE, 1.5)
	draw_colored_polygon(toile, couleur)
	draw_polyline(toile + PackedVector2Array([toile[0]]), COULEUR_SOMBRE, 1.5, true)


func _texture_point(couleur: Color) -> ImageTexture:
	const COTE := 64
	var image := Image.create(COTE, COTE, false, Image.FORMAT_RGBA8)
	var echelle := (rayon_point + 2.5) / (COTE / 2.0)
	for y in COTE:
		for x in COTE:
			var d := Vector2(x + 0.5 - COTE / 2.0, y + 0.5 - COTE / 2.0).length() * echelle
			var teinte := couleur
			if d > rayon_point + 1.0:
				teinte = COULEUR_SOMBRE
			elif d > rayon_point:
				teinte = Color.WHITE
			teinte.a = clampf((rayon_point + 2.5 - d) * 2.0, 0.0, 1.0)
			image.set_pixel(x, y, teinte)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _dessiner_joueur(p: Vector2) -> void:
	var avant := direction_joueur() * (rayon_point + 6.0)
	var cote := avant.orthogonal() * 0.7
	_forme(PackedVector2Array([p + avant, p - avant * 0.7 + cote,
		p - avant * 0.3, p - avant * 0.7 - cote]), COULEUR_JOUEUR)


## Le but de l'histoire : un lieu, un anneau doré autour d'un point ; un personnage, son
## « ! » ou son « ? » doré. Plus loin que la vue : collé au bord, une flèche vers lui.
func dessiner_but(repere: Dictionary) -> void:
	var p: Vector2 = repere["ecran"]
	var signe := str(repere.get("symbole", ""))
	if signe != "":
		draw_circle(p, 9.0, COULEUR_SOMBRE)
		_ecrire(p + Vector2(0.0, 7.0), signe, 19, COULEUR_QUETE)
	else:
		draw_arc(p, 8.0, 0.0, TAU, 24, COULEUR_SOMBRE, 4.5, true)
		draw_arc(p, 8.0, 0.0, TAU, 24, COULEUR_QUETE, 2.5, true)
		draw_circle(p, 3.5, COULEUR_SOMBRE)
		draw_circle(p, 2.5, COULEUR_QUETE)
	var vers: Vector2 = repere.get("vers", Vector2.ZERO)
	if vers != Vector2.ZERO:
		var pointe := p + vers * 15.0
		_forme(PackedVector2Array([pointe, p + vers * 9.0 + vers.orthogonal() * 5.0,
			p + vers * 9.0 - vers.orthogonal() * 5.0]), COULEUR_QUETE)


## Une petite tour crénelée.
func _dessiner_chateau(p: Vector2) -> void:
	var tour := PackedVector2Array()
	for q in [Vector2(-7, 6), Vector2(-7, -6), Vector2(-4, -6), Vector2(-4, -3), Vector2(-1.5, -3),
			Vector2(-1.5, -6), Vector2(1.5, -6), Vector2(1.5, -3), Vector2(4, -3), Vector2(4, -6),
			Vector2(7, -6), Vector2(7, 6)]:
		tour.append(p + q)
	_forme(tour, Color.WHITE)


## Un crâne : la tête, la mâchoire, deux orbites.
func _dessiner_crane(p: Vector2, couleur: Color) -> void:
	draw_circle(p + Vector2(0, -1), 8.0, COULEUR_SOMBRE)
	draw_rect(Rect2(p + Vector2(-5.5, 2), Vector2(11, 8)), COULEUR_SOMBRE)
	draw_circle(p + Vector2(0, -1), 6.5, couleur)
	draw_rect(Rect2(p + Vector2(-4, 3), Vector2(8, 5.5)), couleur)
	for x in [-2.8, 2.8]:
		draw_circle(p + Vector2(x, -0.5), 2.0, COULEUR_SOMBRE)
	draw_line(p + Vector2(0, 5), p + Vector2(0, 8.5), COULEUR_SOMBRE, 1.2)


## Un losange clair.
func _dessiner_depart(p: Vector2) -> void:
	_forme(PackedVector2Array([p + Vector2(0, -6), p + Vector2(6, 0),
		p + Vector2(0, 6), p + Vector2(-6, 0)]), Color(0.45, 0.85, 1.0))


func _forme(points: PackedVector2Array, couleur: Color) -> void:
	draw_colored_polygon(points, couleur)
	points.append(points[0])
	draw_polyline(points, COULEUR_SOMBRE, 1.5, true)


func _ecrire_nom(p: Vector2, nom: String) -> void:
	if noms_des_lieux:
		_ecrire(p + Vector2(0.0, 22.0), nom, 14, Color.WHITE)


## Texte centré sur p, avec un contour sombre.
func _ecrire(p: Vector2, texte: String, taille_police: int, couleur: Color) -> void:
	var police := ThemeDB.fallback_font
	var largeur := police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille_police).x
	var origine := p - Vector2(largeur / 2.0, 0.0)
	draw_string_outline(police, origine, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille_police, 5, COULEUR_SOMBRE)
	draw_string(police, origine, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille_police, couleur)
