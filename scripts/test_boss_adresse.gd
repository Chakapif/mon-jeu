extends SceneTree
## =============================================================================
## test_boss_adresse.gd — Cethiel vise-t-elle juste ? Arc et épée comparés
## =============================================================================
## Un joueur simulé, protégé de la mort, se bat contre Cethiel sur la carte
## d'essai, à l'arc puis à l'épée, de quatre manières :
##   immobile  il ne bouge pas ;
##   droit     il court ou frappe sans regarder ce qu'elle prépare ;
##   moyen     0,75 s après avoir vu une zone rouge, il en sort en courant ;
##   esquive   0,35 s après, il en sort, au dash au besoin.
## On compte les attaques qui touchent (une salve de météorites compte pour une),
## et ses dégâts donnent la durée du combat. « arc_loin » : le même archer, à 30 m.
##
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_adresse.gd
##   … -- secondes=120 anciens     plus long ; réglages d'avant la nouvelle visée
##   … -- seul=epee_esquive        un seul combat, et où était le joueur touché
##   … -- sans_runes               pour voir ce que les runes changent

const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const PLACE := Vector3(30.0, 0.0, -20.0)
const VITESSE := 10.0
const REACTION := {"moyen": 0.75, "esquive": 0.35}
const DISTANCE_ARC := {"arc": 18.0, "arc_loin": 30.0}
## Ce qu'une attaque coûte, en vies ; les runes ont leur part dans leurs données.
const COUT := {"souffle": 1.0, "charge": 1.0, "salve de météorites": 1.0, "coup de pied": 0.0}
const PART_GRIFFES := 0.02
const CONTACT := 1.2  # m du bord du corps : là où frappe l'épée
const DASH_VITESSE := 30.0

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _boss: Node3D
var _personnage: Personnage
var _donnees: Node
var _secondes := 60.0
var _anciens := false
var _seul := ""
var _sans_runes := false
var _runes: Node3D  # celles de Cethiel, ou null
var _rng := RandomNumberGenerator.new()

