extends SceneTree
## =============================================================================
## test_derniere_charge.gd — Le roi appelle son cheval, on charge derrière lui, encerclés, le cor
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_derniere_charge.gd
## Au moment d'essai « derniere_charge » (nuit.json) : l'ordre des moments, le cheval qu'on dirige, la
## frappe en selle avec chaque sorte d'arme, la chute et la remontée ; puis les cas à part : le
## seigneur encore debout, un héros qui ne vient jamais, et la nuit qui recommence à chaque moment.
## Toute erreur d'un script rend l'essai rouge. Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const DerniereCharge := preload("res://scripts/grand_siege/derniere_charge.gd")
const Tenue := preload("res://scripts/grand_siege/tenue.gd")
const Butin := preload("res://scripts/butin.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const VolPlane := preload("res://scripts/vol_plane.gd")
const Phase := DerniereCharge.Phase
const ARMES := ["epee", "lance", "arc", "baton"]
const ORDRE := ["le roi se prépare", "« Mon cheval. »", "se rangent devant", "le héros monte à cheval", "qu'il nous voie", "part à cheval",
	"encerclés, ", "un cavalier tombe", "le cor sonne", "un cor, loin", "un cavalier seul paraît", "toute la ligne se dresse",
	"la charge descend", "la charge brise l'armée", "la nuit est tenue"]

var _echecs := 0
var _nuit: Node3D
var _d: Node3D
var _joueur: Node
var _lignes: Array[String] = []
var _erreurs := Erreurs.new()


class Erreurs extends Logger:
	var lues: Array[String] = []
	var _verrou := Mutex.new()

	func _log_error(fonction: String, fichier: String, ligne: int, code: String, raison: String, _editeur: bool,
			sorte: int, _traces: Array[ScriptBacktrace]) -> void:
		if sorte == ERROR_TYPE_WARNING:
			return
		_verrou.lock()
		lues.append("%s:%d %s : %s %s" % [fichier, ligne, fonction, code, raison])
		_verrou.unlock()


func _initialize() -> void:
	OS.add_logger(_erreurs)
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _jusqu_a(quoi: Callable, au_plus_s: float) -> bool:
	for i in roundi(au_plus_s * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return quoi.call()


func _ligne(morceau: String) -> int:
	for i in _lignes.size():
		if morceau in _lignes[i]:
			return i
	return -1


func _dit(morceau: String, au_plus_s: float) -> bool:
	return await _jusqu_a(func() -> bool: return _ligne(morceau) >= 0, au_plus_s)


func _heros() -> CharacterBody3D:
	return _nuit.heros()


func _vol() -> Node:
	return _heros().get_node("VolPlane")


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void:
		if "[siege]" in l:
			_lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	_joueur = root.get_node("Joueur")
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	_d = DerniereCharge.new()  # la vraie carte la pose (carte.gd) ; le banc, non
	_nuit.add_child(_d)
	Tenue.donner_au_depart(_joueur, _nuit.reglages["heros"])
	await _jusqu_a(func() -> bool: return Navigation.pour(_nuit).est_prete(), 120.0)
	_joueur.personnage.immortel = true  # l'essai regarde la charge, pas le combat
	await _d_un_bout_a_l_autre()
	await _le_cavalier_seul()
	await _frapper_en_selle()
	await _les_sorts_en_selle()
	await _arriver_en_planant()
	await _tomber_de_cheval()
	await _le_seigneur_debout()
	await _un_heros_absent()
	await _la_nuit_recommence()
	await _mourir()
	await _perdre_pendant_que_l_histoire_parle()
	_verifier(_erreurs.lues.is_empty(), "aucune erreur d'un script (%d) %s" % [_erreurs.lues.size(), _erreurs.lues.slice(0, 6)])
	print("DERNIÈRE CHARGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _au_moment() -> void:
	_lignes.clear()
	_nuit.aller_au_moment(PackedStringArray(["derniere_charge"]))
	await _secondes(0.2)


# Le héros va au cheval qui l'attend, et le roi part.
func _en_selle() -> void:
	await _au_moment()
	await _dit("se rangent devant", 30.0)
	_heros().global_position = _d.cheval.global_position + Vector3(1.0, 0.1, 0.0)
	await _jusqu_a(func() -> bool: return _d.phase == Phase.TRAVERSE, 20.0)


# --- D'un bout à l'autre -----------------------------------------------------------------------

func _d_un_bout_a_l_autre() -> void:
	print("-- D'un bout à l'autre --")
	_verifier(_d.roi == "Aldebrand", "le roi s'appelle %s" % _d.roi)
	await _en_selle()
	_verifier(_vol().etat == VolPlane.Etat.MONTURE and _d.cheval.en_selle, "le héros est en selle")
	_verifier(not _nuit.horloge.visible, "aucune heure à l'écran")
	_verifier(_nuit.armee.front < -30.0, "la cour est déjà pleine quand le roi part (premier rang à z = %.0f)" % -_nuit.armee.front)
	# Il suit le roi tout seul ; une touche, et c'est le joueur qui mène.
	await _jusqu_a(func() -> bool: return _heros().global_position.z < 30.0, 20.0)
	_verifier(_heros().global_position.y < 1.0 and _heros().global_position.distance_to(_d._roi.global_position) < 16.0,
		"sans touche, son cheval descend la rampe derrière le roi (à %.0f m de lui)" % _heros().global_position.distance_to(_d._roi.global_position))
	_heros().cap = PI * 0.5  # vers +x
	Input.action_press("avancer")
	var avant := _heros().global_position
	await _secondes(1.0)
	Input.action_release("avancer")
	var fait := _heros().global_position - avant
	_verifier(fait.length() > 4.0 and fait.x > 2.0, "une touche, et il va où le joueur veut : %s en une seconde" % fait.snappedf(0.1))
	_verifier(_nuit.armee.sillons() > 3, "la foule tombe sous les chevaux : %d places" % _nuit.armee.sillons())
	_verifier(await _dit("encerclés, ", 40.0), "ils sont arrêtés au milieu de la cour")
	_verifier(_vol().etat == VolPlane.Etat.SOL and not _d.cheval.libre, "son cheval s'abat : il est à pied, et ne remonte pas")
	_verifier(_heros().knight.position.length() < 0.05, "son corps est revenu au sol")
	var aube: float = _nuit.suite.aube_s() - _nuit.heure
	_verifier(aube >= float(_d.reglages["garde_s"]) - 0.5, "l'aube attend (%.0f s)" % aube)
	_verifier(await _dit("le cor sonne", 70.0), "le cor sonne au pire moment")
	_verifier(await _dit("la nuit est tenue", 40.0), "la nuit est tenue")
	var places: Array = ORDRE.map(_ligne)
	var suivi := places.duplicate()
	suivi.sort()
	_verifier(not -1 in places and suivi == places, "les moments dans l'ordre : %s" % [places])
	_verifier(await _jusqu_a(func() -> bool: return _d.phase == Phase.FINIE, 5.0) and not _nuit.vraie_mort(), "elle finit, et l'essai ne coûte rien")


# --- Le cavalier seul -----------------------------------------------------------------------------------

# Il paraît pendant que le héros est étourdi : rien à l'écran que lui, grand et net.
func _le_cavalier_seul() -> void:
	print("-- Le cavalier seul, pendant qu'on est étourdi --")
	await _au_moment()
	await _jusqu_a(func() -> bool: return _d.phase == Phase.COR, 150.0)
	_verifier(_nuit.etat_porte.phrase() == "", "au cor, plus aucune consigne à l'écran (« %s »)" % _nuit.etat_porte.phrase())
	await _jusqu_a(func() -> bool: return _d._depuis > float(_d.reglages["cor"]["attend_s"]) - 0.5, 20.0)
	_joueur.personnage.immortel = false
	_heros().get_node("CombatJoueur").intouchable = false
	Etourdissement.appliquer(_heros(), 6.0)
	_joueur.personnage.immortel = true
	var etat: Node = _heros().get_node("Etourdissement")
	_verifier(etat.restant > 5.0 and etat._calque.visible, "il est étourdi, et ça se voit")
	_verifier(await _jusqu_a(func() -> bool: return is_instance_valid(_d._oeil), 5.0), "la vue part vers la crête")
	await _secondes(float(_d.reglages["cor"]["tourne_s"]) + float(_d.reglages["cor"]["serre_s"]) + 0.2)
	_verifier(Etourdissement.est_etourdi(_heros()) and not etat._calque.visible and (etat._vue == null or not etat._vue.visible),
		"toujours étourdi, mais l'image est nette, sans mot ni jauge")
	_verifier(_nuit.etat_porte.phrase() == "", "aucune consigne quand il paraît")
	var pieds: Vector3 = _nuit.charge.premier()
	var haut: float = absf(_d._oeil.unproject_position(pieds).y - _d._oeil.unproject_position(pieds + Vector3.UP * 5.5).y) / root.get_visible_rect().size.y
	_verifier(haut > 0.25 and haut < 0.6, "le cavalier et sa bannière prennent %.0f %% de la hauteur de l'écran" % (haut * 100.0))
	await _jusqu_a(func() -> bool: return _d._vue_rendue, 6.0)
	_verifier(not etat._ailleurs and etat._calque.visible == (etat.restant > 0.0), "la vue rendue, son étourdissement se revoit s'il dure")
	await _dit("la nuit est tenue", 40.0)


# --- Frapper en selle -------------------------------------------------------------------------------

func _frapper_en_selle() -> void:
	print("-- Frapper en selle, avec chaque arme --")
	var renverse: float = _d.reglages["renverse_m"]
	var des_cavaliers: float = _d.reglages["cavaliers_renversent_m"]
	_d.reglages["renverse_m"] = 0.0
	_d.reglages["cavaliers_renversent_m"] = 0.0  # sinon un cheval abat la cible avant lui
	for id: String in ARMES:
		await _en_selle()
		var cle: String = Butin.creer_objet(_joueur, id, "peu_commun")
		_joueur.inventaire.ajouter(cle, 1)
		_verifier(_joueur.equiper("arme", cle), "%s en main" % id)
		await _jusqu_a(func() -> bool: return _heros().global_position.z < 34.0, 20.0)
		for autre: CharacterBody3D in _nuit.vivants().duplicate():
			autre.queue_free()
		await _secondes(0.1)
		var cible: CharacterBody3D = _nuit.creer_un_soldat(_heros().global_position + _heros().knight.global_basis.z * 3.0 + Vector3.RIGHT * 2.0, "essai")
		cible.set_physics_process(false)
		var combat: Node = _heros().get_node("CombatJoueur")
		var coups := [0, 0]
		var compter := func(_c: Dictionary) -> void: coups[0] += 1
		var toucher := func(_e: Node3D, _n: int) -> void: coups[1] += 1
		combat.capacite_appliquee.connect(compter)
		combat.coup_porte.connect(toucher)
		_heros().get_node("Ciblage").choisir(cible)
		for i in 300:  # la cible reste à portée, comme si on tournait autour d'elle
			if not is_instance_valid(cible) or not cible.est_vivant() or not _d.cheval.en_selle:
				break
			cible.global_position = _heros().global_position + Vector3(1.9, 0.0, 0.6)
			if i % 20 == 0:
				combat.lancer_case(0)  # ce que fait la touche, sort appris ou non : jamais d'erreur
				combat.lancer("coup_puissant")
			await physics_frame
		_verifier(coups[0] > 0 and coups[1] > 0, "%s : %d sorts partis, %d coups portés, en selle (barre : %s)" % [id, coups[0], coups[1], combat._barre()])
		_verifier(_d.cheval.en_selle or _d.phase > Phase.TRAVERSE, "   frapper ne fait pas descendre")
		combat.capacite_appliquee.disconnect(compter)
		combat.coup_porte.disconnect(toucher)
		_verifier(_ligne("frappe de son cheval") >= 0, "   au journal")
	_d.reglages["renverse_m"] = renverse
	_d.reglages["cavaliers_renversent_m"] = des_cavaliers


# --- Tomber, remonter ---------------------------------------------------------------------------------

func _tomber_de_cheval() -> void:
	print("-- Étourdi, il tombe ; il remonte --")
	await _en_selle()
	await _jusqu_a(func() -> bool: return _heros().global_position.z < 38.0, 20.0)
	_joueur.personnage.immortel = false
	Etourdissement.appliquer(_heros(), 1.0)
	await _secondes(0.3)
	_joueur.personnage.immortel = true
	_verifier(not _d.cheval.en_selle and _vol().etat == VolPlane.Etat.SOL, "un coup l'étourdit : il est à pied")
	_verifier(_ligne("descend de cheval") >= 0, "   au journal")
	await _secondes(3.0)
	_heros().global_position = _d.cheval.global_position + Vector3(0.5, 0.1, 0.0)
	_verifier(await _jusqu_a(func() -> bool: return _d.cheval.en_selle, 3.0), "il retourne à son cheval et remonte")
	_verifier(await _dit("encerclés, ", 40.0), "   la charge ne l'a pas attendu")


# --- Le seigneur encore debout ---------------------------------------------------------------------------

func _le_seigneur_debout() -> void:
	print("-- Le seigneur des morts tient encore à la fin de la nuit --")
	_lignes.clear()
	_nuit.aller_au_moment(PackedStringArray(["porte"]))
	_verifier(await _dit("le seigneur des morts entre", 30.0), "il entre")
	await _secondes(2.0)
	_verifier(_d.phase == Phase.ATTEND, "   le roi attend")
	var seigneur: CharacterBody3D = _nuit.suite.seigneur
	seigneur.set_physics_process(false)  # il ne fait rien : la porte tient
	_nuit.suite.cible_salle.pv_max = 10000000
	_nuit.suite.cible_salle.pv = 10000000
	_verifier(await _dit("encore debout, mais l'aube est là", 120.0), "l'aube proche, le roi charge quand même")
	_verifier(await _dit("la nuit est tenue", 160.0), "la nuit finit, avec lui")


# --- Un héros qui ne vient pas ----------------------------------------------------------------------------

func _un_heros_absent() -> void:
	print("-- Le héros reste sur le mur --")
	await _au_moment()
	for i in 220:
		_heros().global_position = Vector3(-36.0, 9.1, 0.6)
		await _secondes(1.0)
		if _ligne("la nuit est tenue") >= 0:
			break
	_verifier(_ligne("le héros à pied") >= 0, "le roi part sans lui")
	_verifier(_ligne("la nuit est tenue") >= 0, "la nuit finit pareil, sans rien attendre de lui")


# --- La nuit recommence ------------------------------------------------------------------------------------

func _la_nuit_recommence() -> void:
	print("-- La nuit recommence, à chaque moment --")
	for voulue: int in [Phase.RASSEMBLEMENT, Phase.TRAVERSE, Phase.ENCERCLES, Phase.COR, Phase.FINIE]:
		await _en_selle() if voulue > Phase.RASSEMBLEMENT else await _au_moment()
		_verifier(await _jusqu_a(func() -> bool: return _d.phase == voulue, 130.0), "phase %d" % voulue)
		await _secondes(1.0)
		_nuit.recommencer()
		await _secondes(0.3)
		_verifier(_d.phase == Phase.ATTEND and _d.get_child_count() == 0 and _d.cheval == null, "   plus de roi, de cavaliers ni de cheval")
		_verifier(_vol().etat == VolPlane.Etat.SOL and _heros().knight.position.length() < 0.05 and _vol().monture == null, "   le héros est à pied")
		_verifier(_nuit.armee.sillons() == 0 and _nuit.horloge.visible and _nuit.suite.aube_repoussee == 0.0 and not _nuit.charge.commencee,
			"   la foule est debout, l'heure est revenue, la crête est vide")
		_verifier(_heros().find_children("JambesEnSelle", "", true, false).is_empty(), "   ses jambes sont à lui")


# --- Mourir ---------------------------------------------------------------------------------------------------

# Une vraie mort, à pied avant, en selle, encerclé, puis après le cor : il se relève, la nuit repart sans rien garder.
func _mourir() -> void:
	print("-- Mourir avant, pendant et après --")
	for voulue: int in [Phase.RASSEMBLEMENT, Phase.TRAVERSE, Phase.ENCERCLES, Phase.COR]:
		await _en_selle() if voulue > Phase.RASSEMBLEMENT else await _au_moment()
		await _jusqu_a(func() -> bool: return _d.phase == voulue, 130.0)
		await _secondes(1.5)
		var monte: bool = _d.cheval.en_selle
		_joueur.personnage.immortel = false
		_joueur.personnage.definir_pv(0)
		await _secondes(0.3)
		_verifier(not _joueur.personnage.est_vivant() and not _d.cheval.en_selle and _vol().etat == VolPlane.Etat.SOL,
			"phase %d : il meurt%s" % [voulue, ", et n'est plus en selle" if monte else ""])
		var releve := await _jusqu_a(func() -> bool: return _joueur.personnage.est_vivant() and _d.phase == Phase.ATTEND \
			and not _heros().get_node("RetourAuSpawn").en_cours(), 60.0)
		_verifier(releve, "   il se relève, et la nuit est repartie (%s)" % [_d.phase])
		_verifier(_d.get_child_count() == 0 and _nuit.armee.sillons() == 0 and _heros().knight.position.length() < 0.05
			and _heros().find_children("JambesEnSelle", "", true, false).is_empty(), "   plus rien de la charge, ni sur lui")
		_joueur.personnage.immortel = true


# --- Les sorts en selle, et l'arrivée en vol ---------------------------------------------------------------------

func _les_sorts_en_selle() -> void:
	print("-- Ses sorts, du haut de la selle --")
	await _en_selle()
	var combat: Node = _heros().get_node("CombatJoueur")
	_heros().cap = _d.cheval._cap + PI * 0.5  # la vue ailleurs, et plongeante
	_heros().camera_rig.tourner(0.0, -1.0, false)
	await _secondes(0.2)
	_heros().get_node("Ciblage").perdre()
	var devant: Vector3 = _d.cheval.avant()
	var tout_droit: Vector3 = combat._droit_devant()
	_verifier(combat._devant().dot(devant) > 0.99 and tout_droit.dot(devant) > 0.97 and tout_droit.y < 0.0 and tout_droit.y > -0.2,
		"sans cible, devant le cheval et non dans l'axe de la vue : %s" % tout_droit.snappedf(0.01))
	_verifier(absf(combat.hauteur_de_tir().y - 2.4) < 0.01, "depuis la hauteur du cavalier (%.1f m)" % combat.hauteur_de_tir().y)
	_verifier(not combat._en_vol_de_combat(), "les mêmes règles qu'à pied : ni les murs ni le sol ne s'oublient")
	_verifier(not combat.lancer("dash") and _d.cheval.en_selle, "ce qui le déplacerait est refusé, il reste en selle")
	await _jusqu_a(func() -> bool: return _d.phase == Phase.ENCERCLES, 40.0)
	await _secondes(0.2)
	_verifier(absf(combat.hauteur_de_tir().y - 1.0) < 0.01, "à pied, tout part de nouveau de sa main")


func _arriver_en_planant() -> void:
	print("-- Arrivé près du cheval en planant --")
	await _au_moment()
	await _dit("se rangent devant", 30.0)
	_heros().global_position = _d.cheval.global_position + Vector3(8.0, 0.1, 0.0)
	await _secondes(0.2)
	_vol().decoller({}, false, "essai")
	await _secondes(0.1)
	_heros().global_position = _d.cheval.global_position + Vector3(1.5, 1.5, 0.0)
	_vol()._retenir_la_position()
	var avant := _heros().global_position
	_verifier(not _d.cheval._a_portee(), "en vol, le cheval ne le prend pas")
	await _secondes(0.1)
	_verifier(not _d.cheval.en_selle and _vol().etat != VolPlane.Etat.MONTURE and _heros().global_position.distance_to(_d.cheval.global_position) > 1.0,
		"il vole toujours, et n'est pas ramené dessus (de %s à %s)" % [avant.snappedf(0.1), _heros().global_position.snappedf(0.1)])
	_verifier(await _jusqu_a(func() -> bool:
		if _vol().etat == VolPlane.Etat.SOL:
			_heros().global_position = _d.cheval.global_position + Vector3(1.0, 0.1, 0.0)
		return _d.cheval.en_selle, 20.0), "posé, il monte")


# Dans la quête 11, l'histoire parle 13,5 s avant le roi : ni cheval ni cavaliers n'existent encore.
func _perdre_pendant_que_l_histoire_parle() -> void:
	print("-- La nuit perdue pendant que l'histoire parle --")
	var parler := func() -> void: _d.laisser_parler(13.5)
	_d.appel.connect(parler)
	for quoi: String in ["le héros tombe", "la porte cède"]:
		await _au_moment()
		await _jusqu_a(func() -> bool: return _d.phase == Phase.APPEL, 30.0)
		await _secondes(3.0)
		_verifier(_d.phase == Phase.APPEL and _d.cheval == null, "le roi attend son tour")
		var fautes := _erreurs.lues.size()
		if quoi == "le héros tombe":
			_joueur.personnage.immortel = false
			_joueur.personnage.definir_pv(0)
		else:
			_nuit.perdre("la porte de la grande salle cède")
		await _secondes(2.0)
		_verifier(_nuit.acte == _nuit.Acte.PERDU and _erreurs.lues.size() == fautes, "%s : aucune erreur (%d)" % [quoi, _erreurs.lues.size() - fautes])
		_verifier(await _jusqu_a(func() -> bool: return _d.phase == Phase.ATTEND and _joueur.personnage.est_vivant(), 60.0) and _d.get_child_count() == 0,
			"   la nuit repart, sans rien garder")
		_joueur.personnage.immortel = true
	_d.appel.disconnect(parler)
