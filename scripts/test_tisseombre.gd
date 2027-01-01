extends SceneTree
## =============================================================================
## test_tisseombre.gd — La forme du Vide, ses sorts, L'Abandon et ses trois fins
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tisseombre.gd
## Sur une plateforme en l'air (banc_combat.gd), avec les vraies touches du clavier.
## Après « -- », le nom d'une ou plusieurs parties : seulement celles-là.

const BancCombat := preload("res://scripts/banc_combat.gd")
const Tisseombre := preload("res://scripts/tisseombre.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Regle := preload("res://scripts/regle_degats.gd")
const SalveDoree := preload("res://scripts/duel_dragons/salve_doree.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const Etat := Tisseombre.Etat

var _echecs := 0
var _banc := BancCombat.new()
var _combat: Node
var _p: Personnage
var _donnees: Node
var _t: Node          # tisseombre.gd
var _facons: Node
var _traces: Array = []  # les lignes du journal de la partie


## Une cible qu'aucun coup n'atteint.
class Intouchable extends Node3D:
	var touchable := false

	func est_vivant() -> bool:
		return true


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== Tisseombre ===")
	root.add_child(_banc)
	_donnees = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(_traces.append)
	var demandees := OS.get_cmdline_user_args()
	var veut := func(nom: String) -> bool: return demandees.is_empty() or nom in demandees
	if veut.call("ailleurs"):
		for carte: String in ["jeu", "jeanzantest"]:
			await _ailleurs(carte)
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte ne se recharge pas au milieu
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_donnees.relire_donnees()  # comme main.gd en changeant de carte : rien de Jeanzantest ne reste
	await _banc.ouvrir("essai")
	_combat = _banc.combat
	_facons = _banc.scene.get_node("FaconsDeJouer")
	_t = _facons.get_node("Tisseombre")
	_t.explique = true
	_t.talents.tout_su = true  # tous ses sorts, sans point dans son arbre
	for partie: Array in [["style", _style], ["forme", _forme], ["sorts", _sorts], ["nourrir", _nourrir], ["empiler", _empiler], ["minute", _minute], ["cible", _sous_la_cible], ["dernier_mot", _dernier_mot],
			["lancer", _s_abandonner], ["couper", _couper], ["gagner", _gagner], ["figee", _figee],
			["dispersion", _dispersion], ["bouclier", _bouclier], ["maelle", _maelle], ["mourir", _mourir], ["partir", _partir], ["quitter", _quitter]]:
		if veut.call(partie[0]):
			await partie[1].call()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils ------------------------------------------------------------------------

func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _secondes(s: float) -> void:
	await _images(roundi(s * 60.0))


## Le héros neuf, le style pris, un ennemi increvable à 8 m, choisi.
func _nouveau(prendre := true) -> Node3D:
	_facons.rendre()
	await _banc.vider("baton")
	_p = _donnees.personnage
	_p.immortel = false
	_p.repit = false
	_p.restaurer_tout()
	var ennemi: Node3D = _banc.poser(Vector3(0.0, 0.0, 8.0))
	_banc.choisir(ennemi)
	if prendre:
		var refus: String = _facons.prendre("tisseombre")
		if refus != "":
			_verifier(false, "le style se prend : " + refus)
	await _images(3)
	_p.restaurer_tout()
	return ennemi


func _case(id: String) -> int:
	return _combat._barre().find(id)


func _clavier(enfoncee: bool) -> void:
	var touche := InputEventKey.new()
	touche.physical_keycode = (KEY_1 + _case(Tisseombre.FORME)) as Key
	touche.keycode = touche.physical_keycode
	touche.pressed = enfoncee
	Input.parse_input_event(touche)
	Input.flush_buffered_events()


## Un appui bref sur la touche de la forme.
func _appuyer() -> void:
	_clavier(true)
	await _images(3)
	_clavier(false)
	await _images(2)


func _entrer() -> void:
	await _appuyer()
	if _t.etat != Etat.FORME:
		_verifier(false, "il entre dans la forme")


## Dans L'Abandon, la touche relâchée et la coupe prête.
func _abandon(prete := true) -> void:
	await _entrer()
	_clavier(true)
	await _secondes(1.1)
	_clavier(false)
	if _t.etat != Etat.ABANDON:
		_verifier(false, "il s'abandonne")
	if prete:
		await _secondes(2.1)


func _part_de_vie() -> float:
	return float(_p.obtenir_pv()) / _p.obtenir_pv_max()


## La vie qu'enlève [param coup], puis la vie rendue.
func _perte(coup: Callable) -> int:
	_p.definir_pv(_p.obtenir_pv_max())
	coup.call()
	var perdu := _p.obtenir_pv_max() - _p.obtenir_pv()
	_p.definir_pv(_p.obtenir_pv_max())
	return perdu


## Un coup ordinaire et une salve dorée qui touche (runes_boss.gd), le héros en vie.
## Chaque sorte de coup, l'un après l'autre : la vie qu'il enlève.
func _chaque_coup() -> Dictionary:
	var vie := _p.obtenir_pv_max()
	return {
		"un coup": _perte(func() -> void: _combat.recevoir_degats(roundi(vie * 0.4), false, "un coup")),
		"un coup imparable (braise)": _perte(func() -> void: _combat.recevoir_degats(roundi(vie * 0.4), true, "braise")),
		"une salve dorée, une zone": _perte(func() -> void: _combat.recevoir_part_de_vie(0.3, "salve dorée")),
		"une brûlure, un poison": _perte(func() -> void: _combat.stats.blesser(roundi(vie * 0.2))),
		"une mort en un coup": _perte(func() -> void: _combat.tuer(false, "mort en un coup")),
	}


func _pertes() -> Array:
	return [_perte(func() -> void: _combat.recevoir_degats(roundi(_p.obtenir_pv_max() * 0.4), false, "un coup")),
		_perte(func() -> void: _combat.recevoir_part_de_vie(0.3, "salve dorée"))]


# --- Les parties ----------------------------------------------------------------------

func _ailleurs(carte: String) -> void:
	print("\n-- %s : rien ne change --" % carte)
	await _banc.ouvrir(carte)
	_verifier(not Tisseombre.actif() and not _banc.scene.has_node("FaconsDeJouer"), "ni système, ni façon de jouer")
	# Le jeu les connaît partout (une partie d'essai ouverte ici ne les perd pas) ; ce héros, non.
	_verifier((Tisseombre.SORTS + [Tisseombre.DISPERSION]).all(func(id: String) -> bool: return not _donnees.personnage.sorts.a_appris(id)), "aucun de ses sorts")
	_verifier(_banc.combat.facon == null and not _donnees.personnage.sorts.est_pretee(), "aucune barre prêtée")


func _style() -> void:
	print("\n-- Prendre le style et revenir --")
	await _nouveau(false)
	_p.gagner_niveaux(10)  # deux points : les poignards, puis Économe
	for id: String in ["lancer_poignards"]:
		_donnees.talents.mettre(id)
	_p.sorts.deplacer_dans_barre(0, _p.sorts.obtenir_barre()[2])
	var avant: Dictionary = _donnees.vers_dictionnaire().duplicate(true)
	var barre := _p.sorts.obtenir_barre()
	var entiere: Mesh = _banc.joueur.find_child("Heros_Cape", true, false).mesh
	Commandes.executer("/facon tisseombre")
	await _images(2)
	var cape: MeshInstance3D = _banc.joueur.find_child("Heros_Cape", true, false)
	_verifier(cape != null and cape.mesh != entiere and cape.get_surface_override_material(0) is ShaderMaterial, "sa cape est en lambeaux")
	_verifier(_p.sorts.obtenir_barre() == Tisseombre.reglages()["barre"], "sa barre : %s" % [_p.sorts.obtenir_barre()])
	_verifier(_donnees.vers_dictionnaire()["personnage"]["sorts"] == avant["personnage"]["sorts"], "la partie garde la vraie barre")
	_verifier(_banc.scene.get_node("Hud").emplacements_sorts.size() >= 6, "six cases à l'écran")
	var textes := Tisseombre.SORTS.slice(0, 3).map(func(id: String) -> String: return _banc.scene.get_node("Hud").fournisseur_donnees._detail_du_sort(id))
	_verifier(textes.all(func(t: String) -> bool: return "% de ton attaque, soit" in t and t.length() > 60), "l'info-bulle dit l'effet, le % et le nombre : " + str(textes[0]).replace("\n", " / "))
	_donnees.talents.mettre("econome")
	Commandes.executer("/facon normal")
	_verifier(_p.sorts.obtenir_barre() == barre and _donnees.talents.rang("econome") == 1, "la barre d'avant revient, un point mis entre-temps reste")
	await _images(2)
	_verifier(_combat.facon == null and _t.get_children() == [_t.talents], "plus rien du style (son arbre seul reste, il dort)")
	_verifier(cape.mesh == entiere and cape.get_surface_override_material(0) == null, "sa cape d'avant revient")
	_verifier(Tisseombre.SORTS.all(func(id: String) -> bool: return _donnees.capacite(id).get("facon") == "tisseombre"), "ses sorts disent à quelle façon ils sont")
	var connus := Regle.attaques().map(func(a: Dictionary) -> String: return a["id"])
	_verifier(not Tisseombre.TRAIT in connus, "la vie des boss ne compte pas ses sorts")


func _forme() -> void:
	print("\n-- La forme du Vide --")
	await _nouveau()
	_p.definir_mana(roundi(_p.obtenir_mana_max() * 0.4))
	await _appuyer()
	_verifier(_t.etat == Etat.HORS, "refusée avec 40 % de mana")
	_p.restaurer_tout()
	await _entrer()
	var a: float = _t.reste
	await _secondes(3.0)
	var b: float = _t.reste
	await _secondes(3.0)
	var c: float = _t.reste
	_verifier(a > b and b > c and b - c > (a - b) * 1.15, "elle se vide de plus en plus vite : %.3f puis %.3f en 3 s" % [a - b, b - c])
	_verifier(absf(float(_p.obtenir_mana()) / _p.obtenir_mana_max() - _t.reste) < 0.02, "la mana, c'est la barre")
	_verifier(_t.puissance() > 1.2 and _t.allure() > 1.1, "il frappe plus fort (×%.2f) et plus vite (×%.2f)" % [_t.puissance(), _t.allure()])
	var presse: Dictionary = _t.presser(_donnees.capacite(Tisseombre.TRAIT))
	_verifier(float(presse["incantation_s"]) < 1.0 / 1.1 and float(presse["delai_recharge"]) < 1.5 / 1.1,
		"dans la forme, le trait se prépare (%.2f s) et revient (%.2f s) plus vite" % [presse["incantation_s"], presse["delai_recharge"]])
	_combat.lancer(Tisseombre.TRAIT)
	await _images(5)
	_verifier(_combat.incante(), "le trait se prépare")
	while _combat.incante():
		await physics_frame
	_t.reste = 0.3
	await _secondes(0.6)
	_verifier(_t.reste > 0.32, "un trait qui touche la remplit (%.3f)" % _t.reste)
	var hud: Node = _banc.scene.get_node("Hud")
	_verifier(hud.etiquette_mana.text.begins_with("Vide"), "l'écran montre « %s »" % hud.etiquette_mana.text)
	_t.reste = 0.002
	await _images(8)
	_verifier(_t.etat == Etat.EPUISE and _p.est_vivant(), "à zéro : épuisé, vivant")
	_verifier(not _combat.lancer(Tisseombre.TRAIT) and not _combat.lancer(Tisseombre.MALEDICTION), "aucun sort de la branche")
	_verifier(_combat.lancer("dash"), "l'esquive marche toujours")
	await _secondes(4.1)
	_verifier(_t.etat == Etat.HORS, "l'épuisement passe")
	var mana := _p.obtenir_mana()
	_combat.lancer(Tisseombre.TRAIT)
	await _secondes(2.3)
	_verifier(_p.obtenir_mana() - mana > _p.obtenir_mana_max() * 0.06, "hors de la forme, le trait rend de la mana")


func _sorts() -> void:
	print("\n-- La malédiction --")
	var ennemi := await _nouveau()
	var voisin: Node3D = _banc.poser(Vector3(3.0, 0.0, 10.0))
	var loin: Node3D = _banc.poser(Vector3(0.0, 0.0, 40.0))
	var pv: int = ennemi.personnage.obtenir_pv()
	_verifier(_combat.lancer(Tisseombre.MALEDICTION), "elle part")
	await _secondes(3.4)
	var perdu: int = pv - ennemi.personnage.obtenir_pv()
	_verifier(perdu >= 3 * _t.force(Tisseombre.MALEDICTION), "elle ronge : %d en 3 s" % perdu)
	ennemi.personnage.definir_pv(1)
	await _secondes(1.3)
	_verifier(not ennemi.est_vivant() and _t.est_maudit(voisin) and not _t.est_maudit(loin), "l'ennemi mort, elle passe au voisin, pas à celui qui est loin")
	await _secondes(6.5)
	_verifier(not _t.est_maudit(voisin), "elle finit au bout de 6 s")
	_banc.choisir(voisin)
	# Les nombres du sort, sans la hâte de ce héros-ci, qui presse la préparation.
	var fiche := Catalogue.obtenir_capacite(Tisseombre.TRAIT)
	var mot := Catalogue.obtenir_capacite(Tisseombre.DERNIER_MOT)
	_verifier(float(fiche["incantation_s"]) == 1.0 and float(fiche["delai_recharge"]) == 1.5
		and float(mot["incantation_s"]) == 2.0 and float(mot["delai_recharge"]) == 10.0,
		"le trait se prépare %s s et revient en %s s (1 et 1,5 voulus) ; Dernier mot, %s s et %s s (2 et 10) : le même rythme qu'avant" % [
			fiche["incantation_s"], fiche["delai_recharge"], mot["incantation_s"], mot["delai_recharge"]])
	Input.action_press("avancer")
	await _images(5)
	_verifier(not _combat.lancer(Tisseombre.TRAIT) and not _combat.incante(), "en courant, le trait ne part pas")
	Input.action_release("avancer")
	await _images(10)
	_verifier(_combat.lancer(Tisseombre.TRAIT) and _combat.incante(), "arrêté, il se prépare")
	Input.action_press("avancer")
	await _images(5)
	Input.action_release("avancer")
	_verifier(not _combat.incante() and _combat.recharge_restante(Tisseombre.TRAIT) == 0.0,
		"bouger l'interrompt, comme la boule de feu : rien n'est payé")
	# Un essai arrêté : le dragon sort de l'arbre, encore vivant, et n'est libéré qu'à la fin
	# de l'image. Rien ne doit lire sa place, ni la passer à un voisin.
	ennemi = await _nouveau()
	voisin = _banc.poser(Vector3(3.0, 0.0, 10.0))
	_combat.lancer(Tisseombre.MALEDICTION)
	await _secondes(1.0)
	var maudit_avant: bool = _t.est_maudit(ennemi)
	ennemi.get_parent().remove_child(ennemi)
	await _images(3)
	_verifier(maudit_avant and not _t.est_maudit(ennemi) and not _t.est_maudit(voisin), "la cible retirée vivante de la carte : la malédiction s'arrête, sans erreur")
	ennemi.free()
	_banc.ennemis.erase(ennemi)


## La vie rendue par la malédiction, lue au journal depuis la ligne [param depuis] :
## [ce qu'elle a rendu, combien de lignes].
func _rendu_au_journal(depuis: int) -> Array:
	var rendu := 0
	var lignes := 0
	for l: String in _traces.slice(depuis):
		if l.begins_with("[tisseombre] la malédiction le nourrit : +"):
			rendu += int(l.get_slice("+", 1).get_slice(" ", 0))
			lignes += 1
	return [rendu, lignes]


## Maudits, rongés pendant [param s] secondes puis libérés : [ôté en tout, rendu, lignes au journal].
func _ronger(ennemis: Array, s: float) -> Array:
	var depuis := _traces.size()
	var avant: int = _p.obtenir_pv()
	var pv: Array = ennemis.map(func(e: Node3D) -> int: return e.personnage.obtenir_pv())
	for e: Node3D in ennemis:
		_t._maudire(e)
	await _secondes(s)
	_t._maudits.clear()
	var ote := 0
	for i in ennemis.size():
		ote += pv[i] - ennemis[i].personnage.obtenir_pv()
	var rendu: int = _p.obtenir_pv() - avant
	await _secondes(1.2)  # le dernier regroupement s'écrit
	return [ote, rendu] + _rendu_au_journal(depuis)


func _nourrir() -> void:
	print("\n-- La malédiction le nourrit --")
	var ennemi := await _nouveau()
	_p.definir_pv(1)
	var r: Array = await _ronger([ennemi], 3.05)
	var chiffres: Node = _banc.scene.get_node_or_null("ChiffresDegats")
	var vert: bool = chiffres != null and chiffres._actifs.any(func(c) -> bool: return c.genre == "soin" and c.texte.begins_with("+"))
	_verifier(r[0] > 0 and r[1] >= r[0] and r[2] == r[0] and r[3] >= 1 and r[3] <= 3,
		"un ennemi : %d ôtés en 3 s, %d rendus (%.1f de vie par seconde), %d au journal en %d lignes" % [r[0], r[1], r[1] / 3.0, r[2], r[3]])
	_verifier(vert, "un chiffre vert « + » au-dessus du héros")
	var huit: Array = [ennemi]
	for i in 7:
		huit.append(_banc.poser(Vector3(-6.0 + 2.0 * i, 0.0, 12.0)))
	_p.definir_pv(1)
	r = await _ronger(huit, 2.05)
	_verifier(r[2] == mini(r[0], _p.obtenir_pv_max() - 1) and r[1] >= r[2] and r[3] >= 1 and r[3] <= 2,
		"huit ennemis : %d ôtés en 2 s, %d rendus (%.1f de vie par seconde, vie max %d), %d lignes" % [r[0], r[2], r[0] / 2.0,
		_p.obtenir_pv_max(), r[3]])
	_verifier(_traces.any(func(l: String) -> bool: return l.begins_with("[tisseombre] la malédiction le nourrit") and "8 ennemis" in l),
		"chacun des huit compte")
	_p.definir_pv(_p.obtenir_pv_max() - 1)
	r = await _ronger([ennemi], 1.05)
	_verifier(_p.obtenir_pv() == _p.obtenir_pv_max() and r[2] == 1, "jamais au-dessus de sa vie max (%d/%d)" % [_p.obtenir_pv(), _p.obtenir_pv_max()])
	ennemi = await _nouveau()
	ennemi.personnage.definir_pv(5)
	_p.definir_pv(1)
	r = await _ronger([ennemi], 1.05)
	_verifier(not ennemi.est_vivant() and r[0] == 5 and r[2] == 5, "un ennemi à 5 de vie : 5 rendus, pas la morsure entière (%d)" % r[2])
	ennemi = await _nouveau()
	ennemi.personnage.invulnerable = true
	_p.definir_pv(1)
	r = await _ronger([ennemi], 2.05)
	_verifier(r[0] == 0 and r[2] == 0 and r[3] == 0, "un ennemi intouchable : rien de rendu (%d, %d de vie gagnés)" % [r[2], r[1]])


func _relancer() -> void:
	_combat._recharges.clear()
	_combat.lancer(Tisseombre.MALEDICTION)
	await _secondes(0.5)


## Une morsure de l'ennemi [param e] : sa force, critique ôté, à la morsure suivante.
func _morsure_de(e: Node3D) -> int:
	var vue := [0]
	var voir := func(c: Node3D, sort: String, voulu: int, _pris: int, _ev: String, critique: bool) -> void:
		if c == e and sort == Tisseombre.MALEDICTION and vue[0] == 0:
			vue[0] = roundi(voulu / float(Caracteristiques.reglage("critique_multiplie"))) if critique else voulu
	_donnees.coup_donne.connect(voir)
	for i in 200:
		await physics_frame
		if vue[0] > 0:
			break
	_donnees.coup_donne.disconnect(voir)
	return vue[0]


func _minute() -> void:
	print("\n-- La forme d'une minute, par son bouton --")
	await _nouveau()
	_facons.rendre()
	await _images(3)
	var regle: Dictionary = Tisseombre.reglages()["forme_d_une_minute"]
	var lignes := _traces.size()
	var dit: String = _t._commande_minute(PackedStringArray())
	await _images(3)
	var boss: Array = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.get_meta("origine", "") == "forme d'une minute")
	_verifier(_t.minute and _combat.facon == _t and Tisseombre.MALEDICTION in _p.sorts.obtenir_barre() and Tisseombre.FORME in _p.sorts.obtenir_barre(),
		"le bouton : le style, ses sorts (%s) — « %s »" % [_p.sorts.obtenir_barre(), dit])
	_verifier(boss.size() == 1 and boss[0].personnage.obtenir_pv() == int(regle["boss_vie"]) and boss[0].portee_attaque == 0.0,
		"un boss debout devant, %d points de vie, qui ne frappe pas" % int(regle["boss_vie"]))
	_verifier(_traces.slice(lignes).any(func(l: String) -> bool: return l.begins_with("[tisseombre] forme d'une minute : prête")), "le journal le dit (la ligne « À tester » se coche)")
	_t._temps = 0.0
	_verifier(absf(_t.fonte() - float(regle["vide_par_s"])) < 0.0001, "elle fond comme la forme d'une minute (%.4f par s)" % _t.fonte())
	_facons.rendre()
	await _images(3)
	_verifier(not _t.minute and absf(_t.fonte() - float(Tisseombre.reglages()["forme"]["vide_par_s"])) < 0.0001,
		"le style rendu (« Revenir »), la forme d'avant revient")
	_verifier(not get_nodes_in_group("ennemis").any(func(e: Node) -> bool: return e.get_meta("origine", "") == "forme d'une minute"),
		"et son boss s'en va avec")


func _empiler() -> void:
	print("\n-- La malédiction s'empile --")
	var ennemi := await _nouveau()
	await _relancer()
	await _relancer()
	_verifier(not _t.minute and _t.charges_de_malediction(ennemi) == 1, "la forme d'avant : relancée, elle ne s'empile pas")
	# La forme d'une minute (son bouton) : elle change la puissance, l'empilement va avec.
	ennemi = await _nouveau()
	_t.minute = true
	var lignes := _traces.size()
	var charges: Array = []
	var restes: Array = []
	for i in 4:
		await _relancer()
		charges.append(_t.charges_de_malediction(ennemi))
		restes.append(snappedf(_t.reste_de_malediction(ennemi), 0.1))
	_verifier(charges == [1, 2, 3, 3], "relancée, une charge de plus, trois au plus (%s)" % [charges])
	_verifier(restes[1] > 8.0 and restes[1] <= 9.0 and restes[2] > 11.0 and restes[3] > 11.0, "son temps repart : 6, 9 puis 12 s (%s)" % [restes])
	_verifier(_traces.slice(lignes).any(func(l: String) -> bool: return l.begins_with("[tisseombre] malédiction relancée sur") and "3 charges" in l), "le journal le dit")
	var base: int = _t.force(Tisseombre.MALEDICTION)
	var trois: int = await _morsure_de(ennemi)
	_verifier(absi(trois - base * 2) <= 2, "trois charges : chaque morsure 2 fois la valeur de base (%d, base %d)" % [trois, base])
	ennemi = await _nouveau()
	_t.minute = true
	await _relancer()
	await _relancer()
	var deux: int = await _morsure_de(ennemi)
	_verifier(absi(deux - roundi(base * 1.5)) <= 2, "deux charges : 1,5 fois (%d)" % deux)
	var case: Node = _banc.joueur.get_node("Ciblage/CadreCible").effets.get_node_or_null("Malediction/Charges")
	_verifier(case != null and case.text == "×2", "sous la cible, à côté du temps : « %s »" % [case.text if case != null else "rien"])
	# La forme du Vide : 5 % plus vite et plus fort par seconde, sans plafond, ni puissance ni allure en plus.
	ennemi = await _nouveau()
	_t.minute = true
	await _entrer()
	_t._temps = 20.0
	_t.reste = 1.0
	_t._maudire(ennemi)
	var avant: int = ennemi.personnage.obtenir_pv()
	var en_forme: int = await _morsure_de(ennemi)
	var fois: float = 1.0 + float(Tisseombre.reglages()["malediction"]["en_forme_par_s"]) * _t._temps
	_verifier(absi(en_forme - roundi(base * fois)) <= base * 0.1, "20 s de forme : morsures ×%.2f (%d, base %d), pas la puissance de la forme en plus" % [fois, en_forme, base])
	var pv: int = ennemi.personnage.obtenir_pv()
	await _secondes(2.0)
	var morsures: float = float(pv - ennemi.personnage.obtenir_pv()) / maxi(en_forme, 1)
	_verifier(morsures >= 3.0, "et plus vite : %.1f morsures en 2 s (2 hors de la forme)" % morsures)
	_facons.rendre()
	await _images(3)
	ennemi = await _nouveau()
	_t.minute = true
	await _relancer()
	var apres: int = await _morsure_de(ennemi)
	_verifier(avant > 0 and absi(apres - base) <= 2, "la forme finie, tout retombe (%d)" % apres)


func _sous_la_cible() -> void:
	print("\n-- Sa malédiction, sous la barre de la cible --")
	var ennemi := await _nouveau()
	var autre: Node3D = _banc.poser(Vector3(3.0, 0.0, 10.0))
	var effets: HBoxContainer = _banc.joueur.get_node("Ciblage/CadreCible").effets
	var case := func() -> Control: return effets.get_node_or_null("Malediction")
	_verifier(case.call() == null, "rien tant qu'elle n'est pas maudite")
	_combat.lancer(Tisseombre.MALEDICTION)
	await _secondes(1.0)
	var voile: Node = case.call().get_node("Voile") if case.call() != null else null
	var reste: float = _t.reste_de_malediction(ennemi)
	_verifier(voile != null and voile.visible and reste > 4.5 and voile.etiquette.text == "%ds" % ceili(reste),
		"une case sous sa barre, le temps qui reste : « %s » pour %.1f s" % [voile.etiquette.text if voile != null else "rien", reste])
	_banc.choisir(autre)
	await _images(2)
	_verifier(case.call() == null, "une autre cible, pas maudite : plus rien")
	_banc.choisir(ennemi)
	await _images(2)
	_verifier(case.call() != null, "de retour sur la maudite : la case revient")
	await _secondes(5.5)
	_verifier(case.call() == null, "la malédiction finie, la case part")
	_combat.lancer(Tisseombre.MALEDICTION)
	await _secondes(0.5)
	_facons.rendre()
	await _images(2)
	_verifier(effets.get_child_count() == 0, "le style rendu, la rangée est vide")


func _dernier_mot() -> void:
	print("\n-- Dernier mot --")
	var ennemi := await _nouveau()
	var vie := _p.obtenir_pv()
	_combat.lancer(Tisseombre.DERNIER_MOT)
	await _secondes(2.6)
	_verifier(vie - _p.obtenir_pv() == _t.prix_du_dernier_mot(), "il survit, intact : 20 %% de la vie perdus (%d sur %d)" % [vie - _p.obtenir_pv(), _p.obtenir_pv_max()])
	ennemi = await _nouveau()
	ennemi.personnage.definir_pv(ennemi.personnage.obtenir_pv_max() / 2 + _t.force(Tisseombre.DERNIER_MOT))
	vie = _p.obtenir_pv()
	var lignes := _traces.size()
	_combat.lancer(Tisseombre.DERNIER_MOT)
	await _secondes(2.6)
	var part: float = float(ennemi.personnage.obtenir_pv()) / ennemi.personnage.obtenir_pv_max()
	_verifier(ennemi.est_vivant() and vie - _p.obtenir_pv() == _t.prix_du_dernier_mot(part) and vie - _p.obtenir_pv() < _t.prix_du_dernier_mot() * 0.6,
		"il survit à %d %% : %d perdus, moins de la moitié du prix entier (%d)" % [roundi(part * 100.0), vie - _p.obtenir_pv(), _t.prix_du_dernier_mot()])
	_verifier(_traces.slice(lignes).any(func(l: String) -> bool: return l.begins_with("[tisseombre] dernier mot : il survit à ") and "payés" in l),
		"le journal dit sa part de vie et le prix payé")
	ennemi = await _nouveau()
	ennemi.personnage.definir_pv(1)
	vie = _p.obtenir_pv()
	_combat.lancer(Tisseombre.DERNIER_MOT)
	await _secondes(2.6)
	_verifier(not ennemi.est_vivant() and _p.obtenir_pv() == vie, "il meurt : rien à payer")
	await _nouveau()
	_p.immortel = true
	_p.definir_pv(5)
	await _images(2)
	_verifier(_t.get_node("Ecran")._mortel, "l'écran dit qu'il tuerait")
	_combat.lancer(Tisseombre.DERNIER_MOT)
	await _secondes(2.6)
	_verifier(_p.obtenir_pv() == 1, "/immortel protège")
	await _nouveau()
	_p.definir_pv(5)
	_combat.lancer(Tisseombre.DERNIER_MOT)
	await _secondes(2.6)
	_verifier(not _p.est_vivant() and _combat.derniere_attaque == "Dernier mot", "sinon, il tue celui qui le lance")
	await _revivre()


func _s_abandonner() -> void:
	print("\n-- Lancer L'Abandon --")
	await _nouveau()
	_t.explique = false
	await _entrer()
	_clavier(true)
	await _secondes(0.5)
	_clavier(false)
	await _images(3)
	_verifier(_t.etat == Etat.FORME, "une demi-seconde d'appui ne suffit pas")
	_clavier(true)
	await _secondes(1.2)
	_verifier(_t.etat == Etat.FORME and _t.get_node("Ecran").has_node("Explication"), "la première fois, il s'explique et ne part pas")
	_clavier(false)
	await _images(3)
	_clavier(true)
	await _secondes(1.2)
	_verifier(_t.etat == Etat.ABANDON, "la fois suivante, il part")
	_clavier(false)
	await _images(3)
	await _appuyer()
	_verifier(_t.etat == Etat.ABANDON and _p.obtenir_pv() == _p.obtenir_pv_max(), "un appui par réflexe ne coupe pas")
	_t.reste = 0.9
	_t._temps = 60.0
	_verifier(_t.puissance() > 2.2, "la puissance n'a plus de plafond (×%.2f)" % _t.puissance())
	await _nouveau()
	_banc.ciblage.choisir(null)
	await _entrer()
	_clavier(true)
	await _secondes(1.2)
	_clavier(false)
	_verifier(_t.etat == Etat.FORME, "sans cible à marquer, il ne part pas")


func _couper() -> void:
	print("\n-- Couper le fil --")
	for part: float in [0.4, 0.1, 0.01]:
		await _nouveau()
		await _abandon()
		_t.reste = part
		_clavier(true)
		await _images(1)
		_clavier(false)
		_verifier(_p.est_vivant() and _t.etat == Etat.EPUISE and _part_de_vie() <= part + 0.001 and _part_de_vie() > part * 0.5,
			"coupé à %d %% : %.1f %% de vie" % [roundi(part * 100.0), _part_de_vie() * 100.0])
	await _nouveau()
	await _abandon()
	_p.definir_pv(roundi(_p.obtenir_pv_max() * 0.1))
	var vie := _p.obtenir_pv()
	_t.reste = 0.6
	await _appuyer()
	_verifier(_p.obtenir_pv() == vie, "couper ne soigne jamais")
	await _nouveau()
	await _abandon()
	_t.reste = 0.5
	Etourdissement.appliquer(_banc.joueur, 3.0)
	await _images(2)
	await _appuyer()
	_verifier(_t.etat == Etat.EPUISE and _p.est_vivant(), "même étourdi")
	Etourdissement.lever(_banc.joueur)


func _gagner() -> void:
	print("\n-- La cible marquée meurt --")
	for cas: Array in [[3.0, 0.3, 0.3], [3.0, 1.0, 0.5], [20.0, 0.3, 0.5], [20.0, 1.0, 0.5]]:
		var ennemi := await _nouveau()
		await _abandon()
		_t.reste = 0.8
		_t._abandon_s = cas[0]
		_p.definir_pv(roundi(_p.obtenir_pv_max() * cas[1]))
		var vie := _p.obtenir_pv()
		ennemi.subir_degats(ennemi.personnage.obtenir_pv())
		await _images(3)
		# En points : tuer peut donner un niveau, et la vie maximale monte avec lui.
		var voulue := vie if cas[2] == cas[1] else roundi(_p.obtenir_pv_max() * cas[2])
		_verifier(_t.etat == Etat.EPUISE and absi(_p.obtenir_pv() - voulue) <= 1,
			"après %d s, avec %d de vie : %d sur %d (voulu %d)" % [cas[0], vie, _p.obtenir_pv(), _p.obtenir_pv_max(), voulue])
	var retire := await _nouveau()
	await _abandon()
	_t.reste = 0.05
	retire.free()
	_banc.ennemis.clear()
	await _images(3)
	_verifier(_t.etat == Etat.EPUISE and _p.est_vivant(), "la cible retirée ne tue pas")


func _figee() -> void:
	print("\n-- La barre figée --")
	await _nouveau()
	await _abandon()
	var cible := Intouchable.new()
	_banc.scene.add_child(cible)
	_t._marquee = cible
	_t.reste = 0.5
	await _images(2)
	var reste: float = _t.reste
	var force: float = _t.puissance()
	await _secondes(5.0)
	_verifier(_t.reste == reste and _t.puissance() == force and _t.figee, "cible intouchable : ni la barre ni la puissance ne bougent")
	await _secondes(15.5)
	_verifier(_t.etat == Etat.EPUISE and _p.est_vivant(), "au bout de 20 s, le fil se coupe seul")
	cible.free()

	await _nouveau()
	await _abandon()
	_t.reste = 0.5
	_combat.longue_vue_en_main = true
	await _secondes(1.0)
	_verifier(_t.reste < 0.48 and not _t.figee, "la longue-vue en main n'abrite pas : la barre se vide (%.3f)" % _t.reste)
	await _appuyer()
	_combat.longue_vue_en_main = false
	_verifier(_t.etat == Etat.EPUISE and _p.est_vivant(), "et la touche coupe toujours")

	var maudit := await _nouveau()
	await _abandon()
	_t._maudire(maudit)
	var loin := Intouchable.new()
	_banc.scene.add_child(loin)
	_t._marquee = loin
	_t.reste = 0.5
	await _images(2)
	reste = _t.reste
	await _secondes(2.0)
	_verifier(_t.reste == reste, "figée, une malédiction ne la remplit pas non plus")
	loin.free()

	await _nouveau()
	await _abandon()
	_t.reste = 0.5
	await _images(1)
	reste = _t.reste
	paused = true
	for i in 90:
		await process_frame
	paused = false
	_verifier(absf(_t.reste - reste) < 0.01, "une pause ne vide rien")

	# Une image d'une seconde : Godot donne sa vraie durée à _process.
	_t.reste = 0.0
	_t.set_process(false)
	_t._process(1.0)
	_verifier(_t.etat == Etat.ABANDON and _p.est_vivant() and _t.reste > 0.0, "un arrêt d'image d'une seconde ne tue pas, barre à zéro")
	reste = _t.reste
	await _images(20)
	_verifier(_t.reste == reste, "et laisse une demi-seconde pour couper")
	_t.set_process(true)
	await _appuyer()
	_verifier(_p.est_vivant() and _t.etat == Etat.EPUISE, "il coupe juste après, vivant")


func _dispersion() -> void:
	print("\n-- Dispersion, sa parade --")
	await _nouveau()
	var regle: Dictionary = Tisseombre.reglages()["dispersion"]
	var duree := float(regle["duree_s"])
	var parade: Dictionary = Catalogue.obtenir_capacite("parade")
	var recharge := duree + float(parade["delai_recharge"])
	_verifier(duree == float(parade["duree_blocage"]) and recharge == 38.0, "2 s comme la garde de la parade, et sa recharge comptée depuis la fin : %.0f s" % recharge)
	_verifier(_case(Tisseombre.DISPERSION) >= 0, "Dispersion dans sa barre : %s" % [_combat._barre()])
	var sans := _pertes()
	await _entrer()
	await _secondes(1.0)
	_verifier(_combat.lancer(Tisseombre.DISPERSION) and _t.disperse() and _combat.pare(), "elle part dans la forme, et protège dès l'appui")
	var debut := Engine.get_physics_frames()
	await _images(2)
	var reste: float = _t.reste
	var force: float = _t.puissance()
	_verifier(float(regle["reduction"]) == 1.0 and sans[0] > 10 and sans[1] > 10, "sans elle, les coups portent (%d, %d)" % sans)
	var lignes := _traces.size()
	var coups := _chaque_coup()
	for coup: String in coups:
		_verifier(coups[coup] == 0 and _p.est_vivant(), "%s : %d de vie perdue" % [coup, coups[coup]])
	var absorbes := _traces.slice(lignes).filter(func(l: String) -> bool: return l.begins_with("[tisseombre] dispersion : coup absorbé"))
	_verifier(absorbes.size() >= coups.size(), "le journal dit chaque coup absorbé, et par quoi : %s" % [absorbes.slice(0, 2)])
	Etourdissement.appliquer(_banc.joueur, 2.0)
	_verifier(not Etourdissement.est_etourdi(_banc.joueur), "rien ne l'étourdit")
	_verifier(not Bousculade.bousculer(_banc.joueur, Vector3.FORWARD, 5.0), "rien ne le repousse")
	var signes: Node = _t.get_node("Signes")
	_verifier(signes._brume.all(func(b: CPUParticles3D) -> bool: return b.emitting), "une brume noire et violette l'entoure")
	await _secondes(0.35)  # le geste de Dispersion fini : seule elle les refuse
	_verifier(not _combat.en_action() and not _combat.lancer(Tisseombre.TRAIT) and not _combat.lancer(Tisseombre.MALEDICTION)
		and not _combat.lancer("dash") and not _combat.lancer(Tisseombre.DISPERSION), "ni sort ni esquive")
	var auto: Node = _combat.get_node_or_null("CoupAutomatique")
	_verifier(auto == null or auto._empeche(), "ni coup automatique")
	var depart := _banc.joueur.global_position
	Input.action_press("avancer")
	await _secondes(0.6)
	Input.action_release("avancer")
	_verifier(_banc.joueur.global_position.distance_to(depart) > 1.0, "il marche (%.1f m)" % _banc.joueur.global_position.distance_to(depart))
	while Engine.get_physics_frames() < debut + roundi((duree - 0.2) * 60.0):
		await physics_frame
	_verifier(_t.disperse() and _t.reste == reste and _t.puissance() == force and _t.figee,
		"%.1f s plus tard, encore là : la barre (%.3f) et la puissance (×%.2f) n'ont pas bougé" % [duree - 0.2, _t.reste, _t.puissance()])
	await _secondes(0.3)
	# Depuis la fin, un dixième de seconde : la barre a juste recommencé à se vider.
	_verifier(not _t.disperse() and not _combat.pare() and _t.reste < reste and _t.reste > reste - _t.fonte() * 0.5,
		"finie au bout de %.0f s : la barre reprend où elle était (%.3f puis %.3f)" % [duree, reste, _t.reste])
	await _secondes(1.0)
	_verifier(_t.reste < reste - 0.02 and _t.puissance() > force, "puis elle se vide, et la puissance remonte")
	_verifier(_pertes() == sans and not signes._brume.any(func(b: CPUParticles3D) -> bool: return b.emitting),
		"les coups reprennent leur prix, la brume se lève")
	Etourdissement.appliquer(_banc.joueur, 0.5)
	_verifier(Etourdissement.est_etourdi(_banc.joueur), "et l'on peut de nouveau l'étourdir")
	await _secondes(0.6)
	_verifier(_combat.lancer(Tisseombre.TRAIT), "les sorts reviennent")
	var passe := (Engine.get_physics_frames() - debut) / 60.0
	var attente: float = _combat.recharge_restante(Tisseombre.DISPERSION)
	_verifier(not _combat.lancer(Tisseombre.DISPERSION) and absf(attente - (recharge - passe)) < 0.5,
		"%d s de recharge depuis l'appui : encore %.0f s" % [roundi(recharge), attente])
	_verifier(absf(_combat.recharge_restante("parade") - attente) < 0.1, "la parade attend autant : une recharge pour les deux (%.0f s)" % _combat.recharge_restante("parade"))
	# Hors de la forme aussi, et la mort l'arrête.
	await _nouveau()
	_verifier(_combat.lancer(Tisseombre.DISPERSION) and _t.disperse() and _t.etat == Etat.HORS, "hors de la forme aussi")
	await _images(2)
	_combat.tuer(true, "le vide")
	await _images(3)
	_verifier(not _p.est_vivant() and not _t.disperse(), "seul le vide le tue encore, et la mort l'arrête")
	await _revivre()


func _bouclier() -> void:
	print("\n-- Le bouclier, la parade et Dispersion --")
	var salve := SalveDoree.new()
	await _nouveau(false)
	await _banc.vider("epee")  # au bâton, à deux mains, ce serait une parade : une part passe
	_verifier(_combat.lancer("blocage") and _combat.bouclier_leve() and _combat.pare(), "sans le style, le bouclier se lève et pare")
	_verifier(_perte(func() -> void: _combat.recevoir_degats(roundi(_p.obtenir_pv_max() * 0.4), false, "un coup")) == 0
		and _perte(func() -> void: _combat.recevoir_part_de_vie(0.3, "salve dorée")) == 0, "et arrête tout, comme avant")
	_verifier(not salve._sans_bouclier(_combat), "la salve dorée compte sur son bouclier")
	_facons.prendre("tisseombre")
	await _images(2)
	_verifier(not _combat.bouclier_leve(), "le style pris, le bouclier levé se baisse")
	_combat._recharges.clear()
	_verifier(not _combat.lancer("blocage") and not _combat.bouclier_leve(), "pris par /facon, le Tisseombre ne le lève pas, même appelé par son nom")
	_verifier(not _combat.bloque_le_coup() and _perte(func() -> void: _combat.recevoir_degats(50, false, "un coup")) > 0, "rien ne l'arrête")
	_verifier(salve._sans_bouclier(_combat), "la salve dorée ne compte que sur son dash")
	_facons.rendre()
	await _images(2)
	_combat._recharges.clear()
	_verifier(_combat.lancer("blocage") and _combat.bouclier_leve(), "le style rendu, le bouclier revient")
	_verifier(not salve._sans_bouclier(_combat), "et la salve compte de nouveau sur lui")
	_combat.interrompre()
	salve.free()
	# Éveillé par un point de sa branche : sa parade et Dispersion, dans la même partie, une
	# seule recharge pour les deux.
	await _nouveau(false)
	var arbre = _donnees.talents
	_t.talents.tout_su = false
	_banc.joueur.get_node("Regeneration").avancer_temps(6.0)
	arbre.vider()
	_p.gagner_niveaux(12)
	arbre.mettre("tisseombre_dispersion_retour")
	await _images(3)
	var parade: Dictionary = Catalogue.obtenir_capacite("parade")
	var ensemble := float(parade["duree_blocage"]) + float(parade["delai_recharge"])
	_combat._recharges.clear()
	_verifier(_combat.facon == _t and _combat.lancer("parade") and _combat.bouclier_leve(), "éveillé par son arbre, il pare toujours (%s)" % [_p.sorts.obtenir_barre()])
	var attente: float = _combat.recharge_restante(Tisseombre.DISPERSION)
	_verifier(absf(attente - ensemble) < 0.2 and not _combat.lancer(Tisseombre.DISPERSION), "Dispersion attend avec la parade, %.0f s : on ne les enchaîne pas" % attente)
	_combat.interrompre()
	await _images(2)
	_combat._recharges.clear()
	_verifier(_combat.lancer(Tisseombre.DISPERSION) and _t.disperse() and absf(_combat.recharge_restante("parade") - ensemble) < 0.2,
		"Dispersion partie, la parade attend autant (%.0f s)" % _combat.recharge_restante("parade"))
	await _secondes(2.2)
	arbre.vider()
	_t.talents.tout_su = true
	await _images(3)


func _maelle() -> void:
	print("\n-- Maëlle le voit faire --")
	var memoire = _donnees.histoire
	var gardee: Dictionary = memoire.vers_dictionnaire()
	memoire.charger_dictionnaire({})
	var traces: Array = []
	var noter := func(l: String) -> void: traces.append(l)
	root.get_node("Debug").ligne_notee.connect(noter)
	var maelle: Node3D = null
	for pnj: Node in _banc.scene.get_tree().get_nodes_in_group("pnj_amicaux"):
		if pnj.id_pnj == "pnj_villageoise":
			maelle = pnj
	_verifier(maelle != null and maelle.donnees["reactions"].has("tisseombre"), "Maëlle est là, sa phrase est dans ses données")
	if maelle == null:
		return
	var reaction: Dictionary = maelle.donnees["reactions"]["tisseombre"]
	var a_plat := func() -> float: return ((maelle.global_position - _banc.joueur.global_position) * Vector3(1, 0, 1)).length()
	for cas: Array in [[float(reaction["rayon_m"]) + 3.0, false, false, "trop loin : rien"],
			[3.0, false, true, "à 3 m, un sort : elle recule d'un pas et le dit"],
			[3.0, false, false, "une fois seulement pour ce héros"],
			[3.0, true, true, "un autre héros, une autre mémoire : elle le dit à son tour"]]:
		await _nouveau()
		if cas[1]:
			memoire.charger_dictionnaire({})
		maelle.global_position = _banc.joueur.global_position + Vector3(cas[0], 0.0, 0.0)
		var avant: float = a_plat.call()
		var lignes := traces.size()
		_combat.lancer(Tisseombre.MALEDICTION)
		await _secondes(0.6)
		var recul: float = a_plat.call() - avant
		var dit := traces.slice(lignes).any(func(l: String) -> bool: return l.begins_with("[tisseombre]") and str(reaction["phrase"]) in l)
		_verifier(dit == cas[2] and (absf(recul - float(reaction["recul_m"])) < 0.05 if cas[2] else absf(recul) < 0.01),
			"%s (recul %.2f m, %s au journal)" % [cas[3], recul, "dit" if dit else "rien"])
	_verifier(memoire.sait(Tisseombre.A_VU % "pnj_villageoise"), "c'est écrit dans la mémoire du monde du héros")
	root.get_node("Debug").ligne_notee.disconnect(noter)
	memoire.charger_dictionnaire(gardee)


func _mourir() -> void:
	print("\n-- Barre à zéro --")
	await _nouveau()
	_p.immortel = true
	await _abandon()
	_t.reste = 0.001
	await _images(8)
	_verifier(_p.obtenir_pv() == 1 and _t.etat == Etat.EPUISE, "/immortel protège : 1 point de vie, épuisé")
	await _nouveau()
	await _abandon()
	_t.reste = 0.001
	await _images(8)
	_verifier(not _p.est_vivant() and _combat.derniere_attaque == "L'Abandon", "sinon, on meurt")
	_verifier(_banc.joueur.get_node("RetourAuSpawn").en_cours(), "de la mort ordinaire")
	_verifier(_facons.en_cours == "" and _t.etat == Etat.HORS and not _p.sorts.est_pretee(), "le style est rendu, plus rien en cours")
	await _revivre()
	await _nouveau()
	await _abandon()
	_combat.tuer(true, "un ennemi")
	await _images(3)
	_verifier(not _p.est_vivant() and _combat.derniere_attaque == "un ennemi" and _facons.en_cours == ""
		and _t.etat == Etat.HORS and not _p.sorts.est_pretee(), "tué par un ennemi pendant L'Abandon : pareil, et c'est l'ennemi qui l'a tué")
	await _revivre()


func _revivre() -> void:
	for i in 1200:
		await physics_frame
		if _donnees.personnage.est_vivant() and not _banc.joueur.get_node("RetourAuSpawn").en_cours():
			break
	_verifier(_donnees.personnage.est_vivant(), "il revient")


func _partir() -> void:
	print("\n-- Partir pendant L'Abandon --")
	await _nouveau()
	await _abandon()
	_t.reste = 0.4
	PassageMonde.de(_banc.joueur)._arreter_ce_qui_tue()
	_verifier(_t.etat == Etat.EPUISE and absf(_part_de_vie() - 0.4) < 0.01, "changer de monde coupe le fil, au prix ordinaire")
	await _nouveau()
	await _entrer()
	PassageMonde.de(_banc.joueur)._arreter_ce_qui_tue()
	_verifier(_t.etat == Etat.EPUISE and _p.obtenir_pv() == _p.obtenir_pv_max(), "hors de L'Abandon, partir ne coûte rien")
	await _nouveau()
	await _abandon()
	_t.reste = 0.4
	_facons.rendre()
	_verifier(absf(_part_de_vie() - 0.4) < 0.01 and _p.est_vivant(), "rendre le style aussi")
	await _nouveau()
	await _abandon()
	_t.reste = 0.4
	root.get_node("Sauvegarde").bientot_fermee.emit()  # ce que fait la croix de la fenêtre
	_verifier(absf(_part_de_vie() - 0.4) < 0.01 and _p.est_vivant(), "et quitter le jeu, avant que la partie s'écrive")
	# Ce que donne la même partie relue sans le style : c'est à elle qu'il faut ressembler.
	await _nouveau(false)
	var rangee := _p.sorts.obtenir_barre()
	_donnees.charger_dictionnaire(JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire())))
	await _images(5)
	_p = _donnees.personnage
	var barre := _p.sorts.obtenir_barre()
	_verifier(barre == rangee, "une partie relue garde ses cases, sans le style : %s puis %s" % [rangee, barre])
	await _nouveau()
	_verifier(_p.sorts.barre_a_lui() == barre, "prendre le style ne touche pas la vraie barre %s" % [_p.sorts.barre_a_lui()])
	await _abandon()
	_t.reste = 0.05
	await _images(1)
	var partie: Dictionary = JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire()))
	_donnees.charger_dictionnaire(partie)
	await _secondes(3.0)
	_p = _donnees.personnage
	_verifier(_p.est_vivant() and not _t.en_forme() and _facons.en_cours == "", "une partie enregistrée pendant L'Abandon se rouvre sans lui, vivant")
	_verifier(_part_de_vie() > 0.99, "avec toute sa vie : écrite en route puis relue, comme après un plantage, elle n'est pas punie")
	_verifier(_p.sorts.obtenir_barre() == barre, "avec la vraie barre %s" % [_p.sorts.obtenir_barre()])


# En dernier : la carte d'essai n'existe plus ensuite.
func _quitter() -> void:
	print("\n-- Quitter la carte pendant L'Abandon --")
	await _nouveau()
	await _abandon()
	_t.reste = 0.4
	await _banc.ouvrir("jeu")
	_p = _donnees.personnage
	_verifier(_p.est_vivant(), "vivant (vie : %d sur %d)" % [_p.obtenir_pv(), _p.obtenir_pv_max()])
	_verifier(not _p.sorts.est_pretee() and _p.obtenir_mana() > 0, "sa barre à lui, et de la mana")