var _comptes := {}   # type -> [touchées, total]
var _griffes := 0
var _salve_jugee := false
var _salve_touche := false
var _vu_depuis := 0.0
var _abri: Variant = null
var _dash_pret := 0.0
var _dash_reste := 0.0
var _sens := 1.0
var _change_dans := 0.0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("secondes="):
			_secondes = float(argument.get_slice("=", 1))
		elif argument.begins_with("seul="):
			_seul = argument.get_slice("=", 1)
		_anciens = _anciens or argument == "anciens"
		_sans_runes = _sans_runes or argument in ["anciens", "sans_runes"]
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Adresse de Cethiel ===")
	_scene = load("res://scenes/essai.tscn").instantiate()
	for nom: String in ["EvenementManche", "DragonVolant", "BulleEnnemis", "Ennemis", "IlesVolantes", "BossDragon"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(_scene)
	current_scene = _scene
	await _images(60)
	_joueur = get_first_node_in_group("joueur")
	_joueur.set_physics_process(false)
	_combat = _joueur.get_node("CombatJoueur")
	_donnees = root.get_node("Joueur")
	_personnage = _donnees.personnage
	var bilan := {}
	for arme: String in ["arc", "arc_loin", "epee"]:
		for maniere: String in ["immobile", "droit", "moyen", "esquive"]:
			if arme == "arc_loin" and maniere == "immobile":
				continue  # le même que « arc » : c'est elle qui vient
			if _seul != "" and _seul != arme + "_" + maniere:
				continue
			bilan[arme + " " + maniere] = await _combattre(arme, maniere)
	if not _anciens and _seul == "":
		for arme: String in ["arc", "epee"]:
			_verifier(bilan[arme + " immobile"]["part"] >= 0.6, "%s, immobile : touché souvent" % arme)
			_verifier(bilan[arme + " droit"]["part"] >= 0.5, "%s, sans regarder : touché souvent" % arme)
			_verifier(bilan[arme + " esquive"]["part"] <= 0.2, "%s, en esquivant : touché rarement" % arme)
		_verifier(bilan["arc_loin droit"]["part"] >= 0.4, "arc à 30 m, sans regarder : touché souvent aussi")
		# De loin ne doit pas être plus sûr, le temps d'un combat.
		var vies: Array = [bilan["arc moyen"]["vies"], bilan["epee moyen"]["vies"]]
		_verifier(vies[0] >= vies[1] * 0.7, "joueur moyen, un combat entier : %.1f vies perdues à l'arc, %.1f à l'épée" % vies)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _combattre(arme: String, maniere: String) -> Dictionary:
	_rng.seed = hash(arme + maniere)
	_boss = load("res://scenes/boss.tscn").instantiate()
	_boss.position = _au_sol(PLACE + Vector3(0.0, 0.0, -12.0))
	_scene.add_child(_boss)
	await _images(10)
	_boss._salve.tirage.seed = 5
	if _anciens:
		_remettre_les_anciens_reglages()
	var tenue := "epee" if arme == "epee" else "arc"
	if _personnage.equipement.obtenir("arme") != tenue and not _donnees.inventaire.possede(tenue):
		_donnees.inventaire.ramasser(tenue)
	if not _donnees.equiper("arme", tenue):
		_verifier(false, "%s en main" % tenue)
	_joueur.global_position = _au_sol(PLACE + Vector3(0.0, 0.0, 6.0))
	_joueur.velocity = Vector3.ZERO
	var vie := VieSelonNiveau.vie_pour(_joueur, VieSelonNiveau.reglage("cethiel_duree_s"))
	_boss.pv_max = 100000000
	_boss.personnage.definir_pv_max(_boss.pv_max)
	_boss.personnage.definir_pv(_boss.pv_max)
	_comptes.clear()
	_griffes = 0
	_vu_depuis = 0.0
	_abri = null
	_dash_reste = 0.0
	_salve_jugee = false
	_boss.attaque_jugee.connect(_noter)
	_runes = _boss.get_node_or_null("Runes")
	if _runes != null and _sans_runes:
		_boss.remove_child(_runes)
		_runes.free()
		_runes = null
	if _runes != null:
		_runes.salve_jugee.connect(func(touche: bool) -> void: _noter("salve de runes", touche))
	_boss.get_node("Griffes").a_griffe.connect(func(_d: int) -> void: _griffes += 1)
	_joueur.get_node("Ciblage").choisir(_boss)
	_boss.traquer()
	var images := int(_secondes * 60.0)
	for i in images:
		_personnage.invulnerable = true
		_boss.enerve = i > images / 2  # comme un vrai combat : furieuse à mi-vie
		if i % 60 == 0:
			_personnage.restaurer_tout()
		_jouer(arme, maniere, 1.0 / 60.0)
		await physics_frame
		_compter_la_salve()
	var degats: int = _boss.pv_max - _boss.personnage.obtenir_pv()
	var touchees := 0
	var total := 0
	var detail := PackedStringArray()
	for type: String in _comptes:
		touchees += _comptes[type][0]
		total += _comptes[type][1]
		detail.append("%s %d/%d" % [type, _comptes[type][0], _comptes[type][1]])
	var part := float(touchees) / maxi(total, 1)
	var duree := vie / maxf(degats / _secondes, 0.001)
	var vies := _griffes * PART_GRIFFES
	for type: String in _comptes:
		vies += _comptes[type][0] * float(COUT[type] if COUT.has(type) else _runes._reglages["degats_part"])
	vies *= duree / _secondes
	print("MESURE %s, %s : touché %d fois sur %d (%d %%) — %s ; griffes %d ; combat de %.0f s, %.1f vies perdues par combat" % [
		arme, maniere, touchees, total, roundi(part * 100.0), ", ".join(detail), _griffes, duree,
		vies])
	_boss.queue_free()
	await _images(10)
	return {"part": part, "duree": duree, "vies": vies, "total": total}


func _noter(type: String, touche: bool) -> void:
	if type == "météorite":
		_salve_jugee = true
		_salve_touche = _salve_touche or touche
		return
	if not _comptes.has(type):
		_comptes[type] = [0, 0]
	_comptes[type][0] += int(touche)
	_comptes[type][1] += 1
	if touche and _seul != "":
		var ecart := _a_plat(_joueur.global_position - _boss.global_position)
		print("  touché par %s : %.1f m devant, %.1f m de côté, vu depuis %.2f s, dash dans %.1f s" % [
			type, ecart.dot(_boss.avant()), ecart.cross(_boss.avant()).y, _vu_depuis, _dash_pret])


func _compter_la_salve() -> void:
	if not _salve_jugee or _boss._salve.en_cours():
		return
	_salve_jugee = false
	_noter("salve de météorites", _salve_touche)
	_salve_touche = false


# Ceux de la version 03fc57d, sans les nouvelles clés.
func _remettre_les_anciens_reglages() -> void:
	var r: Dictionary = _boss.reglages.duplicate(true)
	for cle in ["visee", "loin", "souffle_long"]:
		r.erase(cle)
	r["souffle"] = {"annonce": 3.0, "portee": 22.0, "demi_angle": 45, "duree": 0.8, "marge_joueur": 0.3}
	r["charge"]["annonce"] = 3.0
	r["charge"]["verrou_avant"] = 3.0
	_boss.reglages = r
	_boss._salve._reglages.merge({"annonce": 5.0, "intervalle": 0.3, "crachat": 0.4,
		"au_hasard": 4, "repos_s": 0.0, "sans_mur_s": 0.0}, true)


# --- Le joueur simulé ----------------------------------------------------------

func _jouer(arme: String, maniere: String, delta: float) -> void:
	_dash_pret -= delta
	_dash_reste -= delta
	var vers := _a_plat(_boss.global_position - _joueur.global_position)
	_joueur.cap = atan2(vers.x, vers.z)
	if Etourdissement.est_etourdi(_joueur):
		_bouger(Vector3.ZERO, delta)
		return
	_combat.lancer("coup_puissant" if arme == "epee" else "tir_puissant")
	var allure := Vector3.ZERO
	if maniere != "immobile":
		allure = _course(arme, vers, delta)
	if REACTION.has(maniere):
		var fuite: Variant = _esquiver(arme, maniere, delta)
		if fuite != null:
			allure = fuite
	_bouger(allure, delta)


# À l'arc : il tourne autour d'elle à distance, et change de sens de temps en
# temps. À l'épée : il va au contact et y reste.
func _course(arme: String, vers: Vector3, delta: float) -> Vector3:
	var loin := vers.length()
	if arme == "epee":
		return vers.normalized() * VITESSE if _boss.distance_bord(_joueur.global_position) > CONTACT else Vector3.ZERO
	_change_dans -= delta
	if _change_dans <= 0.0:
		_change_dans = _rng.randf_range(3.0, 6.0)
		# Vers le milieu de la place, pour ne pas finir contre un mur.
		var cote := vers.normalized().cross(Vector3.UP)
		_sens = signf(cote.dot(_a_plat(PLACE - _joueur.global_position)))
		if _sens == 0.0:
			_sens = 1.0
	var travers := vers.normalized().cross(Vector3.UP) * _sens
	return (travers + vers.normalized() * clampf((loin - float(DISTANCE_ARC[arme])) / 6.0, -1.0, 1.0)).normalized() * VITESSE


# null : rien à esquiver.
func _esquiver(arme: String, maniere: String, delta: float) -> Variant:
	var ici := _joueur.global_position
	if not _danger_annonce():
		_vu_depuis = 0.0
		_abri = null
		return null
	_vu_depuis += delta
	if _vu_depuis < REACTION[maniere]:
		return null
	if not _en_danger(ici):
		# À l'abri. L'archer attend que ça passe ; à l'épée, il revient au contact
		# par un côté sans danger.
		return Vector3.ZERO if arme != "epee" else _revenir_sans_risque(ici)
	if _abri == null or _en_danger(_abri):
		_abri = _chercher_un_abri(ici, arme == "epee")
	if _abri == null:
		return null
	var vers := _a_plat(_abri - ici)
	if maniere == "esquive" and _dash_pret <= 0.0 and vers.length() > 1.5:
		_dash_pret = float(Catalogue.obtenir_capacite("dash")["delai_recharge"])
		_dash_reste = float(Catalogue.obtenir_capacite("dash")["distance"]) / DASH_VITESSE
	return vers.normalized() * (DASH_VITESSE if _dash_reste > 0.0 else VITESSE)


func _revenir_sans_risque(ici: Vector3) -> Vector3:
	if _boss.distance_bord(ici) <= CONTACT:
		return Vector3.ZERO
	var vers := _a_plat(_boss.global_position - ici).normalized()
	for angle: float in [0.0, 0.8, -0.8, 1.6, -1.6]:
		var sens := vers.rotated(Vector3.UP, angle)
		if not _en_danger(ici + sens * 0.8):
			return sens * VITESSE
	return Vector3.ZERO


# Le plus proche ; [param pres_d_elle] : à distance égale, le plus près de Cethiel.
func _chercher_un_abri(ici: Vector3, pres_d_elle: bool) -> Variant:
	for loin: float in [1.0, 2.0, 3.0, 4.5, 6.0, 8.0, 10.0, 13.0, 16.0, 20.0]:
		var trouves: Array[Vector3] = []
		for i in 16:
			var point := ici + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0) * loin
			if not _en_danger(point) and _boss.distance_bord(point) > 0.4 and _passe_a_cote(ici, point):
				trouves.append(point)
		if trouves.is_empty():
			continue
		if pres_d_elle:
			trouves.sort_custom(func(a: Vector3, b: Vector3) -> bool:
				return _boss.distance_bord(a) < _boss.distance_bord(b))
		return trouves[0]
	return null


