extends Node
## =============================================================================
## foule_signes.gd — Ce qu'on voit et entend de la foule qui presse
## =============================================================================
## Créé par vagues_chateau.gd avec foule_qui_presse.gd, dont il suit les signaux. Aucune
## règle ici, et aucune lampe :
##   juste avant d'être agrippé : un grognement, ceux qui collent tendent les bras ;
##   agrippé : le mot au-dessus du héros, tiré vers eux ; les touches qui le libèrent
##     s'allument, seulement celles qui partiraient ;
##   juste avant de tomber : toute la foule hurle, le cercle rouge se ferme sur ses pieds ;
##   à terre : la touche 5 s'allume, si elle est prête ; relevé : le cercle s'ouvre ;
##   féroces : un cri, les yeux rouges ; calmés : ils s'éteignent, ils reculent d'un pas ;
##   mort : l'écran de fin dit s'il était à terre ou agrippé.
## Le texte est dans le monde, pas sur l'écran : la barre de vie et les sorts restent
## dessinés par-dessus. Réglages : assauts.json, « foule_qui_presse », « signes ».

const Assaut := preload("res://scripts/assaut.gd")
const Bras := preload("res://scripts/foule_bras.gd")
const Cercle := preload("res://scripts/foule_cercle.gd")
const CoupsGroupes := preload("res://scripts/coups_groupes.gd")
const PremierDessin := preload("res://scripts/premier_dessin.gd")
const SecousseCamera := preload("res://scripts/secousse_camera.gd")
const Yeux := preload("res://scripts/foule_yeux.gd")

const REGARDE_TOUTES_LES_S := 0.1
const MOTIF := "foule"                 # sur les cases du HUD
const VERT := Color(0.35, 1.0, 0.4)
const CLIGNOTE_S := 0.3
const TEXTE_M := 2.55                  # au-dessus de ses pieds
const TAILLE := 0.00105                # d'une lettre, à la même taille de près et de loin
const ORANGE := Color(1.0, 0.72, 0.25)
const ROUGE := Color(1.0, 0.22, 0.12)
const TIRE_M := 0.09
const CHUTE_M := 0.14                  # secousse de l'écran quand il tombe
const BUS := ["Bruitages", "Musique", "Ambiance"]
const BAISSER_DB_S := 180.0
const REMONTER_DB_S := 25.0

var _foule: Node
var _vagues: Node3D
var _heros: CharacterBody3D
var _combat: Node
var _knight: Node3D
var _hud: CanvasLayer
var _reglages: Dictionary

var _texte: Label3D
var _cercle: Cercle
var _yeux := Yeux.new()
var _bras := {}               # ennemi -> ses bras (foule_bras.gd)
var _cernees := {}            # cases allumées
var _tire := Vector3.ZERO     # décalage du chevalier en ce moment
var _renverse_par := 0

var _regarde_dans := 0.0
var _tour := 0
var _temps := 0.0
var _avant_de_grogner := 0.0
var _avant_de_crier := 0.0
var _avant_de_hurler := 0.0
var _baisse := 0.0            # décibels en moins pour tout le reste
var _baisse_pendant := 0.0

@onready var _joueur: Node = get_node("/root/Joueur")
@onready var _sons: Node = get_node("/root/Sons")


func _init(foule: Node, vagues: Node3D, heros: CharacterBody3D) -> void:
	name = "FouleSignes"
	_foule = foule
	_vagues = vagues
	_heros = heros


