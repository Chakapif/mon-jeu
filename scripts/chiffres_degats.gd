extends CanvasLayer
## =============================================================================
## chiffres_degats.gd — Les dégâts que fait le héros, au-dessus de l'ennemi
## =============================================================================
## Système « chiffres_degats » (data/systemes.json), créé par main.gd. Il écoute le
## signal coup_donne de l'autoload Joueur, et ne fait que montrer. Réglages :
## data/chiffres_degats.json. Avec les styles et sans ce système (Jeanzantest), il
## n'écrit que les coups critiques. Le coup qui tue écrit la vie qui restait, ou toute
## sa force (système « coup_mortel_entier »).
##
## Tout est dessiné par un seul nœud : un coup n'en crée aucun. Les chiffres
## viennent d'une réserve faite au départ ; vide, le plus ancien est repris.
## Dessinés sur l'écran et pas dans le monde : même taille de loin comme de près.

const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const DragonCible := preload("res://scripts/dragon_cible.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const CHEMIN := "res://scripts/bdd/data/chiffres_degats.json"
const COUP_AUTOMATIQUE := "auto_attaque"
const COUP_DU_LOUP := "morsure du loup"  # loup.gd, COUP
const CONTOUR := 0.22        # épaisseur du bord noir, en part de la taille
const ELAN_S := 0.1          # il naît plus gros, et reprend sa taille
const ELAN := 0.35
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


## Un chiffre de la réserve.
class Chiffre:
	var actif := false
	var cible: Node3D
	var genre := ""      # « auto », « sort » ou « mot » : ne s'additionne qu'au même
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
var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))

var _reserve: Array[Chiffre] = []
var _actifs: Array[Chiffre] = []  # du plus ancien au plus récent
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
	_dessin = Control.new()
	_dessin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dessin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dessin.draw.connect(_dessiner)
	add_child(_dessin)
	_vider_le_bilan()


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
	var chiffre := _en_cours(cible, genre)
	if chiffre == null:
		chiffre = _prendre()
		chiffre.cible = cible
		chiffre.genre = genre
		chiffre.fort = false
		chiffre.critique = false
		chiffre.total = 0
		chiffre.age = 0.0
		chiffre.place = Vector2.INF
		chiffre.ecran = Vector2.INF
		chiffre.ancre = _au_dessus_de(cible)
		_bilan["mots" if mot != "" else "chiffres"] += 1
	else:
		_bilan["additionnes"] += 1
	chiffre.ajoute_a = chiffre.age
	chiffre.total += nombre
	chiffre.fort = chiffre.fort or tue or mot == "" and evite == "" and _est_gros(cible, chiffre.total)
	chiffre.critique = chiffre.critique or critique and mot == ""
	chiffre.en_vol = mot == "" and cible is DragonCible and cible.fois > 1.0
	_habiller(chiffre, mot)
	_silence = 0.0
	if chiffre.total > _bilan["plus_gros"]:
		_bilan["plus_gros"] = chiffre.total
		_bilan["sort"] = sort
	_bilan["ensemble"] = maxi(_bilan["ensemble"], _actifs.size())


## De la vie rendue au héros, déjà regroupée par qui la rend : « +N », en vert, au-dessus de
## [param cible]. Montrée même quand seuls les critiques s'écrivent.
func soin(cible: Node3D, montant: int) -> void:
	if montant <= 0:
		return
	var chiffre := _prendre()
	chiffre.cible = cible
	chiffre.genre = "soin"
	chiffre.fort = false
	chiffre.critique = false
	chiffre.en_vol = false
	chiffre.total = montant
	chiffre.age = 0.0
	chiffre.ajoute_a = 0.0
	chiffre.place = Vector2.INF
	chiffre.ecran = Vector2.INF
	chiffre.ancre = _au_dessus_de(cible)
	_habiller(chiffre, "+%d" % montant)
	_silence = 0.0
	_bilan["chiffres"] += 1


func _est_gros(cible: Node3D, total: int) -> bool:
	var personnage: Personnage = cible.get("personnage")
	return personnage != null and total >= personnage.obtenir_pv_max() * float(reglages["gros_coup_part"])


# Le chiffre déjà affiché auquel ce coup s'additionne, ou null.
func _en_cours(cible: Node3D, genre: String) -> Chiffre:
	for chiffre in _actifs:
		if chiffre.cible == cible and chiffre.genre == genre \
				and chiffre.age - chiffre.ajoute_a <= float(reglages["regrouper_s"]):
			return chiffre
	return null


