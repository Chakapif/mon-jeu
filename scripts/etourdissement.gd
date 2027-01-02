extends Node
## =============================================================================
## etourdissement.gd — Le joueur étourdi : ni déplacement, ni dash, ni sort
## =============================================================================
## Un état réutilisable (boss, futur sort...) :
##     const Etourdissement := preload("res://scripts/etourdissement.gd")
##     Etourdissement.appliquer(joueur, 3.0)
##     Etourdissement.est_etourdi(joueur)
## Lu par player.gd (déplacement, saut) et combat_joueur.gd (sorts, dash).
## Avec le système « touche_5_etourdi », le sort de la touche 5 part quand même et le
## relève aussitôt : combat_joueur.gd appelle lever().
## Le chevalier tombe à la renverse, reste au sol puis se relève : il est debout
## quand il peut bouger. Trop court pour cela, il vacille debout. Des étoiles
## tournent au-dessus de sa tête et le temps restant s'affiche ; avec le système
## « etourdi_sans_etoiles », signe_etourdi.gd, une vue troublée et une jauge les remplacent.

const SigneEtourdi := preload("res://scripts/signe_etourdi.gd")
const VueTroublee := preload("res://scripts/vue_troublee.gd")
const LigneEffets := preload("res://scripts/ligne_effets.gd")
## Le groupe des punitions du combat final (punitions.gd) : là, aucune ligne d'effet sous les barres du héros.
const COMBAT_FINAL := &"punitions_boss_final"
const NOM := "Etourdissement"
const HAUTEUR_ETOILES := 0.9  # au-dessus de l'os de la tête
## Tant qu'un nœud de ce groupe existe (le combat final : punitions.gd), rien n'est
## écrit : les étoiles, plus grandes, tournent autour de la tête.
const SANS_TEXTE := &"etourdi_sans_texte"
const TAILLE_SANS_TEXTE := 1.8
const HAUTEUR_SANS_TEXTE := 0.4
const BIBLIOTHEQUE := "etourdi"
const CHUTE := "Death_A"
const RELEVE := "Lie_StandUp"
const VACILLE := "Hit_B"
const DUREE_RELEVE := 1.1     # secondes, à la fin de l'étourdissement

var restant := 0.0

var _repit := 0.0  # secondes sans pouvoir être étourdi par un ennemi ordinaire

var _etoiles: Node3D         # null avec « etourdi_sans_etoiles »
var _texte: Label
var _calque: CanvasLayer
var _jauge: ProgressBar      # le temps qui reste, à la place des secondes écrites
var _total := 0.0
var _vue: VueTroublee
var _passe := 0.0            # secondes depuis le début
var _lecteur: AnimationPlayer
var _squelette: Skeleton3D
var _tete := -1
var _geste := ""             # clip de l'étourdissement en cours
var _mot := ""               # ce qui est écrit sous lui


## [param mot] : ce qui est écrit, « Renversé » pour la foule (foule_qui_presse.gd).
static func appliquer(joueur: Node, duree: float, mot := "Étourdi") -> void:
	var combat := joueur.get_node_or_null("CombatJoueur")
	if duree <= 0.0 or (combat != null and (not combat.est_vivant() or combat.bouclier_leve() or combat.protege() or combat.inebranlable())):
		return
	var etat := preparer(joueur)
	etat.restant = maxf(etat.restant, duree)
	etat._mot = mot
	etat._afficher()
	etat._tomber()
	if combat != null:
		combat.interrompre()


## Ses gestes, chargés une seule fois. Appelé d'avance, la première chute ne fige pas l'image.
static func preparer(joueur: Node) -> Node:
	var etat := joueur.get_node_or_null(NOM)
	if etat == null:
		etat = (load("res://scripts/etourdissement.gd") as GDScript).new()
		etat.name = NOM
		joueur.add_child(etat)
	etat.restant = maxf(etat.restant, duree)
	if joueur.get_tree().get_first_node_in_group(COMBAT_FINAL) == null:  # jamais dans le combat final
		LigneEffets.montrer(joueur, "Étourdi", "etourdi", etat.restant)  # sous ses barres de vie
	etat._afficher()
	etat._tomber()
	if combat != null:
		combat.interrompre()


