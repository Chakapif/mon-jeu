extends Node
## =============================================================================
## saut_de_gardien.gd — Il s'arrête net, prévient, et saute sur le héros
## =============================================================================
## Posé par gardien_d_epreuve.gd sur le gardien dont le coin a une clé « saut » : l'Ogre.
## Il part de temps en temps à la place de son coup, sur un héros dans son coin, ou qui l'a
## frappé de plus loin. Courir ne sert à rien. Trois temps : il s'arrête, il prévient (un cri,
## un signe sur lui, un sur le héros), il saute.
##
## Ce qui compte, c'est la touche, pas la distance :
##   - touche 3 depuis le signal : il s'écrase là où était le héros, sur les siens, sonné ;
##   - touche 5 en cours quand il retombe, ou qui attend la fin d'un tir : elle l'arrête ;
##   - rien : le héros est sonné, et sous la moitié de la vie du gardien il perd une part de
##     sa vie entière, sans compter l'armure.
##
## Un écran ouvert en plein saut (une carte à choisir) : ce saut est oublié, il recommencera.
## Réglages : epreuves.json, son coin, « saut ».

const Etourdissement := preload("res://scripts/etourdissement.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const NOM := "Saut"
const CRI := "cri_du_saut"
const SIGNES := &"signes_du_saut"
const TOUCHE_3 := 2            # les cases commencent à 0
const TOUCHE_5 := 4
const SONNE := "Sonné !"
const A_COTE_M := 1.2          # il ne retombe pas dans le corps du héros
const EN_L_AIR_M := 1.5        # plus haut que ça, il l'attrape en l'air
const OR := Color(1.0, 0.85, 0.3)
const ROUGE := Color(1.0, 0.12, 0.05)
const ECLAT := 0.55
const FIGE_APRES_S := 0.3
const AU_SOL_S := 0.25         # dans son geste, l'instant où il est retombé, accroupi

var _gardien: CharacterBody3D  # gardien_d_epreuve.gd
var _fiche: Dictionary
var _avant := 0.0              # secondes avant le prochain
var _temps := -1.0             # secondes depuis qu'il s'est arrêté, -1 : aucun saut
var _signale := false
var _parti := false
var _mortel := false           # sous la moitié de sa vie quand il prévient
var _evite := false
var _la := Vector3.ZERO        # où était le héros en partant
var _depart := Vector3.ZERO
var _voix: AudioStreamPlayer3D
var _signes: Array[Node] = []


func _init(gardien: CharacterBody3D, fiche: Dictionary) -> void:
	name = NOM
	_gardien = gardien
	_fiche = fiche
	_avant = float(fiche["premier_s"])


func _ready() -> void:
	_voix = get_node("/root/Sons").donner_une_voix(CRI, self)


# Le jeu s'arrête en plein saut : au retour, il ne resterait plus le temps de réagir.
func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_PAUSED and en_cours() and not _evite:
		oublier()
		avancer_le_prochain()


func en_cours() -> bool:
	return _temps >= 0.0


## Il a prévenu et n'est pas retombé : c'est maintenant que la touche 3 compte.
func previent() -> bool:
	return _signale


## Secondes avant qu'il retombe, INF s'il ne saute pas.
func reste() -> float:
	return _debut_du_vol() + float(_fiche["vol_s"]) - _temps if en_cours() else INF


func voix() -> AudioStreamPlayer3D:
	return _voix


## Pour essayer : le prochain part dès que possible.
func avancer_le_prochain() -> void:
	_avant = 0.0


## À chaque image. Vrai tant qu'il saute : il ne fait rien d'autre.
func avancer(delta: float) -> bool:
	if not en_cours():
		if not _gardien.se_bat_ici():
			return false
		_avant -= delta
		if _avant > 0.0 or not _gardien.peut_sauter(delta) or _occupe_en_l_air() or Etourdissement.est_etourdi(_heros()):
			return false
		_s_arreter()
	elif not _gardien._joueur_vivant() or not _evite and _gardien._la_herse_le_separe(false):
		oublier()
		return false
	_temps += delta
	if not _parti:
		_gardien._regarder(_heros().global_position - _gardien.global_position)
	if not _signale and _temps >= float(_fiche["arret_s"]):
		_prevenir()
	if _temps >= _debut_du_vol():
		_voler()
	if reste() <= 0.0:
		_retomber()
	return true


## Il n'a pas eu lieu : le héros est mort ou à l'abri de la herse, lui est mort, ou le jeu s'est
## arrêté.
func oublier() -> void:
	if not en_cours():
		return
	_finir()
	_gardien.global_position = _gardien._ramener(_gardien.global_position)


func _heros() -> CharacterBody3D:
	return _gardien._joueur


func _combat() -> Node:
	return _heros().get_node("CombatJoueur")


func _debut_du_vol() -> float:
	return float(_fiche["arret_s"]) + float(_fiche["signal_s"])


# En plein bond ou en plein piqué, sa touche 3 vient de servir.
func _occupe_en_l_air() -> bool:
	return _combat().en_bond()


# --- Les trois temps ------------------------------------------------------------------------

func _s_arreter() -> void:
	_temps = 0.0
	_evite = false
	_depart = _gardien.global_position
	_gardien.velocity = Vector3.ZERO
	_gardien._jouer(_gardien.anim_repos)


func _prevenir() -> void:
	_signale = true
	_mortel = _gardien.sous_la_moitie()
	_gardien._jouer(_fiche["gestes"]["prepare"], true)
	_montrer(ROUGE if _mortel else OR)
	if _voix != null:
		_voix.position = Vector3.UP * float(_gardien.reglage["taille"])
		_voix.play()
	if not _combat().capacite_lancee.is_connected(_sur_capacite):
		_combat().capacite_lancee.connect(_sur_capacite)


func _voler() -> void:
	if not _parti:
		_parti = true
		_gardien._jouer(_fiche["gestes"]["saute"], true)
	var arrivee := _arrivee()
	var part := clampf(1.0 - reste() / float(_fiche["vol_s"]), 0.0, 1.0)
	_gardien.global_position = _depart.lerp(arrivee, part) + Vector3.UP * sin(part * PI) * float(_fiche["hauteur_m"])
	if arrivee.distance_to(_depart) > 0.1:
		_gardien._regarder(arrivee - _depart)


func _retomber() -> void:
	if not _evite and _attend_son_tour(TOUCHE_3):
		_evite = true
		_la = _heros().global_position
	var arrivee := _arrivee()
	_finir()
	_gardien.global_position = arrivee
	_gardien.se_reposer()
	_avant = float(_fiche["toutes_les_s"])
	_gardien._jouer(_fiche["gestes"]["retombe"], true)
	_gardien.lecteur.seek(AU_SOL_S, true)
	EffetsDanger.poussiere_ronde(_gardien, 0.5, float(_fiche["rayon_m"]), 1.5)
	get_node("/root/Sons").jouer("choc", arrivee)
	_gardien.coup_donne.emit()
	if _evite:
		_noter("évité, il s'écrase")
		_gardien.ecraser(_gardien._les_siens_dans([_zone(arrivee)]))
		_gardien.rester_coince(float(_fiche["sonne_s"]), SONNE)
	elif _attend_son_tour(TOUCHE_5) or _combat().bloque_le_coup():
		_noter("arrêté par la touche 5")
	else:
		_toucher()


func _finir() -> void:
	_temps = -1.0
	_signale = false
	_parti = false
	_effacer()
	if _voix != null:
		_voix.stop()
	if is_instance_valid(_heros()) and _combat().capacite_lancee.is_connected(_sur_capacite):
		_combat().capacite_lancee.disconnect(_sur_capacite)


# Sonné d'abord : une charge partie trop tôt s'arrête là, elle n'adoucit rien.
func _toucher() -> void:
	_noter("touché%s" % (", la moitié de sa vie en moins" if _mortel else ""))
	Etourdissement.appliquer(_heros(), float(_fiche["etourdi_s"]))
	if _mortel:
		get_node("/root/Debug").annoncer_attaque(_gardien, "saut")
		_combat().recevoir_part_de_vie(float(_fiche["part_de_vie"]), _fiche["cause"])


# --- Répondre ---------------------------------------------------------------------------------

func _sur_capacite(capacite: Dictionary) -> void:
	if _signale and not _evite and _est_la_touche(TOUCHE_3, capacite["id"]):
		_evite = true
		_la = _heros().global_position
		for ennemi in _gardien._les_siens_dans([_zone(_arrivee())]):
			ennemi.etourdir(reste() + FIGE_APRES_S)


func _est_la_touche(case: int, id: String) -> bool:
	return id != "" and _combat()._barre().find(id) == case


# Pressée à temps, mais le coup en cours doit porter d'abord (combat_joueur.gd).
func _attend_son_tour(case: int) -> bool:
	return _est_la_touche(case, _combat()._appui_garde)


func _arrivee() -> Vector3:
	var cible := _la if _evite else _heros().global_position
	var recul := ((_depart - cible) * Vector3(1.0, 0.0, 1.0)).limit_length(A_COTE_M)
	var sol: Vector3 = _gardien._ramener(cible + recul)
	if not _evite and cible.y - sol.y > EN_L_AIR_M:
		return cible + recul + Vector3.DOWN * EN_L_AIR_M
	return sol


func _zone(centre: Vector3) -> Dictionary:
	return _gardien._zone(centre, float(_fiche["rayon_m"]))


# --- Le signal --------------------------------------------------------------------------------

func _montrer(couleur: Color) -> void:
	_signes = [_signe(_gardien, float(_gardien.reglage["taille"]) + 1.2, 0.014, couleur), _signe(_heros(), 2.9, 0.007, couleur)]
	var eclat := StandardMaterial3D.new()
	eclat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eclat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	eclat.albedo_color = Color(couleur, ECLAT)
	_couvrir(eclat)


func _signe(sur: Node3D, haut: float, taille: float, couleur: Color) -> Label3D:
	var signe := Label3D.new()
	signe.text = "!"
	signe.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	signe.no_depth_test = true
	signe.modulate = couleur
	signe.font_size = 160
	signe.outline_size = 40
	signe.pixel_size = taille
	signe.position = Vector3.UP * haut
	signe.add_to_group(SIGNES)
	sur.add_child(signe)
	return signe


func _effacer() -> void:
	for signe in _signes:
		if is_instance_valid(signe):
			signe.queue_free()
	_signes.clear()
	_couvrir(null)


func _couvrir(matiere: Material) -> void:
	for maille: MeshInstance3D in _gardien.modele_racine.find_children("*", "MeshInstance3D", true, false):
		maille.material_overlay = matiere


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("epreuves", "saut de %s : %s" % [_gardien.personnage.obtenir_nom(), quoi])