func _prendre() -> Chiffre:
	for chiffre in _reserve:
		if not chiffre.actif:
			chiffre.actif = true
			_actifs.append(chiffre)
			return chiffre
	var ancien: Chiffre = _actifs.pop_front()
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
	chiffre.texte = mot if mot != "" else str(chiffre.total) + ("!" if chiffre.critique and _habit == null else "")
	chiffre.taille = maxi(roundi(float(style["taille"]) * taille()), 1)
	chiffre.couleur = Color(str(style["couleur"]))
	chiffre.largeur = _police.get_string_size(
		chiffre.texte, HORIZONTAL_ALIGNMENT_LEFT, -1, chiffre.taille).x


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
	if _actifs.is_empty():
		_silence += delta
		if _silence >= float(reglages["bilan_apres_s"]):
			_ecrire_le_bilan()
		return
	var camera := get_viewport().get_camera_3d()
	var duree := float(reglages["duree_s"])
	var i := 0
	while i < _actifs.size():
		var chiffre := _actifs[i]
		chiffre.age += delta
		# Un coup additionné le garde lisible : il vit encore une demi-durée après.
		if chiffre.age >= maxf(duree, chiffre.ajoute_a + duree / 2.0):
			chiffre.actif = false
			chiffre.cible = null
			_actifs.remove_at(i)
			continue
		_placer(chiffre, camera, i)
		i += 1
	_dessin.queue_redraw()


# De 0 (il naît) à 1 (il disparaît).
func _part(chiffre: Chiffre) -> float:
	var duree := float(reglages["duree_s"])
	return chiffre.age / maxf(duree, chiffre.ajoute_a + duree / 2.0)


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
	base.y -= montee * (1.0 - pow(1.0 - _part(chiffre), 2.0))
	if chiffre.place == Vector2.INF:
		_choisir_la_place(chiffre, base + tremble, rang, chiffre.taille + BORD + montee + tremble.y)
	chiffre.ecran = base + tremble + chiffre.place
	chiffre.cadre = _cadre(chiffre.ecran, chiffre)


# De combien de pixels l'écran qui tremble déplace [param ou] (secousse_camera.gd). Le bord de
# l'écran retient le chiffre, pas la barre de vie : sans en tenir compte, elle remonte dessus.
func _secousse(camera: Camera3D, ou: Vector3) -> Vector2:
	if not CombatsDynamiques.actifs():
		return Vector2.ZERO
	var decalage := camera.global_basis * Vector3(camera.h_offset, camera.v_offset, 0.0)
	return camera.unproject_position(ou) - camera.unproject_position(ou + decalage)


# La première place libre parmi les chiffres déjà posés. [param haut] : au-dessus, il
# sortirait de l'écran en montant.
func _choisir_la_place(chiffre: Chiffre, base: Vector2, rang: int, haut: float) -> void:
	var pas := Vector2(chiffre.largeur + ESPACE + 1.0, chiffre.taille)
	chiffre.place = Vector2.ZERO
	for place in PLACES:
		if place.y < 0.0 and base.y + place.y * pas.y < haut:
			continue
		var cadre := _cadre(base + place * pas, chiffre)
		var libre := true
		for autre in rang:
			if _actifs[autre].ecran != Vector2.INF and cadre.intersects(_actifs[autre].cadre):
				libre = false
				break
		if libre:
			chiffre.place = place * pas
			return


func _cadre(bas: Vector2, chiffre: Chiffre) -> Rect2:
	var largeur := chiffre.largeur + ESPACE
	return Rect2(bas.x - largeur / 2.0, bas.y - chiffre.taille * 0.8, largeur, chiffre.taille * 0.85)


func _dessiner() -> void:
	if not _caracteres_prets:
		_caracteres_prets = true
		_preparer_les_caracteres()
	if _habit != null:
		_habit.mesurer(reglages["styles"], taille())
	for chiffre in _actifs:
		if chiffre.ecran == Vector2.INF:
			continue
		var opacite := minf((1.0 - _part(chiffre)) / EFFACEMENT, 1.0)
		var echelle: float = 1.0 + (ELAN if _habit == null else _habit.elan) * maxf(1.0 - (chiffre.age - chiffre.ajoute_a) / ELAN_S, 0.0)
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
		var texte := "0123456789" if genre != "mot" else "".join(reglages["mots"].values())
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
