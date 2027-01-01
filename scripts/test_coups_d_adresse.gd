extends SceneTree
## =============================================================================
## test_coups_d_adresse.gd — Coup évité de justesse, esquive parfaite, mise à mort
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coups_d_adresse.gd
## Après « -- », le nom d'une ou plusieurs parties : seulement celles-là.

const BancTalents := preload("res://scripts/banc_talents.gd")
const BancCombat := preload("res://scripts/banc_combat.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")
const NOMS := ["CoupEvite", "EsquiveParfaite", "MiseAMort"]
const ACIER := "immediat"

var _echecs := 0
var _banc := BancCombat.new()
var _carte := ""
var _journal: Node
var _evites: Array = []  # [attaque, sort]
var _barre := ["coup_puissant", "blocage", "dash", "lancer_poignards", "boule_de_feu", "foudre"]


## Le combat final, sans rien de lui : seulement ce que les autres lui demandent.
class FauxCombatFinal extends Node:
	func en_cours() -> bool:
		return true


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Coups d'adresse ===")
	root.add_child(_banc)
	_ouvrir_le_journal()
	var demandees := OS.get_cmdline_user_args()
	for partie: Array in [["jeu", _carte_de_jeu], ["heritiere", _carte_heritiere], ["fenetre", _fenetre],
			["vrais", _vrais_coups], ["immediat", _sort_immediat], ["sans", _sans_incantation], ["seuils", _seuils],
			["mort", _mise_a_mort], ["coupee", _coupee], ["arc", _arc], ["final", _combat_final], ["signes", _signes],
			["traces", _traces]]:
		if not demandees.is_empty() and not partie[0] in demandees:
			continue
		if not partie[0] in ["jeu", "heritiere"] and _carte != "essai":
			await _ouvrir("essai")
		if _carte == "essai":
			_reapprendre()
		await partie[1].call()
	DirAccess.remove_absolute(_journal._chemin_fichier)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	await _banc.ouvrir(carte)
	_carte = carte
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	var ici := CoupEvite.de(_banc.joueur)
	if ici != null:
		ici.evite.connect(func(_par: Node, attaque: String, sort: String) -> void: _evites.append([attaque, sort]))


## Les six sorts de ces essais : une mort ou un niveau gagné ne laisse que ceux de l'arbre des talents.
func _reapprendre() -> void:
	var sorts: RefCounted = _banc.donnees.personnage.sorts
	BancTalents.savoir(_banc.donnees, _barre)
	sorts.remplacer(_barre)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


# Le vrai journal de partie, éteint pendant les tests, dans son propre fichier.
func _ouvrir_le_journal() -> void:
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal


func _pv(e: Node3D) -> int:
	return e.personnage.obtenir_pv()


func _pv_heros() -> int:
	return _banc.donnees.personnage.obtenir_pv()


## Un ennemi planté là, choisi, à qui il reste [param part] de sa vie.
func _face(part := 1.0, distance := 2.0, arme := "epee", id := "squelette_guerrier") -> Node3D:
	await _banc.vider(arme)
	var e := _banc.poser(Vector3(0.0, 0.0, distance), id, false, false)
	await _banc.images(5)
	e.personnage.definir_pv(ceili(e.pv_max * part))
	_banc.choisir(e)
	return e


## Le même, qui survit à tous les sorts : tué, il donnerait des niveaux, et la barre changerait.
func _face_increvable(distance: float) -> Node3D:
	var e := await _face(1.0, distance)
	e.personnage.definir_pv_max(_banc.INCREVABLE)
	e.personnage.definir_pv(_banc.INCREVABLE)
	return e


func _attendre(condition: Callable, au_plus: float) -> bool:
	for i in roundi(au_plus * 60.0):
		if condition.call():
			return true
		await physics_frame
	return false


# --- Les autres cartes ----------------------------------------------------------

func _carte_de_jeu() -> void:
	print("-- Carte de jeu : rien ne change --")
	await _ouvrir("jeu")
	await _rien_ne_change()


