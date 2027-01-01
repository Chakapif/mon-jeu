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
const DEFENSES := ["roulade", "dash", "blocage", "soin"]  # « soin » : pas une attaque
const ESQUIVE_S := 0.5    # le pas de côté, après un gros coup annoncé
const ESQUIVE_ENTRE_S := 1.5  # au plus un pas de côté toutes les 2 s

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
	return is_instance_valid(n) and n is Node3D and (n as Node3D).is_inside_tree() and n.has_method("est_vivant") and n.est_vivant()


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
	# Le pas de côté ne coupe pas le tir : à plusieurs ennemis, les annonces se suivent, et
	# s'arrêter de tirer à chacune, c'est ne plus jamais tirer.
	var s_ecarte := esquiver_l_annonce(p)
	var loin := d > portee(p) * 0.85
	if not s_ecarte:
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
	if not rester and annonce > _esquive_vue and t - annonce > 0.25 and t - annonce < 0.9 and t - _esquive_jusqu_a > ESQUIVE_ENTRE_S:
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


# --- Arriver quelque part, y rester (les étapes « script » de l'histoire) -----------------
# Le but est lu dans le jeu (un lieu vivant, les ruines), son rayon dans la fiche de l'étape.
# Il y marche par les chemins (W, A, D), combat ce qui s'approche ou le touche, et attend là
# que l'histoire passe à la suite, comme un joueur.

const EN_CHEMIN_M := 12.0
const COINCE_S := 2.5

var au_but := false
var combattre_en_chemin := true
var _but: Node3D = null
var _but_point := Vector3.INF
var _but_m := 0.0
var _but_pv := -1
var _but_touche_a := -100.0
var _but_bouge := Vector3.INF
var _but_bouge_a := 0.0
var _arrive_dit := false
var _but_debut := 0.0


static func lieu_vivant(p, id: String) -> Node3D:
	for n: Node in p.get_nodes_in_group(&"lieux_vivants"):
		if str(n.get("id")) == id and n is Node3D and (n as Node3D).is_inside_tree():
			return n
	return null


## « qui » : le nœud du but (il peut bouger), sinon « point ». « rayon » : où il s'arrête.
func aller_au_but(p, qui: Node3D, point: Vector3, rayon: float, pourquoi: String) -> void:
	au_but = true
	_but = qui
	_but_point = point
	_but_m = rayon
	_but_pv = vie(p)
	_debut = p._temps
	_but_debut = p._temps
	_pv_debut = _but_pv
	_pv_min = _but_pv
	_arrive_dit = false
	cible = null
	p._noter("au but : %s, à %.0f m (il s'arrête à %.0f m) ; vie %d / %d" % [pourquoi, _a_plat_c(but_ici() - p._joueur.global_position).length(),
		rayon, _but_pv, vie_max(p)])


func but_ici() -> Vector3:
	return _but.global_position if is_instance_valid(_but) else _but_point


## Une image : vrai tant qu'il y va ou y reste.
func tenir_le_but(p) -> bool:
	if not heros_vivant(p):
		lacher(p)
		return false
	var v := vie(p)
	if v < _but_pv:
		_but_touche_a = p._temps
	_but_pv = v
	_pv_min = mini(_pv_min, v)
	var ici: Vector3 = p._joueur.global_position
	var but := but_ici()
	battement(p, "au but, à %.0f m (il s'arrête à %.0f m)" % [_a_plat_c(but - ici).length(), _but_m])
	if combattre_en_chemin and _se_battre_en_chemin(p):
		return true
	var vers := _a_plat_c(but - ici)
	if vers.length() <= _but_m:
		if not _arrive_dit:
			_arrive_dit = true
			_compter("arrivé au but")
			p._noter("au but : arrivé, à %.0f m, en %d s ; il attend la suite" % [vers.length(), roundi(p._temps - _but_debut)])
		lacher(p)
		return true
	var pas: Vector3 = p._prochain_pas(but) if vers.length() > 6.0 else but
	var dir := _a_plat_c(pas - ici)
	var tourne: bool = p._orienter(dir)
	tenir(p, KEY_W, tourne or _angle_cap(p, dir) < 0.8)
	# Coincé (un rocher, une marche) : un saut, comme un joueur.
	if _but_bouge == Vector3.INF or ici.distance_to(_but_bouge) > 1.0:
		_but_bouge = ici
		_but_bouge_a = p._temps
	elif p._temps - _but_bouge_a > COINCE_S:
		_but_bouge_a = p._temps
		_compter("saut, coincé")
		p._appuyer(KEY_SPACE)
	return true