func _ready() -> void:
	_reglages = _foule.reglages()["signes"]
	_combat = _heros.get_node("CombatJoueur")
	_knight = _heros.get_node("Knight")
	_hud = _heros.get_node_or_null("../Hud")
	_texte = _creer_le_texte()
	add_child(_texte)
	_cercle = Cercle.new(_heros)
	add_child(_cercle)
	CoupsGroupes.toutes_les_s = float(_reglages["coups_groupes_s"])
	for nom: String in BUS:
		var bus := AudioServer.get_bus_index(nom)
		AudioServer.add_bus_effect(bus, AudioEffectAmplify.new())
		AudioServer.set_bus_effect_enabled(bus, _rang(bus), false)
	_foule.bientot_agrippe.connect(_sur_bientot_agrippe)
	_foule.agrippe.connect(_sur_agrippe)
	_foule.alerte.connect(_sur_alerte)
	_foule.alerte_finie.connect(_cercle.effacer)
	_foule.renverse.connect(_sur_renverse)
	_foule.releve.connect(_sur_releve)
	_foule.feroce.connect(_sur_feroce)
	_foule.calme.connect(_sur_calme)
	for passe: Signal in [_foule.agrippement_evite, _foule.libere]:
		passe.connect(func(_par_un_sort := false) -> void: _regarder())
	_dessiner_d_avance()


# Les sons et le groupement des coups vivent plus longtemps que la carte.
func _exit_tree() -> void:
	CoupsGroupes.toutes_les_s = 0.0
	for nom: String in BUS:
		var bus := AudioServer.get_bus_index(nom)
		if _rang(bus) >= 0:
			AudioServer.remove_bus_effect(bus, _rang(bus))


## Ce que l'écran de fin écrit, ou "" si la foule n'y est pour rien de plus que d'habitude.
## [param dernier] : qui a donné le dernier coup. Un troll est nommé, même en pleine foule.
func cause(dernier: String, autour: int) -> String:
	var gros: bool = _reglages["nommes"].any(func(mot: String) -> bool: return mot in dernier.to_lower())
	if _foule.a_terre():
		return Assaut.mot("renverse") % (Assaut.mot("foule") % _renverse_par) + (Assaut.mot("acheve") % dernier if gros else "")
	if autour < int(Assaut.reglages()["fin"]["foule_des"]):
		return ""
	if gros:
		return "Tué par : " + dernier + Assaut.mot("autour") % autour
	return Assaut.mot("agrippe") % (Assaut.mot("foule") % autour) if _foule.est_agrippe() else ""


# --- À chaque image -------------------------------------------------------------------------

func _process(delta: float) -> void:
	_temps += delta
	_avant_de_grogner -= delta
	_avant_de_crier -= delta
	_avant_de_hurler -= delta
	_etouffer(delta)
	_regarde_dans -= delta
	if _regarde_dans <= 0.0:
		_regarde_dans = REGARDE_TOUTES_LES_S / 3.0
		_tour = (_tour + 1) % 3
		match _tour:  # jamais tout dans la même image
			0: _ecrire()
			1: _yeux.suivre(_foule.feroces())
			2: _tendre_les_bras(_foule.qui_le_tient())
	if _texte.visible:
		_texte.global_position = _heros.get_global_transform_interpolated().origin + Vector3.UP * TEXTE_M
		var battement := absf(sin(_temps * 11.0)) if _foule.en_alerte() else 0.0
		_texte.pixel_size = TAILLE * (1.0 + 0.15 * battement)
		_texte.modulate = ROUGE.lerp(Color.WHITE, 0.35 * battement) if _foule.en_alerte() else ORANGE


# Tiré d'un côté puis de l'autre : le modèle seulement, il reste où il est.
func _physics_process(delta: float) -> void:
	var voulu := Vector3.ZERO
	if _foule.est_agrippe() and _combat.est_vivant():
		voulu = Vector3(sin(_temps * 13.0) + 0.5 * sin(_temps * 29.0), 0.0, cos(_temps * 17.0)) * TIRE_M / 1.5
	if voulu == Vector3.ZERO and _tire == Vector3.ZERO:
		return
	var avant := _tire
	_tire = _tire.move_toward(voulu, delta * 1.5)
	_knight.position += _tire - avant


# Chacun dix fois par seconde, et tous aussitôt quand quelque chose change.
func _regarder() -> void:
	_ecrire()
	_yeux.suivre(_foule.feroces())
	_tendre_les_bras(_foule.qui_le_tient())


# Le mot au-dessus de lui, et ses touches.
func _ecrire() -> void:
	var dit := ""
	if _foule.en_alerte():
		dit = _reglages["mots"]["alerte"]
	elif _foule.est_agrippe():
		dit = _reglages["mots"]["agrippe"]
	_texte.visible = dit != ""
	if dit != "" and _texte.text != dit:
		_texte.text = dit
	_cerner(_cases_qui_sauvent())