# Jeanzantest reprend tous les réglages de la carte d'essai : ceci doit y rester éteint.
func _carte_heritiere() -> void:
	print("-- Une carte qui hérite de la carte d'essai : rien ne change --")
	CarteHeritiere.preparer()
	await _ouvrir("essai")
	await _rien_ne_change()
	CarteHeritiere.ranger()
	_carte = ""


func _rien_ne_change() -> void:
	var combat := _banc.combat
	_verifier(NOMS.all(func(nom: String) -> bool: return combat.get_node_or_null(nom) == null)
		and _banc.scene.get_node_or_null("SignesAdresse") == null, "systèmes éteints, rien n'est posé")
	var e := await _face(0.1)
	var id: String = combat._barre()[0]
	var lances: Array = []
	var noter := func(c: Dictionary) -> void: lances.append(c["id"])
	combat.capacite_lancee.connect(noter)
	combat.lancer_case(0)
	_verifier(lances == [id] and not combat.met_a_mort(), "touche 1 sur un ennemi presque mort : %s, comme avant" % [lances])
	await _banc.secondes(1.5)
	combat.capacite_lancee.disconnect(noter)
	e = await _face(0.1)
	_verifier(not combat.lancer("mise_a_mort"), "la mise à mort demandée quand même : refusée")
	e = await _face(1.0, 8.0)
	combat.lancer("dash")
	await _banc.images(6)
	var depart: Vector3 = BancCombat.SOL
	CoupEvite.juger(self, func(point: Vector3) -> bool: return point.distance_to(depart) < 0.5, e, "essai")
	await _banc.secondes(0.6)
	var foudre: Dictionary = _banc.donnees.capacite("foudre")
	var pv := _pv(e)
	if combat.lancer("foudre"):
		await _banc.images(3)
		_verifier(combat.incante() == (float(foudre.get("incantation_s", 0.0)) > 0.0) and _pv(e) == pv,
			"une esquive au dernier moment ne rend aucun sort immédiat")
	combat.interrompre()


# --- Ce qui est « de justesse » ---------------------------------------------------

## Le héros dashe depuis le centre d'un cercle de [param rayon] mètres, qui s'abat
## [param avant] secondes plus tard.
func _esquiver(rayon: float, avant: float, centre := BancCombat.SOL) -> void:
	await _banc.vider()
	_evites.clear()
	_banc.combat.lancer("dash")
	await _banc.secondes(avant)
	_abattre(rayon, centre)


func _abattre(rayon: float, centre := BancCombat.SOL) -> void:
	CoupEvite.juger(self, func(point: Vector3) -> bool: return Vector2(point.x - centre.x, point.z - centre.z).length() <= rayon,
		_banc.scene, "essai")


func _fenetre() -> void:
	print("-- De justesse, ou pas --")
	var fenetre: float = Catalogue.reglages_adresse()["coup_evite"]["fenetre_s"]
	_verifier(is_equal_approx(fenetre, 0.3), "la fenêtre des données : %.2f s" % fenetre)
	await _esquiver(2.5, 0.25)
	_verifier(_evites == [["essai", "dash"]], "parti 0,25 s avant : de justesse %s" % [_evites])
	_abattre(2.5)
	_verifier(_evites.size() == 1, "un second coup au même instant : une seule fois")
	await _esquiver(2.5, 0.45)
	_verifier(_evites.is_empty(), "parti 0,45 s avant : trop tôt")
	await _esquiver(2.5, 0.05)
	_verifier(_evites.is_empty(), "parti 0,05 s avant : encore dans le cercle, rien")
	await _esquiver(1.0, 0.2, BancCombat.SOL + Vector3(4.0, 0.0, 0.0))
	_verifier(_evites.is_empty(), "un coup qui ne le touchait pas : rien")
	await _banc.vider()
	_evites.clear()
	_banc.joueur.global_position += Vector3(0.0, 0.0, 3.0)
	_abattre(2.5)
	_verifier(_evites.is_empty(), "sorti en marchant : rien")
	# À quel moment faut-il partir ? Pour un cercle donné, le temps d'en sortir.
	for rayon: float in [1.3, 2.5, 4.0, 5.0]:
		var bons: Array = []
		for image in range(1, 20):
			await _esquiver(rayon, image / 60.0)
			if not _evites.is_empty():
				bons.append(image / 60.0)
		print("  cercle de %.1f m, du centre : %s" % [rayon, "jamais" if bons.is_empty()
			else "de %.2f à %.2f s avant le choc" % [bons[0], bons[-1]]])


