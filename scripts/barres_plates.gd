extends CanvasLayer
## =============================================================================
## barres_plates.gd — Les barres de vie des ennemis, à plat sur l'écran
## =============================================================================
## Système « barres_plates » (carte d'essai, grand siège), posé par main.gd. Un seul nœud
## dessine toutes les barres, en 2D ; les barres 3D d'avant (barre_vie_ennemi.gd) ne sont
## plus dessinées : elles ne donnent que leur place au-dessus de la tête et disent si
## l'ennemi en a une (vivant, à combattre, pas un boss dont la vie est en haut).
##
## - Deux barres ne se chevauchent pas, et chacune reste près de sa tête (voir _empiler) :
##   « frequence_hz » fois par seconde, elles se placent par importance ; trop nombreuses,
##   les moins importantes deviennent un trait mince ou s'effacent. La poussée suit d'image en
##   image (« pas_max_px ») : pas d'à-coups. Les chiffres de dégâts passent devant (calque).
## - Clic gauche sur une barre (zone élargie de « marge_clic_px ») : l'ennemi devient la
##   cible (ciblage.gd), y compris quand son corps est masqué par un voisin. Le clic s'arrête
##   ici : la vue et l'arme n'en savent rien. Le clic droit, la molette et le glissé passent.
##   Une fenêtre ouverte (HUD, dialogue, carte) coupe ces clics.
## - La cible : plus grande, bordée de clair ; les autres plus discrètes ; au survol, un
##   liseré. La vie en %, le gros coup qui se prépare (doré : à parer, rouge : à fuir,
##   les couleurs de controles.json) et les malédictions du héros posées sur lui, avec
##   le temps qui reste.
## - Pas de barre sur un corps, un boss, à travers un mur ni au-delà de « distance_max_m » :
##   plus l'ennemi est loin, plus la barre est petite, jusqu'à partir en fondu.
## Tailles, distances et couleurs : barres_plates.json. Au journal (« barres ») : la cible
## prise par une barre, le clic refusé, le nombre de barres quand il change.
##
## Système « noms_au_dessus » (le même nœud, le même dessin, le même empilement) : le nom des
## gens (groupe « pnj_amicaux ») au-dessus de leur tête, couleur parchemin, sans barre. Jusqu'à
## « distance_max_m » de « noms », fondu au loin ; caché derrière un mur, quand on lui parle
## ou l’œil dans la lunette du fusil. Cliquer le nom revient à cliquer la personne :
## dialogue.gd demande personne_sous() avant son rayon. Une case dans Options les cache
## (user://reglages.cfg, comme les images par seconde). Un nom que l'histoire cache encore :
## « tus » de barres_plates.json dit pendant quelles étapes de l'histoire quelqu'un tait son nom
## (Maëlle, « une femme » jusqu'à ses premiers mots) ; la méta « nom_montre » du PNJ passe avant son nom.
##
## D'autres effets sous la barre : un nœud du groupe GROUPE_EFFETS avec
## effets_sur(ennemi) -> [{"icone": Texture2D, "reste": s, "duree": s}].