# --- Ses touches ---------------------------------------------------------------------------

func _cases_qui_sauvent() -> Array:
	if not _combat.est_vivant():
		return []
	if _foule.a_terre():
		var survie: int = _combat.CASE_DE_SURVIE
		return [survie] if _partirait(survie) and _combat._part_meme_etourdi(_combat._barre()[survie]) else []
	if _foule.est_agrippe() or _foule.en_alerte():
		return _foule.reglages()["libere"].map(func(case: float) -> int: return int(case)).filter(_partirait)
	return []


func _partirait(case: int) -> bool:
	var barre: Array = _combat._barre()
	var id: String = barre[case] if case < barre.size() else ""
	if id == "" or _combat.recharge_restante(id) > 0.0:
		return false
	var capacite: Dictionary = _joueur.capacite(id)
	if capacite.is_empty() or _combat.pouvoirs != null and _combat.pouvoirs.refus(capacite) != "":
		return false
	return _combat.stats.mana_courante >= capacite["cout_mana"] and _combat._charges >= int(capacite.get("charges_requises", 0))


func _cerner(cases: Array) -> void:
	if _hud == null:
		return
	var teinte := VERT if fmod(_temps, CLIGNOTE_S * 2.0) < CLIGNOTE_S else Color.WHITE
	for case: int in _cernees.keys():
		if not case in cases:
			_cernees.erase(case)
			_hud.faire_briller(case, false, MOTIF)
	for case: int in cases:
		_cernees[case] = true
		_hud.faire_briller(case, true, MOTIF, teinte)


# --- Leurs bras ----------------------------------------------------------------------------

# Quelques-uns seulement : dans une foule, on n'en voit pas plus. Celui qui le tient continue
# tant qu'il colle, puis un autre prend sa place.
func _tendre_les_bras(ennemis: Array) -> void:
	var places := int(_reglages["bras"])
	for ennemi in _bras.keys():
		if not is_instance_valid(ennemi):
			_bras.erase(ennemi)
		elif _bras[ennemi].tendu:
			if ennemi.est_vivant() and ennemi in ennemis:
				places -= 1
			else:
				_bras[ennemi].tendre(false)
	for ennemi in ennemis:
		if places <= 0:
			return
		if not is_instance_valid(ennemi) or not ennemi.est_vivant() or _bras.has(ennemi) and _bras[ennemi].tendu:
			continue
		if not _bras.has(ennemi):
			var squelettes: Array = ennemi.modele_racine.find_children("*", "Skeleton3D", true, false)
			if squelettes.is_empty() or not Bras.possible(squelettes[0]):
				continue
			_bras[ennemi] = Bras.new(ennemi, _heros)
			squelettes[0].add_child(_bras[ennemi])
		_bras[ennemi].tendre(true)
		places -= 1


# --- Chaque moment -------------------------------------------------------------------------

func _sur_bientot_agrippe(ennemis: Array, _dans_s: float) -> void:
	_tendre_les_bras(ennemis)
	if _avant_de_grogner <= 0.0:
		_avant_de_grogner = float(_reglages["grogne_toutes_les_s"])
		_sons.jouer("foule_grogne")


func _sur_agrippe(ennemis: Array) -> void:
	_noter("agrippé par %d" % ennemis.size())
	_regarder()


func _sur_alerte(ennemis: Array, dans_s: float) -> void:
	_noter("encerclé par %d, à terre dans %.1f s" % [ennemis.size(), dans_s])
	_cercle.fermer(dans_s)
	_regarder()
	if _avant_de_hurler <= 0.0:
		_avant_de_hurler = float(_reglages["hurle_toutes_les_s"])
		_hurler()


func _sur_renverse(combien: int, a_terre_s: float) -> void:
	_noter("renversé par %d, %.1f s à terre" % [combien, a_terre_s])
	_renverse_par = combien
	_cercle.effacer()
	SecousseCamera.secouer(get_tree(), CHUTE_M)
	_regarder()