## Les coups annoncés d'un vrai ennemi.
func _vrais_coups() -> void:
	print("-- Un vrai gros coup --")
	for cas: Array in [["au dernier moment", 0.22, true], ["dès l'annonce", 0.8, false]]:
		await _banc.vider()
		_evites.clear()
		var hache := _banc.poser(Vector3(0.0, 0.0, 3.0), "squelette_hache", true)
		var coup: Node = hache.get_node("CoupAnnonce")
		if not await _attendre(func() -> bool: return coup.annonce > 0.0, 5.0):
			_verifier(false, "le porteur de hache annonce un gros coup")
			continue
		var pv := _pv_heros()
		_banc.joueur.cap = PI  # il lui tourne le dos pour sortir du cercle
		await _attendre(func() -> bool: return coup.annonce <= cas[1], 2.0)
		_banc.combat.lancer("dash")
		await _attendre(func() -> bool: return coup.annonce <= 0.0, 2.0)
		await _banc.images(2)
		_verifier(_pv_heros() >= pv and (_evites == [["gros coup", "dash"]]) == cas[2],
			"%s : pas touché, %s" % [cas[0], "de justesse" if cas[2] else "rien de plus"])
	print("-- Un vrai bond --")
	await _banc.vider()
	_evites.clear()
	var e := _banc.poser(Vector3(0.0, 0.0, 5.0), "squelette_guerrier", true)
	e._changer_etat(e.Etat.POURSUITE)
	var conduite: Node = e.get_node("ConduiteVive")
	conduite._attente_bond = 0.0
	if not await _attendre(func() -> bool: return conduite.annonce > 0.0, 2.0):
		_verifier(false, "le squelette bondit")
		return
	_banc.joueur.cap = PI * 0.5
	await _attendre(func() -> bool: return conduite.annonce <= 0.2, 2.0)
	_banc.combat.lancer("dash")
	await _banc.secondes(0.4)
	_verifier(_evites == [["bond", "dash"]], "bond évité au dernier moment : de justesse %s" % [_evites])


# --- Esquive parfaite --------------------------------------------------------------

