extends Node
## =============================================================================
## le_nord_s_endort.gd — La seule fin : le lac, l'aube, Maëlle qui attend
## =============================================================================
## Histoire, quête 18 : un « decor » de la fiche, posé sur la carte de la fin de Morvan
## jusqu'à ce que l'image soit revenue (si « fait:17_morvan » et pas « fait:fin_eteinte »),
## reposé à chaque ouverture de carte. Il suit l'étape en cours :
##   aube, eau_noire  Maëlle est au bord de l'eau noire, le Néant ouvert au-dessus. L'aube
##                finit quand le héros est resté « aube_s » au lac (« arrivee_m » de Maëlle),
##                « fin : l'aube s'est levée » : déjà là à la fin de Morvan, il la voit quand même.
##   geste        le ciel descend, le vide avance vers le lac. Aucun message d'abord ; après
##                « aide.apres_s », l'objectif dit quoi faire. Elle peut être frappée et ne se
##                défend pas : un geste, le silence, ses derniers mots (« derniers_mots » de l'étape), puis « passage : dernier geste ».
##                Si personne ne lève son arme, le vide prend tout, le héros compris.
##   dernier_nom  le Néant se referme (apres_la_fin.gd) : les squelettes s'assoient,
##                l'eau redevient claire, la forteresse est presque vide. Sa lueur reste
##                où elle est tombée : qui la prend grave son nom à elle, sinon le sien.
##                Au mur, le nom s'écrit, et l'image s'éteint avant qu'on lise.
## Rien n'est gardé dans ses variables qui ne se retrouve dans la mémoire du monde : une
## carte rouverte reprend l'étape à son début (le vide repart de loin, la lueur attend).
## Réglages : « reglages » de la fiche (18_le_nord_s_endort.json).