const SYSTEME := "barres_plates"
const SYSTEME_NOMS := "noms_au_dessus"
const CLE_NOMS := "noms_au_dessus"      # dans user://reglages.cfg
const CASES_NOMS := &"cases_noms_au_dessus"
const ReglagesImage := preload("res://scripts/reglages_image.gd")
const DONNEES := "res://scripts/bdd/data/barres_plates.json"
const NOM := "BarresPlates"
const GROUPE := &"barres_plates"
const GROUPE_EFFETS := &"effets_sur_ennemis"
## Ce que devient une barre à l'empilement.
const PLEINE := 0
const MINCE := 1
const CACHEE := 2
const ORIGINE := "appelé par une action d'essai"  # comme actions_essai.gd : /ennemis_retirer les reprend
const Coulisses := preload("res://scripts/coulisses.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Calques := preload("res://scripts/calques.gd")
const Tisseombre := preload("res://scripts/tisseombre.gd")
const Histoire := preload("res://scripts/histoire/histoire.gd")
const Ennemi := preload("res://scripts/ennemi.gd")


## Une barre : ce qui se calcule à chaque passe et ce qui glisse à chaque image.
class Barre:
	var ennemi: Node3D
	var ancre: Node3D        # sa BarreVie : la place au-dessus de la tête
	var montree := false     # à cette passe : à l'écran, assez près, sans mur devant
	var mur := false         # un mur entre la caméra et la barre, au dernier rayon
	var rayon_passe := -1000 # la passe du dernier rayon
	var nouvelle := true
	var est_cible := false   # à la dernière passe : sa taille le suit
	var ecran := Vector2.ZERO
	var y_passe := 0.0       # la place de l'ancre à la passe, pour l'ordre
	var poussee := 0.0       # vers le haut, en pixels, à l'image
	var poussee_visee := 0.0
	var cote := 0.0          # de côté, en pixels, à l'image
	var ecran_passe := Vector2.ZERO  # l'ancre à l'écran, à la passe
	var place_ecran := Vector2.INF   # l'ancre à l'écran au dernier empilement
	var place_taille := Vector2.ZERO # sa taille pleine au dernier empilement
	var place_taille_finale := Vector2.ZERO  # pleine ou mince, ce qu'il a choisi
	var place_seau := -1             # son rang d'importance (cible, nom, attaquant, autre)
	var place_cible := false
	var monde_vu := Vector3.INF      # l'ancre dans le monde, à la dernière image refaite
	var rayon_depuis := Vector3.INF  # la caméra au dernier rayon
	var rayon_vers := Vector3.INF    # l'ancre au dernier rayon
	var revoir_passe := 0            # trop loin : rien à revoir avant cette passe
	var geo := ""                    # le verdict de place (loin, derrière, hors de l'écran) à la passe d'avant
	var geo_passe := -1
	var geo_point := Vector3.INF
	var geo_cible := false
	var immobile := false            # rien n'a bougé depuis la passe d'avant : mêmes distance et taille
	var annonce: Node                # son CoupAnnonce, cherché une fois
	var opacite_place := 0.0         # selon la distance seule
	var perso: Object                # son personnage (la vie), cherché une fois
	var brute := false               # il a une hache à lever (coup_de_brute.gd)
	var coulisses := false           # en coulisses, revu toutes les « coulisses_passes » passes
	var coulisses_passe := -1000
	var cote_vise := 0.0
	var echelle := 1.0
	var opacite := 0.0
	var opacite_visee := 0.0
	var pv := -1
	var part := 1.0
	var texte := ""          # « 78 % », refait quand la vie change
	var taille := Vector2.ZERO  # le bloc entier (effets, vie, coup)
	var rect := Rect2()      # le bloc dessiné, à cette image
	var vie := Rect2()       # la barre de vie seule
	var coup := {}           # {"part", "parable", "nom"} ; vide : rien ne se prépare
	var effets: Array = []   # [{"icone", "reste", "duree"}]
	var nom := false         # le nom d'un des gens, sans barre de vie
	var forme := 2           # PLEINE (0), MINCE (1) ou CACHEE (2), à la dernière passe
	var rang := 0.0          # son importance, pour l'ordre de placement
	var distance := 0.0      # de la caméra, à la passe
	var hauteur := 0.0       # au-dessus de l'ancre, en mètres
	var etiquette := ""      # le nom écrit
	var largeur_texte := 0.0

	func point() -> Vector3:
		return ancre.global_position + Vector3.UP * hauteur


## Le nœud qui dessine et qui reçoit la souris.
class Dessin extends Control:
	var maitre: CanvasLayer

	func _draw() -> void:
		maitre._dessiner(self)

	func _has_point(point: Vector2) -> bool:
		return maitre._clic_possible() and maitre.barre_sous(point) != null

	func _gui_input(evenement: InputEvent) -> void:
		maitre._sur_clic(evenement)


var reglages: Dictionary
var dessin := Dessin.new()
var survolee: Barre = null

var _barres := {}          # id de l'ennemi -> Barre
var _ordre: Array = []     # les barres montrées, de la plus basse à la plus haute
var _passe := 0
var _depuis := INF         # secondes depuis la dernière passe
var _clic_pris := false    # l'appui était pour une barre : le relâchement aussi
var _nombre_note := -1
var _depuis_note := INF
var _couleurs := {}
var _police: Font
var _icones := {}          # chemin -> Texture2D
var _barres_allumees := false
var _noms_allumes := false
var _noms_voulus := true   # la case d'Options
var _noms_note := -1
var _tisse: Node           # le Tisseombre, cherché une fois par passe
var _actives: Array = []   # celles qui se voient ou s'effacent : les seules qui glissent
var _deja_placees := {}    # id -> vrai, l'ensemble du dernier empilement
var empilements := 0       ## empilements refaits (les tests et l'outil de mesure les comptent)
var empilements_gardes := 0  ## passes où rien n'avait bougé l'une par rapport à l'autre
var _r := {}               # les réglages lus à chaque image, en nombres
var _change := false       # cette passe a changé une place, une taille ou ce qui est écrit
var _sale := true          # il faut redessiner
var _souris := Vector2.INF
var _vue := Transform3D()  # la caméra à la dernière image : si rien n'a bougé, rien n'est refait
var _fov := 0.0
var _taille_vue := Vector2.ZERO
var _liste_dessin: Array = []  # l'ordre du dessin : celles qui s'effacent, les autres, la cible
var _requete := PhysicsRayQueryParameters3D.new()
var _exclus: Array[RID] = []
var _lunette := false
var dessin_us := 0         ## temps passé à dessiner, en microsecondes (l'outil de mesure le lit)
var dessins_faits := 0     ## images redessinées
var chronometre := false   ## vrai : le temps de chaque partie s'ajoute dans [member chrono]
var chrono := {}           ## partie -> microsecondes (l'outil de mesure les lit)
var _top := 0
var _vue_passe := Transform3D()  # la caméra à la passe d'avant
var _fov_passe := 0.0
var _taille_passe := Vector2.ZERO
var _vue_bougee := true
var _souris_vue := Vector2.INF   # la souris, suivie par ses mouvements (la demander au système coûte cher)
var _tisse_ok := false
var _coulisses := StringName(Coulisses.GROUPE)
var _case_px := 0.0
var _case_cible_px := 0.0
var _haut_px := 0.0
var _haut_cible_px := 0.0
var _larg_px := 0.0
var _larg_cible_px := 0.0
var _inc_px := 0.0
var _inc_cible_px := 0.0
var _hors_ecran := 0.0
var _bonus := 0.0
var _ecart := 0.0
var _ecart_mince := 0.0
var _pleines_max := 0
var _poussee_max := 0.0
var _mince_part := 0.0
var _mince_px := 0.0
var _cote_part := 0.0
var _descente := 0.0
var _max_cible := 0.0
const SANS_EFFET: Array = []
const RANGS := [0.0, 10000.0, 50000.0, 100000.0]  # par seau (voir _seau)
const ATTAQUES := [Ennemi.Etat.POURSUITE, Ennemi.Etat.ATTAQUE, Ennemi.Etat.TOUCHE]
var _fournisseurs: Array = []


## Vrai si la carte dessine les barres à plat.
static func actif() -> bool:
	return _allume(SYSTEME)


## Vrai si la carte écrit le nom des gens au-dessus d'eux.
static func noms_actifs() -> bool:
	return _allume(SYSTEME_NOMS)


static func _allume(systeme: String) -> bool:
	return Catalogue.a_un_systeme(systeme) and Catalogue.systeme_actif(systeme)


## La personne dont le nom est sous ce point de l'écran, ou null (dialogue.gd, au clic).
static func personne_sous(depuis: Node, point: Vector2) -> Node3D:
	var barres := depuis.get_tree().get_first_node_in_group(GROUPE)
	return barres.nom_sous(point) if barres != null else null


## Le nom voulu ou non dans Options (vrai sans réglage gardé).
static func noms_voulus() -> bool:
	var fichier := ConfigFile.new()
	if ReglagesImage.chemin_reglages == "" or fichier.load(ReglagesImage.chemin_reglages) != OK:
		return true
	return fichier.get_value(ReglagesImage.SECTION, CLE_NOMS, true) != false


## La case d'Options (menu_pause.gd) ; toutes disent la même chose.
static func case_des_noms() -> CheckBox:
	var coche := CheckBox.new()
	coche.name = "CaseNoms"
	coche.text = "Le nom des gens au-dessus de leur tête"
	coche.button_pressed = noms_voulus()
	coche.focus_mode = Control.FOCUS_NONE
	coche.add_to_group(CASES_NOMS)
	coche.toggled.connect(func(oui: bool) -> void: coche.get_tree().call_group(GROUPE, "montrer_les_noms", oui))
	return coche


func _init() -> void:
	name = NOM
	add_to_group(GROUPE)


func _ready() -> void:
	reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	_barres_allumees = actif()
	for cle: String in ["frequence_hz", "vitesse_glissement", "pas_max_px", "fondu_s", "case_effet_cible_px",
			"case_effet_px", "hauteur_cible_px", "hauteur_px", "garde_empilement_px", "rayon_bouge_m", "rayon_age_passes",
			"distance_pleine_m", "distance_max_m", "distance_fondu_m", "coulisses_passes", "echelle_loin", "opacite_autres", "largeur_cible_px",
			"largeur_px", "incantation_cible_px", "incantation_px", "loin_marge_m"]:
		_r[cle] = float(reglages[cle])
	_case_px = _r["case_effet_px"]
	_case_cible_px = _r["case_effet_cible_px"]
	_haut_px = _r["hauteur_px"]
	_haut_cible_px = _r["hauteur_cible_px"]
	_larg_px = _r["largeur_px"]
	_larg_cible_px = _r["largeur_cible_px"]
	_inc_px = _r["incantation_px"]
	_inc_cible_px = _r["incantation_cible_px"]
	_hors_ecran = float(reglages["hors_ecran_px"])
	_bonus = float(reglages["bonus_garde_m"])
	_ecart = float(reglages["ecart_px"])
	_ecart_mince = float(reglages["ecart_mince_px"])
	_pleines_max = int(reglages["pleines_max"])
	_poussee_max = float(reglages["poussee_max_hauteurs"])
	_mince_part = float(reglages["mince_largeur_part"])
	_mince_px = float(reglages["mince_px"])
	_cote_part = float(reglages["cote_part"])
	_descente = float(reglages["descente_max_hauteurs"])
	_max_cible = float(reglages["distance_max_cible_m"])
	_noms_allumes = noms_actifs()
	_noms_voulus = noms_voulus()
	layer = int(reglages["calque"])
	for cle: String in reglages["couleurs"]:
		_couleurs[cle] = Color(str(reglages["couleurs"][cle]))
	var annonces: Dictionary = Catalogue.reglages_controles().get("annonces", {})
	_couleurs["parable"] = Color(str(annonces.get("parable", "#ffd21f")))
	_couleurs["imparable"] = Color(str(annonces.get("imparable", "#ff1408")))
	dessin.name = "Dessin"
	dessin.maitre = self
	dessin.mouse_filter = Control.MOUSE_FILTER_PASS
	dessin.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dessin)
	_police = dessin.get_theme_default_font()
	Commandes.ajouter("barres_essai", "douze squelettes serrés devant le héros, pour essayer les barres de vie à plat",
		_commande_essai)
	get_node("/root/Debug").noter("barres", "barres à plat %s, noms des gens %s : un seul dessin pour tous, %d passes par seconde"
		% ["allumées" if _barres_allumees else "éteintes", ("montrés" if _noms_voulus else "cachés dans Options")
		if _noms_allumes else "éteints", int(reglages["frequence_hz"])])