func _sort_immediat() -> void:
	print("-- Le prochain sort est immédiat --")
	var combat := _banc.combat
	var parfaite: Node = combat.get_node("EsquiveParfaite")
	var lances: Array = []
	combat.capacite_lancee.connect(func(c: Dictionary) -> void: lances.append(c["id"]))
	var e := await _face_increvable(12.0)
	_banc.combat.lancer("dash")
	await _banc.secondes(0.25)
	_abattre(2.5)
	_verifier(parfaite.reste > 3.9 and parfaite.cases_a_incantation().size() >= 2, "offert pour %.1f s" % parfaite.reste)
	await _banc.secondes(0.3)
	Input.action_press("avancer")
	await _banc.images(2)
	var pv := _pv(e)
	var mana: int = combat.stats.mana_courante  # juste avant : en combat, elle remonte point par point
	lances.clear()
	_verifier(_banc.appuyer("foudre") and lances == ["foudre"] and not combat.incante() and _pv(e) < pv,
		"la foudre part tout de suite, en courant")
	Input.action_release("avancer")
	_verifier(mana - combat.stats.mana_courante == int(_banc.donnees.personnage.presser(_banc.donnees.capacite("foudre"))["cout_mana"]) and combat.recharge_restante("foudre") > 2.0,
		"elle coûte son mana et sa recharge")
	_verifier(parfaite.reste == 0.0, "un seul sort")
	await _banc.secondes(0.4)
	_banc.appuyer("boule_de_feu")
	await _banc.images(3)
	_verifier(combat.incante(), "le suivant s'incante comme d'habitude")
	combat.interrompre()

	print("-- Une touche pressée pendant l'esquive --")
	combat.stats.restaurer_mana(100000)
	e = await _face_increvable(12.0)
	_banc.combat.lancer("dash")
	await _banc.secondes(0.2)
	_abattre(2.5)
	lances.clear()
	_banc.appuyer("foudre")
	await _banc.secondes(0.4)
	_verifier(lances == ["foudre"] and parfaite.reste == 0.0, "retenue, puis immédiate aussi %s" % [lances])

	parfaite.reste = 4.0
	var soin: Dictionary = _banc.donnees.capacite("soin")
	_verifier(parfaite.offrir(soin) == soin and float(soin["incantation_s"]) > 0.0
		and parfaite.offrir(_banc.donnees.capacite("foudre"))["incantation_s"] == 0.0, "le soin, lui, s'incante toujours")
	parfaite.reste = 0.0

	print("-- Trop tard, mort, sort sans incantation --")
	e = await _face_increvable(2.0)
	parfaite._sur_evite(e, "essai", "dash")
	_banc.appuyer("coup_puissant")
	await _banc.secondes(0.6)
	_verifier(parfaite.reste > 3.0, "un sort sans incantation ne la dépense pas")
	await _banc.secondes(3.6)
	_verifier(parfaite.reste == 0.0, "perdue après 4 s")
	_banc.choisir(e)
	combat.stats.restaurer_mana(100000)
	_banc.appuyer("foudre")
	await _banc.images(3)
	_verifier(combat.incante(), "la foudre s'incante de nouveau")
	combat.interrompre()
	parfaite._sur_evite(e, "essai", "dash")
	combat.tuer(true)
	await _banc.images(3)
	_verifier(parfaite.reste == 0.0, "perdue à la mort")
	await _ouvrir("essai")


func _sans_incantation() -> void:
	print("-- Sans sort à incantation : la touche 1 est prête --")
	var combat := _banc.combat
	var sorts: RefCounted = _banc.donnees.personnage.sorts
	var e := await _face(1.0, 2.0)
	sorts.remplacer(["coup_puissant", "blocage", "dash", "lancer_poignards"])
	_banc.appuyer("coup_puissant")
	await _banc.secondes(0.7)
	_verifier(combat.recharge_restante("coup_puissant") > 1.0, "la touche 1 se recharge")
	e.global_position = BancCombat.SOL + Vector3(0.0, 0.02, 2.0)  # le premier coup l'a repoussé
	combat.get_node("EsquiveParfaite")._sur_evite(null, "essai", "dash")
	_verifier(combat.recharge_restante("coup_puissant") == 0.0 and combat.get_node("EsquiveParfaite").reste == 0.0
		and _banc.appuyer("coup_puissant"), "rendue tout de suite")


# --- Mise à mort ---------------------------------------------------------------------

func _seuils() -> void:
	print("-- Qui peut être achevé --")
	var mort: Node = _banc.combat.get_node("MiseAMort")
	for cas: Array in [[0.25, false, false], [0.19, false, true], [0.4, true, false], [0.33, true, true]]:
		var e := await _face(cas[0])
		if cas[1]:
			e.etourdir(2.0)
			await _banc.images(2)
		_verifier(mort.a_bout(e) == cas[2] and mort.prete() == cas[2], "%d %% de vie%s : %s" % [roundi(cas[0] * 100.0),
			", étourdi" if cas[1] else "", "oui" if cas[2] else "non"])
	var loin := await _face(0.1, 6.0)
	_verifier(mort.a_bout(loin) and not mort.prete() and mort.a_la_place_de("coup_puissant") == "coup_puissant", "à 6 m : à bout, mais pas à portée")
	_verifier(mort.a_la_place_de("foudre") == "foudre", "les autres touches ne changent pas")
	for cas: Array in [["mannequin", "mannequin"], ["elephant_guerre", "elephant_guerre"], ["gardien_ogre", "ennemi"]]:
		await _banc.vider()
		var gros: Node3D = load("res://scenes/%s.tscn" % cas[1]).instantiate()
		if cas[1] == "ennemi":
			gros.set_script(load("res://scripts/gardien.gd"))
			gros.reglage = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/gardiens_iles.json"))["monstres"][cas[0]]
			gros.centre_ile = BancCombat.SOL
		gros.id_pnj = cas[0]
		gros.position = BancCombat.SOL + Vector3(0.0, 0.0, 3.0)
		_banc.scene.add_child(gros)
		await _banc.images(2)
		gros.personnage.definir_pv(1)
		_verifier(not mort.a_bout(gros), "%s : jamais" % cas[0])
		gros.free()