# Son corps est solide : on le contourne, on ne le traverse pas.
func _passe_a_cote(de: Vector3, a: Vector3) -> bool:
	for i in range(1, 8):
		if _boss.distance_bord(de.lerp(a, i / 8.0)) < 0.4:
			return false
	return true


func _danger_annonce() -> bool:
	return is_instance_valid(_boss._zone) or not _boss._salve.zones.is_empty() \
			or (_runes != null and _runes.salve_en_cours())


# Ce que montrent les zones rouges, un peu élargi.
func _en_danger(point: Vector3) -> bool:
	var salve: Node = _boss._salve
	for i in range(salve._impacts, salve.zones.size()):
		if _a_plat(point - salve.zones[i]).length() < float(salve._reglages["rayon"]) + 0.3:
			return true
	if _runes != null and _runes.salve_en_cours() \
			and _a_plat(point - _runes._but).length() < float(_runes._reglages["rayon_m"]) + 0.3:
		return true
	if not is_instance_valid(_boss._zone):
		return false
	match _boss.phase:
		_boss.Phase.PIED:
			return _boss.distance_bord(point) < float(_boss.reglages["pied"]["rayon"]) + 0.5
		_boss.Phase.RECUL, _boss.Phase.SOUFFLE:
			var vers := _a_plat(point - _boss.global_position)
			return vers.length() < float(_boss._souffle["portee"]) + 0.5 \
					and absf(rad_to_deg(_boss.avant().angle_to(vers))) < float(_boss._souffle["demi_angle"]) + 2.0
		_boss.Phase.BALANCE, _boss.Phase.CHARGE:
			var ecart := _a_plat(point - _boss.global_position)
			var le_long: float = ecart.dot(_boss.avant())
			return le_long > 0.0 and le_long < _boss._avant_du_corps() + _boss._longueur - _boss._parcouru + 0.5 \
					and absf(ecart.cross(_boss.avant()).y) < _boss._demi_couloir() + 0.5
	return false


func _bouger(allure: Vector3, delta: float) -> void:
	_joueur.velocity = Vector3(allure.x, 0.0 if _joueur.is_on_floor() else _joueur.velocity.y - 18.0 * delta, allure.z)
	_joueur.move_and_slide()


# --- Outils --------------------------------------------------------------------

func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _au_sol(point: Vector3) -> Vector3:
	var touche := root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(point + Vector3.UP * 20.0, point + Vector3.DOWN * 20.0, 1, [_joueur.get_rid()]))
	return touche.get("position", point) + Vector3.UP * 0.1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print(("  [OK] " if ok else "  [ECHEC] ") + texte)
	if not ok:
		_echecs += 1
