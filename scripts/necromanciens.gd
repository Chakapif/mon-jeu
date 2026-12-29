extends Node3D
## =============================================================================
## necromanciens.gd — Dans quelle vague vient le nécromancien, et qui il relève
## =============================================================================
## Système « necromancien » (data/systemes.json), éteint par défaut. Réglages :
## data/necromancien.json. Lui-même : necromancien.gd.
##
## Un relevé est un squelette neuf, posé là où l'autre est tombé, et attendu par la
## vague comme les siens. Sa mort est « en sursis » (ennemi.gd) et le reste : ni niveau,
## ni butin, ni quête. Ce que le premier corps portait reste par terre.
##
## Pour l'essayer : /necromancien au terminal, ou F1. Il vient alors avec trois
## squelettes.

const Apparition := preload("res://scripts/apparition.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Signes := preload("res://scripts/signes_necromancien.gd")
const Vagues := preload("res://scripts/vagues.gd")
const Commandes := "res://scripts/commandes_terminal.gd"

const ID := "necromancien"
const FAMILLE := "squelette"
const DEJA := &"deja_releve"   # sur un corps qui a servi
const ESCORTE := ["squelette_guerrier", "squelette_hache", "squelette_bretteur"]
const ALERTE := Color(0.72, 0.85, 0.62)

var _reglages: Dictionary
var _vagues: Node
var _debout := {}  # nécromancien -> ses relevés


func _ready() -> void:
	name = "Necromanciens"
	add_to_group("necromanciens")
	_reglages = Catalogue.reglages_necromancien()
	_vagues = get_tree().get_first_node_in_group("vagues")
	if _vagues != null:
		_vagues.vague_preparee.connect(_sur_vague_preparee)
	if ResourceLoader.exists(Commandes):
		(load(Commandes) as GDScript).ajouter("necromancien", "fait venir le nécromancien et trois squelettes", commande)


## Vrai s'il vient dans cette vague.
func vient(numero: int) -> bool:
	var regle: Dictionary = _reglages["vagues"]
	var depuis := numero - int(regle["premiere"])
	return depuis >= 0 and depuis % int(regle["toutes_les"]) == 0


# Il prend la place des derniers de la liste, et entre parmi les premiers.
func _sur_vague_preparee(numero: int, composition: Array) -> void:
	if not vient(numero) or ID in composition:
		return
	var regle: Dictionary = _reglages["vagues"]
	for i in mini(int(regle["a_la_place_de"]) - 1, composition.size() - 1):
		composition.pop_back()
	composition[mini(int(regle["rang"]), composition.size() - 1)] = ID


## Appelé par tout nécromancien qui apparaît, d'où qu'il vienne.
func suivre(lui: CharacterBody3D) -> void:
	_debout[lui] = []
	Signes.poser(lui)
	lui.mort.connect(_sur_sa_mort.bind(lui))
	lui.tree_exited.connect(func() -> void: _debout.erase(lui))
	var debug := get_node("/root/Debug")
	debug.noter("necromancien", "arrive : %s" % debug.id_et_lieu(lui))
	_dire("Un nécromancien relève les morts : tue-le en premier", ALERTE)


# --- Relever ------------------------------------------------------------------------

## Les corps qu'il peut relever à [param rayon] mètres de [param ici], le plus proche
## d'abord.
func a_relever(ici: Vector3, rayon: float) -> Array:
	var corps := get_tree().get_nodes_in_group("ennemis").filter(func(e: Node3D) -> bool:
		return _relevable(e) and e.global_position.distance_to(ici) <= rayon)
	corps.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(ici) < b.global_position.distance_squared_to(ici))
	return corps


func _relevable(e: Node) -> bool:
	return not e.est_vivant() and e.donnees["famille"] == FAMILLE and not e.is_queued_for_deletion() \
		and not e.has_meta(DEJA) and not e.fouille and not e.retenir_mort


## Relève ceux de [param corps] qui sont encore là. Renvoie combien.
func relever(corps: Array, lui: CharacterBody3D) -> int:
	var combien := 0
	for mort in corps:
		if is_instance_valid(mort) and _relevable(mort):
			_relever_un(mort, lui)
			combien += 1
	return combien