func _hauteur_de_la_tete(e: Node3D) -> float:
	var os: Skeleton3D = e.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	return (os.global_transform * os.get_bone_global_pose(os.find_bone("head"))).origin.y - e.global_position.y


# Couché par une bombe de choc (mise_a_terre.gd) : achevé là où il est, sans se redresser.
func _mise_a_mort_a_terre() -> void:
	var e := await _face(1.0, 2.0)
	_banc.choisir(e, true)
	await _banc.images(2)
	var controles: Node = load("res://scripts/controles_ennemi.gd").de(e)
	controles.projeter(Vector3.UP, 0.01, 0.0)  # sur place
	var terre: Node = controles.get_node("MiseATerre")
	for i in 120:
		if terre.etape == terre.Etape.AU_SOL:
			break
		await _banc.images(1)
	await _banc.images(12)
	e.personnage.definir_pv(ceili(e.pv_max * 0.15))  # au sol seulement : l'arme frappe toute seule
	await _banc.images(2)
	var couche := _hauteur_de_la_tete(e)
	_verifier(terre.etape == terre.Etape.AU_SOL and _banc.appuyer("coup_puissant") and _banc.combat.met_a_mort() and couche < 0.8,
		"à terre, tête à %.2f m : la touche 1 est la mise à mort" % couche)
	await _banc.images(10)
	_verifier(e.est_vivant() and controles.a_terre() and _hauteur_de_la_tete(e) < couche + 0.1,
		"il reste couché pendant le geste (tête à %.2f m, puis %.2f m)" % [couche, _hauteur_de_la_tete(e)])
	await _banc.secondes(0.6)
	_verifier(not e.est_vivant(), "et meurt au bout")


