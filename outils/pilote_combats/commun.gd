extends RefCounted
## =============================================================================
## commun.gd — Ce que partagent les combats des quêtes, pour le pilote de l'alpha
## =============================================================================
## Un fichier par quête dans ce dossier, « <id de la quête>.gd » (04_le_phare.gd…), qui étend
## celui-ci ; le pilote (outils/pilote_alpha.gd) l'appelle comme le dit outils/LISEZMOI.md,
## « Les combats des quêtes » : debut(), image() à chaque image, fin().
## Ici, un combat de joueur, image par image : tourné vers la cible avec A et D, W tenu tant
## qu'elle est hors de portée de l'arme, un clic droit sur elle pour engager l'arme (le tir ou
## le coup part seul), et la touche 1 de temps en temps. Rien n'est écrit dans le jeu.
## Au journal du pilote, une ligne au début et à la fin de chaque combat, avec les valeurs.

## Ce qu'il voit de l'arme : une arbalète ou un arc tire à cette portée (coup_automatique.gd,
## le tir simple), une arme de contact frappe à celle-là.
const PORTEE_TIR := 12.0
const PORTEE_CONTACT := 1.6
const CLIC_S := 2.0       # il reclique sur la cible si elle n'est pas engagée, au plus toutes les 2 s
const TOUCHE_1_S := 1.2
const BARRE_S := 0.7      # une attaque de la barre, au plus toutes les 0,7 s
const DEFENSES := ["roulade", "dash", "blocage"]
const ESQUIVE_S := 0.5    # le pas de côté, après un gros coup annoncé

var cible: Node3D = null
var rester := false        # vrai : il ne marche pas vers elle (le bord d'une tour)
var _debut := 0.0
var _w := false
var _tenues := {}          # touche -> tenue
var _clic_a := -100.0
var _un_a := -100.0
var _clics := 0
var _pv_debut := -1
var _pv_min := -1
var _barre_a := -100.0
var _esquive_jusqu_a := -100.0
var _esquive_vue := -100.0
var _cote := 1.0
var _hud: Node = null
var _faits := {}           # ce qu'il a fait, compté (au journal à la fin)


## Le nœud de la carte dont le script finit par [param fin] (« histoire_acte1b/phare.gd »).
static func noeud_au_script(p, fin: String) -> Node3D:
	for n: Node in p.root.find_children("*", "Node3D", true, false):
		var script: Script = n.get_script()
		if script != null and script.resource_path.ends_with(fin) and (n as Node3D).is_inside_tree():
			return n
	return null


## Le même, pour un nœud qui n'est pas en 3D (une étape jouée, le passage vers un monde).
static func noeud_du_script(p, fin: String) -> Node:
	for n: Node in p.root.find_children("*", "Node", true, false):
		var script: Script = n.get_script()
		if script != null and script.resource_path.ends_with(fin) and n.is_inside_tree():
			return n
	return null


static func vivant(n: Variant) -> bool:
	return n is Node3D and is_instance_valid(n) and (n as Node3D).is_inside_tree() and n.has_method("est_vivant") and n.est_vivant()


func heros_vivant(p) -> bool:
	if p._joueur == null or not is_instance_valid(p._joueur) or not p._joueur.is_inside_tree():
		return false
	var combat: Node = p._joueur.get_node_or_null("CombatJoueur")
	return combat != null and combat.est_vivant()


func vie(p) -> int:
	return int(p._personnage().obtenir_pv()) if heros_vivant(p) else 0


func vie_max(p) -> int:
	return int(p._personnage().obtenir_pv_max())


func portee(p) -> float:
	var arme := str(p._personnage().equipement.obtenir("arme")).get_slice(":", 0)
	return PORTEE_TIR if arme.begins_with("arc") or arme.begins_with("arbalete") else PORTEE_CONTACT


func distance(p, n: Node3D) -> float:
	var vers: Vector3 = n.global_position - p._joueur.global_position
	return Vector2(vers.x, vers.z).length()


## Attendre [param secondes] de jeu (seulement dans debut() ou fin(), qui peuvent attendre).
func attendre(p, secondes: float) -> void:
	for i in ceili(secondes * 60.0):
		await p.physics_frame


