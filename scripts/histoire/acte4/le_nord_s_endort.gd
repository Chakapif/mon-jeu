extends Node
## =============================================================================
## le_nord_s_endort.gd — La seule fin : le lac, l'aube, Maëlle qui attend
## =============================================================================
## Histoire, quête 18. Lancé par sa première étape (« aube », type « script ») ; il
## reste là toute la quête et suit l'étape en cours de la fiche :
##   aube         Maëlle est au bord de l'eau noire. Le héros arrive : « passage : le lac ».
##   eau_noire    on lui parle (l'histoire s'en charge).
##   geste        le ciel descend, le vide avance vers le lac. Aucun message. Elle peut
##                être frappée et ne se défend pas : un geste, le silence, puis
##                « passage : dernier geste » (ses derniers mots sont dans la fiche).
##                Si personne ne lève son arme, le vide prend tout, le héros compris.
##   dernier_nom  le Néant se referme : les squelettes s'assoient, l'eau redevient
##                claire, la forteresse est presque vide. Sa lueur reste où elle est
##                tombée : qui la prend grave son nom à elle, sinon le sien. Au mur, le
##                nom s'écrit, et l'image s'éteint avant qu'on lise.
## Réglages : « reglages » de la fiche (18_le_nord_s_endort.json).
## Aucun menu, aucun texte à l'écran en plus des phrases de la fiche.

