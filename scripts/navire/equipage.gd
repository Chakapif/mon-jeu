extends Node3D
## =============================================================================
## equipage.gd — Les morts du navire : qui se montre, et quand
## =============================================================================
## Des ennemis ordinaires (pnjs.json : noye_harponneur, noye_gabier), avec chacun leur geste.
## Ils se réveillent quand le héros monte à bord. Chaque montée où l'un d'eux tombe fait
## passer à la troupe suivante de « passages » : jamais deux fois le même combat.
## Sur un pont qui avance, la carte des chemins ne vaut rien : ils vont droit sur le héros.

const Apparition := preload("res://scripts/apparition.gd")
const Pont := preload("res://scripts/navire/pont_du_navire.gd")
const Chute := preload("res://scripts/navire/chute_du_gabier.gd")
const Harpon := preload("res://scripts/navire/harpon.gd")
const ORIGINE := "navire fantôme"


## À la place de navigation_ennemis.gd : aucun chemin, donc tout droit.
class SansChemins extends Node:
	func chemin(_de: Vector3, _a: Vector3) -> PackedVector3Array:
		return PackedVector3Array()


var reglages: Dictionary
var pont: Pont

var _garde: Dictionary      # « montees » : combien de troupes déjà entamées
var _troupe: Array = []
var _morts: Array[CharacterBody3D] = []
var _reveil := -1.0         # secondes depuis la montée ; négatif : ils attendent
var _suivant := 0
var _entamee := false
var _chutes := 0            # en train de tomber


func _init(tous_les_reglages: Dictionary, le_pont: Pont, garde: Dictionary) -> void:
	name = "Equipage"
	reglages = tous_les_reglages
	pont = le_pont
	_garde = garde
	var passages: Array = reglages["equipage"]["passages"]
	_troupe = passages[mini(int(garde.get("montees", 0)), passages.size() - 1)]


func se_reveiller() -> void:
	if _reveil < 0.0:
		_reveil = 0.0


## Ceux qui sont là, debout ou tombés.
func tous() -> Array:
	_morts = _morts.filter(func(m: Variant) -> bool: return is_instance_valid(m) and not m.is_queued_for_deletion())
	return _morts


func debout() -> int:
	return tous().filter(func(m: Node) -> bool: return m.est_vivant()).size()


func partir() -> void:
	for mort: Node in tous():
		mort.queue_free()
	queue_free()


func _physics_process(delta: float) -> void:
	if _reveil < 0.0 or _suivant >= _troupe.size():
		return
	_reveil += delta
	var fiche: Dictionary = _troupe[_suivant]
	if _reveil < float(fiche["a_s"]) or debout() + _chutes >= int(reglages["equipage"]["a_la_fois"]):
		return
	var place := Vector3(fiche["place"][0], fiche["place"][1], fiche["place"][2])
	if fiche.get("d_en_haut", false):
		if not _heros_a_bord():
			return  # il attend que quelqu'un passe dessous
		_chutes += 1
		var chute := Chute.new(self, fiche)
		pont.add_child(chute)
		chute.finie.connect(func() -> void: _chutes -= 1)
	else:
		poser(fiche["id"], pont.au_sol(place))
	_suivant += 1


func _heros_a_bord() -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	return heros != null and pont.porte(heros) and heros.get_node("CombatJoueur").est_vivant()


## Le met debout sur le pont, à [param place] (repère du navire).
func poser(id: String, place: Vector3) -> CharacterBody3D:
	var mort := Apparition.creer(id)
	mort.set_meta("origine", ORIGINE)
	mort.position = pont.to_global(place) + Vector3.UP * 0.05
	add_child(mort, true)
	mort.route = null
	var sans_chemins := SansChemins.new()
	mort.add_child(sans_chemins)
	mort._navigation = sans_chemins
	mort.distance_abandon = 0.0
	mort.hauteur_abandon = 0.0
	mort.reapparition = 0.0
	mort.mort.connect(_sur_mort.bind(mort))
	if id == "noye_harponneur":
		mort.add_child(Harpon.new(mort, pont, reglages["gestes"]["harpon"]))
	_morts.append(mort)
	_noter("%s se dresse" % get_node("/root/Debug").id_de(mort))
	return mort


func _sur_mort(mort: Node) -> void:
	_noter("%s est tombé, il en reste %d debout" % [get_node("/root/Debug").id_de(mort), debout()])
	if not _entamee:
		_entamee = true
		_garde["montees"] = int(_garde.get("montees", 0)) + 1


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("navire", quoi)
