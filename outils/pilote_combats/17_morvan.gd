extends RefCounted
## =============================================================================
## 17_morvan.gd — Le pilote de l'alpha, quête 17 : le dernier assaut, puis Morvan devant
## =============================================================================
## Module de outils/pilote_alpha.gd (outils/LISEZMOI.md, « Les combats des quêtes »).
##   pere     le combat final continue : le même duel que la quête 16 (sorcier.gd), jusqu'au
##            dernier assaut tenu (« étape FIN »). Attendre n'y gagne rien : il frappe et pare.
##   devant   Morvan revient à taille d'homme et se met devant lui. Il le désigne d'un clic
##            droit bref et le frappe (touche de son premier sort prêt), trois fois : il tombe.
##            CHOIX PROVISOIRE : frapper (« choix:morvan » = frappe), le plus court.
## Il lit le jeu, il n'écrit rien : touches et souris par 16_les_cinq_prisonniers/mains.gd.

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Seize := preload("res://outils/pilote_combats/16_les_cinq_prisonniers.gd")
const SORTS := ["coup_puissant", "lancer_poignards", "boule_de_feu", "foudre"]
const CLIC_TOUTES_LES_S := 0.5

var _seize: Seize = Seize.new()   # le combat, tel qu'il se joue à la quête 16
var _mains: Mains
var _debut_s := 0.0
var _clic_a := -10.0
var _heure := 0.0
var _vu_morvan := false
var _frappes := 0


func debut(pilote, etape: Dictionary) -> bool:
	if not is_instance_valid(pilote._joueur) or not pilote._joueur.is_inside_tree():
		return false  # la carte change : le héros d'avant est libéré
	_debut_s = float(pilote._temps)
	match str(etape.get("id", "")):
		"pere":
			var pris: bool = await _seize.debut(pilote, etape)
			_mains = _seize._mains
			return pris
		"devant":
			if _mains == null or _mains.pilote != pilote:
				_mains = Mains.new(pilote)
			_mains.noter("quête 17, étape devant : il attend Morvan, puis le frappe (choix provisoire : frapper)")
			return true
	return false


func image(pilote, etape: Dictionary) -> bool:
	if not is_instance_valid(pilote._joueur) or not pilote._joueur.is_inside_tree():
		return false  # la carte change : le héros d'avant est libéré
	if str(etape.get("id", "")) == "pere":
		return _seize.image(pilote, etape)
	var delta: float = pilote._joueur.get_physics_process_delta_time()
	_heure += delta
	_mains.tic(delta)
	if pilote._joueur.get_tree().paused:
		_mains.lacher_tout()
		return true
	var morvan := _morvan(pilote)
	if morvan == null:
		_mains.arreter()
		return true
	if not _vu_morvan:
		_vu_morvan = true
		_mains.noter("Morvan est devant lui, à %.1f m" % pilote._joueur.global_position.distance_to(morvan.global_position))
	_mains.tourner_vers(morvan.global_position)
	if not bool(morvan.get("touchable")):
		return true  # à genoux : il attend qu'il se relève
	var ciblage: Node = pilote._joueur.get_node("Ciblage")
	if ciblage.cible_actuelle() != morvan:
		if _heure - _clic_a > CLIC_TOUTES_LES_S:
			_clic_a = _heure
			_mains.designer(morvan)
		return true
	for sort: String in SORTS:
		if _mains.lancer(sort):
			_frappes += 1
			break
	return true


func fin(pilote, etape: Dictionary) -> void:
	if not is_instance_valid(pilote._joueur):
		return
	if str(etape.get("id", "")) == "pere":
		await _seize.fin(pilote, etape)
		return
	if _mains != null:
		_mains.lacher_tout()
		_mains.noter("quête 17, étape devant : fin après %d s, %d touches de sort sur Morvan, choix « %s »" % [
			roundi(float(pilote._temps) - _debut_s), _frappes, str(pilote._histoire.deroulement.memoire().valeur("choix:morvan"))])


# Ce qu'on frappe sur lui : la cible posée sur « MorvanDevant » (morvan_devant.gd).
func _morvan(pilote) -> Node3D:
	var scene: Node = pilote._joueur.get_tree().current_scene
	var corps: Node = scene.get_node_or_null("MorvanDevant") if scene != null else null
	if corps == null:
		return null
	for enfant in corps.get_children():
		if enfant is Node3D and enfant.has_signal("blesse"):
			return enfant
	return null
