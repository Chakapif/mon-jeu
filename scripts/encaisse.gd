extends Node
## =============================================================================
## encaisse.gd — Le chevalier survit à une attaque mortelle de dragon (#239)
## =============================================================================
## Enfant de pouvoirs.gd, interrogé par CombatJoueur.tuer(). Avec la cuirasse et une
## arme de mêlée, l'attaque ne prend qu'une part de la vie maximale. S'il ne lui en
## reste pas plus, il meurt. Chiffres dans styles.json (« encaisse »).
##
## Le souffle, la charge et les flaques touchent à chaque image : pendant le répit
## qui suit, les autres attaques mortelles ne comptent pas. Le mur de feu, si.
##
## Pour que cela se comprenne tout seul : un choc de métal, l'écran bordé de rouge et
## le héros qui clignote en doré pendant le répit, puis quelques secondes de texte qui
## dit quoi faire. Ce doré n'est pas un coup doré : rien à étourdir ici (CoupDore).

const BarreBoss := preload("res://scripts/barre_boss.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const OR := Color(1.0, 0.78, 0.2)
const ROUGE := Color(0.85, 0.05, 0.0)
const CLIGNOTEMENT_S := 0.25
const OPACITE := 0.65
const TITRE := "Ta cuirasse a encaissé !"
const CONSEIL := "Soigne-toi, ou la prochaine grosse attaque te tue."
const DUREE_TEXTE_S := 3.5
const HAUTEUR := Vector3(0.0, 1.1, 0.0)

var _repit := 0.0
var _duree := 1.0
var _dorure: StandardMaterial3D  # posée par-dessus tout ce qu'il porte
var _voile: CanvasLayer
var _bord: TextureRect
var _texte: VBoxContainer
var _fondu: Tween

var _combat: Node
var _joueur: CharacterBody3D
var _donnees: Node


func _ready() -> void:
	name = "Encaisse"
	_combat = get_parent().get_parent()
	_joueur = _combat.get_parent()
	_donnees = get_node("/root/Joueur")
	_dorure = Effets._matiere(Color(OR, 0.0))
	_creer_le_bord()
	_ecrire_le_texte()


## Vrai si l'attaque s'arrête là : encaissée, ou venue pendant le répit.
func encaisser() -> bool:
	var fiche := Styles.encaisse(_donnees)
	if fiche.is_empty():
		return false
	if en_repit():
		return true
	var vie: int = _combat.stats.pv_courants
	# Arrondi au-dessus : deux coups tuent toujours.
	var perte := ceili(_combat.stats.pv_max * float(fiche["part_de_vie"]))
	if vie <= perte:
		return false
	_combat.stats.blesser(perte)
	if _combat.stats.pv_courants < vie:
		_duree = float(fiche["repit_s"])
		_repit = _duree
		_montrer()
	return true


func en_repit() -> bool:
	return _repit > 0.0


## Mort ou set défait : plus de répit, et plus rien à l'écran.
func finir() -> void:
	_finir_le_repit()
	_effacer_le_texte()


func _finir_le_repit() -> void:
	_repit = 0.0
	if _bord.visible:
		_bord.visible = false
		_dorer(null)


func _physics_process(delta: float) -> void:
	if not en_repit():
		return
	_repit -= delta
	if _repit <= 0.0:
		_finir_le_repit()


func _process(_delta: float) -> void:
	if not en_repit():
		return
	var passe := _duree - _repit
	_dorure.albedo_color.a = OPACITE if fmod(passe, CLIGNOTEMENT_S) < CLIGNOTEMENT_S / 2.0 else 0.0
	_bord.modulate.a = _repit / _duree


func _montrer() -> void:
	Effets.etincelle(_joueur.get_parent(), _joueur.global_position + HAUTEUR)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("encaisse", _joueur.global_position)
	_dorer(_dorure)
	_bord.visible = true
	_effacer_le_texte()
	_texte.visible = true
	_fondu = create_tween()
	_fondu.tween_property(_texte, "modulate:a", 0.0, 0.5).set_delay(DUREE_TEXTE_S)
	_fondu.tween_callback(_texte.hide)


func _effacer_le_texte() -> void:
	if _fondu != null:
		_fondu.kill()
	_texte.hide()
	_texte.modulate.a = 1.0


func _dorer(matiere: Material) -> void:
	for maillage: MeshInstance3D in _joueur.get_node("Knight").find_children("*", "MeshInstance3D", true, false):
		maillage.material_overlay = matiere


# Rouge sur les bords, rien au milieu : on voit toujours où l'on court.
func _creer_le_bord() -> void:
	var degrade := Gradient.new()
	degrade.offsets = PackedFloat32Array([0.55, 1.0])
	degrade.colors = PackedColorArray([Color(ROUGE, 0.0), Color(ROUGE, 0.85)])
	var texture := GradientTexture2D.new()
	texture.gradient = degrade
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 1.0)
	_voile = CanvasLayer.new()
	_voile.name = "Encaisse"
	_voile.layer = 0  # sur le monde, sous l'interface
	_bord = TextureRect.new()
	_bord.texture = texture
	_bord.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bord.stretch_mode = TextureRect.STRETCH_SCALE
	_bord.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bord.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bord.visible = false
	_voile.add_child(_bord)
	add_child(_voile)


# Au-dessus du héros, sous les barres des dragons.
func _ecrire_le_texte() -> void:
	_texte = VBoxContainer.new()
	_texte.visible = false
	_texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texte.set_anchors_preset(Control.PRESET_FULL_RECT)
	_texte.anchor_top = 0.2
	_texte.add_to_group(BarreBoss.GROUPE_DESSOUS)
	for ligne in [[TITRE, 34, OR], [CONSEIL, 24, Color.WHITE]]:
		var etiquette := Label.new()
		etiquette.text = ligne[0]
		etiquette.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		etiquette.mouse_filter = Control.MOUSE_FILTER_IGNORE
		etiquette.add_theme_font_size_override("font_size", ligne[1])
		etiquette.add_theme_color_override("font_color", ligne[2])
		etiquette.add_theme_constant_override("outline_size", 8)
		etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
		_texte.add_child(etiquette)
	_voile.add_child(_texte)