## La case d'Options : les noms se montrent ou se cachent, et le choix est gardé.
func montrer_les_noms(oui: bool) -> void:
	_noms_voulus = oui
	get_tree().call_group(CASES_NOMS, "set_pressed_no_signal", oui)
	get_node("/root/Debug").noter("barres", "noms des gens : %s (Options)" % ("montrés" if oui else "cachés"))
	if ReglagesImage.chemin_reglages == "":
		return
	var fichier := ConfigFile.new()
	var erreur := fichier.load(ReglagesImage.chemin_reglages)
	if erreur != OK and erreur != ERR_FILE_NOT_FOUND:
		push_warning("reglages.cfg illisible : le choix des noms n'est pas gardé")
		return
	fichier.set_value(ReglagesImage.SECTION, CLE_NOMS, oui)
	fichier.save(ReglagesImage.chemin_reglages)


func _exit_tree() -> void:
	Commandes.oublier("barres_essai")


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	_depuis += delta
	_depuis_note += delta
	_change = false
	var passe: bool = _depuis >= 1.0 / float(_r["frequence_hz"])
	if passe:
		_depuis = 0.0
		_placer(camera)
	_chrono("")
	_glisser(camera, delta, _change)
	_chrono("glissement")
	_sale = _sale or _change
	# Le survol : quand la souris bouge, ou à chaque passe si les barres ont bougé dessous.
	var souris := _souris_vue
	if souris != _souris or passe and _sale:
		_souris = souris
		var avant := survolee
		survolee = barre_sous(souris) if _clic_possible() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED else null
		_sale = _sale or survolee != avant
	if _sale:
		_sale = false
		dessin.queue_redraw()
	_chrono("souris et dessin demandé")


# --- Chaque passe : qui a une barre, à quelle taille, poussée de combien -------------

# Le temps depuis le dernier appel s'ajoute à [param partie] ("" : on part de maintenant).
func _chrono(partie: String) -> void:
	if not chronometre:
		return
	var t := Time.get_ticks_usec()
	if partie != "":
		chrono[partie] = int(chrono.get(partie, 0)) + t - _top
	_top = t


func _placer(camera: Camera3D) -> void:
	_chrono("")
	_passe += 1
	var cible := _cible()
	_tisse = get_tree().get_first_node_in_group(Tisseombre.GROUPE)
	_fournisseurs = get_tree().get_nodes_in_group(GROUPE_EFFETS)
	_tisse_ok = is_instance_valid(_tisse) and _tisse.has_method(&"reste_de_malediction")
	var rayons := int(reglages["rayons_par_passe"])
	_lunette = _noms_allumes and _dans_la_lunette()
	if camera != null:
		_vue_bougee = camera.global_transform != _vue_passe or camera.fov != _fov_passe or dessin.size != _taille_passe
		_vue_passe = camera.global_transform
		_fov_passe = camera.fov
		_taille_passe = dessin.size
	_exclus.clear()
	for joueur: Node in get_tree().get_nodes_in_group("joueur"):
		if joueur is CollisionObject3D:
			_exclus.append(joueur.get_rid())
	for ennemi: Node in (get_tree().get_nodes_in_group("ennemis") if _barres_allumees else []):
		var cle := ennemi.get_instance_id()
		if _barres.has(cle):
			continue
		var ancre := ennemi.get_node_or_null("BarreVie") as Node3D
		if ancre != null and ennemi is Node3D:
			var neuve := Barre.new()
			neuve.ennemi = ennemi
			neuve.ancre = ancre
			neuve.annonce = ennemi.get_node_or_null("CoupAnnonce")
			neuve.perso = ennemi.get(&"personnage")
			neuve.brute = &"coup_leve" in ennemi
			_barres[cle] = neuve
	for gens: Node in (get_tree().get_nodes_in_group("pnj_amicaux") if _noms_allumes else []):
		var cle := gens.get_instance_id()
		if gens is Node3D and not _barres.has(cle):
			var neuve := Barre.new()
			neuve.ennemi = gens
			neuve.ancre = gens
			neuve.nom = true
			neuve.hauteur = float(reglages["noms"]["hauteur_m"])
			_barres[cle] = neuve
	_chrono("collecte")
	var montrees: Array = []
	# Les rayons d'abord pour les barres jamais vérifiées, puis les plus anciens.
	var a_verifier: Array = []
	for cle: int in _barres.keys():
		var barre: Barre = _barres[cle]
		if not is_instance_valid(barre.ennemi) or not barre.ennemi.is_inside_tree():
			if barre.opacite > 0.0:
				_noter_retiree(barre, "disparu")
			_barres.erase(cle)
			continue
		if barre.revoir_passe > _passe and barre.ennemi != cible:
			continue  # encore loin, il n'a pas pu arriver
		var avant := barre.opacite_visee > 0.0
		var pourquoi := _sans_barre(barre, camera, cible)
		if pourquoi != "":
			barre.montree = false
			barre.opacite_visee = 0.0
			_change = _change or avant
			if avant and pourquoi == "mort":
				_noter_retiree(barre, pourquoi)
			continue
		a_verifier.append(barre)
	_chrono("tri")
	# Un rayon seulement pour ce qui a bougé, ce qui était derrière un mur, ou ce qui n'a pas
	# été vérifié depuis « rayon_age_passes » passes.
	var bouge: float = _r["rayon_bouge_m"]
	var age := int(_r["rayon_age_passes"])
	var depuis := camera.global_position if camera != null else Vector3.ZERO
	var a_tirer: Array = a_verifier.filter(func(b: Barre) -> bool: return b.rayon_passe < 0 or b.mur \
		or _passe - b.rayon_passe >= age or b.rayon_depuis.distance_to(depuis) > bouge \
		or b.rayon_vers.distance_to(b.point()) > bouge)
	a_tirer.sort_custom(func(a: Barre, b: Barre) -> bool: return a.rayon_passe < b.rayon_passe)
	for barre: Barre in a_tirer.slice(0, rayons):
		var vers := barre.point()
		var mur := not _voit(camera, depuis, vers, barre.ennemi)
		_change = _change or mur != barre.mur or barre.rayon_passe < 0
		barre.rayon_passe = _passe
		barre.rayon_depuis = depuis
		barre.rayon_vers = vers
		barre.mur = mur
	_chrono("rayons")
	for barre: Barre in a_verifier:
		if barre.rayon_passe < 0 or barre.mur:
			_change = _change or barre.opacite_visee > 0.0
			barre.montree = false
			barre.opacite_visee = 0.0
			continue
		barre.montree = true
		if barre.nom:
			_mesurer_le_nom(barre, camera)
		else:
			_mesurer(barre, camera, barre.ennemi == cible)
		montrees.append(barre)
	_chrono("mesures")
	_empiler(montrees)
	_chrono("empilement")
	montrees = montrees.filter(func(b: Barre) -> bool: return b.forme != CACHEE)
	# Ne glissent et ne se dessinent que celles qui se voient ou s'effacent encore.
	var actives: Array = _barres.values().filter(func(b: Barre) -> bool: return b.opacite > 0.0 or b.opacite_visee > 0.0)
	if actives != _actives:
		_change = true
	_actives = actives
	var liste: Array = _actives.filter(func(b: Barre) -> bool: return not b.montree)  # elles s'effacent
	var cibles: Array = []
	for barre: Barre in montrees:
		(cibles if barre.est_cible else liste).append(barre)
	_liste_dessin = liste + cibles
	var noms := montrees.filter(func(b: Barre) -> bool: return b.nom).size()
	if noms != _noms_note and _depuis_note >= float(reglages["journal_nombre_s"]):
		_noms_note = noms
		get_node("/root/Debug").noter("barres", "noms à l'écran : %d" % noms)
	var vies := montrees.size() - noms
	if vies != _nombre_note and _depuis_note >= float(reglages["journal_nombre_s"]):
		_nombre_note = vies
		_depuis_note = 0.0
		get_node("/root/Debug").noter("barres", "barres à l'écran : %d" % vies)
	_chrono("fin de passe")


