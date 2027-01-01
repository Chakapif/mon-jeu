extends SceneTree
## =============================================================================
## test_boss_final_entrainement.gd — /boucle : une seule attaque de Sauron, en boucle
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_entrainement.gd
## Pour chacun des neuf boutons de la liste « À tester » : la commande lance le combat,
## Sauron seul refait cette attaque et seulement elle, sans fantôme, sans bascule, sans
## grand sort ni changement de phase, /immortel allumé ; le sol tombe comme en vrai, puis la
## dalle est refaite ; l'implosion efface aussi le sol du vrai combat ; à 1 point de
## vie, l'essai repart avec la même attaque ; /phase 0 en sort. Code de sortie 1 si un test échoue.

const EssaiMJ := preload("res://scripts/boss_final/ossature/essai_mj.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const Cartes := preload("res://scripts/cartes.gd")
const DUREE_S := 16.0  # deux fois au moins chacune, même une jaune (7,5 s entre deux)

var _echecs := 0
var _final: Node
var _personnage: Personnage
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("boss_final", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	root.get_node("Sauvegarde").actif = false
	_personnage = root.get_node("Joueur").personnage
	_final = get_first_node_in_group("boss_final")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	for attaque: String in EssaiMJ.ATTAQUES:
		await _une(attaque)
	await _repart_avec_elle()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(0 if _echecs == 0 else 1)


func _une(attaque: String) -> void:
	if attaque in ["ombre", "regard"]:
		await _un_grand(attaque)
		return
	print("\n-- /boucle %s --" % attaque)
	_journal.clear()
	var dit := Commandes.executer("/boucle " + attaque)
	_verifier("en boucle" in dit, "la commande répond : %s" % dit)
	_verifier(_final.en_cours() and _final.essai.en_essai, "le combat commence, en essai : rien n'est perdu")
	_verifier(_personnage.immortel, "/immortel allumé")
	var efface: bool = _final.sorcier.sorte_de(attaque) == "zone"
	var vues := {}       # les attaques annoncées, d'un Sorcier à l'autre si la dalle est refaite
	var annonces := 0
	var avant := ""
	var plus_bas := 1.0  # le moins de sol vu
	var refaite := false
	var temps := 0.0
	while temps < DUREE_S + (4.0 if efface else 0.0):
		await physics_frame
		temps += 1.0 / 60.0
		_personnage.restaurer_tout()  # qu'aucune reprise ne vienne remettre ses comptes à zéro
		var lui: Node = _final.sorcier
		var ici: String = lui._attaque if lui._sorte != "" else ""
		if ici != "" and ici != avant:
			vues[ici] = true
			annonces += 1
		avant = ici
		var parts: Array = lui.terrain.parts()
		plus_bas = minf(plus_bas, parts[0])
		refaite = refaite or plus_bas < 0.999 and parts[0] >= 0.999
	var sorcier: Node = _final.sorcier
	_verifier(sorcier.entrainement == attaque, "le Sorcier s'entraîne toujours à « %s »" % attaque)
	_verifier(vues.keys() == [attaque] and annonces >= 2, "elle, et seulement elle, en boucle : %d fois %s" % [annonces, vues.keys()])
	_verifier(_final.fantomes.elements().is_empty() and _final.regles.poses.is_empty(), "ni esprit ni fantôme")
	_verifier(sorcier.phase() == 0 and _final.etape == CombatFinal.Etape.DUEL, "pas de changement de phase")
	_verifier(sorcier.terrain.fois == 0, "pas de bascule")
	if efface:
		_verifier(plus_bas < 0.99 and refaite, "le sol tombe comme en vrai (%.0f %% au plus bas), puis la dalle est refaite entière" % (plus_bas * 100.0))
		_verifier(_journal.any(func(ligne: String) -> bool: return "%s efface " % attaque in ligne and "morceau" in ligne)
			and _journal.any(func(ligne: String) -> bool: return "la dalle est refaite entière" in ligne), "au journal : les morceaux effacés, par elle, et la dalle refaite")
	else:
		_verifier(plus_bas >= 0.999, "elle n'efface rien, le sol reste entier")
	var annoncees := _journal.filter(func(ligne: String) -> bool: return "Sorcier, phase 1 : " in ligne and "%s, " % sorcier._magie_de[attaque] in ligne)
	_verifier(_journal.any(func(ligne: String) -> bool: return "entraînement : %s en boucle" % attaque in ligne) and annoncees.size() >= 2,
		"au journal : le bouton, et chaque attaque lancée (%d)" % annoncees.size())
	var autres := _journal.filter(func(ligne: String) -> bool: return "grand sort" in ligne)
	_verifier(autres.is_empty(), "aucun grand sort %s" % [autres])
	# Assez de coups pour passer son plancher : il reprend sa vie, la phase ne change pas.
	var p: Personnage = sorcier.personnage
	p.definir_pv(sorcier.plancher)
	sorcier.blesse.emit(1)
	await physics_frame
	await physics_frame
	_verifier(_final.etape == CombatFinal.Etape.DUEL and sorcier.personnage.obtenir_pv() == p.obtenir_pv_max(),
		"à son plancher, il reprend sa vie au lieu de changer de phase")
	_verifier(_journal.any(func(ligne: String) -> bool: return "reprend sa vie" in ligne), "et le journal le dit")


# Un grand sort en boucle : lui, et rien d'autre ; le regard revient après sa pause.
func _un_grand(attaque: String) -> void:
	print("\n-- /boucle %s, un grand sort --" % attaque)
	_journal.clear()
	var dit := Commandes.executer("/boucle " + attaque)
	_verifier("en boucle" in dit, "la commande répond : %s" % dit)
	_verifier(_final.en_cours() and _final.essai.en_essai and _personnage.immortel, "le combat commence, en essai, /immortel allumé")
	var temps := 0.0
	while temps < 20.0:
		await physics_frame
		temps += 1.0 / 60.0
		_personnage.restaurer_tout()
	var sorcier: Node = _final.sorcier
	var lances := _journal.filter(func(ligne: String) -> bool: return "entraînement : grand sort %s" % attaque in ligne)
	_verifier(sorcier.entrainement == attaque and lances.size() >= (2 if attaque == "regard" else 1),
		"au journal, il le lance et le relance (%d fois en 20 s)" % lances.size())
	var autres := _journal.filter(func(ligne: String) -> bool: return "grand sort : " in ligne)
	_verifier(autres.is_empty(), "aucun autre grand sort %s" % [autres])
	_verifier(sorcier.phase() == 0 and _final.etape == CombatFinal.Etape.DUEL and sorcier.terrain.fois == 0, "ni changement de phase, ni bascule")


# À 1 point de vie, l'essai recommence : avec la même attaque.
func _repart_avec_elle() -> void:
	print("\n-- À 1 point de vie, puis /phase 0 --")
	# Par le chat, comme le bouton : aucun autre mot ne la prend pour lui.
	get_first_node_in_group("terminal").lancer("/boucle orbe", "un test")
	for i in 5:
		await physics_frame
	_verifier(_final.en_cours() and _final.entrainement == "orbe", "par le chat aussi, c'est l'orbe en boucle")
	var avant: Node = _final.sorcier
	_personnage.definir_pv(EssaiMJ.PLANCHER)
	for i in 10:
		await physics_frame
	_verifier(_final.sorcier != avant and _final.sorcier.entrainement == "orbe", "l'essai repart, toujours l'orbe")
	print(Commandes.executer("/phase 0"))
	await physics_frame
	_verifier(not _final.en_cours() and _final.entrainement == "", "/phase 0 : on en sort")
	Commandes.executer("/phase 1")
	await physics_frame
	_verifier(_final.sorcier.entrainement == "", "/phase 1 ensuite : le vrai combat")
	# Dans le vrai combat, l'implosion efface le sol (« efface » et « chute » de sorcier.json).
	_journal.clear()
	for i in 90:
		await physics_frame
	var lui: Node = _final.sorcier
	lui._interrompre_l_attaque()
	lui._annoncer("implosion")
	var plus_bas := 1.0
	for i in roundi((lui.duree_de("implosion") + 1.0) * 60.0):
		await physics_frame
		if _final.sorcier == lui:
			plus_bas = minf(plus_bas, lui.terrain.parts()[0])
	print("        vrai combat, implosion : il reste au plus bas %.1f %% de la dalle" % (plus_bas * 100.0))
	_verifier(plus_bas < 0.99 and _journal.any(func(ligne: String) -> bool: return "implosion efface " in ligne),
		"dans le vrai combat, l'implosion détruit bien le sol (%.0f %% partis)" % ((1.0 - plus_bas) * 100.0))
	Commandes.executer("/phase 0")
	await physics_frame
