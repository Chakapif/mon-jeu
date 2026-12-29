extends RefCounted
## =============================================================================
## conduite.gd — Prendre la main sur le déplacement d'un joueur, puis la rendre
## =============================================================================
## L'aimant porte le joueur : pendant ce temps player.gd ne calcule plus rien. Le
## bouclier, les sorts et la mort marchent toujours.

const SAUT := "kaykit/Jump_Full_Short"


## Vrai si on a la main ; faux si quelqu'un l'a déjà (ou s'il vole, s'il est mort).
static func prendre(joueur: CharacterBody3D) -> bool:
	if not libre(joueur):
		return false
	joueur.set_physics_process(false)
	joueur.velocity = Vector3.ZERO
	var combat := joueur.get_node_or_null("CombatJoueur")
	if combat != null:
		combat._dash_restant = 0.0  # sinon il finirait son dash à l'arrivée
	var lecteur := joueur.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if lecteur != null and lecteur.has_animation(SAUT):
		lecteur.play(SAUT)
	return true


static func rendre(joueur: CharacterBody3D, elan := Vector3.ZERO) -> void:
	if not is_instance_valid(joueur):
		return
	joueur.velocity = elan
	joueur.set_physics_process(true)
	joueur.reprendre_animation()


static func libre(joueur: CharacterBody3D) -> bool:
	if not joueur.is_physics_processing() or not vivant(joueur):
		return false
	var vol := joueur.get_node_or_null("VolPlane")
	return vol == null or not vol.actif()


static func vivant(joueur) -> bool:
	return is_instance_valid(joueur) and joueur.get_node("CombatJoueur").est_vivant()


## Vrai pendant qu'il dashe.
static func dashe(joueur: Node3D) -> bool:
	return joueur.get_node("CombatJoueur")._dash_restant > 0.0


## Dans combien de secondes sa capacité [param id] sera prête, bouclier baissé compris.
static func prete_dans(joueur: Node3D, id: String) -> float:
	var combat := joueur.get_node("CombatJoueur")
	var fiche := Catalogue.obtenir_capacite(id)
	if fiche.get("effet", "") == "blocage" and combat.bouclier_leve():
		return combat._bouclier + float(fiche["delai_recharge"])
	return combat.recharge_restante(id)


## Pose le joueur quelque part, sans glissade à l'écran.
static func poser(joueur: CharacterBody3D, point: Vector3) -> void:
	joueur.global_position = point
	joueur.velocity = Vector3.ZERO
	joueur.reset_physics_interpolation()