func _mise_a_mort() -> void:
	print("-- La mise à mort --")
	var combat := _banc.combat
	var mort: Node = combat.get_node("MiseAMort")
	var personnage: Personnage = _banc.donnees.personnage
	var recus: Array = []
	_banc.donnees.coup_donne.connect(func(cible: Node3D, sort: String, _voulu: int, pris: int, _evite: String, _critique: bool) -> void:
		recus.append([cible, sort, pris]))
	for id: String in ["squelette_guerrier", "squelette_hache", "squelette_arbaletrier", "squelette_mage_feu"]:
		var e := await _face(0.15, 2.0, "epee", id)
		_banc.choisir(e, true)  # l'arme frappe aussi toute seule
		await _banc.images(2)
		personnage.definir_pv(personnage.obtenir_pv_max() / 2)
		combat.stats.consommer_mana(combat.stats.mana_courante / 2)
		e.personnage.definir_pv(ceili(e.pv_max * 0.15))
		var vie := personnage.obtenir_pv()
		var mana := personnage.obtenir_mana()
		var ici := _banc.joueur.global_position
		var la := e.global_position
		recus.clear()
		_verifier(_banc.appuyer("coup_puissant") and combat.met_a_mort(), "%s : la touche 1 est la mise à mort" % id)
		Input.action_press("avancer")
		Input.action_press("sauter")
		await _banc.images(2)
		Input.action_release("sauter")
		await _banc.images(18)
		_verifier(e.est_vivant() and _banc.joueur.global_position.distance_to(ici) < 0.1 and e.global_position.distance_to(la) < 0.1
			and recus.is_empty(), "%s : pendant le geste, ni l'un ni l'autre ne bouge" % id)
		await _banc.secondes(0.35)
		Input.action_release("avancer")
		_verifier(not e.est_vivant() and recus.size() >= 1 and recus[0][1] == "mise_a_mort", "%s : il meurt au bout du geste" % id)
		_verifier(personnage.obtenir_pv() - vie >= ceili(combat.stats.pv_max * 0.03) and personnage.obtenir_mana() - mana >= ceili(combat.stats.mana_max * 0.06),
			"%s : elle rend %d de vie et %d de mana" % [id, personnage.obtenir_pv() - vie, personnage.obtenir_mana() - mana])
	await _mise_a_mort_a_terre()
	print("-- À la hache, un autre ennemi à côté --")
	var proie := await _face(0.15, 2.0, "hache")
	var voisin := _banc.poser(Vector3(1.2, 0.0, 2.0), "squelette_guerrier", false, false)
	# Loin derrière : la mort de la proie change parfois la vie de tous, un niveau gagné suffit.
	var temoin := _banc.poser(Vector3(0.0, 0.0, -9.0), "squelette_guerrier", false, false)
	await _banc.images(5)
	recus.clear()
	_verifier(Catalogue.systeme_actif("rythme_des_armes") and _banc.appuyer("coup_puissant") and combat.met_a_mort(), "la mise à mort part")
	await _banc.secondes(0.8)
	_verifier(not proie.est_vivant() and _pv(voisin) == _pv(temoin) and recus.all(func(r: Array) -> bool: return r[0] == proie),
		"la hache qui balaie ne touche que sa proie (voisin : %d PV, témoin : %d)" % [_pv(voisin), _pv(temoin)])
	print("-- Pas deux d'affilée --")
	var e := await _face(0.15)
	combat._recharges["mise_a_mort"] = 1.0
	_verifier(mort.a_la_place_de("coup_puissant") == "coup_puissant", "en recharge : le coup puissant, comme d'habitude")
	print("-- Pendant l'attaque de l'ennemi --")
	await _banc.vider()
	e = _banc.poser(Vector3(0.0, 0.0, 2.0), "squelette_hache", true, false)
	var coup: Node = e.get_node("CoupAnnonce")
	await _attendre(func() -> bool: return coup.annonce > 0.0, 5.0)
	e.personnage.definir_pv(ceili(e.pv_max * 0.1))
	_banc.choisir(e)
	await _attendre(func() -> bool: return coup.annonce < 0.3, 2.0)
	var pv := _pv_heros()
	_banc.appuyer("coup_puissant")
	await _banc.secondes(0.7)
	_verifier(not e.est_vivant() and _pv_heros() >= pv, "son gros coup est arrêté, il meurt")


func _coupee() -> void:
	print("-- Une esquive la coupe --")
	var combat := _banc.combat
	var e := await _face(0.15)
	var pv := _pv(e)
	_banc.appuyer("coup_puissant")
	await _banc.secondes(0.2)
	_verifier(e.gestes.any(func(g: Node) -> bool: return g.name == "Prise") and _banc.appuyer("dash"), "tenu, puis le dash part")
	await _banc.secondes(0.5)
	_verifier(_pv(e) == pv and e.est_vivant() and not e.gestes.any(func(g: Node) -> bool: return g.name == "Prise")
		and not combat.met_a_mort(), "il vit, il est relâché")
	_verifier(combat.recharge_restante("mise_a_mort") == 0.0, "elle est rendue")
	var barre: CanvasLayer = load("res://scripts/barre_boss.gd").new()  # un boss est là : le dash n'y coupe plus un coup
	root.add_child(barre)
	barre.visible = true
	e = await _face(0.15)
	_banc.appuyer("coup_puissant")
	await _banc.secondes(0.2)
	_verifier(combat.met_a_mort() and _banc.appuyer("dash") and not combat.met_a_mort() and combat.recharge_restante("dash") > 0.0,
		"près d'un boss aussi, tout de suite")
	await _banc.secondes(0.5)
	_verifier(e.est_vivant(), "et il vit")
	barre.free()
	print("-- Le héros meurt en plein geste --")
	e = await _face(0.15)
	_banc.appuyer("coup_puissant")
	await _banc.secondes(0.2)
	combat.recevoir_degats(1000000, true)
	await _banc.secondes(0.4)
	_verifier(e.est_vivant() and not e.gestes.any(func(g: Node) -> bool: return g.name == "Prise"), "relâché aussi")
	await _ouvrir("essai")
	print("-- La touche retenue ne tue pas un autre --")
	combat = _banc.combat
	e = await _face(0.15)
	var autre := _banc.poser(Vector3(1.0, 0.0, 1.5), "squelette_guerrier", false, false)
	_banc.choisir(autre)
	_verifier(not combat.lancer("mise_a_mort") and _pv(autre) == autre.pv_max, "un ennemi en pleine forme : refusé")
	var sons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/sons.json"))["evenements"]
	for id: String in ["mise_a_mort", "mise_a_mort_pied"]:
		_verifier(not sons.get(Catalogue.obtenir_capacite(id)["son"], {}).get("fichiers", []).is_empty(), "%s a un son" % id)