## Un coup d'ennemi ordinaire, toujours annoncé : court, et jamais coup sur coup
## (« heros » dans data/controles.json). Vrai s'il est étourdi.
static func sonner(joueur: Node, duree: float) -> bool:
	var etat := joueur.get_node_or_null(NOM)
	if etat != null and (etat.restant > 0.0 or etat._repit > 0.0):
		return false
	appliquer(joueur, minf(duree, Catalogue.reglages_controles()["heros"]["etourdi_max_s"]))
	return est_etourdi(joueur)


static func est_etourdi(joueur: Node) -> bool:
	var etat := joueur.get_node_or_null(NOM)
	return etat != null and etat.restant > 0.0


## Fin de l'étourdissement, s'il l'est : debout, sans étoiles ni temps affiché.
static func lever(joueur: Node) -> void:
	var etat := joueur.get_node_or_null(NOM)
	if etat != null and etat.restant > 0.0:
		etat.restant = 0.0
		etat._finir()


## Trois étoiles en rond, à faire tourner au-dessus d'une tête (héros, ennemis).
static func creer_etoiles(a_travers_tout: bool) -> Node3D:
	var etoiles := Node3D.new()
	etoiles.name = "Etoiles"
	for i in 3:
		var etoile := Label3D.new()
		etoile.text = "★"
		etoile.font_size = 64
		etoile.pixel_size = 0.005
		etoile.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		etoile.no_depth_test = a_travers_tout
		etoile.modulate = Color(1.0, 0.9, 0.2)
		etoile.position = Vector3(0.45, 0.0, 0.0).rotated(Vector3.UP, i * TAU / 3.0)
		etoiles.add_child(etoile)
	return etoiles


func _ready() -> void:
	# Visibles même derrière le corps du boss.
	if not SigneEtourdi.actif():
		_etoiles = creer_etoiles(true)
		_etoiles.position = Vector3(0.0, HAUTEUR_ETOILES, 0.0)
		_etoiles.visible = false
		add_child(_etoiles)
	_calque = CanvasLayer.new()
	_texte = Label.new()
	_texte.set_anchors_preset(Control.PRESET_CENTER)
	_texte.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_texte.offset_top = 90.0
	_texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texte.add_theme_font_size_override("font_size", 28)
	_texte.add_theme_constant_override("outline_size", 8)
	_texte.add_theme_color_override("font_outline_color", Color.BLACK)
	_calque.add_child(_texte)
	if _etoiles == null:
		_jauge = _creer_la_jauge()
		_calque.add_child(_jauge)
		_vue = VueTroublee.new(SigneEtourdi.reglages())
		add_child(_vue)
	add_child(_calque)
	_preparer()
	_afficher()
	var joueur := get_node_or_null("/root/Joueur")
	if joueur != null:
		joueur.personnage.pv_change.connect(_sur_pv)


# La mort lève l'étourdissement, même si le retour est immédiat.
func _sur_pv(pv: int, _pv_max: int) -> void:
	if pv <= 0 and restant > 0.0:
		restant = 0.0
		_finir()


func _preparer() -> void:
	var chevalier := get_parent().get_node_or_null("Knight")
	_lecteur = get_parent().get_node_or_null("AnimationPlayer") as AnimationPlayer
	if chevalier == null or _lecteur == null:
		_lecteur = null
		return
	var squelettes := chevalier.find_children("*", "Skeleton3D", true, false)
	if not squelettes.is_empty():
		_squelette = squelettes[0]
		_tete = _squelette.find_bone("head")
	if not _lecteur.has_animation_library(BIBLIOTHEQUE):
		AnimationsKayKit.charger(_lecteur, chevalier, BIBLIOTHEQUE, [CHUTE, RELEVE, VACILLE], [])


func _tomber() -> void:
	# Déjà au sol (second coup) : il y reste, la relève sera plus tard.
	if _geste != CHUTE:
		if restant < Catalogue.reglages_controles()["heros"]["debout_sous_s"]:
			_jouer(VACILLE, 0.1, _longueur(VACILLE) / restant)
		else:
			_jouer(CHUTE, 0.1, 1.0)
	_total = restant
	if _etoiles == null:
		SigneEtourdi.montrer(get_parent(), restant)
		return
	_placer_les_etoiles()
	_etoiles.visible = true


func _jouer(clip: String, fondu: float, cadence: float) -> void:
	if _lecteur == null or not _lecteur.has_animation(BIBLIOTHEQUE + "/" + clip):
		return
	_geste = clip
	_lecteur.play(BIBLIOTHEQUE + "/" + clip, fondu, cadence)


