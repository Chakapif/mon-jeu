extends Node
## =============================================================================
## signes_controles.gd — Ce qu'on voit et entend d'un contrôle
## =============================================================================
## Posé par controles_ennemi.gd, dont il suit les signaux. Rien ici ne touche au
## jeu. Peu de signes, mais nets : étoiles (ou signe_etourdi.gd), choc, « Interrompu »,
## « Résiste ». Une seule icône d'état au-dessus de l'ennemi. Les dégâts s'écrivent
## ailleurs, pour tous les coups : chiffres_degats.gd.

const Etourdissement := preload("res://scripts/etourdissement.gd")
const SigneEtourdi := preload("res://scripts/signe_etourdi.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const GivreDuRalenti := preload("res://scripts/givre_du_ralenti.gd")
const GIVRE := Color(0.6, 0.85, 1.0, 0.55)
const DUREE_TEXTE := 0.9
const GRANDS_EFFETS := "grands_effets"
## Au-dessus de ceux de ce groupe, aucun mot (Cethiel avec Vorndrak : duel_dragons.gd).
const SANS_MOT := &"controles_sans_mot"

static var _moment := -1  # pour _encore_un()
static var _montres := 0

var _ennemi: CharacterBody3D
var _controles: Node
var _corps: Node3D       # le modèle : lui seul penche et vacille
var _etoiles: Node3D
var _givre: Node3D       # sur le corps, ou l'ancien disque sans « effets_heros »
var _temps := 0.0
var _penche := 0.0       # inclinaison de l'envol, en radians


func _ready() -> void:
	_controles = get_parent()
	_ennemi = _controles.get_parent()
	_corps = _ennemi.modele_racine
	_controles.commence.connect(_sur_debut)
	_controles.fini.connect(_sur_fin)
	_controles.choc.connect(_sur_choc)
	_controles.envole.connect(func() -> void:
		if _encore_un():
			_son("repousse"))
	_controles.atterri.connect(func() -> void:
		if _encore_un():
			_poussiere(0.4, 2.0, 0.8, "choc_sol")
			_son("choc"))
	_controles.interrompu.connect(func() -> void:
		_texte("Interrompu", Color(0.7, 0.95, 1.0), 0.45)
		_son("interrompu"))
	_controles.refuse.connect(_sur_refus)
	set_process(false)


func _sur_refus() -> void:
	if not _ennemi.is_in_group(SANS_MOT):
		_texte("Résiste", Color(0.85, 0.85, 0.85), 0.45)
		return
	# Sans mot : une gerbe d'étincelles sur la peau, du côté du joueur.
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	var monde := _ennemi.get_parent() as Node3D
	if joueur == null or monde == null or not EffetsHeros.actifs():
		return
	var vers := (joueur.global_position - _ennemi.global_position) * Vector3(1, 0, 1)
	var rayon: float = _ennemi.get("rayon_corps") if _ennemi.get("rayon_corps") != null else 1.0
	EffetsHeros.jouer(monde, "parade", _ennemi.global_position + vers.normalized() * rayon
			+ Vector3.UP * _hauteur() * 0.4, vers)


func _sur_debut(quoi: String, duree: float) -> void:
	match quoi:
		"repousser":
			_ennemi._jouer(_ennemi.anim_touche, true)
			# Penché en arrière, dans le sens où il part.
			_penche = 0.6 if _controles._direction.dot(_corps.global_basis.z) > 0.0 else -0.6
			_poussiere(0.2, 0.9, 0.5, "glissade")
			_son("repousse")
		"etourdir":
			_ennemi._jouer(_ennemi.anim_repos)
			_ennemi.lecteur.speed_scale = 0.4
			if SigneEtourdi.actif():
				SigneEtourdi.montrer(_ennemi, duree)
			else:
				if _etoiles == null:
					_etoiles = Etourdissement.creer_etoiles(false)
					_ennemi.add_child(_etoiles)
					_etoiles.position.y = _hauteur() + 0.3
				_etoiles.visible = true
			_son("etourdi")
		"ralentir":
			# Un objet lancé montre lui-même ce qui retient l'ennemi : glace, aimant.
			var beaux := get_tree().get_first_node_in_group("effets_lances")
			if beaux == null or not beaux.tenir(_ennemi, duree):
				if _givre == null:
					_givre = _creer_givre()
					_ennemi.add_child(_givre)
				_givre.visible = true
			_son("ralenti")
	set_process(true)


func _sur_fin(quoi: String) -> void:
	match quoi:
		"repousser":
			_corps.rotation.x = 0.0
		"etourdir":
			_corps.rotation.z = 0.0
			SigneEtourdi.finir(_ennemi)
			if _etoiles != null:
				_etoiles.visible = false
			# Celui qui rentrait à son poste ne change pas d'état : il remarche ici.
			if _ennemi.etat == _ennemi.Etat.RETOUR:
				_ennemi._jouer(_ennemi.anim_poursuite)
		"ralentir":
			if _givre != null:
				_givre.visible = false
	set_process(_controles.repousse() or _controles.etourdi())


func _process(delta: float) -> void:
	_temps += delta
	if _controles.repousse():
		_corps.rotation.x = lerpf(_corps.rotation.x, _penche, minf(delta * 25.0, 1.0))
	if _controles.etourdi() and _etoiles != null and _etoiles.visible:
		_corps.rotation.z = sin(_temps * 8.0) * 0.2
		_etoiles.rotate_y(delta * 5.0)


func _sur_choc(_contre: Node) -> void:
	var monde := _ennemi.get_parent() as Node3D
	if monde != null and not EffetsHeros.actifs():
		Effets.etincelle(monde, _ennemi.global_position + Vector3.UP + _controles._direction * 0.5)
	_poussiere(0.4, 2.0, 0.8, "choc_sol")
	_son("choc")


# Au-delà du plafond, les nouveaux ne se montrent pas : le jeu reste fluide.
# [param effet] : celui de effets_heros.json, si ce système est allumé.
func _poussiere(depuis: float, jusqu: float, taille: float, effet: String) -> void:
	if EffetsHeros.actifs():
		var ici := _ennemi.global_position
		EffetsHeros.jouer(_ennemi.get_parent(), effet, ici + Vector3.UP * 0.1,
			_controles._direction if effet == "glissade" else Vector3.UP, ici.y)
		return
	if get_tree().get_node_count_in_group(GRANDS_EFFETS) \
			>= int(Catalogue.reglages_controles()["signes"]["effets_max"]):
		return
	var beaux := get_tree().get_first_node_in_group("effets_lances")
	var nuage: Node3D = beaux.bouffee(_ennemi, jusqu) if beaux != null \
			else EffetsDanger.poussiere_ronde(_ennemi, depuis, jusqu, taille)
	nuage.add_to_group(GRANDS_EFFETS)


# Une bombe en projette vingt d'un coup : quelques-uns seulement se montrent et s'entendent.
static func _encore_un() -> bool:
	var moment := Engine.get_physics_frames() / 15  # un quart de seconde
	if moment != _moment:
		_moment = moment
		_montres = 0
	_montres += 1
	return _montres <= int(Catalogue.reglages_controles()["signes"]["effets_max"])


func _hauteur() -> float:
	var barre := _ennemi.get_node_or_null("BarreVie") as Node3D
	return barre.position.y if barre != null else float(_ennemi.donnees["boss"].get("hauteur", 2.2))


func _texte(mots: String, couleur: Color, plus_haut: float) -> void:
	var texte := Label3D.new()
	texte.text = mots
	texte.add_to_group("textes_de_combat")
	texte.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	texte.no_depth_test = true
	texte.pixel_size = 0.01
	texte.font_size = 64
	texte.outline_size = 14
	texte.modulate = couleur
	Signes.ecrire(texte, true)
	texte.position = Vector3(0.0, _hauteur() + 0.35 + plus_haut, 0.0)
	_ennemi.add_child(texte)
	var glisse := texte.create_tween()
	glisse.tween_property(texte, "position:y", texte.position.y + 0.8, DUREE_TEXTE).set_ease(Tween.EASE_OUT)
	glisse.tween_callback(texte.queue_free)


func _creer_givre() -> Node3D:
	if EffetsHeros.actifs():
		return GivreDuRalenti.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 0.75
	disque.bottom_radius = 0.75
	disque.height = 0.06
	disque.material = Effets._matiere(GIVRE)
	var givre := MeshInstance3D.new()
	givre.name = "Givre"
	givre.mesh = disque
	givre.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	givre.position.y = 0.08
	return givre


func _son(evenement: String) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(evenement, _ennemi.global_position + Vector3.UP)