func _arc() -> void:
	print("-- Avec un arc, un coup de pied --")
	var lances: Array = []
	_banc.combat.capacite_lancee.connect(func(c: Dictionary) -> void: lances.append(c["id"]))
	var e := await _face(0.15, 2.0, "arc")
	lances.clear()
	_banc.appuyer("coup_puissant")
	await _banc.secondes(0.6)
	_verifier(lances == ["mise_a_mort_pied"] and not e.est_vivant(), "%s, il meurt" % [lances])
	e = await _face(0.15, 8.0, "arc")
	lances.clear()
	_banc.appuyer("coup_puissant")
	_verifier(lances != [] and not lances[0].begins_with("mise_a_mort"), "de loin : le tir habituel %s" % [lances])
	await _banc.vider()


# Le combat final : l'esquive parfaite y compte comme ailleurs, la mise à mort jamais.
func _combat_final() -> void:
	print("-- Un combat final est en cours --")
	var faux := FauxCombatFinal.new()
	faux.add_to_group("boss_final")
	_banc.scene.add_child(faux)
	var e := await _face(0.1)
	_verifier(not _banc.combat.get_node("MiseAMort").a_bout(e), "pas de mise à mort")
	await _esquiver(2.5, 0.25)
	_verifier(_banc.combat.get_node("EsquiveParfaite").reste > 3.0, "l'esquive parfaite compte")
	_banc.combat.get_node("EsquiveParfaite").reste = 0.02  # la suite commence sans sort offert
	await _banc.images(5)
	faux.free()


# --- Ce qu'on voit -----------------------------------------------------------------------