const Outils := preload("res://scripts/histoire/acte4/outils_acte4.gd")
const Apres := preload("res://scripts/histoire/acte4/apres_la_fin.gd")
const Morvan := preload("res://scripts/histoire/acte4/morvan_devant.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Cible := preload("res://scripts/boss_final/ossature/cible.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Compte := preload("res://scripts/histoire/histoire_du_compte.gd")
const PERIODE_S := 0.25
const VIOLET := Color(0.4, 0.12, 0.8)
const QUETE := "18_le_nord_s_endort"
const ETEINTE := "fait:fin_eteinte"

var _deroulement
var _fiche: Dictionary
var _attente := 0.0
var _vu := ""                  # l'étape déjà préparée
var _maelle                    # son PNJ (pnj_amical.gd), au bord du lac
var _cible: Cible              # ce qu'on frappe, sur elle
var _ciel: MeshInstance3D      # le plafond qui descend
var _vide: MeshInstance3D      # l'anneau qui se resserre
var _vide_depuis := -1.0       # secondes depuis que le ciel descend ; -1 : pas encore
var _frappee := false
var _sans_geste_s := 0.0
var _silence := ""             # l'objectif d'avant l'aide, rendu dès le geste, ou en partant
var _aidee := {}               # l'étape dont l'objectif a changé
var _lueur: Node3D             # ce qui reste d'elle
var _lueur_suit := false
var _mur: Node3D
var _grave := false
var _chercher_dans := 0.0      # secondes avant de la chercher de nouveau sur la carte
var _aube_depuis := -1.0       # secondes du héros au lac, à l'aube ; -1 : pas là


## Appelé par l'histoire quand le décor est posé.
func poser(deroulement, _decor: Dictionary) -> void:
	_deroulement = deroulement
	_fiche = Recit.par_numero(18, deroulement.dossier)
	Outils.noter(self, "fin : posée sur la carte")


func _r(cle: String, defaut: Variant) -> Variant:
	return _fiche.get("reglages", {}).get(cle, defaut)


func _lac() -> Vector3:
	return Outils.vers_vecteur(_r("lac", [100.0, -0.5, -105.0]))


func _process(delta: float) -> void:
	if _vide_depuis >= 0.0 and not _frappee:
		_avancer_le_vide(delta)
	if _lueur_suit and is_instance_valid(_lueur):
		var heros := Outils.heros(self)
		if heros != null:
			_lueur.global_position = _lueur.global_position.lerp(heros.global_position + Vector3(0.6, 1.8, 0.0), minf(delta * 2.0, 1.0))
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = PERIODE_S
	suivre()


## Ce que l'étape en cours demande. Aussi appelé par les tests.
func suivre() -> void:
	if _deroulement == null or _grave:
		return
	var memoire = _deroulement.memoire()
	if memoire.sait("fait:" + QUETE):
		Outils.noter(self, "fin : déjà finie, le Nord dort")
		memoire.noter(ETEINTE)  # finie, la carte rouverte au milieu du noir : c'est fait
		return
	var fiche: Dictionary = _deroulement.quete_en_cours()
	if fiche.get("id", "") != QUETE:
		return
	var id := str(_deroulement.etape_en_cours().get("id", ""))
	if id in ["aube", "eau_noire", "geste"]:
		_tenir_maelle()
		Apres.poser_l_eau(get_tree().current_scene, _fiche, Apres.EAU_NOIRE)
		Morvan.ouvrir_le_neant(get_tree().current_scene, _lac() + Outils.vers_vecteur(_r("neant", [40.0, 120.0, -160.0])))
	if id != _vu:
		_vu = id
		Outils.noter(self, "fin : étape %s" % id)
		match id:
			"geste": _faire_descendre_le_ciel()
			"dernier_nom": _refermer()
	if id == "aube":
		_attendre_l_aube()
	if id == "geste":
		_aider()
	if id == "dernier_nom":
		_surveiller_la_lueur_et_le_mur()


# La carte rouverte, le vide repart de loin, et ce silence recommence avec lui.
func _aider() -> void:
	var etape: Dictionary = _deroulement.etape_en_cours()
	var aide: Dictionary = etape.get("aide", {})
	if aide.is_empty() or _silence != "" or _frappee:
		return
	_sans_geste_s += PERIODE_S
	if _sans_geste_s < float(aide["apres_s"]):
		return
	_silence = str(etape["journal"])
	_aidee = etape
	etape["journal"] = aide["journal"]
	Outils.noter(self, "fin : %.0f s sans un geste, l'objectif dit « %s »" % [_sans_geste_s, aide["journal"]])
	_deroulement.change.emit()


func _exit_tree() -> void:
	_rendre_l_objectif()
	if is_instance_valid(_cible):  # posée sur elle, qui reste quand la carte reste (relever_sur_place.gd)
		_cible.queue_free()


# Vrai s'il y avait une aide à retirer.
func _rendre_l_objectif() -> bool:
	if _aidee.is_empty():
		return false
	_aidee["journal"] = _silence
	_aidee = {}
	return true


# L'aube se voit au lac : le héros y reste « aube_s », qu'il y arrive ou qu'il y soit déjà.
func _attendre_l_aube() -> void:
	var heros := Outils.heros(self)
	if heros == null:
		return
	var place := Outils.vers_vecteur(_r("place_maelle", [67.0, 0.0, -100.0]))
	var loin := Vector2(heros.global_position.x - place.x, heros.global_position.z - place.z).length()
	if loin > float(_r("arrivee_m", 12.0)):
		_aube_depuis = -1.0
		return
	if _aube_depuis < 0.0:
		_aube_depuis = 0.0
		Outils.noter(self, "fin : le héros est au lac, à %.0f m de Maëlle ; l'aube se lève" % loin)
	_aube_depuis += PERIODE_S
	if _aube_depuis >= float(_r("aube_s", 6.0)):
		_aube_depuis = -1.0
		Outils.noter(self, "fin : l'aube s'est levée")


# Le terrain à cette place, jamais les îles ni leur escalier : il passe tout près, au-dessus de la rive.
func _rive(ou: Vector3) -> float:
	var y: Variant = PlaceDeCombat.terrain(get_tree().current_scene as Node3D, Vector3(ou.x, ou.y + 40.0, ou.z))
	return ou.y if y == null else float(y)


# --- Maëlle au bord de l'eau noire ------------------------------------------------

func _tenir_maelle() -> void:
	if _deroulement.memoire().est_mort("maelle") or is_instance_valid(_maelle):
		return
	_chercher_dans -= PERIODE_S
	if _chercher_dans > 0.0:
		return
	_maelle = Outils.pnj(self, Recit.pnj_de("maelle"))
	if _maelle == null:
		_chercher_dans = 5.0  # une autre carte (le grand siège) : pas à chaque instant
		return
	var place := Outils.vers_vecteur(_r("place_maelle", [67.0, 0.0, -100.0]))
	place.y = _rive(place)
	_maelle.global_position = place
	if _maelle.has_method("tourner_vers"):
		_maelle.tourner_vers(_lac())
	Outils.noter(self, "fin : Maëlle au bord du lac, en (%.0f, %.0f, %.0f)" % [place.x, place.y, place.z])


# --- Le ciel descend, le vide avance -------------------------------------------------

func _faire_descendre_le_ciel() -> void:
	var scene := get_tree().current_scene
	if scene == null or _deroulement.memoire().est_mort("maelle"):
		return
	_tenir_maelle()
	var centre: Vector3 = _maelle.global_position if is_instance_valid(_maelle) else _lac()
	_ciel = _disque(scene, "CielQuiDescend", centre + Vector3(0, float(_r("ciel_haut_m", 160.0)), 0),
		float(_r("vide_depart_m", 140.0)) * 1.5, Color(0.03, 0.0, 0.06, 0.85))
	var anneau := CylinderMesh.new()
	anneau.top_radius = 1.0
	anneau.bottom_radius = 1.0
	anneau.height = 1.0
	anneau.cap_top = false
	anneau.cap_bottom = false
	anneau.radial_segments = 64
	_vide = MeshInstance3D.new()
	_vide.name = "VideQuiAvance"
	_vide.mesh = anneau
	var matiere := Outils.matiere(Color(0.02, 0.0, 0.04), 0.0)
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.emission_enabled = true
	matiere.emission = VIOLET
	matiere.emission_energy_multiplier = 0.4
	_vide.material_override = matiere
	_vide.add_to_group(&"de_l_histoire")
	scene.add_child(_vide)
	_vide.global_position = centre
	_vide_depuis = 0.0
	_ajouter_la_cible()
	Outils.noter(self, "fin : le ciel descend, le vide avance, %.0f s avant qu'il prenne tout" % float(_r("vide_s", 300.0)))


func _disque(scene: Node, nom: String, ou: Vector3, rayon: float, couleur: Color) -> MeshInstance3D:
	var forme := CylinderMesh.new()
	forme.top_radius = rayon
	forme.bottom_radius = rayon
	forme.height = 0.5
	var disque := MeshInstance3D.new()
	disque.name = nom
	disque.mesh = forme
	var matiere := Outils.matiere(couleur)
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	disque.material_override = matiere
	disque.add_to_group(&"de_l_histoire")
	scene.add_child(disque)
	disque.global_position = ou
	return disque


# Elle ne se défend pas : un coup suffit. Hors de la carte : rien ne la signale.
func _ajouter_la_cible() -> void:
	if not is_instance_valid(_maelle) or is_instance_valid(_cible):
		return
	_cible = Cible.new({"nom": "Maëlle", "niveau": 1, "points_de_vie": 1, "rayon_corps": 0.5})
	_cible.touchable = true
	_cible.hauteur_visee = 1.5
	_maelle.add_child(_cible)
	_cible.position = Vector3.ZERO
	_cible.blesse.connect(func(_degats: int) -> void: _dernier_geste())


func _avancer_le_vide(delta: float) -> void:
	_vide_depuis += delta
	var duree := float(_r("vide_s", 300.0))
	var avance := clampf(_vide_depuis / duree, 0.0, 1.0)
	var rayon := lerpf(float(_r("vide_depart_m", 140.0)), float(_r("vide_fin_m", 3.0)), avance)
	if is_instance_valid(_vide):
		_vide.scale = Vector3(rayon, float(_r("vide_haut_m", 80.0)), rayon)
	if is_instance_valid(_ciel) and is_instance_valid(_vide):
		var haut := lerpf(float(_r("ciel_haut_m", 160.0)), float(_r("ciel_bas_m", 6.0)), avance)
		_ciel.global_position.y = _vide.global_position.y + haut
	var heros := Outils.heros(self)
	if heros == null or not is_instance_valid(_vide):
		return
	var ecart := Vector2(heros.global_position.x - _vide.global_position.x, heros.global_position.z - _vide.global_position.z).length()
	if ecart > rayon or avance >= 1.0:
		_vide_depuis = -1.0
		Outils.noter(self, "fin : le vide a tout pris, le héros avec (%.0f s, à %.0f m)" % [duree * avance, ecart])
		if heros.has_node("CombatJoueur"):
			OutilsJoueur.combat(heros).tuer(true, "le vide")


func _dernier_geste() -> void:
	if _frappee:
		return
	_frappee = true
	_vide_depuis = -1.0
	_cible.touchable = false
	Outils.noter(self, "fin : Maëlle frappée, elle ne s'est pas défendue")
	if _rendre_l_objectif():  # c'est fait : l'objectif ne le demande plus
		_deroulement.change.emit()
	var pose: Tween = _maelle.create_tween()
	# Un geste : elle baisse la tête et se laisse aller à genoux, lentement.
	var lent := float(_r("geste_s", 1.6))
	pose.tween_property(_maelle, "position:y", _maelle.position.y - 0.45, lent).set_trans(Tween.TRANS_SINE)
	pose.parallel().tween_property(_maelle, "rotation:x", deg_to_rad(12.0), lent)
	await pose.finished
	await get_tree().create_timer(float(_r("silence_s", 3.0))).timeout
	var etape: Dictionary = _deroulement.etape_en_cours()
	_deroulement.dire(etape.get("derniers_mots", []))
	await get_tree().create_timer(float(_r("efface_s", 5.0))).timeout
	Outils.noter(self, "passage : dernier geste")  # l'étape finit : elle est morte, sa place reste vide


# --- Le Néant se referme -----------------------------------------------------------

func _refermer() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	for nom in ["CielQuiDescend", "VideQuiAvance", "NeantOuvert"]:
		var reste := scene.get_node_or_null(nom) as Node3D
		if reste != null:
			var tween := reste.create_tween()
			tween.tween_property(reste, "scale", reste.scale * 0.01, float(_r("referme_s", 4.0))).set_trans(Tween.TRANS_EXPO)
			tween.tween_callback(reste.queue_free)
	var assis := Apres.asseoir_les_squelettes(self)
	Apres.poser_l_eau(scene, _fiche, Apres.EAU_CLAIRE)
	var partis := Apres.vider_la_forteresse(self, _fiche)
	Outils.noter(self, "fin : le Néant se referme, %d squelettes s'assoient, l'eau est claire, %d places vides à la forteresse" % [assis, partis])
	_laisser_la_lueur(scene)
	_mur = Apres.dresser_le_mur(self, _fiche, _deroulement.lire_compte.call())


func _laisser_la_lueur(scene: Node) -> void:
	var ou := Outils.vers_vecteur(_r("place_maelle", [67.0, 0.0, -100.0]))
	_lueur = Node3D.new()
	_lueur.name = "LueurDeMaelle"
	_lueur.add_to_group(&"de_l_histoire")
	scene.add_child(_lueur)
	ou.y = _rive(ou)
	_lueur.global_position = ou + Vector3(0, 1.0, 0)
	Outils.boule(_lueur, 0.12, Vector3.ZERO, Color(0.85, 0.9, 1.0), 4.0)
	var lampe := OmniLight3D.new()
	lampe.light_color = Color(0.8, 0.88, 1.0)
	lampe.light_energy = 1.2
	lampe.omni_range = 4.0
	_lueur.add_child(lampe)


func _surveiller_la_lueur_et_le_mur() -> void:
	var heros := Outils.heros(self)
	if heros == null or _grave:
		return
	if is_instance_valid(_lueur) and not _lueur_suit and heros.global_position.distance_to(_lueur.global_position) < float(_r("lueur_m", 2.0)):
		_lueur_suit = true
		Outils.noter(self, "fin : la lueur de Maëlle suit le héros")
	if is_instance_valid(_mur) and heros.global_position.distance_to(_mur.global_position) < float(_r("mur_m", 3.0)):
		graver()


## Le dernier nom. Aussi appelé par les tests.
func graver() -> void:
	if _grave:
		return
	_grave = true
	var nom: String = "Maëlle" if _lueur_suit else _deroulement.joueur.personnage.obtenir_nom()
	var sauvegarde := get_node_or_null("/root/Sauvegarde")
	var manche := int(sauvegarde.manche()) if sauvegarde != null and sauvegarde.has_method("manche") else 0
	Compte.graver(_deroulement.lire_compte.call(), nom, "dernier_nom", 18, manche)
	Outils.noter(self, "fin : dernier nom gravé : %s" % nom)
	var noir := Outils.calque_noir(self, 45)
	var lettres := Label3D.new()
	lettres.font_size = 26
	lettres.pixel_size = 0.004
	lettres.modulate = Color(0.08, 0.08, 0.08)
	lettres.position = Vector3(0.9, 0.5, 0.26)
	if is_instance_valid(_mur) and _mur.has_method("rafraichir"):
		_mur.rafraichir()  # le mur de la cour grave lui-même, lettre à lettre
	elif is_instance_valid(_mur):
		_mur.add_child(lettres)
	var tween := create_tween()
	for i in mini(2, nom.length()):
		tween.tween_callback(func() -> void: lettres.text = nom.substr(0, i + 1))
		tween.tween_interval(0.35)
	tween.tween_property(noir, "color:a", 1.0, float(_r("eteint_s", 0.6)))
	await tween.finished
	lettres.free()
	Outils.noter(self, "fin : l'image s'éteint avant qu'on lise")
	await get_tree().create_timer(float(_r("noir_s", 10.0))).timeout
	# Le choix, puis la fin de la quête : elle se note dans le noir.
	Outils.noter(self, "passage : nom de Maëlle" if _lueur_suit else "passage : nom du héros")
	var retour := create_tween()
	retour.tween_property(noir, "color:a", 0.0, float(_r("retour_s", 3.0)))
	await retour.finished
	Outils.noter(self, "fin : le jour, la forteresse presque vide")
	_deroulement.memoire().noter(ETEINTE)  # ce décor s'en va, apres_la_fin.gd le remplace