func _longueur(clip: String) -> float:
	var nom := BIBLIOTHEQUE + "/" + clip
	return _lecteur.get_animation(nom).length if _lecteur != null and _lecteur.has_animation(nom) else 0.0


func _physics_process(delta: float) -> void:
	if restant <= 0.0:
		_repit = maxf(_repit - delta, 0.0)
		return
	restant = maxf(restant - delta, 0.0)
	_passe += delta
	var combat := get_parent().get_node_or_null("CombatJoueur")
	if combat != null and not combat.est_vivant():
		restant = 0.0  # la mort lève l'étourdissement
	if restant <= 0.0:
		_finir()
		return
	if restant <= DUREE_RELEVE and _geste == CHUTE:
		# La relève est calée pour finir avec l'étourdissement.
		_jouer(RELEVE, 0.15, maxf(_longueur(RELEVE) / restant, 0.1))
	if _etoiles != null:
		_etoiles.rotate_y(delta * 5.0)
		_placer_les_etoiles()
	_afficher()


# Tout s'arrête net : il peut bouger, player.gd reprend la main.
func _finir() -> void:
	_repit = Catalogue.reglages_controles()["heros"]["repit_s"]
	LigneEffets.retirer(get_parent(), "Étourdi")
	if _etoiles != null:
		_etoiles.visible = false
	else:
		SigneEtourdi.finir(get_parent())
	_calque.visible = false
	_passe = 0.0
	if _vue != null:
		_vue.troubler(0.0, 0.0)
	_geste = ""
	# Sans arrêter le lecteur : à la mort, la chute est peut-être déjà lancée.
	if _lecteur != null:
		get_parent().reprendre_animation()


func _afficher() -> void:
	if _texte == null:
		return
	if _jauge != null:  # aucun mot dans le combat final : la jauge suffit
		_texte.text = _mot
		_texte.visible = not _sans_texte()
		_jauge.value = restant / maxf(_total, restant)
		_calque.visible = restant > 0.0
		_vue.troubler(_passe, restant)
		return
	_texte.text = "%s : %.1f s" % [_mot, restant]
	_calque.visible = restant > 0.0 and not _sans_texte()


## Quelque chose le montre-t-il, dans le monde ?
func se_voit() -> bool:
	return _etoiles.visible if _etoiles != null else SigneEtourdi.de(get_parent()) != null


# Au milieu de l'écran, sous le mot : fine et claire, elle se vide.
func _creer_la_jauge() -> ProgressBar:
	var fiche: Dictionary = SigneEtourdi.reglages()["jauge"]
	var jauge := ProgressBar.new()
	jauge.max_value = 1.0
	jauge.step = 0.0
	jauge.show_percentage = false
	jauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for etat: Array in [["fill", "couleur"], ["background", "fond"]]:
		var fond := StyleBoxFlat.new()
		fond.bg_color = Color(str(fiche[etat[1]]))
		jauge.add_theme_stylebox_override(etat[0], fond)
	jauge.set_anchors_preset(Control.PRESET_CENTER)
	jauge.offset_left = -float(fiche["largeur_px"]) / 2.0
	jauge.offset_right = float(fiche["largeur_px"]) / 2.0
	jauge.offset_top = 130.0
	jauge.offset_bottom = 130.0 + float(fiche["hauteur_px"])
	return jauge


func _sans_texte() -> bool:
	return get_tree().get_first_node_in_group(SANS_TEXTE) != null


# Un Node simple ne transmet pas la position : on la recopie.
func _placer_les_etoiles() -> void:
	var point := (get_parent() as Node3D).global_position + Vector3(0.0, 1.5, 0.0)
	var sans_texte := _sans_texte()
	var hauteur := HAUTEUR_SANS_TEXTE if sans_texte else HAUTEUR_ETOILES
	if _tete >= 0:
		var tete := HerosVisible.pose(_squelette, "head")
		point = (_squelette.global_transform * tete).origin
		hauteur *= tete.basis.get_scale().y  # une petite tête les a plus près d'elle
	_etoiles.scale = Vector3.ONE * (TAILLE_SANS_TEXTE if sans_texte else 1.0)
	_etoiles.global_position = point + Vector3(0.0, hauteur, 0.0)
