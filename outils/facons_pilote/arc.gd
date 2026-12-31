extends RefCounted
## =============================================================================
## arc.gd — La façon « arc » du pilote de l'alpha : le joueur moyen, l'arc en main
## =============================================================================
## Chargée par outils/pilote_alpha.gd (facon=res://outils/facons_pilote/arc.gd) :
##     var facon = load(chemin).new(pilote)
##     await facon.au_depart()                 # sort son arc du sac, place ses points
##     var tue: bool = await facon.combattre(cible, 90.0)
##     await facon.apres_combat()              # points, manger, se reposer
##     facon.relacher()                        # plus aucune touche tenue
##     facon.aides                             # « AIDE : … » ; vide ici, toujours
##
## Ce qu'il fait, comme un joueur moyen (celui de outils/a_froid/joueur_a_froid.gd, etape=moyen) :
## tourné vers l'ennemi le plus proche, il l'engage d'un clic droit et recule en tirant (S
## sous 6 m, W au-delà de 13 m) ; un coup qui s'annonce près de lui (« [combat] … : annoncé »),
## un pas de côté de 0,8 s, 0,35 s après l'annonce ; sous 35 % de vie, il fuit 6 s ; 1 à 4 dès qu'un sort de sa barre est prêt ; ses points dès qu'il
## en a (N, clic sur la case, N), d'abord ceux qui apprennent un sort, jamais la branche du
## Tisseombre ; sous 80 % de vie, hors combat, il mange ce que son sac a (B, clic droit), sinon
## il attend que sa vie remonte. Que de vraies touches et de vrais clics : ni soin, ni
## déplacement direct, ni commande. La caméra tournée vers la cible, comme le reste du pilote.
## Pas encore : acheter et vendre (TODO).

const ESQUIVE_S := 0.8
const RETARD_S := 0.35  # le temps qu'un joueur voie l'annonce et appuie
const ANNONCE_M := 9.0
const TROP_PRES_M := 6.0
const TROP_LOIN_M := 13.0
const MANGER_SOUS := 0.8
const REPOS_JUSQU_A := 0.95
const REPOS_MAX_S := 60.0
const FUIR_SOUS := 0.35  # sous ce tiers de vie, il tourne le dos et court
const FUITE_S := 6.0
const PAS_DE_BRANCHE := ["tisseombre"]

var pilote  # outils/pilote_alpha.gd
var aides: PackedStringArray = []
var nom := "arc"
var _tenue := ""
var _annonces := 0
var _esquive := 0.0
var _retard := -1.0  # une esquive vue, pas encore faite
var _cote := "gauche"
var _touches := {}


func _init(p) -> void:
	pilote = p
	for action in ["avancer", "reculer", "pas_gauche", "pas_droite"]:
		_touches[action] = _touche_de(action)
	var debug: Node = pilote.root.get_node_or_null("Debug")
	if debug != null:
		debug.ligne_notee.connect(_sur_ligne)


func _sur_ligne(texte: String) -> void:
	if texte.begins_with("[combat]") and texte.ends_with(": annoncé"):
		_annonces += 1


func _touche_de(action: String) -> Key:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var k := ev as InputEventKey
			return k.physical_keycode if k.physical_keycode != 0 else k.keycode
	return KEY_NONE


func noter(texte: String) -> void:
	pilote._noter("façon %s : %s" % [nom, texte])


func _heros() -> CharacterBody3D:
	return pilote._joueur


func _vivant() -> bool:
	var h := _heros()
	return h != null and is_instance_valid(h) and h.is_inside_tree() and pilote._personnage().est_vivant()


func _part_de_vie() -> float:
	var p = pilote._personnage()
	return float(p.obtenir_pv()) / maxf(1.0, float(p.obtenir_pv_max()))


# --- Le départ ---------------------------------------------------------------

## L'arc s'il en a un, sinon l'arbalète (le départ d'une partie neuve), sinon ce qu'il tient.
func au_depart() -> void:
	for id in ["arc", "arbalete"]:
		if not _a_distance():
			await _prendre_l_arme(id)
	noter("sac : %s" % ", ".join(PackedStringArray(_cles_du_sac())))
	await placer_les_points()


func _a_distance() -> bool:
	var arme := str(pilote._personnage().equipement.obtenir("arme")).get_slice(":", 0)
	return arme.begins_with("arc") or arme.begins_with("arbalete")


func _cles_du_sac() -> Array:
	var L := []
	var grille := _grille_du_sac()
	if grille != null:
		for c: Node in grille.get_children():
			if c.get("cle") != null and str(c.get("cle")) != "":
				L.append(str(c.get("cle")))
	return L