# "" si l'ennemi a une barre à cette passe, sinon pourquoi pas.
func _sans_barre(barre: Barre, camera: Camera3D, cible: Node3D) -> String:
	if barre.nom:
		return _sans_nom(barre, camera)
	var ennemi := barre.ennemi
	if ennemi.has_method(&"est_vivant") and not ennemi.est_vivant():
		return "mort"
	if camera == null:
		return "sans caméra"
	var geo := _place_de(barre, camera, ennemi == cible)
	if geo != "":
		return geo
	if not barre.ancre.visible or not ennemi.is_visible_in_tree():
		return "sans barre"  # barre_vie_ennemi.gd : vie à 0, épargné, vie en haut de l'écran
	if _passe - barre.coulisses_passe >= int(_r["coulisses_passes"]):
		barre.coulisses = _en_coulisses(ennemi)
		barre.coulisses_passe = _passe
	if ennemi.is_in_group(&"boss") or ennemi.has_meta(&"barre_en_haut") or barre.coulisses:
		return "boss"
	return ""


# Loin, derrière, hors de l'écran, ou "" ; gardé tel quel si ni l'ancre ni la caméra n'ont
# bougé depuis la passe d'avant (alors [member Barre.immobile]).
func _place_de(barre: Barre, camera: Camera3D, est_cible: bool) -> String:
	var ou := barre.point()
	barre.immobile = not _vue_bougee and ou == barre.geo_point and barre.geo_passe == _passe - 1 and barre.geo_cible == est_cible
	barre.geo_passe = _passe
	if barre.immobile:
		return barre.geo
	barre.geo_point = ou
	barre.geo_cible = est_cible
	barre.geo = _calculer_place(barre, camera, ou, est_cible)
	return barre.geo


func _calculer_place(barre: Barre, camera: Camera3D, ou: Vector3, est_cible: bool) -> String:
	var loin := camera.global_position.distance_to(ou)
	barre.distance = loin
	var au_plus: float = _max_cible if est_cible else float(_r["distance_max_m"])
	if barre.nom:
		au_plus = float(reglages["noms"]["distance_max_m"])
	if loin > au_plus:
		# Revu dans une passe par « loin_marge_m » de trop : ni lui ni la caméra ne vont si vite.
		barre.revoir_passe = _passe + mini(int((loin - au_plus) / _r["loin_marge_m"]), 8)
		return "loin"
	if camera.is_position_behind(ou):
		return "derrière"
	barre.ecran_passe = camera.unproject_position(ou)
	if not dessin.get_rect().grow(_hors_ecran).has_point(barre.ecran_passe):
		return "hors de l'écran"
	return ""


# Comme Coulisses.y_est, avec le nom du groupe gardé.
func _en_coulisses(noeud: Node) -> bool:
	while noeud != null:
		if noeud.is_in_group(_coulisses):
			return true
		noeud = noeud.get_parent()
	return false


# "" si ce nom se montre à cette passe, sinon pourquoi pas.
func _sans_nom(barre: Barre, camera: Camera3D) -> String:
	var gens := barre.ennemi
	if not _noms_voulus:
		return "cachés dans Options"
	if not gens.is_visible_in_tree() or _en_coulisses(gens):
		return "caché"
	if gens.get(&"en_dialogue") == true:
		return "en dialogue"
	if _lunette:
		return "lunette"
	if camera == null:
		return "sans caméra"
	var geo := _place_de(barre, camera, false)
	if geo != "":
		return geo
	var texte := _etiquette(gens)
	if texte != barre.etiquette and _police != null:
		barre.etiquette = texte
		barre.largeur_texte = _police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, int(reglages["noms"]["texte_px"])).x
		_change = true
	if texte == "":
		return "sans nom"
	return ""


func _etiquette(gens: Node) -> String:
	if _nom_tu(gens):
		return ""
	if gens.has_meta(&"nom_montre"):
		return str(gens.get_meta(&"nom_montre"))
	var donnees = gens.get("donnees")
	return str(donnees.get("nom", "")) if donnees is Dictionary else ""


# Vrai tant que l'histoire n'a pas dit qui c'est : « tus », id du PNJ -> ses étapes.
func _nom_tu(gens: Node) -> bool:
	var etapes: Array = reglages["noms"].get("tus", {}).get(str(gens.get("id_pnj")), [])
	var histoire: Node = Histoire.ici(self) if not etapes.is_empty() else null
	return histoire != null and histoire.deroulement != null and str(histoire.deroulement.etape_en_cours().get("id", "")) in etapes


func _dans_la_lunette() -> bool:
	var scene := get_tree().current_scene
	var facons := scene.get_node_or_null("FaconsDeJouer") if scene != null else null
	var soldat := facons.get_node_or_null("SoldatDuFutur") if facons != null else null
	return soldat != null and soldat.has_method("dans_la_lunette") and soldat.dans_la_lunette()


# Comme Explosion.voit, une requête gardée d'une passe à l'autre : les murs et les arbres,
# sans le héros ni celui que l'on regarde.
func _voit(camera: Camera3D, depuis: Vector3, vers: Vector3, cible: Node) -> bool:
	_requete.from = depuis
	_requete.to = vers
	_requete.collision_mask = Calques.OBSTACLES
	var exclus: Array[RID] = []
	exclus.append_array(_exclus)
	if cible is CollisionObject3D:
		exclus.append(cible.get_rid())
	_requete.exclude = exclus
	return camera.get_world_3d().direct_space_state.intersect_ray(_requete).is_empty()


func _mesurer_le_nom(barre: Barre, camera: Camera3D) -> void:
	var fiche: Dictionary = reglages["noms"]
	var loin := barre.distance
	var fondu := float(fiche["distance_fondu_m"])
	barre.opacite_visee = 1.0 - clampf((loin - fondu) / maxf(float(fiche["distance_max_m"]) - fondu, 0.01), 0.0, 1.0)
	barre.echelle = 1.0
	barre.taille = Vector2(ceilf(barre.largeur_texte) + 2.0 * float(fiche["marge_px"]), float(fiche["texte_px"]) + 4.0)
	barre.y_passe = barre.ecran_passe.y
	if barre.nouvelle:
		barre.ecran = barre.ecran_passe