func _sur_releve(ennemis: Array) -> void:
	if not ennemis.is_empty():
		_noter("relevé, %d reculent" % ennemis.size())
		_cercle.ouvrir()
	_regarder()


func _sur_feroce(combien: int) -> void:
	_noter("féroces, %d autour de lui" % combien)
	_regarder.call_deferred()  # la foule vient de changer d'humeur, pas encore de vitesse
	if _avant_de_crier <= 0.0:
		_avant_de_crier = float(_reglages["crie_toutes_les_s"])
		_sons.jouer("foule_feroce")


# Mort, ou la vague finie, personne ne recule.
func _sur_calme() -> void:
	_yeux.suivre({})
	if not _vagues.en_cours() or not _combat.est_vivant():
		return
	for ennemi: Node3D in _foule.presents():
		if ennemi._impact_dans < 0.0:
			ennemi.repousser(ennemi.global_position - _heros.global_position, float(_reglages["calme_recul_m"]))


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("foule", quoi)


# --- Le hurlement --------------------------------------------------------------------------

# Il ne peut pas monter plus haut sans grésiller : c'est tout le reste qui baisse.
func _hurler() -> void:
	var lecteur: Node = _sons.jouer("foule_hurle")
	if lecteur != null:
		lecteur.volume_db += linear_to_db(maxf(_sons.obtenir_volume("bruitages"), 0.0001))
		_baisse_pendant = float(_reglages["hurle_s"])


func _etouffer(delta: float) -> void:
	_baisse_pendant -= delta
	var voulu: float = _reglages["hurle_baisse_db"] if _baisse_pendant > 0.0 else 0.0
	if _baisse == voulu:
		return
	_baisse = move_toward(_baisse, voulu, delta * (BAISSER_DB_S if voulu < _baisse else REMONTER_DB_S))
	for nom: String in BUS:
		var bus := AudioServer.get_bus_index(nom)
		var rang := _rang(bus)
		if rang >= 0:
			AudioServer.get_bus_effect(bus, rang).volume_db = _baisse
			AudioServer.set_bus_effect_enabled(bus, rang, _baisse < 0.0)


static func _rang(bus: int) -> int:
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectAmplify:
			return i
	return -1


# --- Le texte, et le premier dessin ----------------------------------------------------------

func _creer_le_texte() -> Label3D:
	var texte := Label3D.new()
	texte.name = "TexteDeLaFoule"
	texte.font_size = 64
	texte.outline_size = 20
	texte.pixel_size = TAILLE
	texte.outline_modulate = Color(0.08, 0.0, 0.0)
	texte.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	texte.fixed_size = true
	texte.no_depth_test = true
	texte.render_priority = 12
	texte.outline_render_priority = 11
	texte.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	texte.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	texte.visible = false
	return texte


# Sans cela, la première alerte figerait l'image (premier_dessin.gd).
func _dessiner_d_avance() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if get_tree().get_first_node_in_group("prechauffage") == null:
		await get_tree().process_frame
	while is_inside_tree() and get_viewport().disable_3d:
		await get_tree().process_frame
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return
	var temoin := Node3D.new()
	add_child(temoin)
	# Près d'une torche, la peau a une autre version : une lampe sans éclat, le temps du chargement.
	var lampe := OmniLight3D.new()
	lampe.light_energy = 0.01
	temoin.add_child(lampe)
	var peau := ShaderMaterial.new()
	peau.shader = Yeux.PEINTS
	for matiere: Material in [_cercle.material_override, peau, Yeux.matiere_des_points()]:
		var carre := MeshInstance3D.new()
		carre.mesh = QuadMesh.new()
		carre.material_override = matiere
		temoin.add_child(carre)
	var texte := _creer_le_texte()
	texte.text = _reglages["mots"]["alerte"]
	texte.visible = true
	temoin.add_child(texte)
	for i in 8:
		if not is_instance_valid(camera) or not is_inside_tree():
			return
		temoin.global_transform = PremierDessin.derriere(camera)
		PremierDessin.garder(temoin)
		await get_tree().process_frame
	temoin.queue_free()