## B, clic droit sur l'arme du sac dont l'id commence par [param id], B.
func _prendre_l_arme(id: String) -> void:
	if str(pilote._personnage().equipement.obtenir("arme")).get_slice(":", 0).begins_with(id):
		return
	var grille := _grille_du_sac()
	if grille == null:
		noter("pas de sac à l'écran")
		return
	await pilote._appuyer(KEY_B)
	await pilote._attendre(0.3)
	for c: Node in grille.get_children():
		var cle := str(c.get("cle")) if c.get("cle") != null else ""
		if cle.get_slice(":", 0).begins_with(id) and c is Control and str((c as Control).tooltip_text).contains("équiper"):
			await pilote._clic((c as Control).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
			await pilote._attendre(0.2)
			break
	await pilote._appuyer(KEY_B)
	noter("arme en main « %s »" % pilote._personnage().equipement.obtenir("arme"))


func _grille_du_sac() -> Control:
	var hud := _hud()
	return hud.grille_objets if hud != null else null


func _hud() -> Node:
	for n: Node in pilote._scene.find_children("*", "", true, false):
		if n.get("grille_objets") != null:
			return n
	return null


# --- Les points ----------------------------------------------------------------

## Le talent qu'il prend : d'abord un qui apprend un sort, hors des branches interdites.
func _choisir(talents) -> String:
	var choix := ""
	for t in talents.talents():
		var id := str(t.get("id", ""))
		if str(t.get("branche", "")) in PAS_DE_BRANCHE or talents.refus(id) != "":
			continue
		if choix == "" or t.has("debloque") and not talents.talent(choix).has("debloque"):
			choix = id
	return choix


## N, un clic gauche sur la case de chaque point à placer, N.
func placer_les_points() -> void:
	var talents = pilote._joueur_commun.get("talents")
	if talents == null or talents.points_restants() <= 0:
		return
	var hud := _hud()
	var panneau: Control = hud.get("panneau_talents") if hud != null else null
	if panneau == null:
		noter("pas de fenêtre des talents")
		return
	await pilote._appuyer(KEY_N)
	await pilote._attendre(0.3)
	for garde in 10:
		if talents.points_restants() <= 0:
			break
		var choix := _choisir(talents)
		if choix == "":
			break
		var case_ := await _case_du_talent(panneau, choix)
		if case_ == null:
			noter("la case de « %s » n'est pas à l'écran" % choix)
			break
		var avant: int = talents.points_mis()
		await pilote._clic(case_.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
		await pilote._attendre(0.2)
		if talents.points_mis() == avant:
			noter("clic sur « %s » sans effet" % choix)
			break
		noter("point placé : %s" % choix)
	if panneau.visible:
		await pilote._appuyer(KEY_N)


## La case du talent, à l'écran ; l'onglet de sa branche cliqué s'il le faut.
func _case_du_talent(panneau: Control, id: String) -> Control:
	for fois in 2:
		for n: Node in panneau.find_children("*", "Control", true, false):
			var donnees = n.get("_donnees")
			if donnees is Dictionary and str(donnees.get("id", "")) == id and (n as Control).is_visible_in_tree():
				return n as Control
		var branche := str(pilote._joueur_commun.talents.talent(id).get("branche", ""))
		var onglets: TabBar = panneau.get("_onglets")
		var pages = panneau.get("_pages")
		if onglets == null or not pages is Array or not branche in pages:
			return null
		var i: int = pages.find(branche)
		await pilote._clic(onglets.get_global_rect().position + onglets.get_tab_rect(i).get_center(), MOUSE_BUTTON_LEFT)
		await pilote._attendre(0.2)
	return null


# --- Le combat -------------------------------------------------------------------

func _tenir(voulue: String) -> void:
	if voulue == _tenue:
		return
	if _tenue != "":
		pilote._touche(_touches[_tenue], false)
	if voulue != "":
		pilote._touche(_touches[voulue], true)
	_tenue = voulue


func relacher() -> void:
	_tenir("")


func _viser(cible: Node3D) -> void:
	var vers := cible.global_position - _heros().global_position
	pilote._pivot.rotation.y = atan2(-vers.x, -vers.z)
	pilote._pivot.aligner_le_heros()


## L'ennemi vivant le plus proche, à moins de [param rayon].
func _plus_proche(rayon: float) -> Node3D:
	return pilote._ennemi_proche(rayon)


## Les sorts de sa barre, case par case (ce que la barre montre).
func _barre() -> Array:
	var hud := _hud()
	var L := []
	if hud != null and hud.get("emplacements_sorts") != null:
		for e in hud.emplacements_sorts:
			L.append(str(e.sort_actuel.get("id", "")) if e.sort_actuel is Dictionary else "")
	return L


## La touche du sort à lancer maintenant ; KEY_NONE : rien.
func _sort_a_lancer(_cible: Node3D, _barre_: Array) -> Key:
	var combat: Node = _heros().get_node_or_null("CombatJoueur")
	if combat == null or combat.en_action():
		return KEY_NONE
	for i in _barre_.size():
		if _barre_[i] != "" and _pret(combat, _barre_[i]):
			return (KEY_1 + i) as Key
	return KEY_NONE


func _pret(combat: Node, id: String) -> bool:
	if combat.has_method("pret"):
		return combat.pret(id)
	if combat.has_method("recharge_restante"):
		return float(combat.recharge_restante(id)) <= 0.0
	return true


func _esquiver() -> void:
	_esquive = ESQUIVE_S
	_cote = "pas_droite" if _cote == "pas_gauche" else "pas_gauche"


## Vrai si la cible est morte ; faux : le temps passé, ou lui mort.
func combattre(cible: Node3D, limite_s := 90.0) -> bool:
	var debut: float = pilote._temps
	var engagee: Node3D = null
	var lus := _annonces
	var sort_t := 0.0
	var points_t := 0.0
	while pilote._temps - debut < limite_s:
		if not _vivant() or pilote._fini_sur_mort:
			break
		if not is_instance_valid(cible) or not cible.is_inside_tree() or not cible.est_vivant():
			var autre := _plus_proche(25.0)
			if autre == null:
				break
			cible = autre
		var vers := (cible.global_position - _heros().global_position) * Vector3(1, 0, 1)
		_viser(cible)
		if cible != engagee:
			engagee = cible
			noter("engage %s à %.0f m, vie %d %%" % [cible.name, vers.length(), roundi(_part_de_vie() * 100)])
			_tenir("")
			await pilote._clic(pilote._camera.unproject_position(cible.global_position + Vector3(0, 1, 0)), MOUSE_BUTTON_RIGHT)
		if _annonces > lus:
			lus = _annonces
			if vers.length() < ANNONCE_M and _retard < 0.0:
				_retard = RETARD_S
		if _retard >= 0.0:
			_retard -= 1.0 / 60.0
			if _retard < 0.0:
				_esquiver()
		if _part_de_vie() < FUIR_SOUS and vers.length() < 20.0:
			noter("fuit, vie %d %%, %s à %.0f m" % [roundi(_part_de_vie() * 100), cible.name, vers.length()])
			var f := 0.0
			while f < FUITE_S and _vivant() and not pilote._fini_sur_mort:
				var loin := (_heros().global_position - cible.global_position) * Vector3(1, 0, 1) if is_instance_valid(cible) else Vector3.FORWARD
				pilote._pivot.rotation.y = atan2(-loin.x, -loin.z)
				pilote._pivot.aligner_le_heros()
				_tenir("avancer")
				await pilote.physics_frame
				pilote._temps += 1.0 / 60.0
				f += 1.0 / 60.0
			_tenir("")
			return false
		var voulue := ""
		if _esquive > 0.0:
			_esquive -= 1.0 / 60.0
			voulue = _cote
		else:
			voulue = _pas(vers.length())
		_tenir(voulue)
		sort_t += 1.0 / 60.0
		if sort_t >= 0.25:
			sort_t = 0.0
			var k := _sort_a_lancer(cible, _barre())
			if k != KEY_NONE:
				await pilote._appuyer(k)
		points_t += 1.0 / 60.0
		if points_t >= 5.0 and _plus_proche(ANNONCE_M) == null:
			points_t = 0.0
			_tenir("")
			await placer_les_points()
		await pilote.physics_frame
		pilote._temps += 1.0 / 60.0
	_tenir("")
	return not is_instance_valid(cible) or not cible.est_vivant()


## Avancer, reculer ou rester, selon la distance (à l'arc : de loin).
func _pas(distance: float) -> String:
	if distance < TROP_PRES_M:
		return "reculer"
	if distance > TROP_LOIN_M:
		return "avancer"
	return ""


# --- Après le combat ---------------------------------------------------------------

func apres_combat() -> void:
	relacher()
	await placer_les_points()
	if not _vivant() or _part_de_vie() >= MANGER_SOUS or _plus_proche(15.0) != null:
		return
	if await _manger():
		return
	await _se_reposer()


## B, clic droit sur une portion du sac, B ; puis il ne bouge plus le temps du repas.
func _manger() -> bool:
	var grille := _grille_du_sac()
	if grille == null:
		return false
	await pilote._appuyer(KEY_B)
	await pilote._attendre(0.3)
	var prise := ""
	for c: Node in grille.get_children():
		var cle := str(c.get("cle")) if c.get("cle") != null else ""
		if cle != "" and c is Control and _est_a_manger(cle, str((c as Control).tooltip_text)):
			prise = cle
			await pilote._clic((c as Control).get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
			break
	await pilote._appuyer(KEY_B)
	if prise == "":
		return false
	var avant := _part_de_vie()
	for s in 22:
		await pilote._attendre(1.0)
		if not _vivant() or _part_de_vie() >= 0.99 or _plus_proche(12.0) != null:
			break
	noter("mangé %s : vie %d %% -> %d %%" % [prise, roundi(avant * 100), roundi(_part_de_vie() * 100)])
	return true


func _est_a_manger(cle: String, bulle: String) -> bool:
	return bulle.to_lower().contains("manger") or cle.get_slice(":", 0) in ["pain", "viande_sechee", "fromage", "poisson_fume"]


## Rien à manger : il attend, immobile, que sa vie remonte.
func _se_reposer() -> void:
	var avant := _part_de_vie()
	var t := 0.0
	while t < REPOS_MAX_S and _vivant() and _part_de_vie() < REPOS_JUSQU_A and _plus_proche(15.0) == null:
		await pilote._attendre(1.0)
		t += 1.0
	noter("reposé %d s : vie %d %% -> %d %%" % [roundi(t), roundi(avant * 100), roundi(_part_de_vie() * 100)])