## Il se met contre [param qui] : ce sera la cible des images suivantes.
func viser(p, qui: Node3D, pourquoi: String) -> void:
	cible = qui
	_debut = p._temps
	_clics = 0
	_pv_debut = vie(p)
	_pv_min = _pv_debut
	p._noter("combat : %s, « %s » à %.1f m (%s) ; vie %d / %d ; arme « %s », portée %.1f m%s" % [pourquoi, _nom(qui), distance(p, qui),
		_vie_de(qui), _pv_debut, vie_max(p), p._personnage().equipement.obtenir("arme"), portee(p), ", sans bouger" if rester else ""])


## Une image de combat. Faux quand la cible est à terre (ou partie) : il lâche les touches.
func frapper(p) -> bool:
	if not vivant(cible) or not heros_vivant(p):
		lacher(p)
		return false
	_pv_min = mini(_pv_min, vie(p))
	var vers: Vector3 = cible.global_position - p._joueur.global_position
	var d := Vector2(vers.x, vers.z).length()
	var tourne: bool = p._orienter(vers)
	if esquiver_l_annonce(p):
		return true
	var loin := d > portee(p) * 0.85
	tenir(p, KEY_W, loin and not rester)
	if tourne and d <= portee(p) + 0.5:
		var t: float = p._temps
		if t - _clic_a > CLIC_S and not _engagee(p):
			_clic_a = t
			_clics += 1
			var ecran: Vector3 = cible.global_position + Vector3.UP
			if not p._camera.is_position_behind(ecran):
				p._clic(p._camera.unproject_position(ecran), MOUSE_BUTTON_RIGHT)  # sans attendre : il tourne seul
		if not attaquer_de_la_barre(p) and t - _un_a > TOUCHE_1_S:
			_un_a = t
			p._appuyer(KEY_1)
	return true


## Un gros coup annoncé à l'écran (le pilote le lit au journal : « annoncé ») : après le temps
## d'un joueur, un pas de côté (Q ou E, chacun son tour) et l'esquive de la barre si elle est
## prête. Pas en haut d'une tour (« rester »). Vrai tant qu'il s'écarte.
func esquiver_l_annonce(p) -> bool:
	var t: float = p._temps
	var annonce: float = float(p.get("_annonce_a")) if p.get("_annonce_a") != null else -100.0
	if not rester and annonce > _esquive_vue and t - annonce > 0.25 and t - annonce < 0.9:
		_esquive_vue = annonce
		_esquive_jusqu_a = t + ESQUIVE_S
		_cote = -_cote
		_compter("esquive")
		barre(p, ["roulade", "dash"], "esquiver un gros coup")
	if t < _esquive_jusqu_a:
		tenir(p, KEY_W, false)
		tenir(p, KEY_Q, _cote < 0.0)
		tenir(p, KEY_E, _cote > 0.0)
		return true
	tenir(p, KEY_Q, false)
	tenir(p, KEY_E, false)
	return false


func _compter(quoi: String) -> void:
	_faits[quoi] = int(_faits.get(quoi, 0)) + 1


## Les cases de la barre de sorts (hud.gd, « emplacements_sorts ») ; [] sans écran.
func cases(p) -> Array:
	if _hud == null or not is_instance_valid(_hud) or not _hud.is_inside_tree():
		_hud = null
		for n: Node in p.current_scene.find_children("*", "", true, false):
			if n.get("emplacements_sorts") != null:
				_hud = n
				break
	return _hud.emplacements_sorts if _hud != null else []


func _sort_de(case_: Variant) -> String:
	var dans: Variant = case_.get("sort_actuel") if is_instance_valid(case_) else null
	return str(dans.get("id", "")) if dans is Dictionary else ""


func _pret(p, sort: String) -> bool:
	var combat: Node = p._joueur.get_node_or_null("CombatJoueur")
	return combat != null and (not combat.has_method("recharge_restante") or float(combat.recharge_restante(sort)) <= 0.0)


## Appuie la touche (1 à 9) de la première case qui porte l'un de [param sorts] et qui est
## prête. Faux s'il n'y en a pas. La première fois, une ligne au journal.
func barre(p, sorts: Array, pourquoi: String) -> bool:
	var les_cases := cases(p)
	for sort: String in sorts:
		for i in mini(les_cases.size(), 9):
			if _sort_de(les_cases[i]) == sort and _pret(p, sort):
				if not _faits.has("barre:" + sort):
					p._noter("combat : %s, la touche %d de la barre (« %s »)" % [pourquoi, i + 1, sort])
				_compter("barre:" + sort)
				p._appuyer((KEY_1 + i) as Key)
				return true
	if not _faits.has("pas dans la barre:" + str(sorts)):
		p._noter("combat : %s voulu, mais ni %s n'est prêt dans la barre" % [pourquoi, str(sorts)])
	_compter("pas dans la barre:" + str(sorts))
	return false


