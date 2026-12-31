extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 04_le_phare.gd — Quête 4, « Le phare » : le gardien, pour le pilote de l'alpha
## =============================================================================
## Le feu allumé, le gardien (squelette à la hache) se retourne et remonte : il arrive en haut,
## là où finit la rampe, derrière le héros (scripts/histoire_acte1b/phare.gd, _lever_le_gardien).
## Le héros reste sur la dalle du sommet : il ne marche pas vers lui (au bord, un pas de trop et
## c'est la chute de quinze mètres). Tourné vers lui (A, D), un clic droit pour l'engager, la
## touche 1, jusqu'à ce qu'il tombe.
## L'étape « sommet » (« Il ne reste que la rampe du dehors. Monte. ») : la rampe lue dans le
## phare (son rayon, ses tours, son départ, la hauteur de la tour) ; il fait le tour au large
## jusqu'à son pied, puis la monte, un peu devant lui sur l'hélice, jusqu'au palier. Qui le
## touche ou s'approche à moins de 6 m, il le combat d'abord (sur la rampe, sans marcher vers
## lui). Les autres étapes : le pilote commun (la porte, le feu).

const AU_LARGE_M := 9.0      # le cercle où il tourne autour du phare, loin de la rampe basse
const DEVANT_RAD := 0.55     # sur la rampe : où il vise, en avant sur l'hélice
const MENACE_M := 6.0
const RIPOSTE_M := 40.0
const TOUCHE_S := 3.0

var _phare: Node3D
var _monte := false
var _pv := -1
var _touche_a := -100.0
var _dit := ""


func debut(p, etape: Dictionary) -> bool:
	var id := str(etape.get("id", ""))
	if id == "sommet":
		_phare = noeud_au_script(p, "histoire_acte1b/phare.gd")
		if _phare == null or not (_phare.get("reglages") is Dictionary) or not _phare.reglages.has("rampe"):
			p._noter("phare, sommet : pas de phare ou pas de rampe lue, le pilote commun joue l'étape")
			return false
		_monte = true
		_pv = vie(p)
		_debut = p._temps
		_pv_debut = _pv
		_pv_min = _pv
		var r: Dictionary = _phare.reglages["rampe"]
		p._noter("phare, sommet : la rampe lue (rayon %.1f m, %.1f tours depuis %d°, tour de %.1f m) ; héros à %.1f m du phare" % [
			float(r["rayon_m"]), float(r["tours"]), int(r["depart_deg"]), float(_phare.hauteur), _a_plat(_ici(p)).length()])
		return true
	_monte = false
	if id != "gardien":
		return false
	_phare = noeud_au_script(p, "histoire_acte1b/phare.gd")
	if _phare == null:
		p._noter("phare, gardien : pas de phare sur la carte, le pilote commun joue l'étape")
		return false
	# Il se retourne quand l'étape commence (phare.gd, deux fois par seconde) : 10 s au plus.
	var depuis: float = p._temps
	while not vivant(_phare.get("gardien")) and p._temps - depuis < 10.0:
		await attendre(p, 0.25)
	if not vivant(_phare.get("gardien")):
		p._noter("phare, gardien : pas levé en %d s, le pilote commun joue l'étape" % roundi(p._temps - depuis))
		return false
	var la: Vector3 = _phare.to_local(p._joueur.global_position)
	rester = la.y > float(_phare.hauteur) - 1.5
	viser(p, _phare.gardien, "le gardien du phare, levé ; héros à %.1f m de haut (sommet à %.1f)" % [la.y, float(_phare.hauteur)])
	return true


func image(p, _etape: Dictionary) -> bool:
	battement(p, "le combat de l'étape")
	if _monte:
		return _monter(p)
	return frapper(p)


func fin(p, _etape: Dictionary) -> void:
	if _monte:
		lacher(p)
		var la := _ici(p) if is_instance_valid(_phare) and heros_vivant(p) else Vector3(0, -1, 0)
		p._noter("phare, sommet : %s ; héros à %.1f m de haut, %.1f m de l'axe" % [chiffres(p), la.y, _a_plat(la).length()])
		return
	var haut := _phare.to_local(p._joueur.global_position).y if is_instance_valid(_phare) and heros_vivant(p) else -1.0
	p._noter("phare, gardien : %s ; héros à %.1f m de haut" % [chiffres(p), haut])


# --- La rampe ---------------------------------------------------------------------

func _ici(p) -> Vector3:
	return _phare.to_local(p._joueur.global_position)