func _mesurer(barre: Barre, _camera: Camera3D, est_cible: bool) -> void:
	if not barre.immobile:
		_mesurer_la_place(barre, est_cible)
	barre.opacite_visee = barre.opacite_place
	if not is_instance_valid(barre.perso):
		barre.perso = barre.ennemi.get(&"personnage")
	var personnage = barre.perso
	if personnage != null:
		var pv: int = personnage.obtenir_pv()
		if pv != barre.pv:
			barre.pv = pv
			barre.part = clampf(float(pv) / maxf(float(personnage.obtenir_pv_max()), 1.0), 0.0, 1.0)
			barre.texte = "%d %%" % ceili(barre.part * 100.0) if pv > 0 else "0 %"
			_change = true
	var coup := _coup_prepare(barre)
	var effets := _effets_sur(barre.ennemi)
	# Un coup qui se prépare, un effet qui s'écoule : redessinés quand ils avancent.
	_change = _change or coup != barre.coup or effets != barre.effets or est_cible != barre.est_cible
	barre.coup = coup
	barre.effets = effets
	barre.est_cible = est_cible
	barre.taille = _taille(barre, est_cible)
	barre.y_passe = barre.ecran_passe.y
	if barre.nouvelle:
		barre.ecran = barre.ecran_passe


# La taille et l'effacement selon la distance.
func _mesurer_la_place(barre: Barre, est_cible: bool) -> void:
	var loin := barre.distance
	var pleine: float = _r["distance_pleine_m"]
	var fin: float = _r["distance_max_m"]
	var t := clampf((loin - pleine) / maxf(fin - pleine, 0.01), 0.0, 1.0)
	barre.echelle = 1.0 if est_cible else lerpf(1.0, _r["echelle_loin"], t)
	var fondu: float = _r["distance_fondu_m"]
	var opacite: float = 1.0 if est_cible else float(_r["opacite_autres"]) \
		* (1.0 - clampf((loin - fondu) / maxf(fin - fondu, 0.01), 0.0, 1.0))
	barre.opacite_place = opacite


# Largeur et hauteur du bloc : les effets dessus, la vie, le coup dessous.
func _taille(barre: Barre, est_cible: bool) -> Vector2:
	var largeur := (_larg_cible_px if est_cible else _larg_px) * barre.echelle
	var hauteur := (_haut_cible_px if est_cible else _haut_px) * barre.echelle
	if not barre.coup.is_empty():
		hauteur += (_inc_cible_px if est_cible else _inc_px) * barre.echelle + 1.0
	if not barre.effets.is_empty():
		hauteur += (_case_cible_px if est_cible else _case_px) * barre.echelle + 2.0
	return Vector2(roundf(largeur), roundf(hauteur))


## L'empilement, à la manière des grandes extensions de barres : chacune reste près de sa
## tête, poussée au plus de « poussee_max_hauteurs » hauteurs de barre. Elles se placent dans
## l'ordre de ce qui compte : la cible, les noms, ceux qui attaquent le héros, puis les plus
## proches. Les « pleines_max » premières sont pleines ; les suivantes, ou celles qui ne
## trouvent pas de place pleine, deviennent un trait mince ; sans place, elles s'effacent.
## Celle qui était pleine garde « bonus_garde_m » d'avance : rien ne clignote d'une passe à
## l'autre.
##
## Si rien n'a bougé l'un par rapport à l'autre depuis le dernier empilement (les mêmes,
## de la même taille, chacun décalé de la même chose à « garde_empilement_px » près), les
## places restent : elles sont comptées par rapport à l'ancre.
func _empiler(montrees: Array) -> void:
	if _garder(montrees):
		empilements_gardes += 1
		return
	empilements += 1
	_change = true
	for barre: Barre in montrees:
		barre.place_seau = _seau(barre)
		barre.rang = _importance(barre) + (_bonus if barre.forme == PLEINE else 0.0)
	# Trié sans fonction de comparaison (bien plus vite) : (-rang, place dans la liste).
	var cles: Array[Vector2] = []
	for i in montrees.size():
		cles.append(Vector2(-montrees[i].rang, i))
	cles.sort()
	var ordre: Array = []
	for cle: Vector2 in cles:
		ordre.append(montrees[int(cle.y)])
	_ordre = ordre
	var ecart := _ecart
	var ecart_mince := _ecart_mince
	var pleines_max := _pleines_max
	var pleines := 0
	var posees: Array[Rect2] = []  # déjà placés, agrandis de leur écart
	_deja_placees.clear()
	for barre: Barre in ordre:
		_deja_placees[barre] = true
		barre.place_ecran = barre.ecran_passe
		barre.place_taille = barre.taille
		barre.place_cible = barre.est_cible
		var limite := _poussee_max * (_haut_px + ecart) * barre.echelle
		var bas := barre.y_passe
		var forme := CACHEE
		var bloc := Rect2()
		if barre.est_cible or barre.nom or pleines < pleines_max:
			bloc = _trouver_place(posees, barre.ecran_passe.x, bas, barre.taille, ecart, INF if barre.est_cible else limite)
			if bloc.size != Vector2.ZERO:
				forme = PLEINE
				pleines += 0 if barre.nom else 1
		if forme == CACHEE and not barre.nom:
			var mince := Vector2(roundf(barre.taille.x * _mince_part), _mince_px)
			bloc = _trouver_place(posees, barre.ecran_passe.x, bas, mince, ecart_mince, limite)
			if bloc.size != Vector2.ZERO:
				forme = MINCE
				barre.taille = mince
		barre.forme = forme
		barre.place_taille_finale = barre.taille
		if forme == CACHEE:
			barre.montree = false
			barre.opacite_visee = 0.0
			continue
		posees.append(bloc)
		barre.poussee_visee = bas - (bloc.end.y)
		barre.cote_vise = bloc.position.x + ecart_de(barre, ecart, ecart_mince) + barre.taille.x / 2.0 - barre.ecran_passe.x
		if barre.nouvelle:
			barre.poussee = barre.poussee_visee
			barre.cote = barre.cote_vise
			barre.nouvelle = false


# Vrai si les places du dernier empilement tiennent encore (voir _empiler).
func _garder(montrees: Array) -> bool:
	if montrees.size() != _deja_placees.size():
		return false
	var tolerance: float = _r["garde_empilement_px"]
	var decalage := Vector2.INF
	for barre: Barre in montrees:
		if not _deja_placees.has(barre) or barre.taille != barre.place_taille or barre.est_cible != barre.place_cible \
				or _seau(barre) != barre.place_seau:
			return false
		var d := barre.ecran_passe - barre.place_ecran
		if decalage == Vector2.INF:
			decalage = d
		elif absf(d.x - decalage.x) > tolerance or absf(d.y - decalage.y) > tolerance:
			return false
	for barre: Barre in montrees:
		barre.taille = barre.place_taille_finale  # la mince garde sa taille de trait
		if barre.forme == CACHEE:
			barre.montree = false
			barre.opacite_visee = 0.0
	return true