## Comme un joueur qui tient sa cible : la première attaque prête de la barre (pas une défense),
## au plus toutes les BARRE_S. Vrai s'il en a lancé une.
func attaquer_de_la_barre(p) -> bool:
	var t: float = p._temps
	if t - _barre_a < BARRE_S:
		return false
	var combat: Node = p._joueur.get_node_or_null("CombatJoueur")
	if combat != null and combat.has_method("en_action") and combat.en_action():
		return false
	var les_cases := cases(p)
	for i in mini(les_cases.size(), 9):
		var sort := _sort_de(les_cases[i])
		if sort == "" or sort in DEFENSES or not _pret(p, sort):
			continue
		_barre_a = t
		_compter("attaque:" + sort)
		p._appuyer((KEY_1 + i) as Key)
		return true
	return false


## La ligne de fin d'un combat : « vie 412 → 120 (plus bas 88) sur 520 ; cible à terre ; 41 s ; 3 clics ».
func chiffres(p) -> String:
	return "vie %d → %d (plus bas %d) sur %d ; « %s » %s ; %d s ; %d clic(s) pour l'engager ; fait : %s" % [_pv_debut, vie(p), _pv_min,
		vie_max(p), _nom(cible), "à terre" if not vivant(cible) else "debout, " + _vie_de(cible), roundi(p._temps - _debut), _clics,
		JSON.stringify(_faits)]


func tenir(p, touche: Key, oui: bool) -> void:
	if bool(_tenues.get(touche, false)) == oui:
		return
	_tenues[touche] = oui
	if touche == KEY_W:
		_w = oui
	p._touche(touche, oui)


## Marcher dans [param direction] (à plat) sans tourner : W, S, Q et E, seuls ou deux à deux,
## selon le cap du héros (huit directions, comme au clavier). Nulle : tout lâché.
func aller_dans(p, direction: Vector3) -> void:
	var plat := Vector2(direction.x, direction.z)
	if plat.length() < 0.05:
		for k: Key in [KEY_W, KEY_S, KEY_Q, KEY_E]:
			tenir(p, k, false)
		return
	var cap: float = float(p._joueur.get("cap"))
	var devant := Vector2(sin(cap), cos(cap))
	var droite := Vector2(-cos(cap), sin(cap))  # devant × haut (player.gd, direction_demandee)
	var av := plat.normalized().dot(devant)
	var co := plat.normalized().dot(droite)
	tenir(p, KEY_W, av > 0.38)
	tenir(p, KEY_S, av < -0.38)
	tenir(p, KEY_E, co > 0.38)
	tenir(p, KEY_Q, co < -0.38)


func lacher(p) -> void:
	for k: Key in [KEY_W, KEY_S, KEY_Q, KEY_E]:
		tenir(p, k, false)
	p._lacher_les_pivots()


func _engagee(p) -> bool:
	var ciblage: Node = p._joueur.get_node_or_null("Ciblage")
	return ciblage != null and ciblage.cible_actuelle() == cible and _arme_engagee(p)


func _arme_engagee(p) -> bool:
	for n: Node in p._joueur.find_children("*", "Node", true, false):
		if n.get("engagee") != null and n.get_script() != null and n.get_script().resource_path.ends_with("coup_automatique.gd"):
			return bool(n.get("engagee"))
	return true  # pas de coup automatique : la cible choisie suffit


static func _nom(n: Variant) -> String:
	if not is_instance_valid(n):
		return "?"
	if n.get("personnage") != null and n.personnage.has_method("obtenir_nom"):
		return str(n.personnage.obtenir_nom())
	return String(n.name)


static func _vie_de(n: Variant) -> String:
	if not is_instance_valid(n) or n.get("personnage") == null:
		return "vie ?"
	return "vie %d / %d" % [n.personnage.obtenir_pv(), n.personnage.obtenir_pv_max()]
