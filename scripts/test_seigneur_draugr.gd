extends SceneTree
## =============================================================================
## test_seigneur_draugr.gd — Le seigneur draugr ne court plus à vide : il charge
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_seigneur_draugr.gd [-- partie…]
##
## Sur une plateforme en l'air de la carte d'essai, avec sa vraie fiche et un pilote
## (pilote_seigneur_draugr.gd) qui se bat comme celui du grand siège.
##   duel    : durée, victoires, temps passé à courir sans menacer, plus long moment sans menace
##   charge  : annoncée, parée, pas parée, évitée ; régulière, jamais deux fois de suite pareille
##   mur     : il s'y cogne ; projeté contre un mur, le héros a plus mal
##   vide    : projeté au bord, le héros tombe
## « DUEL » en tête des lignes de mesure : le même texte avant et après.

const Cartes := preload("res://scripts/cartes.gd")
const Pilote := preload("res://scripts/pilote_seigneur_draugr.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const SOL := Vector3(0.0, 300.0, 0.0)
const DUELS := 3
const DUREE_MAX_S := 150.0
const SANS_MENACE_MAX_S := 2.5

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _donnees: Node
var _poses: Array = []
var _sans_chemin := SansChemin.new()
var _journal := PackedStringArray()


class SansChemin extends Node:
	func est_prete() -> bool:
		return false

	func chemin(_depart: Vector3, _arrivee: Vector3) -> PackedVector3Array:
		return PackedVector3Array()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le seigneur draugr ===")
	var demandees := OS.get_cmdline_user_args()
	await _ouvrir()
	# Mourir ici ne fait rien perdre : la partie ne se recharge pas sous le pilote.
	var gratuite := Node.new()
	gratuite.add_to_group("mort_gratuite")
	root.add_child(gratuite)
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	for partie: Array in [["duel", _duels], ["charge", _charge], ["mur", _mur], ["vide", _vide]]:
		if not demandees.is_empty() and not partie[0] in demandees:
			continue
		await partie[1].call()
	_sans_chemin.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print(("[OK]    " if ok else "[ECHEC] ") + texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _ouvrir() -> void:
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	_scene = current_scene
	await _images(5)
	for nom in ["EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_donnees = root.get_node("Joueur")
	_boite(SOL + Vector3(0.0, -0.5, 0.0), Vector3(120.0, 1.0, 120.0))


func _boite(ou: Vector3, taille: Vector3, calque := 1) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.collision_layer = calque
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	corps.position = ou
	_scene.add_child(corps)
	return corps


func _vider() -> void:
	# Mort au duel d'avant : il revient d'abord au départ, ensuite on le replace.
	var retour: Node = get_first_node_in_group("retour_au_spawn")
	for i in 60 * 20:
		if _combat.est_vivant() and (retour == null or not retour.en_cours()):
			break
		await physics_frame
	for e in _poses:
		if is_instance_valid(e):
			e.free()
	_poses.clear()
	call_group("projectiles_ennemis", "queue_free")
	_donnees.personnage.restaurer_tout()
	Etourdissement.lever(_joueur)
	_joueur.global_position = SOL + Vector3(0.0, 0.05, 0.0)
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	await _images(10)


func _seigneur(ecart: Vector3) -> CharacterBody3D:
	var e: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = "seigneur_draugr"
	e.position = SOL + ecart + Vector3.UP * 0.02
	_scene.add_child(e)
	e.reapparition = 0.0
	e._navigation = _sans_chemin
	_poses.append(e)
	return e


# Une menace : il lève un coup (cercle ou coup simple), ou il charge.
func _menace(chef: Node) -> bool:
	var geste: Node = chef.get_node_or_null("CoupAnnonce")
	var charge: Node = chef.get_node_or_null("ChargeParable")
	return chef._impact_dans >= 0.0 or geste != null and geste.annonce > 0.0 \
		or charge != null and charge.menace()


# --- Le duel, mesuré ----------------------------------------------------------------

func _duels() -> void:
	print("-- Le duel, avec le pilote --")
	var victoires := 0
	var durees := []
	var pires := []
	for i in DUELS:
		var mesure: Dictionary = await _un_duel(i + 1)
		victoires += 1 if mesure["gagne"] else 0
		durees.append(mesure["duree"])
		pires.append(mesure["sans_menace_max"])
		print("DUEL %d : %s en %.0f s ; il court sans menacer %.0f %% du temps (%.1f s : %.1f s à le rattraper, %.1f s ailleurs) ; plus long sans menace %.1f s ; coups levés %d ; charges %s" % [
			i + 1, "gagné" if mesure["gagne"] else ("perdu" if mesure["mort"] else "pas fini"), mesure["duree"],
			100.0 * mesure["course"] / maxf(mesure["duree"], 0.01), mesure["course"], mesure["rattrape"],
			mesure["course"] - mesure["rattrape"], mesure["sans_menace_max"], mesure["leves"], mesure["charges"]])
	print("DUEL bilan : %d victoire(s) sur %d, durées %s s, plus long sans menace %s s" % [victoires, DUELS,
		durees.map(func(d: float) -> int: return roundi(d)), pires.map(func(d: float) -> String: return "%.1f" % d)])
	_verifier(pires.all(func(d: float) -> bool: return d <= SANS_MENACE_MAX_S),
		"jamais plus de %.1f s sans menace (%s)" % [SANS_MENACE_MAX_S, pires.map(func(d: float) -> String: return "%.1f" % d)])


func _un_duel(graine: int) -> Dictionary:
	await _vider()
	var chef := _seigneur(Vector3(0.0, 0.0, 12.0))
	var pilote := Pilote.new(_joueur, chef, graine)
	var m := {"gagne": false, "mort": false, "duree": 0.0, "course": 0.0, "rattrape": 0.0, "sans_menace_max": 0.0,
		"leves": 0, "charges": {}}
	var sans := 0.0
	var levait := false
	var vu := false
	var debut := _journal.size()
	while m["duree"] < DUREE_MAX_S:
		await physics_frame
		var delta := 1.0 / Engine.physics_ticks_per_second
		if not chef.est_vivant():
			m["gagne"] = true
			break
		if not _combat.est_vivant():
			m["mort"] = true
			break
		pilote.jouer(delta)
		m["duree"] += delta
		vu = vu or chef.etat != chef.Etat.REPOS
		if not vu:
			continue
		var menace := _menace(chef)
		if menace and not levait:
			m["leves"] += 1
		levait = menace
		var geste: Node = chef.get_node_or_null("CoupAnnonce")
		var charge: Node = chef.get_node_or_null("ChargeParable")
		# Il souffle après son grand coup, il chancelle après une charge parée : c'est voulu.
		var souffle: bool = geste != null and geste._repos > 0.0 or charge != null and charge.chancelle()
		sans = 0.0 if menace or souffle else sans + delta
		m["sans_menace_max"] = maxf(m["sans_menace_max"], sans)
		if chef.etat == chef.Etat.POURSUITE and not menace:
			m["course"] += delta
			var ecart: Vector3 = (_joueur.global_position - chef.global_position) * Vector3(1, 0, 1)
			if ecart.length() > chef.portee_attaque:
				m["rattrape"] += delta
	for ligne: String in _journal.slice(debut):
		if "[charge]" in ligne:
			for issue in ["parée", "touché", "évitée", "contre un mur", "dans un mur"]:
				if issue in ligne:
					m["charges"][issue] = m["charges"].get(issue, 0) + 1
	return m


# --- La charge ----------------------------------------------------------------------

func _charge() -> void:
	print("-- La charge --")
	await _vider()
	var chef := _seigneur(Vector3(0.0, 0.0, 14.0))
	var charge: Node = chef.get_node_or_null("ChargeParable")
	_verifier(charge != null, "le seigneur a sa charge")
	if charge == null:
		return
	var reglages: Dictionary = chef.donnees["charge"]
	# Le héros reste loin, immobile : la charge vient à lui, toutes les 8 à 10 s.
	var departs := []
	var variantes := []
	charge.commence.connect(func(variante: String) -> void:
		departs.append(Engine.get_physics_frames() / float(Engine.physics_ticks_per_second))
		variantes.append(variante))
	var temps := 0.0
	var premiere := -1.0
	while departs.size() < 3 and temps < 40.0:
		await physics_frame
		temps += 1.0 / Engine.physics_ticks_per_second
		_donnees.personnage.restaurer_tout()
		if departs.size() == 1 and premiere < 0.0:
			premiere = temps
	_verifier(departs.size() >= 3, "trois charges en %.0f s (%d : %s)" % [temps, departs.size(), variantes])
	if departs.size() >= 3:
		var ecarts := [departs[1] - departs[0], departs[2] - departs[1]]
		var bornes: Array = reglages["toutes_les_s"]
		_verifier(ecarts.all(func(e: float) -> bool: return e >= float(bornes[0]) - 1.0 and e <= float(bornes[1]) + 2.5),
			"régulière : %s s entre deux (réglage %s s, plus l'élan)" % [ecarts.map(func(e: float) -> String: return "%.1f" % e), bornes])
		_verifier(variantes[0] != variantes[1] and variantes[1] != variantes[2], "jamais deux fois de suite pareille : %s" % [variantes])
	# Pas parée : projeté, étourdi, blessé.
	await _vider()
	chef = _seigneur(Vector3(0.0, 0.0, 9.0))
	charge = chef.get_node("ChargeParable")
	charge.attendre(0.3)
	var avant: int = _donnees.personnage.obtenir_pv()
	var depart := _joueur.global_position
	var annonce_vue := await _attendre(func() -> bool: return charge.gronde(), 4.0)
	_verifier(annonce_vue, "il s'arrête et gronde avant de partir")
	var vue: float = charge.annonce_s
	_verifier(absf(vue - float(reglages["annonce_s"])) < 0.05 or charge.variante != "", "l'annonce dure %.2f s" % vue)
	var touche := await _attendre(func() -> bool: return Etourdissement.est_etourdi(_joueur), 4.0)
	var recul := (_joueur.global_position - depart) * Vector3(1, 0, 1)
	_verifier(touche and _donnees.personnage.obtenir_pv() < avant, "pas parée : il est étourdi et blessé (%d → %d)" % [avant, _donnees.personnage.obtenir_pv()])
	await _images(30)
	recul = (_joueur.global_position - depart) * Vector3(1, 0, 1)
	_verifier(recul.length() > float(reglages["recul_m"]) * 0.6, "et projeté en arrière de %.1f m" % recul.length())
	_verifier(_dit("[charge]", "touché"), "le journal le dit")
	# Parée au bon moment : c'est lui qui s'arrête net et chancelle.
	await _vider()
	chef = _seigneur(Vector3(0.0, 0.0, 9.0))
	charge = chef.get_node("ChargeParable")
	charge.attendre(0.3)
	avant = _donnees.personnage.obtenir_pv()
	await _attendre(func() -> bool: return charge.fonce(), 4.0)
	var leve := false
	var chancelle := await _attendre(func() -> bool:
		var ecart: float = ((_joueur.global_position - chef.global_position) * Vector3(1, 0, 1)).length()
		if ecart < Pilote.PARER_A_M and not leve:
			leve = _combat.lancer("blocage")
		return charge.chancelle(), 3.0)
	_verifier((leve or _combat.bouclier_leve()) and chancelle, "parée : il s'arrête net et chancelle")
	_verifier(not Etourdissement.est_etourdi(_joueur) and _donnees.personnage.obtenir_pv() == avant, "et le héros n'a rien")
	_verifier(chef.fragilite > 1.0, "il est ouvert : frappe maintenant (×%.1f)" % chef.fragilite)
	_verifier(_dit("[charge]", "parée"), "le journal le dit")
	# Un pas de côté : il passe tout droit.
	await _vider()
	chef = _seigneur(Vector3(0.0, 0.0, 9.0))
	charge = chef.get_node("ChargeParable")
	charge.attendre(0.3)
	avant = _donnees.personnage.obtenir_pv()
	await _attendre(func() -> bool: return charge.fonce(), 4.0)
	_joueur.global_position += charge.sens.cross(Vector3.UP) * 4.0
	var passe := await _attendre(func() -> bool: return not charge.menace(), 4.0)
	_verifier(passe and _donnees.personnage.obtenir_pv() == avant and _dit("[charge]", "évitée"), "un pas de côté : il passe tout droit")


func _mur() -> void:
	print("-- Le mur --")
	# Il charge, le héros s'écarte : un rocher derrière, il s'y cogne.
	await _vider()
	var rocher := _boite(SOL + Vector3(0.0, 1.5, -3.0), Vector3(6.0, 3.0, 1.0))
	var chef := _seigneur(Vector3(0.0, 0.0, 9.0))
	var charge: Node = chef.get_node("ChargeParable")
	charge.attendre(0.3)
	await _attendre(func() -> bool: return charge.fonce(), 4.0)
	_joueur.global_position += charge.sens.cross(Vector3.UP) * 4.0
	var cogne := await _attendre(func() -> bool: return _dit("[charge]", "dans un mur"), 4.0)
	_verifier(cogne and charge.chancelle(), "il finit dans le rocher : il s'y cogne et chancelle")
	rocher.free()
	# Le héros dos au mur : projeté contre lui, il a plus mal.
	var pertes := []
	for contre in [false, true]:
		await _vider()
		var mur: StaticBody3D = _boite(SOL + Vector3(0.0, 1.5, -2.0), Vector3(8.0, 3.0, 1.0)) if contre else null
		chef = _seigneur(Vector3(0.0, 0.0, 9.0))
		charge = chef.get_node("ChargeParable")
		charge.attendre(0.3)
		var pv: int = _donnees.personnage.obtenir_pv()
		await _attendre(func() -> bool: return Etourdissement.est_etourdi(_joueur), 4.0)
		await _images(20)
		pertes.append(pv - _donnees.personnage.obtenir_pv())
		if mur != null:
			mur.free()
	_verifier(pertes[1] > pertes[0] and _dit("[charge]", "contre un mur"), "projeté contre un mur, il perd plus : %s" % [pertes])


func _vide() -> void:
	print("-- Le vide --")
	await _vider()
	# Au bord de la plateforme, la charge l'envoie dehors.
	_joueur.global_position = SOL + Vector3(0.0, 0.05, -58.5)
	_joueur.reset_physics_interpolation()
	var chef := _seigneur(Vector3(0.0, 0.0, -50.0))
	var charge: Node = chef.get_node("ChargeParable")
	charge.attendre(0.3)
	await _attendre(func() -> bool: return Etourdissement.est_etourdi(_joueur), 5.0)
	var tombe := await _attendre(func() -> bool: return _joueur.global_position.y < SOL.y - 6.0, 4.0)
	_verifier(tombe, "projeté dans le vide, il ne se rattrape pas")


func _attendre(condition: Callable, duree_s: float) -> bool:
	var t := 0.0
	while t < duree_s:
		if condition.call():
			return true
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	return condition.call()


func _dit(categorie: String, mot: String) -> bool:
	return Array(_journal).any(func(l: String) -> bool: return categorie in l and mot in l)