func _se_battre_en_chemin(p) -> bool:
	if vivant(cible) and distance(p, cible) < 30.0 and not sans_effet(p):
		frapper(p)
		return true
	var lui: Node3D = ennemi_menacant(p, EN_CHEMIN_M)
	if lui == null and p._temps - _but_touche_a < 3.0:
		lui = ennemi_menacant(p, 30.0, true)
	if lui == null:
		return false
	lacher(p)
	viser(p, lui, "en chemin")
	frapper(p)
	return true


func _angle_cap(p, vers: Vector3) -> float:
	var cap: float = float(p._joueur.get("cap")) if p._joueur.get("cap") != null else 0.0
	return absf(angle_difference(cap, atan2(vers.x, vers.z)))


static func _a_plat_c(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)



# --- Qui vaut un combat, en chemin -------------------------------------------------------
# Un ennemi qui dort (« distance_detection » à 0 : le gardien du phare, le front au mur de sa
# tour) ne se combat pas, sauf s'il frappe. Un combat sans effet (sa vie ne baisse pas en
# SANS_EFFET_S) : il le laisse, comme un joueur qui voit que ses coups ne passent pas.

const SANS_EFFET_S := 15.0

var _laisses := {}           # ennemi -> laissé
var _effet_pv := -1
var _effet_a := 0.0
var _effet_de: Node3D = null


## « depuis » : d'où se mesure le rayon (le héros, sinon).
func ennemi_menacant(p, rayon: float, meme_endormi := false, depuis := Vector3.INF) -> Node3D:
	var meilleur: Node3D = null
	for e: Node in p.get_nodes_in_group(&"ennemis"):
		if not vivant(e) or _laisses.has(e) or p._mannequin(e):
			continue
		if not meme_endormi and e.get("distance_detection") != null and float(e.get("distance_detection")) <= 0.0:
			continue
		var d := distance(p, e as Node3D) if depuis == Vector3.INF else _a_plat_c((e as Node3D).global_position - depuis).length()
		if d < rayon and (meilleur == null or distance(p, e as Node3D) < distance(p, meilleur)):
			meilleur = e
	return meilleur


## Vrai si le combat en cours ne mord pas : la cible est alors laissée.
func sans_effet(p) -> bool:
	if not vivant(cible) or cible.get("personnage") == null:
		return false
	var pv: int = cible.personnage.obtenir_pv()
	if cible != _effet_de or pv < _effet_pv:
		_effet_de = cible
		_effet_pv = pv
		_effet_a = p._temps
		return false
	if p._temps - _effet_a < SANS_EFFET_S:
		return false
	_laisses[cible] = true
	_compter("laissé, sans effet")
	p._noter("combat : « %s » laissé, sa vie ne baisse plus depuis %d s (%s)" % [_nom(cible), roundi(SANS_EFFET_S), _vie_de(cible)])
	lacher(p)
	cible = null
	return true



# Une ligne par minute au journal, tant que le module tient l'étape : où il en est.
const BATTEMENT_S := 60.0
var _battement_a := -1.0


func battement(p, quoi: String) -> void:
	if _battement_a < 0.0:
		_battement_a = p._temps
	if p._temps - _battement_a < BATTEMENT_S:
		return
	_battement_a = p._temps
	p._noter("toujours là : %s ; vie %d / %d ; cible %s ; fait : %s" % [quoi, vie(p), vie_max(p), _nom(cible) if vivant(cible) else "aucune",
		JSON.stringify(_faits)])
