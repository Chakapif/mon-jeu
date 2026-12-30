extends Node
## =============================================================================
## bousculade.gd — Un choc envoie quelqu'un plus loin (météorite, charge...)
## =============================================================================
##     const Bousculade := preload("res://scripts/bousculade.gd")
##     Bousculade.bousculer(cible, direction, 5.0)  # vrai si la cible part
## Vaut pour le héros et pour les ennemis : poussé à plat, vite puis de moins en
## moins, arrêté par les murs, sans perdre ses commandes. Ne bougent pas : un gros
## (rayon_corps), un ennemi non repoussable (repoussable()), un héros mort, en vol
## ou derrière son bouclier. Un ennemi qui a repousser() recule par lui-même.

const SolGlissant := preload("res://scripts/mondes/sol_glissant.gd")

const NOM := "Bousculade"
const DUREE := 0.3  # secondes, quelle que soit la distance (plus sur la glace vive)

var _elan := Vector3.ZERO  # direction × distance
var _temps := DUREE
var _duree := DUREE


static func bousculer(cible: Node3D, direction: Vector3, distance: float) -> bool:
	var sens := Vector3(direction.x, 0.0, direction.z).normalized()
	if sens == Vector3.ZERO or distance <= 0.0 or not _peut_partir(cible):
		return false
	if cible.has_method("repousser"):
		cible.repousser(sens, distance)
		return true
	var etat := cible.get_node_or_null(NOM)
	if etat == null:
		etat = (load("res://scripts/bousculade.gd") as GDScript).new()
		etat.name = NOM
		cible.add_child(etat)
	var glisse := SolGlissant.facteur(cible)  # 1 partout ailleurs
	etat._elan = sens * distance * glisse
	etat._duree = DUREE * maxf(1.0, sqrt(glisse))
	etat._temps = 0.0
	etat.set_physics_process(true)
	return true


static func _peut_partir(cible: Node3D) -> bool:
	if not cible is CharacterBody3D or cible.has_method("repoussable") and not cible.repoussable() \
			or "rayon_corps" in cible and cible.rayon_corps > 0.0:
		return false
	var combat := cible.get_node_or_null("CombatJoueur")
	if combat != null and (not combat.est_vivant() or combat.bouclier_leve() or combat.inebranlable() \
			or combat.has_method("insaisissable") and combat.insaisissable()):
		return false
	var vol := cible.get_node_or_null("VolPlane")
	return vol == null or not vol.actif()


func _physics_process(delta: float) -> void:
	var avant := _avancee()
	_temps = minf(_temps + delta, _duree)
	var corps := get_parent() as CharacterBody3D
	# Une pente, ou un mur pris de biais : il glisse le long.
	var choc := corps.move_and_collide(_elan * (_avancee() - avant))
	if choc != null:
		corps.move_and_collide(choc.get_remainder().slide(choc.get_normal()))
	if _temps >= _duree:
		set_physics_process(false)


# Part du trajet déjà faite : rapide au départ, freinée à la fin.
func _avancee() -> float:
	var reste := 1.0 - _temps / _duree
	return 1.0 - reste * reste
