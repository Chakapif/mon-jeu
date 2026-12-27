extends Node3D
## =============================================================================
## bascule.gd — Geste à essayer : le haut et le bas s'inversent
## =============================================================================
## Toutes les « bascule_toutes_les_s », la dalle du haut devient le sol : le joueur
## doit être sous elle, sinon il tombe dans le vide. Le sol luit en violet là où il y
## a une dalle au-dessus. Un rayon efface aussi le sol, pour tout l'essai.
## Les dalles et le demi-tour sont dans deux_dalles.gd ; ici, les horloges et les
## chutes. Tous les nombres sont dans data/gestes/bascule.json.

signal fini(reussi: bool)
signal message(texte: String)
signal note(texte: String)

const DeuxDalles := preload("res://scripts/gestes/deux_dalles.gd")
const REGLAGES := "res://scripts/bdd/data/gestes/bascule.json"
const MARGE_RAYON_S := 1.0   # entre un rayon et une bascule : un danger à la fois

enum Etat { CALME, RETOURNEMENT, RETOMBEE }

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
var etat := Etat.CALME
var dalles: DeuxDalles

var _joueur: CharacterBody3D
var _avant_bascule: float = reglages["bascule_toutes_les_s"]
var _avant_rayon: float = reglages["rayon_toutes_les_s"]
var _rayon_dans := 0.0
var _depuis := 0.0            # depuis le début de l'essai
# Pour le journal : de quoi juger si le geste est trop dur.
var _abri := 0.0              # depuis combien de temps il a une dalle au-dessus de lui
var _marges := []             # le même temps, à chaque bascule (0 : rien au-dessus)
var _debout := 0
var _rayons := 0
var _touches := 0
var _trous := 0               # chutes hors d'une bascule


func _ready() -> void:
	process_physics_priority = 10  # après le joueur
	dalles = DeuxDalles.new(reglages)
	add_child(dalles)
	dalles.retournees.connect(func() -> void: etat = Etat.RETOMBEE)


func demarrer(joueur: Node3D) -> void:
	_joueur = joueur
	revenir(joueur)
	message.emit(reglages["phrase"])


func arreter() -> void:
	set_physics_process(false)
	_joueur = null


## Après une chute ou une mort. Les trous restent : seule la place change.
func revenir(joueur: Node3D) -> void:
	dalles.finir_le_tour()
	etat = Etat.CALME
	var place := dalles.place_sure(global_position)
	if place == Vector3.INF:
		fini.emit(false)  # plus de sol où poser le joueur
		return
	joueur.global_position = place


func _physics_process(delta: float) -> void:
	if _joueur == null:
		return
	_depuis += delta
	if float(reglages["duree_essai_s"]) > 0.0 and _depuis >= float(reglages["duree_essai_s"]):
		fini.emit(true)
		set_physics_process(false)
		return
	_abri = _abri + delta if dalles.couvert(_joueur.global_position) else 0.0
	_avant_bascule -= delta
	_avant_rayon -= delta
	if etat == Etat.RETOURNEMENT:
		return
	if etat == Etat.RETOMBEE and _joueur.is_on_floor():
		etat = Etat.CALME
		_debout += 1
		note.emit("bascule %d passée, debout" % dalles.fois)
	if _tombe():
		return
	_suivre_le_rayon(delta)
	if _avant_bascule <= float(reglages["bascule_annonce_s"]) and not dalles.eclaire():
		dalles.eclairer()
		_sonner("son_annonce")
	if _avant_bascule <= 0.0:
		etat = Etat.RETOURNEMENT
		_avant_bascule = reglages["bascule_toutes_les_s"]
		_sonner("son_bascule")
		_marges.append(_abri)
		note.emit("bascule %d : %s" % [_marges.size(), "sous une dalle depuis %.1f s" % _abri
			if _abri > 0.0 else "rien au-dessus de lui"])
		dalles.basculer([_joueur], -_joueur.camera_rig.global_basis.z)


func _tombe() -> bool:
	if _joueur.global_position.y > global_position.y - float(reglages["chute_du_geste_m"]):
		return false
	if etat != Etat.RETOMBEE:
		_trous += 1
	message.emit(reglages["phrase_chute"] if etat == Etat.RETOMBEE else reglages["phrase_trou"])
	revenir(_joueur)
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	return true


func _suivre_le_rayon(delta: float) -> void:
	if dalles.rayon_annonce():
		_rayon_dans -= delta
		if _rayon_dans <= 0.0:
			dalles.effacer_le_rayon()
			var esquive := dalles.porte(_joueur.global_position)
			_rayons += 1
			_touches += 0 if esquive else 1
			note.emit("rayon esquivé" if esquive else "rayon : plus de sol sous le joueur")
			_sonner("son_rayon")
		return
	# Jamais en même temps qu'une bascule : il attend qu'elle soit passée.
	if _avant_rayon <= 0.0 and etat == Etat.CALME \
			and _avant_bascule > float(reglages["rayon_annonce_s"]) + MARGE_RAYON_S:
		_avant_rayon += float(reglages["rayon_toutes_les_s"])
		_rayon_dans = reglages["rayon_annonce_s"]
		# Il part du milieu de la dalle et passe là où est le joueur.
		var sens := (_joueur.global_position - global_position) * Vector3(1, 0, 1)
		dalles.annoncer_le_rayon(_joueur.global_position, sens if sens.length() > 1.0 else _joueur.devant())
		_sonner("son_annonce")


func bilan() -> String:
	return "bascules : %d, dont %d debout%s ; rayons : %d, dont %d sous ses pieds ; tombé %d fois dans un trou" % [
		_marges.size(), _debout, "" if _marges.is_empty()
		else " (sous une dalle depuis %.1f s au plus juste)" % _marges.min(), _rayons, _touches, _trous]


func _sonner(cle: String) -> void:
	var evenement: String = reglages.get(cle, "")
	if evenement != "" and _joueur != null:
		get_node("/root/Sons").jouer(evenement, _joueur.global_position)
