extends Node3D
## =============================================================================
## manches.gd — Ce qui entoure les manches des mines
## =============================================================================
## Les manches elles-mêmes sont dans vagues_chateau.gd (nœud ../Vagues), le nain qui les
## lance aussi. Ici :
##   le réveil dans le noir, au début d'une partie (manches_reveil.gd) ;
##   les trois premiers gobelins, qui frappent à la porte tant que la quête n'est pas finie ;
##   la foule qui s'entasse sur le tombeau (manches_marche.gd, manches_places.gd) ;
##   les tambours, de plus en plus pressés quand elle grossit ;
##   le nain, qui fait le mort dès qu'ils entrent ;
##   au journal de la partie, les coups reçus et la porte qui cède (journal_des_coups.gd).
## Réglages : assauts_manches.json, « tambours » et « entassement ».

const Apparition := preload("res://scripts/apparition.gd")
const Assaut := preload("res://scripts/assaut.gd")
const JournalDesCoups := preload("res://scripts/journal_des_coups.gd")
const Lieu := preload("res://scripts/mines/lieu.gd")
const Marche := preload("res://scripts/mines/manches_marche.gd")
const Places := preload("res://scripts/mines/manches_places.gd")
const Reveil := preload("res://scripts/mines/manches_reveil.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const PREMIERE := "quete_premiers_os"
const PREMIERS := {"gobelin_1": "gobelin_des_mines", "gobelin_2": "gobelin_des_mines", "gobelin_3": "gobelin_des_mines"}
const GALERIES := ["galerie_ouest", "galerie_nord", "galerie_est"]
const GESTE_MORT := "faire_le_mort"  # pnjs.json
const ENTRE_REGARDS_S := 0.25
## Trois petits coups à la porte, puis un silence.
const COUPS_S := [0.35, 0.35, 5.0]

var _premiers: Array[Node3D] = []
var _coup := 0
var _avant_de_frapper := 3.0
var _places: Places
var _en_manche := false
var _avant_de_regarder := 0.0
var _nain_couche := false
var _tambours := false
var _battus := 0          # coups de tambour depuis le début de la manche
var _avant_le_coup := 0.0

@onready var _quetes: GestionnaireQuetes = get_node("/root/Joueur").quetes
@onready var _vagues: Node3D = get_node("../Vagues")
@onready var _heros: CharacterBody3D = get_node("../Player")
@onready var _nain: Node3D = get_node("../Pnjs/Nain")


func _ready() -> void:
	_vagues.marche_de = _marche_vers_le_tombeau
	_vagues.add_child(JournalDesCoups.new(_heros, _vagues))
	var demon: Node3D = get_parent().demon
	demon.commence.connect(_sur_demon)
	demon.vaincu.connect(_sur_demon_vaincu)
	_quetes.change.connect(_poser_les_premiers, CONNECT_DEFERRED)
	_poser_les_premiers()
	if _quetes.situation(PREMIERE) == "a_donner":
		get_parent().add_child.call_deferred(Reveil.new())


func _process(delta: float) -> void:
	_frapper_a_la_porte(delta)
	_avant_de_regarder -= delta
	if _avant_de_regarder <= 0.0:
		_avant_de_regarder = ENTRE_REGARDS_S
		# Pas les signaux des vagues : une partie rouverte en pleine manche ne les redonne pas.
		var en_manche: bool = _vagues.en_cours() and _vagues.restants() > 0
		if en_manche != _en_manche:
			_en_manche = en_manche
			tambours(en_manche)
		_faire_le_mort(_vagues.en_cours() and _vagues.dedans() > 0)
	if _tambours:
		_avant_le_coup -= delta
		if _avant_le_coup <= 0.0:
			_battre()


# --- Les tambours ----------------------------------------------------------------

## Ils commencent avec la manche et se taisent avec elle, ou quand le démon arrive.
func tambours(actifs: bool) -> void:
	_tambours = actifs
	_battus = 0
	_avant_le_coup = 0.0


func tambours_battent() -> bool:
	return _tambours


# D'abord une longue annonce, tout près et très fort, avec la poussière qui tombe du noir en
# rythme. Ensuite coup par coup, au loin, par une galerie puis l'autre : plus il y en a sur
# le tombeau, moins ils respirent.
func _battre() -> void:
	var fiche: Dictionary = Assaut.reglages()["tambours"]
	var rythme: Array = fiche["entre_coups_s"]
	var temps := _battus % rythme.size()
	var sons := get_node("/root/Sons")
	if _battus < int(fiche["coups_d_annonce"]):
		if _battus == 0:
			sons.jouer("tambour_annonce")
		if temps == 0:
			Poussiere.souffler(get_parent(), _heros.global_position + Vector3.UP * 7.0, Vector3(7.0, 0.5, 7.0), 14, 1.1,
				Vector3.DOWN * 2.0)
	else:
		sons.jouer("tambour", Lieu.place(GALERIES[_battus / rythme.size() % GALERIES.size()]) + Vector3.UP * 3.0)
	_avant_le_coup = float(rythme[temps])
	_battus += 1
	if temps == rythme.size() - 1 and _battus >= int(fiche["coups_d_annonce"]):
		var foule := clampf(_vagues.dedans() / float(fiche["foule"]), 0.0, 1.0)
		_avant_le_coup += lerpf(float(fiche["silence_s"]), float(fiche["silence_presse_s"]), foule)


func _sur_demon() -> void:
	tambours(false)
	_quetes.textes_en_plus[Assaut.QUETE] = Assaut.phrase("pendant_10")


func _sur_demon_vaincu() -> void:
	get_node("/root/Joueur").assaut.cethiel_battu += 1  # l'écran de fin le compte (« boss_vaincu »)


# --- L'entassement ---------------------------------------------------------------

func _marche_vers_le_tombeau(ennemi: CharacterBody3D, points: PackedVector3Array, porte: int, tetu: bool, cote: float) -> Marche:
	if _places == null:
		_places = Places.new(Lieu.place("tombeau"), _heros, Assaut.reglages()["entassement"])
	return Marche.new(ennemi, points, porte, tetu, cote, _places)


# --- Le nain ---------------------------------------------------------------------

# Couché, on lui marche dessus sans buter sur lui.
func _faire_le_mort(oui: bool) -> void:
	if oui == _nain_couche:
		return
	_nain_couche = oui
	_nain.get_node("Collision").set_deferred("disabled", oui)
	var clip: String = "%s/%s" % [_nain.bibliotheque_animations, _nain.donnees["gestes"].get(GESTE_MORT, "")]
	if not _nain.lecteur.has_animation(clip):
		return
	if oui:
		_nain.lecteur.play(clip, 0.2)
	else:
		_nain.lecteur.play_backwards(clip)
		_nain.lecteur.queue("%s/%s" % [_nain.bibliotheque_animations, _nain.anim_repos])


# --- Les trois premiers ----------------------------------------------------------

func _poser_les_premiers() -> void:
	if not _premiers.is_empty() or _quetes.situation(PREMIERE) not in ["a_donner", "en_cours"]:
		return
	for id: String in PREMIERS:
		var gobelin := Apparition.creer(PREMIERS[id])
		gobelin.position = Lieu.place(id)
		gobelin.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
		gobelin.mort.connect(_enterrer.bind(gobelin))
		_premiers.append(gobelin)
		add_child(gobelin)


func _enterrer(gobelin: Node3D) -> void:
	_premiers.erase(gobelin)
	get_tree().create_timer(gobelin.duree_cadavre).timeout.connect(gobelin.queue_free)


# Tant que personne ne vient, l'un après l'autre.
func _frapper_a_la_porte(delta: float) -> void:
	_avant_de_frapper -= delta
	if _avant_de_frapper > 0.0:
		return
	var calmes := _premiers.filter(func(g: Variant) -> bool: return is_instance_valid(g) and g.etat == g.Etat.REPOS)
	if calmes.is_empty():
		_avant_de_frapper = 1.0
		return
	_avant_de_frapper = COUPS_S[_coup]
	var gobelin: Node3D = calmes[_coup % calmes.size()]
	_coup = (_coup + 1) % COUPS_S.size()
	get_node("/root/Sons").jouer("coups_a_la_porte", Lieu.place("porte") + Vector3.UP * 1.5)
	gobelin._jouer(gobelin.anim_attaque, true)
	var suite := gobelin.create_tween()  # part avec lui
	suite.tween_interval(1.2)
	suite.tween_callback(func() -> void:
		if gobelin.etat == gobelin.Etat.REPOS:
			gobelin._jouer(gobelin.anim_repos))