func _signes() -> void:
	print("-- Ce qu'on voit --")
	var hud: Node = _banc.scene.get_node("Hud")
	var liseres := func() -> Array:
		return hud.emplacements_sorts.filter(func(c: Node) -> bool: return c.get_node_or_null("Lisere") != null and c.get_node("Lisere").visible) \
			.map(func(c: Node) -> String: return c.sort_actuel.get("id", ""))
	var effets := func(debut: String) -> int:
		return get_nodes_in_group(EffetsHeros.GROUPE).filter(func(n: Node) -> bool: return n.name.begins_with("Effet_" + debut)).size()
	await _banc.vider()
	await _banc.images(3)
	_verifier(liseres.call() == [], "rien d'allumé au départ %s" % [liseres.call()])
	await _esquiver(2.5, 0.25)
	await process_frame
	_verifier(effets.call("esquive_parfaite") == 1, "un reflet d'acier au moment du choc")
	var cernees: Array = liseres.call()
	_verifier("foudre" in cernees and "boule_de_feu" in cernees and not "dash" in cernees, "les cases immédiates sont cernées %s" % [cernees])
	_verifier(_banc.scene.find_children("Trainee_sort_immediat*", "", true, false).size() == 2, "un filet à chaque main")
	_banc.combat.get_node("EsquiveParfaite").reste = 0.02
	await _banc.secondes(0.6)
	_verifier(liseres.call() == [] and _banc.scene.find_children("Trainee_sort_immediat*", "", true, false).is_empty(), "puis tout s'éteint")
	var e := await _face(0.15)
	await _banc.secondes(0.6)
	_verifier(liseres.call() == ["coup_puissant"] and effets.call("a_bout") >= 1, "ennemi à bout : la touche 1 est cernée, il s'effrite")
	_banc.donnees.personnage.definir_pv(_pv_heros() / 2)
	_banc.combat.stats.consommer_mana(_banc.combat.stats.mana_courante / 2)
	_banc.appuyer("coup_puissant")
	await _attendre(func() -> bool: return not e.est_vivant(), 1.0)
	await process_frame
	_verifier(effets.call("mise_a_mort") == 1 and _banc.scene.find_children("Trainee_*repris*", "", true, false).size() == 2,
		"achevé : poussière d'os, un filet de vie et un de mana")
	await _banc.secondes(1.2)
	_verifier(liseres.call() == [] and _banc.scene.find_children("Trainee_*repris*", "", true, false).is_empty(), "puis plus rien")
	# Ni violet, ni noir (dernier boss), ni or brûlant (parade).
	var fautives: Array = []
	var fiches: Dictionary = EffetsHeros.reglages()["effets"]
	var couleurs := {"case": Catalogue.reglages_adresse()["signes"]["lisere"]}
	for nom: String in fiches:
		if nom in ["esquive_parfaite", "main_vive", "mise_a_mort"] or nom.begins_with("a_bout"):
			for morceau: String in fiches[nom]:
				if fiches[nom][morceau].has("couleur"):  # les éclats d'os ont la leur dans fragments_os.gdshader
					couleurs[nom + "." + morceau] = fiches[nom][morceau]["couleur"]
	for nom: String in ["sort_immediat", "vie_reprise", "mana_repris"]:
		couleurs[nom] = EffetsHeros.reglages()["trainees"][nom]["couleur"]
	for ou: String in couleurs:
		var c := Color(str(couleurs[ou]))
		var violet := c.h > 0.7 and c.h < 0.93 and c.s > 0.15
		var or_vif := c.h > 0.06 and c.h < 0.16 and c.s > 0.5 and c.v > 0.7
		if violet or or_vif or c.v < 0.2:
			fautives.append(ou)
	_verifier(couleurs.size() > 10 and fautives.is_empty(), "%d couleurs : ni violet, ni noir, ni or vif %s" % [couleurs.size(), fautives])


func _traces() -> void:
	print("-- Le journal de partie --")
	var combat := _banc.combat
	await _esquiver(2.5, 0.45)
	await _face(1.0, 12.0)
	combat.lancer("dash")
	await _banc.secondes(0.25)
	_abattre(2.5)
	await _banc.secondes(0.3)
	_banc.appuyer("foudre")
	await _banc.secondes(0.5)
	combat.get_node("EsquiveParfaite")._sur_evite(null, "essai", "dash")
	combat.get_node("EsquiveParfaite").reste = 0.05
	await _banc.secondes(0.2)
	await _face(0.15)
	_banc.donnees.personnage.definir_pv(_pv_heros() / 2)
	_banc.appuyer("coup_puissant")
	await _banc.secondes(0.8)
	await _face(0.15)
	_banc.appuyer("coup_puissant")
	await _banc.secondes(0.2)
	_banc.appuyer("dash")
	await _banc.secondes(0.3)
	var lignes := FileAccess.get_file_as_string(_journal._chemin_fichier)
	for voulue in ["évité de justesse : essai de .+, dash parti 0\\.2\\d s avant", "évité trop tôt : essai de .+, dash parti 0\\.4\\d s avant",
			"esquive parfaite \\(essai\\) : le prochain sort est immédiat pendant 4\\.0 s", "sort immédiat : foudre, 0\\.\\d s après l'esquive",
			"sort immédiat perdu", "mise à mort : squelette_guerrier\\S*, \\+\\d+ vie, \\+\\d+ mana", "mise à mort coupée : squelette_guerrier\\S* relâché"]:
		_verifier(RegEx.create_from_string("\\[combat\\] .*" + voulue).search(lignes) != null, "au journal : « %s »" % voulue)
