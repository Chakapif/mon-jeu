extends Node
## =============================================================================
## dos_tourne.gd — Un ennemi qui a perdu le héros de vue et ne s'est pas retourné
## =============================================================================
## Un geste d'ennemi.gd, comme controles_ennemi.gd et coup_annonce.gd : tant qu'il
## tient, l'ennemi reste comme il était, et le coup qu'il préparait est perdu.
## Il ne prend ni sur un boss, ni sur un gardien, ni sur une Brute (repoussable()), ni
## pendant un gros coup annoncé.

const NOM := "DosTourne"

var _ennemi: CharacterBody3D
var _reste := 0.0


## Renvoie faux si [param ennemi] ne se laisse pas surprendre.
static func surprendre(ennemi: Node, secondes: float) -> bool:
	if not "gestes" in ennemi or not ennemi.has_method("repoussable") or not ennemi.repoussable() \
			or not ennemi.est_vivant() or ennemi.donnees["vitesse"] <= 0.0:
		return false
	if ennemi.gestes.any(func(geste: Node) -> bool: return geste.name != NOM and geste.tient()):
		return false
	var geste := ennemi.get_node_or_null(NOM)
	if geste == null:
		geste = (load("res://scripts/dos_tourne.gd") as GDScript).new()
		geste.name = NOM
		ennemi.add_child(geste)
	geste._commencer(secondes)
	return true


func _ready() -> void:
	_ennemi = get_parent()
	_ennemi.gestes.append(self)


func _commencer(secondes: float) -> void:
	_reste = secondes
	_ennemi._impact_dans = -1.0
	_ennemi._jouer(_ennemi.anim_repos)


func tient() -> bool:
	return _reste > 0.0


# Rien d'annoncé à arrêter : un contrôle qui le coupe ne le compte pas.
func annuler() -> bool:
	_reste = 0.0
	return false


## Appelé par ennemi.gd au début de chaque image.
func tenir(delta: float) -> bool:
	if _reste <= 0.0:
		return false
	_reste -= delta
	_ennemi.velocity.x = 0.0
	_ennemi.velocity.z = 0.0
	_ennemi.velocity.y = 0.0 if _ennemi.is_on_floor() else _ennemi.velocity.y - _ennemi.gravite * delta
	_ennemi.move_and_slide()
	if _reste <= 0.0 and _ennemi.etat in [_ennemi.Etat.POURSUITE, _ennemi.Etat.RETOUR, _ennemi.Etat.MARCHE]:
		_ennemi._jouer(_ennemi.anim_poursuite)
	return true