# Le bloc agrandi de [param ecart] le plus près de l'ancre (bas en [param bas]) qui ne touche
# aucun bloc posé, monté au plus de [param limite] pixels (descendu au plus de
# « descente_max_hauteurs » de sa hauteur : l'ancre est au-dessus de la tête), ou décalé de côté d'au plus
# « cote_part » de sa largeur ; Rect2() s'il n'y en a pas. Les hauteurs essayées : à l'ancre,
# puis juste au-dessus de chaque bloc posé autour ; à chaque hauteur, au milieu puis de côté.
func _trouver_place(posees: Array[Rect2], x: float, bas: float, taille: Vector2, ecart: float, limite: float) -> Rect2:
	var cote := roundf(taille.x * _cote_part)
	var gauche := x - taille.x / 2.0 - ecart
	var largeur := taille.x + ecart
	var hauteur := taille.y + ecart
	var descente := _descente * hauteur
	# Seuls comptent les blocs posés à côté, entre le plus haut et le plus bas essayé.
	var haut_max := bas - limite - hauteur
	var bas_max := bas + descente
	var droite := gauche + largeur + cote
	var a_gauche := gauche - cote
	var autour: Array[Rect2] = []
	for autre: Rect2 in posees:
		if autre.position.x < droite and a_gauche < autre.end.x and autre.end.y > haut_max and autre.position.y < bas_max:
			autour.append(autre)
	var essais: Array[float] = [bas]
	for autre: Rect2 in autour:
		if autre.position.y < bas and bas - autre.position.y <= limite:
			essais.append(autre.position.y)  # juste au-dessus de lui
		if autre.end.y + hauteur > bas and autre.end.y + hauteur - bas <= descente:
			essais.append(autre.end.y + hauteur)  # juste au-dessous, encore au-dessus de la tête
	var proches: Array[Vector2] = []  # (écart à l'ancre, hauteur) : du plus près au plus loin
	for fond: float in essais:
		proches.append(Vector2(absf(fond - bas), fond))
	proches.sort()
	for proche: Vector2 in proches:
		var fond := proche.y
		for k in 3:
			var decale := 0.0 if k == 0 else (-cote if k == 1 else cote)
			var bloc := Rect2(gauche + decale, fond - hauteur, largeur, hauteur)
			var libre := true
			for autre: Rect2 in autour:
				if bloc.intersects(autre):
					libre = false
					break
			if libre:
				return bloc
	return Rect2()


static func ecart_de(barre: Barre, ecart: float, ecart_mince: float) -> float:
	return ecart_mince if barre.forme == MINCE else ecart


# Plus c'est grand, plus elle passe tôt : la cible, un nom, un attaquant, puis les plus proches.
func _importance(barre: Barre) -> float:
	return RANGS[barre.place_seau] - (0.0 if barre.est_cible else barre.distance)


# 3 la cible, 2 un nom, 1 un ennemi qui attaque le héros ou prépare son coup, 0 les autres.
func _seau(barre: Barre) -> int:
	if barre.est_cible:
		return 3
	if barre.nom:
		return 2
	var ennemi := barre.ennemi
	var attaque: bool = not barre.coup.is_empty() or ennemi is Ennemi and ennemi.etat in ATTAQUES
	return 1 if attaque else 0


# --- Chaque image : suivre l'ancre, glisser, s'effacer -------------------------------

# Seules bougent celles dont l'ancre ou la caméra a bougé, ou qui glissent et s'effacent
# encore ; [param tout] : la passe a changé des places ou des tailles.
func _glisser(camera: Camera3D, delta: float, tout: bool) -> void:
	var vitesse := 1.0 - exp(-_r["vitesse_glissement"] * delta)
	var pas_max: float = _r["pas_max_px"]
	var fondu := delta / maxf(_r["fondu_s"], 0.01)
	var vue := camera.global_transform if camera != null else Transform3D()
	var fov := camera.fov if camera != null else 0.0
	if vue != _vue or fov != _fov or dessin.size != _taille_vue:
		tout = true
		_vue = vue
		_fov = fov
		_taille_vue = dessin.size
	for barre: Barre in _actives:
		if not is_instance_valid(barre.ancre):
			if barre.opacite > 0.0:
				barre.opacite = 0.0
				_sale = true
			continue
		var ou := barre.ancre.global_position + Vector3(0.0, barre.hauteur, 0.0)  # point(), sans l'appel
		if not tout and ou == barre.monde_vu and barre.poussee == barre.poussee_visee and barre.cote == barre.cote_vise \
				and barre.opacite == barre.opacite_visee:
			continue
		_sale = true
		barre.monde_vu = ou
		if camera != null and not camera.is_position_behind(ou):
			barre.ecran = camera.unproject_position(ou)
		else:
			barre.opacite = 0.0
		# Au plus « pas_max_px » par image, en tout (pas par direction) ; tout près, elle arrive.
		var reste := Vector2(barre.cote_vise - barre.cote, barre.poussee_visee - barre.poussee)
		if reste.length() < 0.25:
			barre.cote = barre.cote_vise
			barre.poussee = barre.poussee_visee
		else:
			var pas := (reste * vitesse).limit_length(pas_max)
			barre.cote += pas.x
			barre.poussee += pas.y
		barre.opacite = move_toward(barre.opacite, barre.opacite_visee, fondu)
		var bas := roundf(barre.ecran.y - barre.poussee)
		barre.rect = Rect2(roundf(barre.ecran.x + barre.cote - barre.taille.x / 2.0), bas - barre.taille.y, barre.taille.x, barre.taille.y)
		if barre.forme == MINCE or barre.nom:
			barre.vie = barre.rect
			continue
		var dessus := 0.0 if barre.effets.is_empty() else \
			roundf((_case_cible_px if barre.est_cible else _case_px) * barre.echelle) + 2.0
		barre.vie = Rect2(barre.rect.position + Vector2(0.0, dessus), Vector2(barre.rect.size.x,
			roundf((_haut_cible_px if barre.est_cible else _haut_px) * barre.echelle)))


## La barre montrée sous ce point de l'écran (zone de clic élargie), ou null. Si deux zones
## élargies se touchent, celle dont le centre est le plus près.
func barre_sous(point: Vector2, noms := false) -> Barre:
	var marge := float(reglages["marge_clic_px"])
	var meilleure: Barre = null
	var mieux := INF
	for barre: Barre in _ordre:
		if barre.nom != noms or not barre.montree or barre.opacite < 0.3 or not is_instance_valid(barre.ennemi):
			continue
		if barre.rect.grow(marge).has_point(point):
			var ecart := barre.rect.get_center().distance_to(point) - (1000.0 if barre.rect.has_point(point) else 0.0)
			if ecart < mieux:
				mieux = ecart
				meilleure = barre
	return meilleure


## La personne dont le nom est sous ce point (zone élargie), ou null. Une fenêtre ouverte
## n'y change rien : c'est dialogue.gd qui décide, comme pour un clic sur son corps.
func nom_sous(point: Vector2) -> Node3D:
	if not _noms_allumes or not _noms_voulus:
		return null
	var barre := barre_sous(point, true)
	return barre.ennemi if barre != null else null


## La barre de [param ennemi], ou null (les tests la lisent).
func barre_de(ennemi: Node) -> Barre:
	return _barres.get(ennemi.get_instance_id()) if is_instance_valid(ennemi) else null


## Les barres à l'écran en ce moment.
func montrees() -> Array:
	return _ordre.filter(func(b: Barre) -> bool: return b.montree and b.opacite > 0.0 and is_instance_valid(b.ennemi))


