extends CanvasLayer
## =============================================================================
## chiffres_degats.gd — Les dégâts que fait le héros, au-dessus de l'ennemi
## =============================================================================
## Système « chiffres_degats » (data/systemes.json), créé par main.gd. Il écoute le
## signal coup_donne de l'autoload Joueur, et ne fait que montrer. Réglages :
## data/chiffres_degats.json, que chaque carte peut changer (Catalogue). Avec les styles
## et sans ce système, il n'écrit que les coups critiques. Le coup qui tue écrit la vie qui
## restait, ou toute sa force (système « coup_mortel_entier »).
##
## Sur Jeanzantest, les nombres sont petits. Un coup qui touche « groupe_des » ennemis ou
## plus n'en écrit qu'un, le total, au milieu d'eux. Aucun ne cache une barre de vie ni une
## zone au sol (« eviter »), ni ne passe derrière la barre du château : sans place libre, il
## ne s'écrit pas.
##
## Tout est dessiné par un seul nœud : un coup n'en crée aucun. Les chiffres
## viennent d'une réserve faite au départ ; vide, le plus ancien est repris.
## Dessinés sur l'écran et pas dans le monde : même taille de loin comme de près.

const BarreBoss := preload("res://scripts/barre_boss.gd")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const DragonCible := preload("res://scripts/dragon_cible.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const COUP_AUTOMATIQUE := "auto_attaque"
const COUP_DU_LOUP := "morsure du loup"  # loup.gd, COUP
const CONTOUR := 0.22        # épaisseur du bord noir, en part de la taille
const ELAN_S := 0.1          # il naît plus gros, et reprend sa taille
const EFFACEMENT := 0.45     # part de sa vie pendant laquelle il s'efface
const BORD := 12.0           # pixels gardés entre un chiffre et le bord de l'écran
const ESPACE := 8.0          # pixels entre deux chiffres côte à côte
const HAUTEUR_SANS_BARRE := 1.9  # mètres, pour qui n'a ni barre ni hauteur connue
## Places essayées, en largeurs et hauteurs de texte : jamais plus bas, la barre de
## vie y est.
const PLACES: Array[Vector2] = [
	Vector2(0, 0), Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(1, -1), Vector2(-1, -1),
	Vector2(2, 0), Vector2(-2, 0), Vector2(0, -2), Vector2(1, -2), Vector2(-1, -2), Vector2(2, -1),
	Vector2(-2, -1), Vector2(2, -2), Vector2(-2, -2), Vector2(3, 0), Vector2(-3, 0), Vector2(0, -3),
	Vector2(1, -3), Vector2(-1, -3), Vector2(3, -1), Vector2(-3, -1), Vector2(2, -3), Vector2(-2, -3),
	Vector2(4, 0), Vector2(-4, 0), Vector2(3, -2), Vector2(-3, -2), Vector2(4, -1), Vector2(-4, -1),
	Vector2(5, 0), Vector2(-5, 0), Vector2(5, -1), Vector2(-5, -1), Vector2(4, -2), Vector2(-4, -2)]
## Avec « eviter », sous la barre de vie : le haut de l'écran a la barre du château.
const PLACES_DESSOUS: Array[Vector2] = [
	Vector2(0, 2), Vector2(1, 2), Vector2(-1, 2), Vector2(0, 3), Vector2(1, 3), Vector2(-1, 3),
	Vector2(0, 4), Vector2(1, 4), Vector2(-1, 4), Vector2(0, 5), Vector2(0, 6)]
## Plus haut, pour un total : au-dessus des barres de tout le groupe.
const RANGS_DU_TOTAL := 16
const LARGEUR_EN_HAUTEURS := 2.5  # d'un nombre, à peu près : pour ranger les places par distance
const PRES := 5.0          # hauteurs de texte : plus loin, on ne sait plus à qui est le nombre
const DEVANT_M := 0.3      # ce qui est plus près de la caméra ne se projette pas
const SUIT_LE_GROUPE := 8.0  # par seconde : le total glisse vers le nouveau milieu


## Un coup qui touche plusieurs ennemis, ou un sort qui en donne plusieurs de suite.
class Salve:
	var cibles := {}     # numéro de l'ennemi -> le haut de sa barre
	var total := 0
	var fenetre := 0.0   # secondes pendant lesquelles un autre coup s'y ajoute
	var silence := 0.0   # depuis le dernier
	var milieu := Vector3.ZERO

	func ajouter(cible: Node3D, haut: Vector3, nombre: int) -> void:
		cibles[cible.get_instance_id()] = haut
		total += nombre
		silence = 0.0
		milieu = Vector3.ZERO
		for ou: Vector3 in cibles.values():
			milieu += ou / cibles.size()


## Un chiffre de la réserve.
class Chiffre:
	var actif := false
	var cible: Node3D
	var genre := ""      # « auto », « sort », « mot » ou « total » : ne s'additionne qu'au même
	var salve: Salve     # le coup qui l'a écrit, null sans « groupe_des »
	var fort := false
	var critique := false
	var en_vol := false  # un coup qui vaut plus, donné en volant (dragon_cible.gd, « fois »)
	var total := 0
	var texte := ""
	var sorte := ""      # sa ligne dans « styles »
	var taille := 0      # de la police
	var couleur := Color.WHITE
	var largeur := 0.0
	var age := 0.0
	var ajoute_a := 0.0  # âge au dernier coup additionné
	var ancre := Vector3.ZERO  # gardée si l'ennemi disparaît
	var place := Vector2.INF   # décalage choisi ; INF : pas encore posé
	var ecran := Vector2.INF   # milieu du bas du texte ; INF : hors de l'écran
	var cadre := Rect2()       # la place qu'il y prend


## Taille choisie avec F1, tant que le jeu est ouvert. 0 : celle des données.
static var taille_choisie := 0.0

var seulement_les_critiques := not Catalogue.systeme_actif("chiffres_degats")
var reglages: Dictionary = Catalogue.reglages_chiffres().duplicate(true)

var _reserve: Array[Chiffre] = []
var _actifs: Array[Chiffre] = []  # du plus ancien au plus récent
var _salves := {}     # nom du sort -> Salve encore ouverte
var _places := PLACES.duplicate()
var _places_du_total: Array[Vector2] = []
var _barres: Array[Rect2] = []  # à l'écran, pour cette image
var _zones := []      # [cadre, contour] à l'écran, pour cette image
var _contours := {}   # zone au sol -> son contour dans le monde, calculé une fois
var _dessin: Control
var _police: Font
var _habit: RefCounted  # signes/chiffres.gd ; null : l'allure d'origine
var _caracteres_prets := false
var _bilan := {}      # depuis le dernier bilan écrit au journal
var _silence := 0.0


func _init() -> void:
	name = "ChiffresDegats"
	layer = -1  # sous toute l'interface
	for i in int(reglages["reserve"]):
		_reserve.append(Chiffre.new())
	if not reglages["eviter"].is_empty():
		_places.append_array(PLACES_DESSOUS)
	_places_du_total = _places.duplicate()
	for rang in range(4, RANGS_DU_TOTAL):
		_places_du_total.append_array([Vector2(0, -rang), Vector2(1, -rang), Vector2(-1, -rang)])
	if not reglages["eviter"].is_empty():
		var plus_pres := func(a: Vector2, b: Vector2) -> bool: return _eloignement(a) < _eloignement(b)
		_places = _places.filter(func(p: Vector2) -> bool: return _eloignement(p) <= PRES)
		_places.sort_custom(plus_pres)
		_places_du_total.sort_custom(plus_pres)
	_dessin = Control.new()
	_dessin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dessin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dessin.draw.connect(_dessiner)
	add_child(_dessin)
	_vider_le_bilan()


static func _eloignement(place: Vector2) -> float:
	return Vector2(place.x * LARGEUR_EN_HAUTEURS, place.y).length()


func _ready() -> void:
	_police = _dessin.get_theme_default_font()
	if Signes.actif():
		_habit = load("res://scripts/signes/chiffres.gd").new(_dessin)
		_police = _habit.police
	get_node("/root/Joueur").coup_donne.connect(_sur_coup)


func _exit_tree() -> void:
	_ecrire_le_bilan()


## Le facteur qui grossit ou réduit tous les chiffres.
func taille() -> float:
	return taille_choisie if taille_choisie > 0.0 else float(reglages["taille"])


func _sur_coup(cible: Node3D, sort: String, voulu: int, pris: int, evite: String, critique: bool) -> void:
	if seulement_les_critiques and not critique:
		return
	var genre := "auto" if sort == COUP_AUTOMATIQUE else ("loup" if sort == COUP_DU_LOUP else "sort")
	var nombre := pris
	var mot := ""
	if evite == "mannequin":  # il ne perd rien, mais c'est lui qui sert à mesurer
		nombre = voulu
	elif pris == 0:
		mot = reglages["mots"].get(evite, "")
		if mot == "":
			return
		genre = "mot"
	var tue: bool = pris > 0 and cible.has_method("est_vivant") and not cible.est_vivant()
	if tue and Catalogue.systeme_actif("coup_mortel_entier"):
		nombre = voulu
	var salve: Salve = null
	if int(reglages["groupe_des"]) > 0 and mot == "":
		salve = _salve_de(sort)
		salve.ajouter(cible, _au_dessus_de(cible), nombre)
		if salve.cibles.size() >= int(reglages["groupe_des"]):
			_ecrire_le_total(salve, sort)
			return
	var chiffre := _en_cours(cible, genre, salve)
	if chiffre == null:
		chiffre = _nouveau(cible, genre, salve, _au_dessus_de(cible))
		_bilan["mots" if mot != "" else "chiffres"] += 1
	else:
		_bilan["additionnes"] += 1
	chiffre.ajoute_a = chiffre.age
	chiffre.total += nombre
	chiffre.fort = chiffre.fort or tue or mot == "" and evite == "" and _est_gros(cible, chiffre.total)
	chiffre.critique = chiffre.critique or critique and mot == ""
	chiffre.en_vol = mot == "" and cible is DragonCible and cible.fois > 1.0
	_habiller(chiffre, mot)
	_compter(chiffre, sort)


func _compter(chiffre: Chiffre, sort: String) -> void:
	_silence = 0.0
	if chiffre.total > _bilan["plus_gros"]:
		_bilan["plus_gros"] = chiffre.total
		_bilan["sort"] = sort
	_bilan["ensemble"] = maxi(_bilan["ensemble"], _actifs.size())


func _salve_de(sort: String) -> Salve:
	if not _salves.has(sort):
		_salves[sort] = Salve.new()
		_salves[sort].fenetre = float(reglages["fenetres_s"].get(sort, reglages["regrouper_s"]))
	return _salves[sort]


# Les nombres déjà écrits par ce coup s'effacent : le total les compte.
func _ecrire_le_total(salve: Salve, sort: String) -> void:
	var chiffre: Chiffre = null
	for autre: Chiffre in _actifs.duplicate():
		if autre.salve == salve:
			if autre.genre == "total":
				chiffre = autre
			else:
				_rendre(autre)
	if chiffre == null:
		chiffre = _nouveau(null, "total", salve, salve.milieu)
		_bilan["chiffres"] += 1
	else:
		_bilan["additionnes"] += 1
	chiffre.ajoute_a = chiffre.age
	chiffre.total = salve.total
	_habiller(chiffre, "")
	_compter(chiffre, sort)


## De la vie rendue au héros, déjà regroupée par qui la rend : « +N », en vert, au-dessus de
## [param cible]. Montrée même quand seuls les critiques s'écrivent.
func soin(cible: Node3D, montant: int) -> void:
	if montant <= 0:
		return
	var chiffre := _nouveau(cible, "soin", null, _au_dessus_de(cible))
	chiffre.total = montant
	chiffre.ajoute_a = 0.0
	_habiller(chiffre, "+%d" % montant)
	_silence = 0.0
	_bilan["chiffres"] += 1


func _est_gros(cible: Node3D, total: int) -> bool:
	var personnage: Personnage = cible.get("personnage")
	return personnage != null and total >= personnage.obtenir_pv_max() * float(reglages["gros_coup_part"])


# Le chiffre déjà affiché auquel ce coup s'additionne, ou null.
func _en_cours(cible: Node3D, genre: String, salve: Salve) -> Chiffre:
	for chiffre in _actifs:
		if salve != null and chiffre.salve == salve and chiffre.cible == cible:
			return chiffre
		if salve == null and chiffre.cible == cible and chiffre.genre == genre \
				and chiffre.age - chiffre.ajoute_a <= float(reglages["regrouper_s"]):
			return chiffre
	return null


func _nouveau(cible: Node3D, genre: String, salve: Salve, ancre: Vector3) -> Chiffre:
	var chiffre := _prendre()
	chiffre.cible = cible
	chiffre.genre = genre
	chiffre.salve = salve
	chiffre.fort = false
	chiffre.critique = false
	chiffre.en_vol = false
	chiffre.total = 0
	chiffre.age = 0.0
	chiffre.place = Vector2.INF
	chiffre.ecran = Vector2.INF
	chiffre.ancre = ancre
	return chiffre


func _rendre(chiffre: Chiffre) -> void:
	chiffre.actif = false
	chiffre.cible = null
	chiffre.salve = null
	_actifs.erase(chiffre)


func _prendre() -> Chiffre:
	for chiffre in _reserve:
		if not chiffre.actif:
			chiffre.actif = true
			_actifs.append(chiffre)
			return chiffre
	# Un total compte tout un sort : il ne cède sa place que s'il n'y a que des totaux.
	var rang := maxi(_actifs.find_custom(func(c: Chiffre) -> bool: return c.genre != "total"), 0)
	var ancien: Chiffre = _actifs.pop_at(rang)
	_actifs.append(ancien)
	_bilan["repris"] += 1
	return ancien


func _habiller(chiffre: Chiffre, mot: String) -> void:
	if chiffre.en_vol:
		chiffre.sorte = "en_vol_critique" if chiffre.critique else "en_vol"
	else:
		chiffre.sorte = "critique" if chiffre.critique else ("fort" if chiffre.fort else chiffre.genre)
	var style: Dictionary = reglages["styles"][chiffre.sorte]
	# En métal, un coup critique se reconnaît à l'entaille derrière lui.
	chiffre.texte = mot if mot != "" else _en_clair(chiffre.total) + ("!" if chiffre.critique and _habit == null else "")
	chiffre.taille = maxi(roundi(float(style["taille"]) * taille()), 1)
	chiffre.couleur = Color(str(style["couleur"]))
	chiffre.largeur = _police.get_string_size(
		chiffre.texte, HORIZONTAL_ALIGNMENT_LEFT, -1, chiffre.taille).x


# 4800 : « 4 800 », avec le signe que choisit la carte.
func _en_clair(nombre: int) -> String:
	var texte := str(nombre)
	if reglages["milliers"] != "":
		for i in range(texte.length() - 3, 0, -3):
			texte = texte.insert(i, reglages["milliers"])
	return texte


# Juste au-dessus de sa barre de vie. Un boss a la sienne en haut de l'écran : au-dessus
# de son corps.
func _au_dessus_de(cible: Node3D) -> Vector3:
	var pieds := cible.get_global_transform_interpolated().origin
	var barre := cible.get_node_or_null("BarreVie") as BarreVieEnnemi
	if barre != null:
		return pieds + Vector3.UP * (barre.position.y + barre.epaisseur / 2.0)
	var hauteur = cible.get("hauteur_visee")
	return pieds + Vector3.UP * (float(hauteur) if hauteur != null else HAUTEUR_SANS_BARRE)


func _process(delta: float) -> void:
	for sort: String in _salves.keys():
		_salves[sort].silence += delta
		if _salves[sort].silence > _salves[sort].fenetre:
			_salves.erase(sort)
	if _actifs.is_empty():
		_silence += delta
		if _silence >= float(reglages["bilan_apres_s"]):
			_ecrire_le_bilan()
		return
	var camera := get_viewport().get_camera_3d()
	if not reglages["eviter"].is_empty():
		_reperer_ce_qu_on_evite(camera)
	var i := 0
	while i < _actifs.size():
		var chiffre := _actifs[i]
		chiffre.age += delta
		if chiffre.age >= _vie(chiffre):
			_rendre(chiffre)
			continue
		if chiffre.genre == "total":
			chiffre.ancre = chiffre.ancre.lerp(chiffre.salve.milieu, minf(SUIT_LE_GROUPE * delta, 1.0))
		_placer(chiffre, camera, i)
		i += 1
	_dessin.queue_redraw()


# Un coup additionné le garde lisible : il vit encore une demi-durée après, et tant que
# son sort peut frapper encore.
func _vie(chiffre: Chiffre) -> float:
	var duree := float(reglages["duree_s"])
	return maxf(duree, chiffre.ajoute_a + duree / 2.0 + (chiffre.salve.fenetre if chiffre.salve != null else 0.0))


# De 0 (il naît) à 1 (il disparaît). Avec une salve, il ne redescend pas à chaque coup.
func _montee(chiffre: Chiffre) -> float:
	return chiffre.age / _vie(chiffre) if chiffre.salve == null else minf(chiffre.age / float(reglages["duree_s"]), 1.0)


func _opacite(chiffre: Chiffre) -> float:
	var fin := EFFACEMENT * (_vie(chiffre) if chiffre.salve == null else float(reglages["duree_s"]))
	return clampf((_vie(chiffre) - chiffre.age) / fin, 0.0, 1.0)


func _placer(chiffre: Chiffre, camera: Camera3D, rang: int) -> void:
	if is_instance_valid(chiffre.cible) and chiffre.cible.is_inside_tree():
		chiffre.ancre = _au_dessus_de(chiffre.cible)
	chiffre.ecran = Vector2.INF
	if camera == null or camera.is_position_behind(chiffre.ancre):
		return
	var tremble := _secousse(camera, chiffre.ancre)
	var base := camera.unproject_position(chiffre.ancre) - tremble \
		- Vector2(0.0, float(reglages["au_dessus_de_la_barre"]))
	if base.x < 0.0 or base.x > _dessin.size.x or base.y > _dessin.size.y:
		return
	# Un boss tout près a la tête hors de l'écran : son chiffre y reste.
	var montee := float(reglages["montee"]) * taille()
	base.y = maxf(base.y, chiffre.taille + BORD + montee)
	base.x = clampf(base.x, chiffre.largeur / 2.0 + BORD, _dessin.size.x - chiffre.largeur / 2.0 - BORD)
	# Il monte vite d'abord, puis ralentit.
	base.y -= montee * (1.0 - pow(1.0 - _montee(chiffre), 2.0))
	base += tremble
	if chiffre.place == Vector2.INF or _cache(base + chiffre.place, chiffre):
		if not _choisir_la_place(chiffre, base, rang, chiffre.taille + BORD + montee + tremble.y):
			chiffre.place = Vector2.INF
			return
	chiffre.ecran = base + chiffre.place
	chiffre.cadre = _cadre(chiffre.ecran, chiffre)


# De combien de pixels l'écran qui tremble déplace [param ou] (secousse_camera.gd). Le bord de
# l'écran retient le chiffre, pas la barre de vie : sans en tenir compte, elle remonte dessus.
func _secousse(camera: Camera3D, ou: Vector3) -> Vector2:
	if not CombatsDynamiques.actifs():
		return Vector2.ZERO
	var decalage := camera.global_basis * Vector3(camera.h_offset, camera.v_offset, 0.0)
	return camera.unproject_position(ou) - camera.unproject_position(ou + decalage)


# La première place libre parmi les chiffres déjà posés. [param haut] : au-dessus, il
# sortirait de l'écran en montant. Faux s'il cacherait partout une barre ou une zone.
func _choisir_la_place(chiffre: Chiffre, base: Vector2, rang: int, haut: float) -> bool:
	var pas := Vector2(chiffre.largeur + ESPACE + 1.0, chiffre.taille)
	chiffre.place = Vector2.ZERO
	for place: Vector2 in _places_du_total if chiffre.genre == "total" else _places:
		if place.y < 0.0 and base.y + place.y * pas.y < haut:
			continue
		var cadre := _cadre(base + place * pas, chiffre)
		var libre := true
		for autre in rang:
			if _actifs[autre].ecran != Vector2.INF and cadre.intersects(_actifs[autre].cadre):
				libre = false
				break
		if libre and not _cache(base + place * pas, chiffre):
			chiffre.place = place * pas
			return true
	return reglages["eviter"].is_empty()


func _cadre(bas: Vector2, chiffre: Chiffre) -> Rect2:
	var largeur := chiffre.largeur + ESPACE
	return Rect2(bas.x - largeur / 2.0, bas.y - chiffre.taille * 0.8, largeur, chiffre.taille * 0.85)


# --- Ce qu'un nombre ne doit pas cacher -------------------------------------------

# Vrai si, écrit là, il couvrirait une barre de vie ou une zone au sol, ou sortirait de l'écran.
func _cache(bas: Vector2, chiffre: Chiffre) -> bool:
	if reglages["eviter"].is_empty():
		return false
	var bord := _contour(chiffre.taille)
	var echelle := 1.0 + float(reglages["elan"])
	var demi := chiffre.largeur * echelle / 2.0 + bord
	var haut := chiffre.taille * 0.8 * echelle + bord
	var cadre := Rect2(bas.x - demi, bas.y - haut, demi * 2.0, haut + bord)
	if not Rect2(Vector2.ZERO, _dessin.size).encloses(cadre):
		return true
	for barre in _barres:
		if cadre.intersects(barre):
			return true
	var coins := PackedVector2Array([cadre.position, Vector2(cadre.end.x, cadre.position.y), cadre.end, Vector2(cadre.position.x, cadre.end.y)])
	for zone: Array in _zones:
		if cadre.intersects(zone[0]) and not Geometry2D.intersect_polygons(zone[1], coins).is_empty():
			return true
	return false


func _reperer_ce_qu_on_evite(camera: Camera3D) -> void:
	_barres.clear()
	_zones.clear()
	if camera == null:
		return
	var ecran := Rect2(Vector2.ZERO, _dessin.size)
	for grande: CanvasLayer in get_tree().get_nodes_in_group(BarreBoss.GROUPE):
		if grande.visible:
			_barres.append(grande.cadre.get_global_rect())
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		var barre := ennemi.get_node_or_null("BarreVie") as BarreVieEnnemi
		if barre == null or not barre.is_visible_in_tree():
			continue
		var milieu := barre.get_global_transform_interpolated().origin
		if camera.is_position_behind(milieu):
			continue
		var centre := camera.unproject_position(milieu)
		var demi := Vector2(camera.unproject_position(milieu + camera.global_basis.x * barre.largeur / 2.0).distance_to(centre),
			camera.unproject_position(milieu + camera.global_basis.y * barre.epaisseur / 2.0).distance_to(centre))
		var cadre := Rect2(centre - demi, demi * 2.0)
		if cadre.intersects(ecran):
			_barres.append(cadre)
	var vues := {}
	for groupe: String in reglages["eviter"]:
		for zone in get_tree().get_nodes_in_group(groupe):
			for maillage in ([zone] if zone is MeshInstance3D else zone.find_children("*", "MeshInstance3D", true, false)):
				if maillage.is_queued_for_deletion() or not maillage.is_visible_in_tree():
					continue
				var numero: int = maillage.get_instance_id()
				vues[numero] = _contours[numero] if _contours.has(numero) else _tour(maillage)
				_projeter(vues[numero], camera, ecran)
	_contours = vues


# Le tour de la zone vue de dessus, dans le monde. Elle ne bouge plus une fois annoncée.
static func _tour(maillage: MeshInstance3D) -> PackedVector3Array:
	var tour := PackedVector3Array()
	if maillage.mesh == null or maillage.mesh.get_surface_count() == 0:
		return tour
	var a_plat := PackedVector2Array()
	var hauteurs := {}
	for sommet: Vector3 in maillage.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var ou := maillage.global_transform * sommet
		a_plat.append(Vector2(ou.x, ou.z))
		hauteurs[Vector2(ou.x, ou.z)] = ou.y
	for point in Geometry2D.convex_hull(a_plat):
		tour.append(Vector3(point.x, hauteurs[point], point.y))
	return tour


# La ligne d'un tireur passe souvent sous la caméra : ce qui est derrière elle est coupé.
func _projeter(tour: PackedVector3Array, camera: Camera3D, ecran: Rect2) -> void:
	var arriere := camera.global_basis.z.normalized()
	var devant := Geometry3D.clip_polygon(tour, Plane(arriere, camera.global_position - arriere * DEVANT_M))
	if devant.size() < 3:
		return
	var contour := PackedVector2Array()
	var cadre := Rect2(camera.unproject_position(devant[0]), Vector2.ZERO)
	for point in devant:
		contour.append(camera.unproject_position(point))
		cadre = cadre.expand(contour[-1])
	if cadre.intersects(ecran):
		_zones.append([cadre, contour])


func _dessiner() -> void:
	if not _caracteres_prets:
		_caracteres_prets = true
		_preparer_les_caracteres()
	if _habit != null:
		_habit.mesurer(reglages["styles"], taille())
	for chiffre in _actifs:
		if chiffre.ecran == Vector2.INF:
			continue
		var opacite := _opacite(chiffre)
		var elan: float = float(reglages["elan"]) if _habit == null else _habit.elan
		var echelle := 1.0 + elan * maxf(1.0 - (chiffre.age - chiffre.ajoute_a) / ELAN_S, 0.0)
		_dessin.draw_set_transform(chiffre.ecran, 0.0, Vector2.ONE * echelle)
		if _habit != null:
			_habit.dessiner(chiffre.texte, chiffre.sorte, chiffre.taille, chiffre.largeur, opacite)
			continue
		var origine := Vector2(-chiffre.largeur / 2.0, 0.0)
		_dessin.draw_string_outline(_police, origine, chiffre.texte, HORIZONTAL_ALIGNMENT_LEFT, -1,
			chiffre.taille, _contour(chiffre.taille), Color(0.0, 0.0, 0.0, opacite))
		_dessin.draw_string(_police, origine, chiffre.texte, HORIZONTAL_ALIGNMENT_LEFT, -1,
			chiffre.taille, Color(chiffre.couleur, opacite))
	_dessin.draw_set_transform(Vector2.ZERO)


# Godot fabrique l'image d'un caractère la première fois qu'il l'écrit : on les écrit
# tous à l'ouverture de la carte, invisibles, et le premier coup ne coûte rien de plus.
func _preparer_les_caracteres() -> void:
	for genre: String in reglages["styles"]:
		var corps := maxi(roundi(float(reglages["styles"][genre]["taille"]) * taille()), 1)
		var texte: String = "0123456789!" + reglages["milliers"] if genre != "mot" else "".join(reglages["mots"].values())
		if _habit != null:  # invisibles eux aussi : l'opacité est à zéro
			_habit.dessiner(texte, genre, corps, 0.0, 0.0)
			continue
		_dessin.draw_string_outline(_police, Vector2(0.0, corps), texte, HORIZONTAL_ALIGNMENT_LEFT, -1,
			corps, _contour(corps), Color.TRANSPARENT)
		_dessin.draw_string(_police, Vector2(0.0, corps), texte, HORIZONTAL_ALIGNMENT_LEFT, -1,
			corps, Color.TRANSPARENT)


func _contour(corps: int) -> int:
	return maxi(roundi(corps * CONTOUR), 3)


# --- Journal de partie ------------------------------------------------------------

func _vider_le_bilan() -> void:
	_silence = 0.0
	_bilan = {"chiffres": 0, "mots": 0, "additionnes": 0, "repris": 0, "ensemble": 0,
		"plus_gros": 0, "sort": "aucun"}


# Une ligne à la fin d'un combat, jamais une par coup.
func _ecrire_le_bilan() -> void:
	if _bilan["chiffres"] + _bilan["mots"] > 0:
		var texte := "affichés : %d chiffres, %d mots, %d coups additionnés, au plus %d ensemble, le plus gros %d (%s)" % [
			_bilan["chiffres"], _bilan["mots"], _bilan["additionnes"], _bilan["ensemble"],
			_bilan["plus_gros"], _bilan["sort"]]
		if _bilan["repris"] > 0:
			texte += " ; réserve trop petite, %d effacés trop tôt" % _bilan["repris"]
		get_node("/root/Debug").noter("chiffres", texte)
	_vider_le_bilan()
