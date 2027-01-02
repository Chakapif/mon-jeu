extends Node
## =============================================================================
## seigneur.gd — Le seigneur draugr tient deux à trois minutes, par phases
## =============================================================================
## Chaque phase finit à une part de sa vie (« jusqu_a ») ; il n'y descend pas avant « au_moins_s » :
## frapper plus fort ne la raccourcit pas. Ses morts le gardent : tant qu'ils sont debout, au plus
## « garde_au_plus_s », aucun coup ne le touche. Dans la colère, il frappe et court plus vite.
## Réglages : « seigneur », « phases » dans nuit.json. Godot n'a rien de tel ; l'ennemi a déjà de quoi
## changer un coup reçu (ennemi.gd, coup_subi), c'est tout ce qu'il faut.
## Un coup d'essai (les tests, à partir d'ESSAI) passe outre ; /kill aussi (commande_kill.gd).

const ESSAI := 10000000
const GARDE_M := 15.0   # m : ceux qui sont déjà là et le rejoignent

var nuit: Node3D
var lui: CharacterBody3D
## Le numéro de la phase en cours, à partir de 0.
var phase := 0
## Ceux qui le gardent, encore debout.
var gardes: Array[CharacterBody3D] = []

var _phases: Array
var _depuis := 0.0           # s dans la phase en cours
var _garde_depuis := -1.0    # s ; négatif : personne ne le garde
var _cadence := 0.0
var _vitesse := 0.0


func _ready() -> void:
	name = "Phases"
	_phases = nuit.reglages["suite"]["seigneur"]["phases"]
	_cadence = lui.cadence_attaque
	_vitesse = lui.vitesse
	lui.coup_subi = _coup_subi
	_entrer(0)


## Vrai tant que ses morts le gardent : aucun coup ne porte.
func garde() -> bool:
	return _garde_depuis >= 0.0


func _physics_process(delta: float) -> void:
	if not is_instance_valid(lui) or not lui.est_vivant():
		return
	_depuis += delta
	if garde():
		_garde_depuis += delta
		gardes = gardes.filter(func(g: CharacterBody3D) -> bool: return is_instance_valid(g) and g.est_vivant())
		if gardes.is_empty() or _garde_depuis >= float(_phases[phase]["garde_au_plus_s"]):
			_lever_la_garde()
	if phase < _phases.size() - 1 and _part() <= float(_phases[phase]["jusqu_a"]) + 0.001 \
			and _depuis >= float(_phases[phase]["au_moins_s"]):
		_entrer(phase + 1)


func _part() -> float:
	return float(lui.personnage.obtenir_pv()) / lui.pv_max


# La vie sous laquelle il ne descend pas encore.
func _plancher() -> int:
	var p: Dictionary = _phases[phase]
	if phase < _phases.size() - 1:
		return ceili(lui.pv_max * float(p["jusqu_a"]))
	return 1 if _depuis < float(p["au_moins_s"]) else 0


func _coup_subi(_ennemi: CharacterBody3D, montant: int) -> int:
	if montant >= ESSAI:
		return montant
	var debug := get_node("/root/Debug")
	if garde():
		if debug.une_par_seconde("seigneur_garde"):
			nuit.noter("un coup sur le seigneur des morts ne porte pas : %d de sa garde sont debout" % gardes.size())
		return 0
	var reste: int = maxi(lui.personnage.obtenir_pv() - _plancher(), 0)
	if montant > reste and debug.une_par_seconde("seigneur_plancher"):
		nuit.noter("le seigneur des morts ne cède pas encore : %s, %.0f s sur %.0f" % [_phases[phase]["nom"], _depuis, float(_phases[phase]["au_moins_s"])])
	return mini(montant, reste)


func _entrer(numero: int) -> void:
	phase = numero
	_depuis = 0.0
	var p: Dictionary = _phases[numero]
	lui.cadence_attaque = _cadence * float(p.get("cadence", 1.0))
	lui.vitesse = _vitesse * float(p.get("vitesse", 1.0))
	nuit.noter("le seigneur des morts, phase %d sur %d : %s, à %d %% de sa vie, en (%.1f, %.1f, %.1f)" % [
		numero + 1, _phases.size(), p["nom"], roundi(100 * _part()), lui.global_position.x, lui.global_position.y, lui.global_position.z])
	if p.has("dire"):
		var ciblage: Node = get_tree().get_first_node_in_group("ciblage")
		if ciblage != null:
			ciblage.message(String(p["dire"]), 4.0)
	if p.has("gardes"):
		_appeler_la_garde(p["gardes"])


# De nouveaux morts sortent de terre tant qu'il y a de la place (« debout_max ») ; sinon, les plus
# proches de ceux qui sont déjà là le gardent.
func _appeler_la_garde(qui: Dictionary) -> void:
	var ids: Array[String] = []
	for id: String in qui:
		for k in int(qui[id]):
			ids.append(id)
	var ici := lui.global_position
	var voulus := ids.size()
	ids.resize(mini(voulus, maxi(int(nuit.reglages["debout_max"]) - nuit.vivants().size(), 0)))
	for i in ids.size():
		var angle := TAU * i / ids.size()
		var ou := ici + Vector3(cos(angle), 0.0, sin(angle)) * 2.6
		ou.y = nuit.hauteur(ou.x, ou.z) + 0.1 if absf(nuit.hauteur(ou.x, ou.z) - ici.y) < 1.5 else ici.y + 0.1
		var garde_: CharacterBody3D = nuit.creer(ids[i], ou, "la garde du seigneur")
		garde_.distance_detection = 300.0  # ils viennent au héros
		garde_.distance_abandon = 0.0
		gardes.append(garde_)
	var deja: Array = nuit.vivants().filter(func(e: CharacterBody3D) -> bool:
		return e != lui and not e in gardes and e.global_position.distance_to(ici) < GARDE_M)
	deja.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(ici) < b.global_position.distance_to(ici))
	for e: CharacterBody3D in deja.slice(0, voulus - gardes.size()):
		gardes.append(e)
	_garde_depuis = 0.0
	nuit.noter("le seigneur des morts appelle sa garde : %d morts se lèvent autour de lui, %d le rejoignent ; tant qu'ils sont debout, aucun coup ne le touche" % [ids.size(), gardes.size() - ids.size()])
	nuit.son("cor_des_morts")


func _lever_la_garde() -> void:
	_garde_depuis = -1.0
	if gardes.is_empty():
		nuit.noter("la garde du seigneur des morts est abattue : ses coups portent de nouveau")
	else:
		nuit.noter("la garde du seigneur des morts s'efface, %d encore debout : ses coups portent de nouveau" % gardes.size())