func _relever_un(mort: Node3D, lui: CharacterBody3D) -> void:
	mort.set_meta(DEJA, true)
	mort.modele_racine.visible = false
	var releve := Apparition.creer(mort.id_pnj)
	releve.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
	releve.set_meta("origine", "relevé")
	releve.position = mort.global_position + Vector3.UP * 0.05
	releve.retenir_mort = true  # et jamais achevé : sa mort ne rapporte rien
	add_child(releve)
	releve.renforcer(mort.renfort_vie * float(_reglages["relever"]["part_de_vie"]), mort.force)
	releve.part_du_coup = mort.part_du_coup
	releve.distance_detection = 10000.0  # il vient chercher le héros, comme une vague
	releve.distance_abandon = 0.0
	_debout[lui].append(releve)
	if _vagues != null:
		_vagues.accueillir(releve)
	# Le temps de se mettre debout : il ne frappe pas encore.
	releve._changer_etat(releve.Etat.TOUCHE)
	releve._reaction = _reglages["relever"]["debout_s"]
	Signes.lever(releve, _reglages["relever"]["debout_s"])


# --- Sa mort -------------------------------------------------------------------------

# Rien ne les tient plus debout : ils s'affaissent, sans mourir.
func _sur_sa_mort(lui: CharacterBody3D) -> void:
	var regle: Dictionary = _reglages["mort"]
	var siens: Array = _debout.get(lui, []).filter(func(e) -> bool: return is_instance_valid(e) and e.est_vivant())
	for releve: CharacterBody3D in siens:
		var pv: int = releve.personnage.obtenir_pv()
		releve.personnage.modifier_pv(-mini(roundi(pv * float(regle["part_de_vie_perdue"])), pv - 1))
		var controles := Controles.de(releve)
		if controles != null:
			controles.etourdir(regle["etourdi_s"])
	Signes.liberer(lui, siens)
	var debug := get_node("/root/Debug")
	debug.noter("necromancien", "tué : %s, %d relevé(s) affaibli(s)" % [debug.id_et_lieu(lui), siens.size()])


# --- Pour l'essayer --------------------------------------------------------------------

## Le nécromancien et trois squelettes, autour du héros. Celui qui est là, s'il y en a un.
func envoyer() -> CharacterBody3D:
	for lui: CharacterBody3D in _debout:
		if lui.est_vivant():
			return lui
	var lui := _poser(ID, float(_reglages["distance_m"]) + 3.0, 0.0)
	if lui == null:
		return null
	for i in ESCORTE.size():
		_poser(ESCORTE[i], 7.0, (i - 1) * 0.5)
	return lui


func _poser(id: String, distance: float, angle: float) -> CharacterBody3D:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var camera := get_viewport().get_camera_3d()
	if heros == null:
		return null
	var devant := -camera.global_basis.z if camera != null else Vector3.FORWARD
	devant = Vector3(devant.x, 0.0, devant.z).normalized().rotated(Vector3.UP, angle)
	var navigation := Navigation.pour(self)
	for i in 12:
		var voulu := heros.global_position + devant.rotated(Vector3.UP, i * TAU / 12.0) * distance
		var point: Vector3 = navigation.point_praticable(voulu)
		var sol: Variant = PlaceDeCombat.terrain(self, point + Vector3.UP * 2.0)
		if sol == null or point.distance_to(voulu) > 4.0 or not navigation.mene_a(point, heros.global_position):
			continue
		var ennemi := Apparition.creer(id)
		ennemi.set_meta("poste_bulle", true)
		ennemi.set_meta("origine", "appelé")
		ennemi.position = Vector3(point.x, sol + 0.05, point.z)
		add_child(ennemi)
		ennemi.distance_detection = 10000.0
		ennemi.distance_abandon = 0.0
		if _vagues != null:
			_vagues.accueillir(ennemi)
		return ennemi
	return null


## Réponse à /necromancien.
func commande(_arguments: PackedStringArray) -> String:
	return "Le nécromancien arrive." if envoyer() != null else "Il n'a pas la place d'apparaître ici."


func _dire(texte: String, couleur: Color) -> void:
	var messages := get_parent().get_node_or_null("ButinJoueur")
	if messages != null:
		messages.message(texte, couleur)