func _monter(p) -> bool:
	if not heros_vivant(p) or not is_instance_valid(_phare):
		lacher(p)
		return false
	var v := vie(p)
	if v < _pv:
		_touche_a = p._temps
	_pv = v
	_pv_min = mini(_pv_min, v)
	var la := _ici(p)
	var sur_la_rampe := la.y > 0.6
	battement(p, "phare, sommet : %.1f m de haut, %.1f m de l'axe, %s" % [la.y, _a_plat(la).length(), _dit])
	if _se_defendre(p, sur_la_rampe):
		return true
	if vivant(cible):
		lacher(p)
		cible = null
	var r: Dictionary = _phare.reglages["rampe"]
	var R := float(r["rayon_m"])
	var depart := deg_to_rad(float(r["depart_deg"]))
	var fin_a := depart + float(r["tours"]) * TAU
	var k := float(_phare.hauteur) / (fin_a - depart)
	var vise: Vector3
	if sur_la_rampe:
		var a := _sur_l_helice(la, depart, fin_a, k)
		if a >= fin_a - 0.05:
			_dire(p, "sur le palier, vers la dalle")
			vise = Vector3(cos(fin_a + 0.25), 0.0, sin(fin_a + 0.25)) * (R - 1.5) + Vector3.UP * la.y
		else:
			_dire(p, "monte la rampe")
			var b := minf(a + DEVANT_RAD, fin_a + 0.25)
			vise = Vector3(cos(b), 0.0, sin(b)) * R + Vector3.UP * ((b - depart) * k)
	else:
		# Au pied : il arrive par derrière son départ, dans le sens de la montée.
		var pied := Vector3(cos(depart), 0.0, sin(depart)) * R
		var montee := Vector3(-sin(depart), 0.0, cos(depart))  # le sens de l'hélice, à son départ
		var avant := pied - montee * 3.0
		var angle := atan2(la.z, la.x)
		var angle_avant := atan2(avant.z, avant.x)
		var ecart := wrapf(angle_avant - angle, -PI, PI)
		var loin := _a_plat(la).length()
		if _a_plat(la - avant).length() < 1.2 or (_a_plat(la - avant).dot(montee) > -0.3 and _a_plat(la - pied).length() < 3.5):
			_dire(p, "au pied de la rampe, il y monte")
			vise = pied + montee * 3.0
		elif absf(ecart) < 0.35 and loin < AU_LARGE_M + 1.0:
			_dire(p, "derrière le pied de la rampe")
			vise = avant
		elif loin > AU_LARGE_M + 3.0:
			_dire(p, "vers le phare")
			vise = Vector3(cos(angle), 0.0, sin(angle)) * AU_LARGE_M
		else:
			_dire(p, "tourne au large du phare")
			var pas := clampf(ecart, -0.6, 0.6)
			vise = Vector3(cos(angle + pas), 0.0, sin(angle + pas)) * AU_LARGE_M
			if absf(ecart) < 0.6:
				vise = avant
	var vers: Vector3 = _phare.to_global(vise) - p._joueur.global_position
	vers.y = 0.0
	var tourne: bool = p._orienter(vers)
	# Sur la rampe, il ne marche que tourné à peu près dans le bon sens : un pas de travers, et
	# c'est le vide.
	if sur_la_rampe and not tourne and _angle_au_cap(p, vers) > 0.6:
		lacher(p)
	else:
		aller_dans(p, vers)
	return true


## Le point de l'hélice où il se tient : l'angle de son tour (il y en a un par tour) dont la
## hauteur est la plus proche de la sienne.
func _sur_l_helice(la: Vector3, depart: float, fin_a: float, k: float) -> float:
	var angle := fposmod(atan2(la.z, la.x) - depart, TAU) + depart
	var meilleur := angle
	var a := angle
	while a <= fin_a + 0.3:
		if absf((a - depart) * k - la.y) < absf((meilleur - depart) * k - la.y):
			meilleur = a
		a += TAU
	return minf(meilleur, fin_a)


func _angle_au_cap(p, vers: Vector3) -> float:
	var cap: float = float(p._joueur.get("cap")) if p._joueur.get("cap") != null else 0.0
	var devant := Vector3(sin(cap), 0.0, cos(cap))
	return devant.angle_to(Vector3(vers.x, 0.0, vers.z).normalized())


## Qui l'a touché il y a peu, ou s'approche : il le combat. Au pied et bas sur la rampe (moins
## de HAUT_M), il marche vers lui (les arbalétriers de la grève tirent de plus loin que son
## arbalète) ; plus haut, il ne bouge pas et ne vise que ce qui est à sa portée : un pas de
## travers, c'est la chute, et en haut l'étape est faite.
const HAUT_M := 3.0


func _se_defendre(p, _sur_la_rampe: bool) -> bool:
	var haut := _ici(p).y > HAUT_M
	var touche: bool = p._temps - _touche_a < TOUCHE_S
	if vivant(cible) and distance(p, cible) < RIPOSTE_M and not (haut and distance(p, cible) > portee(p)) and not sans_effet(p):
		rester = haut
		frapper(p)
		return true
	var lui: Node3D = ennemi_menacant(p, MENACE_M)
	if lui == null and touche:
		lui = ennemi_menacant(p, portee(p) if haut else RIPOSTE_M)
	if lui == null:
		return false
	lacher(p)
	rester = haut
	viser(p, lui, "sur le chemin du sommet, il %s" % ("le touche" if touche else "approche"))
	_dit = ""
	frapper(p)
	return true


func _dire(p, quoi: String) -> void:
	if quoi != _dit:
		_dit = quoi
		p._noter("phare, sommet : %s (%.1f m de haut)" % [quoi, _ici(p).y])


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
