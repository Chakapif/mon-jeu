extends RefCounted
## =============================================================================
## coups_groupes.gd — Une foule frappe vingt fois par seconde : le bruit, lui, attend
## =============================================================================
## foule_signes.gd règle [member toutes_les_s] tant que sa carte est ouverte. Le bruit d'un
## coup et la secousse de l'écran passent alors une fois par dixième de seconde. La vie, elle,
## baisse toujours à chaque coup.
##     if CoupsGroupes.laisse("secousse"): ...

## 0 : chaque coup passe, comme partout où aucune foule ne presse.
static var toutes_les_s := 0.0

static var _dernier := {}


## Faux si [param quoi] vient déjà de passer.
static func laisse(quoi: String) -> bool:
	if toutes_les_s <= 0.0:
		return true
	var image := Engine.get_physics_frames()
	if image - _dernier.get(quoi, -1000000) < roundi(toutes_les_s * Engine.physics_ticks_per_second):
		return false
	_dernier[quoi] = image
	return true
