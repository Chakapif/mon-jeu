extends "res://scripts/coup_annonce.gd"
## =============================================================================
## lame_de_l_ennemi.gd — Un guerrier mort arrache un sabre planté, et frappe
## =============================================================================
## Un sabre à portée de main et le héros pas loin : il s'arrête, l'arrache (on peut l'en
## empêcher), puis abat un gros coup annoncé comme les autres (coup_annonce.gd) : bouclier,
## pas de côté ou esquive. Touché ou non, la lame casse et il reste ouvert un instant.
##
## La part de vie qu'il retire est « part_du_coup » x « fois », sans jamais dépasser
## « part_max » : aucun coup ne tue seul. Réglages : « lame_ennemie » de monde.json.

const PORTEURS := &"lames_ennemies"   # ceux qui en tiennent une, ou l'arrachent
const MAIN := "handslot.l"            # la droite tient déjà son sabre
const REESSAI := 2.0                  # secondes après en avoir été empêché

var armee := false

var _monde: Node3D
var _regles: Dictionary
var _arrache := 0.0   # secondes avant de l'avoir en main
var _visee := -1
var _attache: BoneAttachment3D


static func donner(ennemi: CharacterBody3D, monde: Node3D, regles: Dictionary) -> void:
	var lame: Node = (load("res://scripts/mondes/lame_de_l_ennemi.gd") as GDScript).new()
	lame.name = NOM
	lame._monde = monde
	lame._regles = regles
	ennemi.add_child(lame)


func _ready() -> void:
	_ennemi = get_parent()
	fiche = _regles.duplicate()
	fiche["degats_part"] = 0.0  # calculée à chaque coup, voir _annoncer()
	_ennemi.gestes.append(self)
	_ennemi.mort.connect(_sur_mort)
	fini.connect(_sur_fini)
	add_child(Signes.new())


func tenir(delta: float) -> bool:
	if _arrache > 0.0:
		_arrache -= delta
		_rester_sur_place(delta)
		if _arrache <= 0.0:
			_prendre()
		return true
	if not armee and not tient() and _attente <= 0.0:
		_visee = _sabre_a_prendre()
		if _visee >= 0:
			_se_pencher()
			return true
	return super(delta)


func tient() -> bool:
	return _arrache > 0.0 or super()


## Étourdi ou repoussé pendant qu'il l'arrache : le sabre reste planté. Pendant qu'il le
## lève : il le garde.
func annuler() -> bool:
	if _arrache > 0.0:
		_arrache = 0.0
		_attente = REESSAI
		remove_from_group(PORTEURS)
		_monde.noter("%s empêché d'arracher un sabre" % _monde.debug().id_de(_ennemi))
		return true
	return super()


# --- L'arracher -------------------------------------------------------------------

func _sabre_a_prendre() -> int:
	if not _ennemi.etat in [_ennemi.Etat.ATTAQUE, _ennemi.Etat.POURSUITE] or _ennemi._impact_dans >= 0.0 \
			or not _ennemi.is_on_floor() or not is_instance_valid(_ennemi._joueur) or not _ennemi._joueur_vivant() \
			or _ennemi.global_position.distance_to(_ennemi._joueur.global_position) > float(_regles["heros_m"]) \
			or get_tree().get_node_count_in_group(PORTEURS) >= int(_regles["a_la_fois"]):
		return -1
	return _monde.lames.la_plus_proche(_ennemi.global_position, float(_regles["cherche_m"]))


func _se_pencher() -> void:
	add_to_group(PORTEURS)
	_arrache = float(_regles["arrache_s"])
	_ennemi._regarder(_monde.lames.place(_visee) - _ennemi.global_position)
	_ennemi._jouer(_ennemi.GESTE_ARRACHER, true)
	_ennemi.lecteur.speed_scale = 1.3 / _arrache  # le clip dure 1,3 s
	_monde.noter("%s arrache un sabre" % _monde.debug().id_de(_ennemi))


func _prendre() -> void:
	_ennemi._jouer(_ennemi.anim_poursuite)
	# Le héros l'a pris avant lui.
	if not _monde.lames.arracher(_visee):
		remove_from_group(PORTEURS)
		return
	armee = true
	_monde.lames.son("coup_dague", _ennemi.global_position)
	var squelettes: Array[Node] = _ennemi.modele_racine.find_children("*", "Skeleton3D", true, false)
	if squelettes.is_empty() or squelettes[0].find_bone(MAIN) < 0:
		return
	_attache = BoneAttachment3D.new()
	_attache.name = "SabreEnMain"
	_attache.bone_name = MAIN
	squelettes[0].add_child(_attache)
	_attache.add_child(_monde.lames.en_main(_visee, 1.35))


# --- Frapper ----------------------------------------------------------------------

func _peut_commencer() -> bool:
	return armee and super()


## La part de vie que perd le héros de référence.
func part() -> float:
	return minf(float(_regles["part_du_coup"]) * float(_regles["fois"]), float(_regles["part_max"]))


func _annoncer() -> void:
	# coup_annonce.gd la multiplie par la force de l'ennemi : ici, « part_max » passe avant.
	fiche["degats_part"] = part() / (maxf(_ennemi.force, 0.01) if _ennemi.rarete_de_reference() != "" else 1.0)
	super()


func _sur_fini(abattu: bool) -> void:
	if abattu and armee:
		_monde.noter("%s abat son sabre arraché : la lame casse" % _monde.debug().id_de(_ennemi))
		_monde.lames.eclater(_attache.global_position if is_instance_valid(_attache) else _ennemi.global_position + Vector3.UP)
		_monde.lames.son("interrompu", _ennemi.global_position)
		_lacher()


func _sur_mort() -> void:
	_arrache = 0.0
	super.annuler()
	_lacher()


func _lacher() -> void:
	armee = false
	remove_from_group(PORTEURS)
	if is_instance_valid(_attache):
		_attache.queue_free()
	_attache = null