const Outils := preload("res://scripts/histoire/acte4/outils_acte4.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Cible := preload("res://scripts/boss_final/ossature/cible.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Compte := preload("res://scripts/histoire/histoire_du_compte.gd")
const PERIODE_S := 0.25
const VIOLET := Color(0.4, 0.12, 0.8)
const EAU_NOIRE := Color(0.01, 0.01, 0.02, 0.97)
const EAU_CLAIRE := Color(0.45, 0.62, 0.7, 0.55)

var _deroulement
var _fiche: Dictionary
var _attente := 0.0
var _vu := ""                  # l'étape déjà préparée
var _maelle                    # son PNJ (pnj_amical.gd), au bord du lac
var _cible: Cible              # ce qu'on frappe, sur elle
var _eau: MeshInstance3D
var _ciel: MeshInstance3D      # le plafond qui descend
var _vide: MeshInstance3D      # l'anneau qui se resserre
var _vide_depuis := -1.0       # secondes depuis que le ciel descend ; -1 : pas encore
var _frappee := false
var _lueur: Node3D             # ce qui reste d'elle
var _lueur_suit := false
var _mur: Node3D
var _grave := false
var _chercher_dans := 0.0     # secondes avant de la chercher de nouveau sur la carte


func commencer(deroulement, _etape: Dictionary) -> void:
	_deroulement = deroulement
	_fiche = Recit.par_numero(18, deroulement.dossier)
	Outils.noter(self, "fin : le lac, l'aube")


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
	if _deroulement == null:
		return
	var fiche: Dictionary = _deroulement.quete_en_cours()
	var id := str(_deroulement.etape_en_cours().get("id", "")) if fiche.get("numero", 0) == 18 else ""
	if id == "":
		if not _grave and _vu != "":
			queue_free()  # la quête n'est plus là (un autre héros, un essai)
		return
	if id in ["aube", "eau_noire", "geste"]:
		_tenir_maelle()
		_poser_l_eau(EAU_NOIRE)
	if id != _vu:
		_vu = id
		Outils.noter(self, "fin : étape %s" % id)
		match id:
			"geste": _faire_descendre_le_ciel()
			"dernier_nom": _refermer()
	match id:
		"aube":
			var heros := Outils.heros(self)
			if heros != null and is_instance_valid(_maelle) \
					and heros.global_position.distance_to(_maelle.global_position) < float(_r("arrivee_m", 12.0)):
				Outils.noter(self, "passage : le lac, Maëlle attend")
		"dernier_nom":
			_surveiller_la_lueur_et_le_mur()


# --- Maëlle au bord de l'eau noire ------------------------------------------------

func _tenir_maelle() -> void:
	if _deroulement.memoire().est_mort("maelle"):
		return
	if not is_instance_valid(_maelle):
		_chercher_dans -= PERIODE_S
		if _chercher_dans > 0.0:
			return
		_maelle = Outils.pnj(self, Recit.pnj_de("maelle"))
		if _maelle == null:
			_chercher_dans = 5.0  # une autre carte (le grand siège) : pas à chaque instant
			return
		var place := Outils.vers_vecteur(_r("place_maelle", [66.0, 0.0, -104.0]))
		place.y = Outils.sol(_maelle, place.x, place.z, place.y)
		_maelle.global_position = place
		if _maelle.has_method("tourner_vers"):
			_maelle.tourner_vers(_lac())
		Outils.noter(self, "fin : Maëlle au bord du lac, en (%.0f, %.0f, %.0f)" % [place.x, place.y, place.z])


func _poser_l_eau(couleur: Color) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	if not is_instance_valid(_eau):
		_eau = scene.get_node_or_null("EauDuLac") as MeshInstance3D
	if not is_instance_valid(_eau):
		var disque := CylinderMesh.new()
		disque.top_radius = 1.0
		disque.bottom_radius = 1.0
		disque.height = 0.02
		disque.radial_segments = 48
		_eau = MeshInstance3D.new()
		_eau.name = "EauDuLac"
		_eau.mesh = disque
		var demi: Array = _r("lac_demi_axes_m", [30.0, 25.0])
		_eau.scale = Vector3(float(demi[0]), 1.0, float(demi[1]))
		var matiere := StandardMaterial3D.new()
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		matiere.roughness = 0.05
		matiere.metallic = 0.3
		matiere.albedo_color = couleur
		_eau.material_override = matiere
		scene.add_child(_eau)
		_eau.global_position = _lac()
	(_eau.material_override as StandardMaterial3D).albedo_color = couleur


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
	scene.add_child(disque)
	disque.global_position = ou
	return disque


# Elle ne se défend pas : un coup suffit.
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
	if is_instance_valid(_ciel):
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
	var pose: Tween = _maelle.create_tween()
	# Un geste : elle baisse la tête et se laisse aller à genoux, lentement.
	var lent := float(_r("geste_s", 1.6))
	pose.tween_property(_maelle, "position:y", _maelle.position.y - 0.45, lent).set_trans(Tween.TRANS_SINE)
	pose.parallel().tween_property(_maelle, "rotation:x", deg_to_rad(12.0), lent)
	await pose.finished
	await get_tree().create_timer(float(_r("silence_s", 3.0))).timeout
	Outils.noter(self, "passage : dernier geste")
	await get_tree().create_timer(float(_r("efface_s", 4.0))).timeout
	if is_instance_valid(_maelle):  # sa place reste vide
		_maelle.visible = false
		_maelle.process_mode = Node.PROCESS_MODE_DISABLED
		_maelle.remove_from_group("pnj_amicaux")
		Outils.noter(self, "fin : Maëlle n'est plus là")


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
	var assis := 0
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		var donnees: Variant = ennemi.get("donnees")
		if ennemi is Node3D and donnees is Dictionary and str(donnees.get("famille", "")) == "squelette":
			_asseoir(ennemi as Node3D)
			assis += 1
	_poser_l_eau(EAU_CLAIRE)
	var restent: Array = _r("restent", ["isaure"])
	var partis := 0
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux").duplicate():
		var qui := Recit.qui_est(str(pnj.get("id_pnj")))
		if pnj is Node3D and not qui in restent:
			(pnj as Node3D).visible = false
			pnj.process_mode = Node.PROCESS_MODE_DISABLED
			partis += 1
	Outils.noter(self, "fin : le Néant se referme, %d squelettes s'assoient, l'eau est claire, %d places vides à la forteresse" % [assis, partis])
	_laisser_la_lueur()
	_dresser_le_mur()


# Il s'assoit, comme fatigué, et ne se relève plus.
func _asseoir(squelette: Node3D) -> void:
	squelette.process_mode = Node.PROCESS_MODE_DISABLED
	squelette.remove_from_group("ennemis")
	var tween := get_tree().create_tween()
	tween.tween_property(squelette, "position:y", squelette.position.y - 0.55, randf_range(1.5, 3.0)).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(squelette, "rotation:x", deg_to_rad(randf_range(-14.0, -6.0)), 2.0)


func _laisser_la_lueur() -> void:
	var scene := get_tree().current_scene
	var ou: Vector3 = _maelle.global_position if is_instance_valid(_maelle) else Outils.vers_vecteur(_r("place_maelle", [66.0, 0.0, -104.0]))
	_lueur = Node3D.new()
	_lueur.name = "LueurDeMaelle"
	scene.add_child(_lueur)
	_lueur.global_position = ou + Vector3(0, 1.0, 0)
	Outils.boule(_lueur, 0.12, Vector3.ZERO, Color(0.85, 0.9, 1.0), 4.0)
	var lampe := OmniLight3D.new()
	lampe.light_color = Color(0.8, 0.88, 1.0)
	lampe.light_energy = 1.2
	lampe.omni_range = 4.0
	_lueur.add_child(lampe)


func _dresser_le_mur() -> void:
	var scene := get_tree().current_scene
	var roland := Outils.pnj(self, Recit.pnj_de("roland"))
	var ou := Outils.vers_vecteur(_r("mur", [6.0, 0.0, -14.0]))
	if roland != null:
		ou = roland.global_position + Vector3(0, 0, -2.0)
	_mur = Node3D.new()
	_mur.name = "MurDesNoms"
	scene.add_child(_mur)
	ou.y = Outils.sol(_mur, ou.x, ou.z, ou.y)
	_mur.global_position = ou
	Outils.bloc(_mur, Vector3(4.0, 2.6, 0.5), Vector3(0, 1.3, 0), Color(0.32, 0.31, 0.3))
	var noms := Label3D.new()
	var mur_lu := Compte.mur(_deroulement.lire_compte.call())
	noms.text = "\n".join(PackedStringArray(mur_lu.slice(maxi(mur_lu.size() - 12, 0)).map(func(l: Dictionary) -> String: return str(l["nom"]))))
	noms.font_size = 22
	noms.pixel_size = 0.004
	noms.modulate = Color(0.12, 0.12, 0.12)
	noms.position = Vector3(-0.8, 1.4, 0.26)
	_mur.add_child(noms)
	Outils.noter(self, "fin : le mur des noms, %d noms, une place en (%.0f, %.0f, %.0f)" % [mur_lu.size(), ou.x, ou.y, ou.z])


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
	var le_sien: String = _deroulement.joueur.personnage.obtenir_nom()
	var nom := "Maëlle" if _lueur_suit else le_sien
	# Le compte de la partie (en jeu, celui de Sauvegarde, sauvé avec la fin de la quête).
	var sauvegarde := get_node_or_null("/root/Sauvegarde")
	var manche := int(sauvegarde.manche()) if sauvegarde != null and get_tree().current_scene is Node3D and sauvegarde.has_method("manche") else 0
	Compte.graver(_deroulement.lire_compte.call(), nom, "dernier_nom", 18, manche)
	Outils.noter(self, "fin : dernier nom gravé : %s" % nom)
	var noir := Outils.calque_noir(self, 45)
	var lettres := Label3D.new()
	lettres.font_size = 26
	lettres.pixel_size = 0.004
	lettres.modulate = Color(0.08, 0.08, 0.08)
	lettres.position = Vector3(0.9, 0.5, 0.26)
	if is_instance_valid(_mur):
		_mur.add_child(lettres)
	var tween := create_tween()
	for i in mini(2, nom.length()):
		tween.tween_callback(func() -> void: lettres.text = nom.substr(0, i + 1))
		tween.tween_interval(0.35)
	tween.tween_property(noir, "color:a", 1.0, float(_r("eteint_s", 0.6)))
	await tween.finished
	lettres.text = ""
	Outils.noter(self, "passage : nom de Maëlle" if nom == "Maëlle" and _lueur_suit else "passage : nom du héros")
	Outils.noter(self, "fin : l'image s'éteint avant qu'on lise")
	await get_tree().create_timer(float(_r("noir_s", 10.0))).timeout
	var retour := create_tween()
	retour.tween_property(noir, "color:a", 0.0, float(_r("retour_s", 3.0)))
	await retour.finished
	Outils.noter(self, "fin : le jour, la forteresse presque vide")
	noir.get_parent().queue_free()
	queue_free()