# --- La souris --------------------------------------------------------------------

func _clic_possible() -> bool:
	return not _fenetre_ouverte()


func _fenetre_ouverte() -> bool:
	var ciblage := get_tree().get_first_node_in_group("ciblage")
	return ciblage != null and ciblage.has_method("_panneau_ouvert") and ciblage._panneau_ouvert()


func _sur_clic(evenement: InputEvent) -> void:
	var clic := evenement as InputEventMouseButton
	if clic == null or clic.button_index != MOUSE_BUTTON_LEFT:
		return
	if not clic.pressed:
		if _clic_pris:
			_clic_pris = false
			dessin.accept_event()
		return
	var barre := barre_sous(clic.position)
	if barre == null:
		return
	_clic_pris = true
	dessin.accept_event()
	var ciblage := get_tree().get_first_node_in_group("ciblage")
	var debug := get_node("/root/Debug")
	if ciblage == null:
		debug.noter("barres", "clic sur la barre de %s : pas de ciblage sur cette carte" % debug.id_de(barre.ennemi))
		return
	ciblage.choisir(barre.ennemi)
	var prise: bool = ciblage.cible_actuelle() == barre.ennemi
	debug.noter("barres", "cible prise par la barre : %s à %.1f m, %d barres à l'écran" % [debug.id_et_lieu(barre.ennemi),
		ciblage._joueur.global_position.distance_to(barre.ennemi.global_position), montrees().size()] if prise
		else "clic sur la barre de %s : refusé par le ciblage" % debug.id_de(barre.ennemi))


# Un clic sur une barre pendant qu'une fenêtre est ouverte : il va à ce qui est dessous,
# et le journal dit pourquoi la barre ne l'a pas pris.
func _input(evenement: InputEvent) -> void:
	if evenement is InputEventMouse:
		_souris_vue = (dessin.make_input_local(evenement) as InputEventMouse).position
	var clic := evenement as InputEventMouseButton
	if clic == null or not clic.pressed or not clic.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	var ici := (dessin.make_input_local(clic) as InputEventMouseButton).position
	var gens := nom_sous(ici)
	if gens != null:
		var journal := get_node("/root/Debug")
		journal.noter("barres", "clic %s sur le nom de %s : comme sur la personne" % [
			"gauche" if clic.button_index == MOUSE_BUTTON_LEFT else "droit", journal.id_et_lieu(gens)])
	if clic.button_index != MOUSE_BUTTON_LEFT or _clic_possible():
		return
	var barre := barre_sous(ici)
	if barre != null:
		var debug := get_node("/root/Debug")
		debug.noter("barres", "clic sur la barre de %s refusé : une fenêtre est ouverte" % debug.id_de(barre.ennemi))


func _cible() -> Node3D:
	var ciblage := get_tree().get_first_node_in_group("ciblage")
	return ciblage.cible_actuelle() if ciblage != null else null


# --- Ce qu'elle montre ------------------------------------------------------------

# Le gros coup qui se prépare : coup_annonce.gd (or : il se pare), la hache de la Brute.
func _coup_prepare(barre: Barre) -> Dictionary:
	var ennemi := barre.ennemi
	if not is_instance_valid(barre.annonce) and _passe % 30 == 0:
		barre.annonce = ennemi.get_node_or_null("CoupAnnonce")  # posé après lui
	var annonce: Node = barre.annonce if is_instance_valid(barre.annonce) else null
	if annonce != null and float(annonce.get(&"annonce")) > 0.0:
		var fiche: Dictionary = annonce.get(&"fiche")
		var total := maxf(float(fiche.get("annonce_s", 1.0)), 0.01)
		return {"part": 1.0 - clampf(float(annonce.annonce) / total, 0.0, 1.0),
			"parable": bool(fiche.get("parable", false)), "nom": str(fiche.get("nom", "Gros coup"))}
	var brute = ennemi.get(&"coup_leve") if barre.brute else null
	if brute is Node and is_instance_valid(brute) and brute.has_method("retombe_dans") and brute.leve():
		var total := maxf(float((brute.get("_fiche") as Dictionary).get("leve_s", 1.0)), 0.01)
		return {"part": 1.0 - clampf(brute.retombe_dans() / total, 0.0, 1.0), "parable": false, "nom": "Hache levée"}
	return {}


# Ce que le héros a posé sur lui : la malédiction du Tisseombre, et tout autre fournisseur.
func _effets_sur(ennemi: Node3D) -> Array:
	if not _tisse_ok and _fournisseurs.is_empty():
		return SANS_EFFET
	var effets: Array = []
	if _tisse_ok:
		var reste: float = _tisse.reste_de_malediction(ennemi)
		if reste > 0.0:
			effets.append({"icone": _icone(str(Catalogue.obtenir_capacite(Tisseombre.MALEDICTION).get("icone", ""))),
				"reste": reste, "duree": float(Tisseombre.reglages()["malediction"]["duree_s"])})
	for fournisseur: Node in _fournisseurs:
		if is_instance_valid(fournisseur) and fournisseur.has_method(&"effets_sur"):
			effets.append_array(fournisseur.effets_sur(ennemi))
	return effets


func _icone(chemin: String) -> Texture2D:
	if not _icones.has(chemin):
		_icones[chemin] = load(chemin) as Texture2D if chemin != "" and ResourceLoader.exists(chemin) else null
	return _icones[chemin]


# --- Le dessin --------------------------------------------------------------------

func _dessiner(toile: Control) -> void:
	# Celles qui s'effacent d'abord, la cible en dernier, par-dessus tout ce qui glisse encore.
	var debut := Time.get_ticks_usec()
	for barre: Barre in _liste_dessin:
		if barre.opacite <= 0.01 or not is_instance_valid(barre.ennemi):
			continue
		if barre.nom:
			_dessiner_nom(toile, barre)
		elif barre.forme == MINCE:
			_dessiner_mince(toile, barre, barre == survolee)
		else:
			_dessiner_barre(toile, barre, barre.est_cible, barre == survolee)
	dessin_us += Time.get_ticks_usec() - debut
	dessins_faits += 1


# Un trait : la vie seule, ou la couleur du gros coup qui se prépare.
func _dessiner_mince(toile: Control, barre: Barre, survol: bool) -> void:
	var a := barre.opacite
	toile.draw_rect(barre.rect.grow(1.0), _avec(_couleurs["ombre"], a))
	var couleur: Color = _couleurs["vie"] if barre.coup.is_empty() else _couleurs["parable" if barre.coup["parable"] else "imparable"]
	if barre.part > 0.0:
		toile.draw_rect(Rect2(barre.rect.position, Vector2(maxf(roundf(barre.rect.size.x * barre.part), 1.0), barre.rect.size.y)),
			_avec(couleur, a))
	if survol:
		toile.draw_rect(barre.rect.grow(2.0), _avec(_couleurs["survol"], a), false, 1.0)


func _dessiner_nom(toile: Control, barre: Barre) -> void:
	var fiche: Dictionary = reglages["noms"]
	if _police == null:
		return
	var taille := int(fiche["texte_px"])
	var ligne := barre.rect.position.y + 2.0 + taille * 0.86
	var gauche := barre.rect.position.x + float(fiche["marge_px"])
	toile.draw_string_outline(_police, Vector2(gauche, ligne), barre.etiquette, HORIZONTAL_ALIGNMENT_LEFT, -1, taille,
		int(fiche["contour_px"]), Color(0, 0, 0, 0.85 * barre.opacite))
	toile.draw_string(_police, Vector2(gauche, ligne), barre.etiquette, HORIZONTAL_ALIGNMENT_LEFT, -1, taille,
		_avec(_couleurs["nom"], barre.opacite))


