extends Node3D
## =============================================================================
## infernal_vue.gd — Ce qu'on voit de l'infernal, en plus de son corps
## =============================================================================
## Enfant d'infernal.gd, dont il suit les signaux : annonce de son coup, poussière
## quand il frappe, braises et lueur autour de lui, flammes sur ceux qu'il brûle.
## Affichage seulement. Aucun son : l'utilisateur les fournira.
##
## Avec le système « infernal_sol_fendu » (carte d'essai), c'est le sol qui prévient : il se
## fend sur de la braise et se soulève, exactement là où ses poings touchent
## (effets_zone/annonce.gd, matière « feu »). Sinon, une zone rouge.

const Effets := preload("res://scripts/effets_danger.gd")
const BRAISES := preload("res://scenes/effets/infernal_braises.tscn")
const BRULURE := preload("res://scenes/effets/infernal_brulure.tscn")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const CHOC := preload("res://scenes/effets/meteorite_choc.tscn")
const NOM_BRULURE := "BrulureInfernal"
const RAYON_DU_CHOC := 4.0  # celui pour lequel cette scène est faite
const ROUGE := Color(1.0, 0.04, 0.02, 0.5)
const ANNONCE := preload("res://scenes/effets_zone/annonce.tscn")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const SOL_FENDU := "infernal_sol_fendu"
const MATIERE := "feu"   # sa ligne dans effets_zone.json
const DENIVELE := 1.2    # m, du milieu au bord : au-delà, c'est un mur ou un trou

var _zone: Node3D
var _sol: EffetZone  # le sol qui se fend, à la place de la zone rouge
var _leve := 0.0     # 0 : à plat ; 1 : le coup tombe
var _duree := 1.0    # secondes entre les deux
var _braises: Node3D

@onready var _infernal: Node3D = get_parent()


func _ready() -> void:
	_infernal.coup_annonce.connect(_montrer_la_zone)
	_infernal.coup_fini.connect(_retirer_la_zone)
	_infernal.brule.connect(_bruler)
	_infernal.mort.connect(_s_eteindre)
	_braises = BRAISES.instantiate()
	# Par le catalogue : le parent n'est pas encore prêt quand son enfant l'est.
	_braises.position.y = Catalogue.obtenir_pnj(_infernal.id_pnj)["taille_m"] * 0.5
	add_child(_braises)


# La zone reste où elle est, même s'il est poussé.
func _montrer_la_zone(zone: Dictionary) -> void:
	if Catalogue.systeme_actif(SOL_FENDU):
		_leve = 0.0
		_duree = zone["duree"]
		_fendre_le_sol(zone["centre"], zone["rayon"])
	_zone = Node3D.new()
	_zone.top_level = true
	_zone.position = zone["centre"]
	add_child(_zone)
	if _sol == null:
		Effets.disque(_zone, zone["rayon"], ROUGE)


func _fendre_le_sol(centre: Vector3, rayon: float) -> void:
	_sol = ANNONCE.instantiate()
	_sol.name = "SolFendu"
	_sol.boss = MATIERE
	_sol.geste = "esquiver"
	_sol.relief = func(ou: Vector3) -> float:
		var y: Variant = PlaceDeCombat.terrain(self, Vector3(ou.x, centre.y + DENIVELE, ou.z))
		return y if y != null and absf(y - centre.y) < DENIVELE else centre.y
	_sol.add_to_group("annonce_sol")
	add_child(_sol)
	var forme := EffetZone.rond(rayon)
	_sol.annoncer(Transform3D(Basis.IDENTITY, centre), forme[0], forme[1], _infernal.global_position)


# Le sol se soulève de plus en plus, jusqu'au coup.
func _physics_process(delta: float) -> void:
	if _sol != null:
		_leve = minf(_leve + delta / _duree, 1.0)
		_sol.suivre(_leve)


# Au coup, tout retombe et il s'efface tout seul ; abandonné, il disparaît.
func _refermer_le_sol(porte: bool) -> void:
	if _sol == null:
		return
	_sol.remove_from_group("annonce_sol")
	if porte:
		_sol.frapper()
	else:
		_sol.annuler()
	_sol = null


func _retirer_la_zone(porte: bool) -> void:
	_refermer_le_sol(porte)
	if not is_instance_valid(_zone):
		return
	for enfant in _zone.get_children():
		enfant.queue_free()
	if porte:
		_soulever_la_terre(_zone)
	get_tree().create_timer(1.6, false, true).timeout.connect(_zone.queue_free)
	_zone = null


# La terre et la poussière du choc d'une météorite, sans son feu.
func _soulever_la_terre(ou: Node3D) -> void:
	var choc: Node3D = CHOC.instantiate()
	choc.scale = Vector3.ONE * float(_infernal.infernal["rayon_m"]) / RAYON_DU_CHOC
	choc.get_node("Eclair").free()
	Poussiere.au_lieu_des_taches([choc.get_node("Anneau"), choc.get_node("Terre")])
	ou.add_child(choc)
	for gerbe: String in ["Anneau", "Terre"]:
		choc.get_node(gerbe).emitting = true


# Avec le feu de lave, une seule à la fois sur le héros, même si plusieurs le brûlent.
func _bruler(cible: Node3D) -> void:
	if not _infernal.donnees["feu"].is_empty() and cible.has_node(NOM_BRULURE):
		return
	var flammes: CPUParticles3D = BRULURE.instantiate()
	flammes.name = NOM_BRULURE
	cible.add_child(flammes)
	flammes.emitting = true
	flammes.finished.connect(flammes.queue_free)


func _s_eteindre() -> void:
	for source: CPUParticles3D in _braises.find_children("*", "CPUParticles3D"):
		source.emitting = false
	create_tween().tween_property(_braises.get_node("Lueur"), "light_energy", 0.0, 1.5)