func _dessiner_barre(toile: Control, barre: Barre, est_cible: bool, survol: bool) -> void:
	var a := barre.opacite
	var e := barre.echelle
	var haut := barre.rect.position.y
	var x := barre.rect.position.x
	var largeur := barre.rect.size.x
	# Les malédictions, au-dessus.
	if not barre.effets.is_empty():
		var case_px := roundf(float(reglages["case_effet_cible_px" if est_cible else "case_effet_px"]) * e)
		var gauche := x
		for effet: Dictionary in barre.effets:
			var case := Rect2(gauche, haut, case_px, case_px)
			toile.draw_rect(case.grow(1.0), _avec(_couleurs["fer"], a))
			if effet.get("icone") is Texture2D:
				toile.draw_texture_rect(effet["icone"], case, false, Color(1, 1, 1, a))
			else:
				toile.draw_rect(case, _avec(_couleurs["malediction"], a))
			var passe := 1.0 - clampf(float(effet["reste"]) / maxf(float(effet["duree"]), 0.01), 0.0, 1.0)
			toile.draw_rect(Rect2(case.position, Vector2(case.size.x, roundf(case.size.y * passe))), Color(0, 0, 0, 0.55 * a))
			if est_cible:
				_ecrire(toile, str(ceili(float(effet["reste"]))), Rect2(case.position + Vector2(0, case.size.y * 0.35), case.size),
					int(reglages["texte_effet_px"]), a)
			gauche += case_px + 3.0
		haut += case_px + 2.0
	# La vie.
	var vie := barre.vie
	var hauteur_vie := vie.size.y
	if est_cible:
		toile.draw_rect(vie.grow(2.0), _avec(_couleurs["ombre"], a))
	toile.draw_rect(vie.grow(1.0), _avec(_couleurs["bord_cible" if est_cible else "fer"], a))
	toile.draw_rect(vie, _avec(_couleurs["fond"], a))
	if barre.part > 0.0:
		var plein := Rect2(vie.position, Vector2(maxf(roundf(vie.size.x * barre.part), 1.0), vie.size.y))
		toile.draw_rect(plein, _avec(_couleurs["vie"], a))
		toile.draw_rect(Rect2(plein.position, Vector2(plein.size.x, maxf(roundf(vie.size.y * 0.3), 1.0))),
			_avec(_couleurs["reflet"], a * 0.5))
	if survol:
		toile.draw_rect(vie.grow(3.0 if est_cible else 2.0), _avec(_couleurs["survol"], a), false, 1.0)
	if est_cible or survol or bool(reglages["pourcent_partout"]):
		_ecrire(toile, barre.texte, vie, int(reglages["texte_cible_px" if est_cible else "texte_px"]), a)
	haut += hauteur_vie + 1.0
	# Le gros coup qui se prépare, dessous.
	if not barre.coup.is_empty():
		var hauteur_coup := roundf(float(reglages["incantation_cible_px" if est_cible else "incantation_px"]) * e)
		var coup := Rect2(x, haut, largeur, hauteur_coup)
		var couleur: Color = _couleurs["parable" if barre.coup["parable"] else "imparable"]
		toile.draw_rect(coup.grow(1.0), _avec(_couleurs["fer"], a))
		toile.draw_rect(coup, _avec(_couleurs["fond"], a))
		toile.draw_rect(Rect2(coup.position, Vector2(roundf(coup.size.x * barre.coup["part"]), coup.size.y)), _avec(couleur, a))
		if est_cible:
			_ecrire(toile, barre.coup["nom"], coup, int(reglages["texte_coup_px"]), a)


func _ecrire(toile: Control, texte: String, dans: Rect2, taille: int, a: float) -> void:
	if texte == "" or _police == null:
		return
	var ligne := dans.position.y + (dans.size.y + taille * 0.72) / 2.0
	toile.draw_string_outline(_police, Vector2(dans.position.x, ligne), texte, HORIZONTAL_ALIGNMENT_CENTER,
		dans.size.x, taille, 3, Color(0, 0, 0, a))
	toile.draw_string(_police, Vector2(dans.position.x, ligne), texte, HORIZONTAL_ALIGNMENT_CENTER,
		dans.size.x, taille, _avec(_couleurs["texte"], a))


static func _avec(couleur: Color, a: float) -> Color:
	return Color(couleur, couleur.a * a)


func _noter_retiree(barre: Barre, pourquoi: String) -> void:
	var debug := get_node("/root/Debug")
	debug.noter("barres", "barre retirée : %s (%s)" % [debug.id_de(barre.ennemi) if is_instance_valid(barre.ennemi) else "?", pourquoi])


# --- L'essai ----------------------------------------------------------------------

## /barres_essai : douze squelettes serrés devant le héros, trois rangs de quatre ; ceux
## à la hache annoncent leur gros coup. Ils ne reviennent pas ; /ennemis_retirer les enlève.
func _commande_essai(_mots: PackedStringArray) -> String:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null:
		return "Pas de héros sur cette carte"
	var essai: Dictionary = reglages["essai"]
	var camera := get_viewport().get_camera_3d()
	var devant := -camera.global_basis.z if camera != null else -heros.global_basis.z
	devant = Vector3(devant.x, 0.0, devant.z).normalized()
	if devant.length() < 0.5:
		devant = Vector3.FORWARD
	var cote := devant.cross(Vector3.UP).normalized()
	var sortes: Array = essai["sortes"]
	var poses: Array = []
	var colonnes := int(essai["colonnes"])
	for rang: int in int(essai["nombre"]):
		var ligne := rang / colonnes
		var colonne := rang % colonnes
		var point: Vector3 = heros.global_position + devant * (float(essai["distance_m"]) + ligne * float(essai["ecart_m"])) \
			+ cote * (colonne - (colonnes - 1) / 2.0) * float(essai["ecart_m"])
		var ennemi = Apparition.creer(str(sortes[rang % sortes.size()]))
		ennemi.set_meta("poste_bulle", true)  # ennemi.gd : pas de réapparition
		ennemi.set_meta("origine", ORIGINE)
		get_tree().current_scene.add_child(ennemi)
		ennemi.global_position = _au_sol(heros, point)
		ennemi.poste = ennemi.global_position
		ennemi.look_at(Vector3(heros.global_position.x, ennemi.global_position.y, heros.global_position.z), Vector3.UP, true)
		poses.append(ennemi)
	var debug := get_node("/root/Debug")
	debug.noter("barres", "essai : %d squelettes serrés devant le héros, en %s" % [poses.size(), debug.lieu(heros.global_position)])
	return "%d squelettes serrés devant le héros" % poses.size()


func _au_sol(monde: Node3D, point: Vector3) -> Vector3:
	# Pas de plus haut que le héros : un arbre ou un toit ne les porte pas.
	var requete := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 3.0, point + Vector3.DOWN * 20.0, Calques.DECOR)
	requete.exclude = [monde.get_rid()] if monde is CollisionObject3D else []
	var touche := monde.get_world_3d().direct_space_state.intersect_ray(requete)
	return touche["position"] + Vector3.UP * 0.1 if not touche.is_empty() else point
