extends SceneTree
## =============================================================================
## test_histoire_acte2b.gd — Quêtes 10, 10 bis et 11 : les dix vagues, les feux, la nuit du siège
## =============================================================================
##   godot --headless --path . -s res://scripts/test_histoire_acte2b.gd
## Les fiches, les deux chemins (mercenaires payés ou non), les scripts d'étape joués
## contre des vagues et une nuit pour rire, et tout ce qu'ils écrivent au journal. À la fin, les
## sept feux joués pour de bon sur la carte d'essai, partie écrite et rouverte au milieu.

const Joueur := preload("res://scripts/joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const Compte := preload("res://scripts/histoire/histoire_du_compte.gd")
const ApresLaNuit := preload("res://scripts/histoire_acte2b/apres_la_nuit.gd")
const DixVagues := preload("res://scripts/histoire_acte2b/dix_vagues.gd")
const CoffreDuMatin := preload("res://scripts/histoire_acte2b/coffre_du_matin.gd")
const NuitDeLaGorge := preload("res://scripts/histoire_acte2b/nuit_de_la_gorge.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const PiloteFeux := preload("res://scripts/lieux/feux/pilote_feux.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Butin := preload("res://scripts/butin.gd")
const Graver := preload("res://scripts/histoire_acte2b/graver.gd")
const MOTS_INTERDITS := ["prêt ?", "attention", "danger", "tu vas mourir", "mourras", "bravo", "!", "soldat du futur"]
const MIENNES := ["10_les_dix_vagues", "10b_les_sept_feux", "11_la_nuit_du_grand_siege"]

var _nb_tests := 0
var _nb_echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de l'histoire, quêtes 10 et 11 ===")
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(_lignes.append)
	_tester_les_fiches()
	_tester_les_chemins()
	await _tester_les_vagues()
	await _tester_le_siege_en_deux_temps()
	await _tester_les_feux()
	await _tester_les_feux_laisses()
	await _tester_les_paroles_du_pays()
	await _tester_la_nuit()
	await _tester_la_pierre()
	await _tester_la_place_de_la_pierre()
	_tester_apres_la_nuit()
	await _tester_les_feux_en_jeu()
	Catalogue.choisir_reglages("")
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _au_journal(motif: String) -> bool:
	var regex := RegEx.create_from_string(motif)
	return _lignes.any(func(l: String) -> bool: return regex.search(l) != null)


func _attendre(secondes: float) -> void:
	await create_timer(secondes).timeout


# --- Les fiches ----------------------------------------------------------------------------

func _tester_les_fiches() -> void:
	print("\n-- Les fiches --")
	Recit.oublier()
	var fautes := Recit.fautes().filter(func(f: String) -> bool: return MIENNES.any(func(m: String) -> bool: return f.begins_with(m)))
	_verifier(fautes.is_empty(), "aucune faute dans les fiches 10, 10 bis et 11 %s" % [fautes])
	for id: String in MIENNES:
		var texte := FileAccess.get_file_as_string(Recit.DOSSIER.path_join(id + ".json")).to_lower()
		var bavard := MOTS_INTERDITS.filter(func(m: String) -> bool: return m in texte)
		_verifier(bavard.is_empty(), "%s : rien de drôle, aucune mise en garde %s" % [id, bavard])
		var fiche := Recit.quete(id)
		for etape: Dictionary in fiche["etapes"]:
			if etape["type"] == "script":
				_verifier(etape.has("trace") and etape.has("exemple"), "%s/%s : un script d'étape a aussi sa trace" % [id, etape["id"]])
	var lignes: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/a_tester.json"))["listes"]["essai"]["lignes"]
	for n: String in ["10", "10b", "11"]:
		_verifier(lignes.any(func(l: Dictionary) -> bool: return l.get("commande", "") == "/histoire %s" % n), "quête %s : son bouton « À tester »" % n)
		var essai: Dictionary = Recit.trouver(n).get("a_tester", {})
		_verifier(str(essai.get("commande", "")).begins_with("/lieu ") or essai.get("lieu") is Array, "quête %s : « Y aller » emmène sur place (%s)" % [n, essai])


# --- Les deux chemins, sans scène ----------------------------------------------------------

func _nouveau(joueur) -> Deroulement:
	var d := Deroulement.new(joueur)
	d.lire_compte = func() -> Dictionary: return {}
	return d


# Joue l'étape en cours. [param payer] : payer Thibault et rebâtir l'étal ; sinon, dire non à Roland.
func _faire(d: Deroulement, payer: bool) -> void:
	var etape := d.etape_en_cours()
	match etape["type"]:
		"parler":
			d.replique(Recit.pnj_de(str(etape["qui"])))
		"tenir":
			for i in int(etape.get("quantite", 1)):
				d.sur_trace(str(etape["exemple"]))
		"choisir":
			if etape["id"] == "etal":
				d.sur_trace("[vagues] vague 10 lancée : 20 ennemis")
				_verifier(d.etape_en_cours() == etape, "une vague ne choisit pas pour lui : l'étal")
				if payer:
					d.sur_trace("[pillage] l'étal d'Isaure rebâti")
				else:
					d.replique(Recit.pnj_de("roland"))
			elif etape["id"] == "mercenaires":
				d.sur_trace("[vagues] vague 7 lancée : 20 ennemis")
				_verifier(d.etape_en_cours() == etape, "une vague ne choisit pas pour lui : les mercenaires")
				d.replique(Recit.pnj_de("thibault" if payer else "roland"))
			else:
				d.sur_trace("[histoire] passage : Thibault %s" % ("vient" if d.memoire().sait("paye:mercenaires") else "reste"))
		"script", "attendre", "aller":
			if etape.has("exemple"):
				d.sur_trace(str(etape["exemple"]))
			else:
				d.sur_position(Vector3(etape["lieu"][0], etape["lieu"][1], etape["lieu"][2]), "essai")


# La paille de Roland, puis la statue d'où part son cavalier.
func _avant_l_armee(d: Deroulement) -> void:
	d.sur_trace("[mannequin] MannequinGauche frappé : 42")
	d.sur_position(Vector3(88.0, 0.0, 21.0), "essai")


func _recharger(joueur):
	var relu := Joueur.new()
	relu.charger_dictionnaire(JSON.parse_string(JSON.stringify(joueur.vers_dictionnaire())))
	joueur.free()
	return relu


func _tester_les_chemins() -> void:
	print("\n-- Les deux chemins --")
	for payer in [true, false]:
		var joueur = Joueur.new()
		var d := _nouveau(joueur)
		var notes: Array[String] = []
		d.note.connect(notes.append)
		d.preparer(10)
		var garde := 0
		var recharge := false
		while d.quete_en_cours().get("numero", 0) in [10, 11] and garde < 40:
			garde += 1
			if not recharge and d.etape_en_cours().get("id", "") == "milieu":
				recharge = true
				var avant := [d.numero_etape(), d.lignes_du_journal()]
				joueur = _recharger(joueur)
				d = _nouveau(joueur)
				d.note.connect(notes.append)
				d.avancer()
				_verifier([d.numero_etape(), d.lignes_du_journal()] == avant, "relue au milieu des vagues : la même étape")
			var avant_etape := d.etape_en_cours()
			_faire(d, payer)
			if d.etape_en_cours() == avant_etape:
				_verifier(false, "l'étape « %s » ne finit pas" % avant_etape.get("id", "?"))
				break
		var m = joueur.histoire
		var chemin := "payés" if payer else "sans or"
		_verifier(m.sait("fait:10_les_dix_vagues") and m.sait("fait:10b_les_sept_feux") and m.sait("fait:11_la_nuit_du_grand_siege") and d.quete_en_cours().get("numero", 0) == 12,
			"%s : les quêtes 10, 10 bis et 11 s'enchaînent jusqu'à la 12" % chemin)
		_verifier(m.est_mort("thibault") != payer, "%s : Thibault %s" % [chemin, "vit" if payer else "est mort"])
		_verifier(m.est_mort("gaspard") and m.est_mort("roland") and m.sait("fait:chateau_tombe") and m.sait("fait:nom_roland"),
			"%s : Gaspard et Roland morts, le château tombé, le nom gravé" % chemin)
		_verifier(m.valeur("choix:mercenaires") == ("payes" if payer else "sans"), "%s : le choix est retenu" % chemin)
		_verifier(d.replique("pnj_maitre_d_armes") == "" and d.replique("pnj_marchand") == "", "%s : Roland et Gaspard ne parlent plus" % chemin)
		var dites := notes.filter(func(n: String) -> bool: return n.begins_with("dit : ")).size()
		var choix := notes.filter(func(n: String) -> bool: return n.begins_with("choix ")).size()
		var etapes := notes.filter(func(n: String) -> bool: return n.begins_with("étape ")).size()
		_verifier(dites >= 8 and choix == 3 and etapes >= 19 and notes.any(func(n: String) -> bool: return n == "quête 11 finie : La nuit du grand siège"),
			"%s : tout est au journal (%d phrases, %d choix, %d étapes)" % [chemin, dites, choix, etapes])
		var passe: Array = d.lignes_du_journal().filter(func(l: Dictionary) -> bool: return str(l["titre"]).begins_with("Les dix vagues"))
		_verifier(passe.size() == 1 and passe[0]["etat"] == "terminée", "%s : le journal garde le passé des dix vagues" % chemin)
		joueur.free()


# --- Les vagues, menées par dix_vagues.gd --------------------------------------------------

const FAUSSES_VAGUES := """extends Node
signal vague_finie(numero: int)
signal vague_preparee(numero: int, composition: Array)
var numero := 0
var lancees: Array = []
var compositions: Array = []
func en_cours() -> bool:
	return numero > 0
func lancer(depart := 1) -> void:
	numero = depart
	lancees.append(depart)
	var composition: Array = ["squelette_guerrier"]
	vague_preparee.emit(depart, composition)
	compositions.append(composition)
	get_node("/root/Debug").noter("vagues", "vague %d lancée : 12 ennemis" % depart)
func arreter() -> void:
	numero = 0
func finir() -> void:
	var n := numero
	get_node("/root/Debug").noter("vagues", "vague %d finie en 30 s : 12 ennemis" % n)
	vague_finie.emit(n)
"""


func _faux(source: String) -> Node:
	var script := GDScript.new()
	script.source_code = source
	script.reload()
	return script.new()


func _tester_les_vagues() -> void:
	print("\n-- Les dix vagues, en jeu --")
	var joueur := root.get_node("Joueur")
	var vagues := _faux(FAUSSES_VAGUES)
	vagues.add_to_group("vagues")
	root.add_child(vagues)
	var d := _nouveau(joueur)
	d.note.connect(func(m: String) -> void: root.get_node("Debug").noter("histoire", m))
	root.get_node("Debug").ligne_notee.connect(d.sur_trace)
	d.preparer(10)
	d.replique(Recit.pnj_de("roland"))
	_avant_l_armee(d)
	var etape := d.etape_en_cours()
	_verifier(etape.get("id", "") == "armee", "l'armée marche après Roland")
	var script: Node = DixVagues.new()
	var reglages: Dictionary = etape["reglages"].duplicate()
	reglages["premiere_pause_s"] = 0.05
	reglages["pause_s"] = 0.05
	reglages.erase("pauses_longues")
	reglages["entre_deux_phrases_s"] = 0.01
	var court := etape.duplicate()
	court["reglages"] = reglages
	root.add_child(script)
	script.commencer(d, court)
	joueur.inventaire.pieces = 1000
	var garde := 0
	var tard := {}
	while d.quete_en_cours().get("numero", 0) == 10 and str(d.etape_en_cours().get("id", "")) in DixVagues.ETAPES_DES_VAGUES and garde < 400:
		garde += 1
		await _attendre(0.1)
		if vagues.en_cours():
			vagues.finir()
		# Les vagues viennent pendant qu'il hésite : elles compteront après son choix.
		var ici := str(d.etape_en_cours().get("id", ""))
		if ici == "mercenaires" and vagues.lancees.size() >= 5:
			tard["mercenaires"] = vagues.lancees.size()
			d.replique(Recit.pnj_de("thibault"))
		elif ici == "etal" and vagues.lancees.size() >= 10 and not vagues.en_cours():
			tard["etal"] = vagues.lancees.size()
			d.replique(Recit.pnj_de("roland"))
	await _attendre(0.2)
	# La vague 10 du château appelle les dragons : la 9 revient à sa place (« remplacees » de la fiche).
	_verifier(vagues.lancees == [4, 5, 6, 7, 8, 9, 9, 11, 12, 13], "dix vagues de l'armée, de plus en plus fortes, sans les dragons : %s" % [vagues.lancees])
	_verifier(vagues.compositions.size() == 10 and "necromancien" in vagues.compositions[4] and vagues.compositions[7].count("necromancien") == 2
		and not "necromancien" in vagues.compositions[0], "des nécromanciens en plus à la cinquième et à la huitième")
	_verifier(_au_journal("\\[histoire\\] vague 5 sur 10 : en plus, necromancien"), "au journal : qui vient en plus")
	_verifier(joueur.inventaire.pieces == 500 and joueur.histoire.valeur("paye:mercenaires") == 500, "les mercenaires prennent la moitié de la bourse (%d)" % joueur.inventaire.pieces)
	_verifier(not joueur.histoire.est_mort("thibault") and str(d.etape_en_cours().get("id", "")) == "portions", "payés, Thibault revient de la brèche")
	_verifier(joueur.histoire.valeur("choix:etal") == "laisse", "l'étal laissé, dit à Roland")
	_verifier(tard.size() == 2 and _au_journal("comptée après le choix"), "les vagues sont venues pendant les deux choix, et comptent après : %s" % [tard])
	d.replique(Recit.pnj_de("gaspard"))
	for motif in ["\\[histoire\\] script « armee » lancé", "\\[histoire\\] l'armée envoie sa vague 1 sur 10", "\\[histoire\\] pause entre deux vagues",
			"\\[histoire\\] mercenaires payés : 500 pièces sur 1000", "\\[histoire\\] les dix vagues sont tenues", "\\[histoire\\] passage : Thibault vient",
			"\\[histoire\\] choix mercenaires : payes", "\\[histoire\\] choix thibault : vient",
			"\\[histoire\\] dit :  : Un cor, au loin", "\\[histoire\\] dit :  : On ramasse les flèches", "\\[histoire\\] dit :  : Plus personne ne ramasse"]:
		_verifier(_au_journal(motif), "au journal : %s" % motif)
	d.replique(Recit.pnj_de("roland"))
	_verifier(d.cle_de_l_etape() == "10b_les_sept_feux/torche", "Roland laisse le mur : la quête 10 finit, les feux commencent (%s)" % d.cle_de_l_etape())
	await _attendre(1.5)
	_verifier(not is_instance_valid(script) and _au_journal("\\[histoire\\] script « armee » arrêté"),
		"le script des vagues s'en va quand sa quête n'est plus en cours")
	root.get_node("Debug").ligne_notee.disconnect(d.sur_trace)
	vagues.queue_free()
	if is_instance_valid(script):
		script.queue_free()


# --- Avec le siège en deux temps (#1428), pour rire ----------------------------------------

const FAUSSE_COMPAGNIE := """extends Node
var reglages := {"prix": 4000}
var hommes: Array = []
func debout() -> Array:
	return hommes
func recruter() -> bool:
	if not get_node("/root/Joueur").inventaire.payer(4000):
		return false
	hommes = ["Le bouclier", "L'arc"]
	get_node("/root/Debug").noter("siège", "cinq mercenaires recrutés pour 40 argent")
	return true
"""

const FAUX_SIEGE := """extends Node
signal vague_finie(vague: int)
signal porte_cedee
var compagnie: Node
var _etape := "vagues"
var _vague := 0
var retenues := {}
var parti := false
func etape() -> String:
	return _etape
func vague() -> int:
	return _vague
func nombre_de_vagues() -> int:
	return 10
func retenir_le_depart(cle: String, _raison := "") -> void:
	retenues[cle] = true
func liberer_le_depart(cle: String) -> void:
	retenues.erase(cle)
func annoncer(n: int) -> void:
	_vague = n
	get_node("/root/Debug").noter("siège", "vague %d sur 10 : elle s'annonce, 12 ennemis" % n)
func finir(n: int) -> void:
	get_node("/root/Debug").noter("siège", "vague %d sur 10 : finie" % n)
	vague_finie.emit(n)
func ceder() -> void:
	_etape = "repli"
	porte_cedee.emit()
func partir() -> bool:
	if not retenues.is_empty() or _etape != "repli":
		return false
	parti = true
	get_node("/root/Debug").noter("siège", "départ vers la gorge : {}")
	return true
"""


func _tester_le_siege_en_deux_temps() -> void:
	print("\n-- Les dix vagues, avec le siège en deux temps --")
	_lignes.clear()  # le journal des vagues d'avant ne compte pas ici
	var joueur := root.get_node("Joueur")
	var siege := _faux(FAUX_SIEGE)
	siege.compagnie = _faux(FAUSSE_COMPAGNIE)
	siege.add_child(siege.compagnie)
	siege.add_to_group("siege_deux_temps")
	root.add_child(siege)
	var d := _nouveau(joueur)
	d.note.connect(func(m: String) -> void: root.get_node("Debug").noter("histoire", m))
	root.get_node("Debug").ligne_notee.connect(d.sur_trace)
	d.preparer(10)
	d.replique(Recit.pnj_de("roland"))
	_avant_l_armee(d)
	var script: Node = DixVagues.new()
	root.add_child(script)
	script.commencer(d, d.etape_en_cours())
	joueur.inventaire.pieces = 10000
	await _attendre(0.2)
	_verifier(not _au_journal("\\[histoire\\] l'armée envoie sa vague") and _au_journal("\\[histoire\\] les dix vagues suivent le siège en deux temps"),
		"le siège mène les vagues : l'histoire n'en lance aucune")
	for n in range(1, 4):
		siege.annoncer(n)
		siege.finir(n)
	_verifier(str(d.etape_en_cours().get("id", "")) == "mercenaires", "trois vagues du siège tenues : les mercenaires")
	d.replique(Recit.pnj_de("thibault"))
	_verifier(not siege.compagnie.debout().is_empty() and joueur.inventaire.pieces == 6000 and joueur.histoire.valeur("paye:mercenaires") == 4000,
		"parler à Thibault recrute ceux du siège (%d pièces restent)" % joueur.inventaire.pieces)
	for n in range(4, 6):
		siege.annoncer(n)
		siege.finir(n)
	siege.ceder()
	await _attendre(0.2)
	_verifier(str(d.etape_en_cours().get("id", "")) == "portions" and not joueur.histoire.est_mort("thibault"),
		"la grande porte cède : la chute, Thibault revient avec les mercenaires debout")
	d.replique(Recit.pnj_de("gaspard"))
	_verifier(siege.retenues.has("quete_10") and not siege.partir(), "le départ attend que Roland ait laissé le mur")
	d.replique(Recit.pnj_de("roland"))
	await _attendre(0.2)
	_verifier(not siege.retenues.has("quete_10"), "Roland a laissé le mur : la quête 10 ne retient plus le départ")
	_poser_les_scripts(d)
	d.relancer()
	_verifier(siege.retenues.has("quete_10b") and not siege.partir(), "tant que les feux attendent, le départ attend aussi")
	for i in 3:
		d.finir_etape()
	await _attendre(1.5)
	_verifier(d.cle_de_l_etape() == "10b_les_sept_feux/repli" and not siege.retenues.has("quete_10b"), "les feux pris, il reste le repli")
	d.finir_etape("repli")
	await _attendre(1.2)
	_verifier(d.cle_de_l_etape() == "11_la_nuit_du_grand_siege/defile" and siege.retenues.has("quete_11") and not siege.partir(), "sur la route de la gorge, le départ attend encore")
	for etape_de_route: String in ["defile", "gue", "village", "abbaye"]:
		d.finir_etape(etape_de_route)
	await _attendre(15.0)
	_verifier(siege.retenues.is_empty() and siege.parti, "la route faite, le siège part tout seul vers la gorge")
	for motif in ["\\[histoire\\] passage : vague 3 sur 10 tenue \\(vague 3 du siège\\)", "\\[histoire\\] la grande porte a cédé",
			"\\[histoire\\] passage : vague 10 sur 10 tenue \\(la porte a cédé\\)", "\\[histoire\\] mercenaires du siège recrutés par Thibault",
			"\\[histoire\\] à la dixième : 2 mercenaires du siège debout", "\\[histoire\\] choix mercenaires : payes"]:
		_verifier(_au_journal(motif), "au journal : %s" % motif)
	root.get_node("Debug").ligne_notee.disconnect(d.sur_trace)
	if is_instance_valid(script):
		script.queue_free()
	siege.queue_free()
	await _attendre(0.1)


# Les scripts que demande l'histoire, comme histoire.gd ; chacun s'en va de lui-même.
func _poser_les_scripts(d: Deroulement) -> void:
	d.script_demande.connect(func(etape: Dictionary) -> void:
		var script: Node = load(str(etape["script"])).new()
		root.add_child(script)
		script.commencer(d, etape))


# --- Les sept feux (quête 10 bis) ----------------------------------------------------------

const FAUX_LIEU := """extends Node3D
var id := "feux"
var etape := "allumage"
var buchers: Array = []
func allumes() -> int:
	return buchers.filter(func(b: Dictionary) -> bool: return b["allume"]).size()
func passer_a(voulue: String) -> void:
	etape = voulue
	for b: Dictionary in buchers:
		b["allume"] = false
"""


# Un lieu pour rire : les feux déjà pris par jeu s'éteignent une fois, puis chacun compte.
func _tester_les_feux() -> void:
	print("\n-- Les sept feux, un lieu pour rire --")
	_lignes.clear()
	var joueur := root.get_node("Joueur")
	var lieu := _faux(FAUX_LIEU)
	for i in 7:
		lieu.buchers.append({"allume": true, "global_position": Vector3(1000.0, 0.0, 0.0)})
	lieu.add_to_group(&"lieux_vivants")
	root.add_child(lieu)
	var d := _nouveau(joueur)
	d.note.connect(func(m: String) -> void: root.get_node("Debug").noter("histoire", m))
	_poser_les_scripts(d)
	d.preparer("10b")
	await _attendre(1.2)
	_verifier(lieu.allumes() == 0 and lieu.etape == "veille" and _au_journal("\\[histoire\\] les feux d'alarme : 7 brûlaient déjà"),
		"allumés avant l'heure, la pluie les a éteints")
	_verifier(d.cle_de_l_etape() == "10b_les_sept_feux/torche", "et la quête commence au premier")
	lieu.buchers[0]["allume"] = true
	await _attendre(1.2)
	_verifier(d.cle_de_l_etape() == "10b_les_sept_feux/colline", "le premier pris : la colline tenue (%s)" % d.cle_de_l_etape())
	d.relancer()
	await _attendre(1.2)
	_verifier(lieu.allumes() == 1, "la carte rouverte n'éteint rien une deuxième fois")
	for i in range(1, 6):
		lieu.buchers[i]["allume"] = true  # deux étapes d'un coup : aucune ne reste derrière
	await _attendre(2.5)
	_verifier(d.cle_de_l_etape() == "10b_les_sept_feux/repli", "les autres pris d'avance : il ne reste que le repli (%s)" % d.cle_de_l_etape())
	d.finir_etape("repli")  # y arriver à pied : _tester_les_feux_en_jeu()
	_verifier(d.quete_en_cours().get("numero", 0) == 11, "la porte de guerre finit la quête")
	for motif in ["quête 10 bis commencée : Les sept feux", "passage : feu 1 pris", "passage : feu 2 pris", "passage : feu 6 pris", "quête 10 bis finie : Les sept feux"]:
		_verifier(_au_journal("\\[histoire\\] " + motif), "au journal : %s" % motif)
	d.preparer(1)  # ses scripts s'en vont avec la quête
	await _attendre(1.2)
	lieu.queue_free()
	await _attendre(0.1)


# La colline laissée : resté au pied du bûcher, ou parti à la porte de guerre. La quête continue.
func _tester_les_feux_laisses() -> void:
	print("\n-- Les feux qu'on laisse --")
	var joueur := root.get_node("Joueur")
	var reglages: Dictionary = Recit.trouver("10b")["etapes"][1]["reglages"]
	var temps: Variant = reglages["laisse_apres_s"]
	_verifier(float(temps) >= 180.0, "il a le temps d'essayer (%d s au pied du bûcher)" % temps)
	reglages["laisse_apres_s"] = 1.0
	for comment: String in ["au pied du bûcher", "il est à la porte de guerre"]:
		_lignes.clear()
		var lieu := _faux(FAUX_LIEU)
		for i in 7:
			lieu.buchers.append({"allume": i == 0, "global_position": Vector3(40.0, 0.0, 72.0)})
		lieu.add_to_group(&"lieux_vivants")
		root.add_child(lieu)
		var heros := CharacterBody3D.new()
		heros.add_to_group("joueur")
		root.add_child(heros)
		heros.global_position = Vector3(300.0, 0.0, 300.0)
		var d := _nouveau(joueur)
		d.note.connect(func(m: String) -> void: root.get_node("Debug").noter("histoire", m))
		d.script_demande.connect(func(etape: Dictionary) -> void:
			var script: Node = load(str(etape["script"])).new()
			root.add_child(script)
			script.commencer(d, etape))
		d.preparer("10b")
		joueur.histoire.noter("vu:feux_eteints")
		d.finir_etape("torche")
		await _attendre(2.0)
		_verifier(d.cle_de_l_etape() == "10b_les_sept_feux/colline", "loin de tout, la colline attend")
		heros.global_position = Vector3(45.0, 0.0, 75.0) if comment == "au pied du bûcher" else Vector3(-75.0, 0.0, -200.0)
		await _attendre(3.5)
		_verifier(_au_journal("passage : feu 2 laissé : .*" + comment) and _au_journal("passage : feu 6 laissé"), "%s : la chaîne est coupée" % comment)
		_verifier(joueur.histoire.sait("perdu:feux") and str(d.cle_de_l_etape()) in ["10b_les_sept_feux/repli", "11_la_nuit_du_grand_siege/defile"], "la quête continue (%s)" % d.cle_de_l_etape())
		_verifier(_au_journal("dit :  : Personne, au loin, ne verra rien") and not _au_journal("dit :  : Un feu répond"), "ce qui est dit va avec ce qui s'est passé")
		d.preparer(1)
		await _attendre(1.2)
		heros.free()
		lieu.free()
	reglages["laisse_apres_s"] = temps


# La vraie carte : /histoire 10b, un pilote aux vraies touches, la partie écrite et relue au milieu.
func _tester_les_feux_en_jeu() -> void:
	print("\n-- Les sept feux, sur la carte d'essai --")
	_lignes.clear()
	var auto := root.get_node("Sauvegarde")
	for reste in [COPIE, COPIE + ".precedent"]:
		DirAccess.remove_absolute(reste)
	auto.chemin = COPIE
	var pilote := await _ouvrir_les_feux()
	root.get_node("Histoire")._commande({"numero": "10b"})
	var d = root.get_node("Histoire").deroulement
	_verifier(d.cle_de_l_etape() == "10b_les_sept_feux/torche", "le bouton mène au début : %s" % d.cle_de_l_etape())
	_equiper()
	_verifier(await _piloter(pilote, "carrefour"), "la torche, le premier feu, puis la colline prise à ses deux gardes (%s)" % d.cle_de_l_etape())
	_verifier(auto._sauvegarder_partie(), "la partie s'écrit au milieu")
	pilote = await _ouvrir_les_feux()
	d = root.get_node("Histoire").deroulement
	var lieu := LieuVivant.trouver(self, "feux")
	_verifier(d.cle_de_l_etape() == "10b_les_sept_feux/carrefour" and lieu.allumes() >= 2, "rouverte : la même étape, %d feux brûlent encore" % lieu.allumes())
	_verifier(await _piloter(pilote, "repli"), "le bois mouillé prend (%s)" % d.cle_de_l_etape())
	var porte := Vector3(-75.0, 0.0, -203.0)
	for i in 60 * 60:
		if d.quete_en_cours().get("numero", 0) == 11:
			break
		pilote._courir_a(porte, 3.0)
		await physics_frame
	pilote.lacher_tout()
	if d.quete_en_cours().get("numero", 0) != 11:  # où il s'est arrêté, et pourquoi
		var heros: CharacterBody3D = current_scene.get_node("Player")
		print("   arrêté en %s, vitesse %s, au sol %s, agit %s, pause %s\n      %s" % [heros.global_position.snappedf(0.1), heros.get_real_velocity().snappedf(0.1),
			heros.is_on_floor(), heros.can_process(), paused, "\n      ".join(_lignes.slice(-25))])
	_verifier(d.quete_en_cours().get("numero", 0) == 11 and root.get_node("Joueur").histoire.sait("fait:10b_les_sept_feux"), "à la porte de guerre, la quête finit et la nuit commence")
	_verifier(_au_journal("\\[lieu\\] feux : feu 2 allumé") and _au_journal("\\[histoire\\] passage : feu 6 pris"), "chaque feu au journal")
	await _tester_la_route_en_jeu(d, pilote)
	auto.actif = false
	DirAccess.remove_absolute(COPIE)


# De la porte de guerre au village, par le gué, à pied, par le vrai pays ; puis le vrai départ.
const ROUTE := {
	"defile": [[-75, -221], [-67, -241], [-58, -259], [-63, -279], [-75, -297], [-77, -318]],
	"gue": [[-74, -336], [-66, -348]],
	"village": [[-30, -352], [20, -356], [70, -362], [105, -365]],
}


# Tout droit, avec les vraies touches : la carte des chemins de la carte d'essai s'arrête à la porte.
func _marcher_vers(pilote: PiloteFeux, point: Vector3) -> bool:
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var vers := (point - heros.global_position) * Vector3(1, 0, 1)
	if vers.length() < 2.5:
		return true
	heros.cap = atan2(vers.x, vers.z)
	pilote.tenir("avancer", true)
	var allure := heros.get_real_velocity()
	if Vector2(allure.x, allure.z).length() < 1.0 and heros.is_on_floor():
		pilote.tenir("sauter", Engine.get_physics_frames() % 30 < 5)
	return false


func _tester_la_route_en_jeu(d, pilote: PiloteFeux) -> void:
	print("\n-- La route de la gorge, sur la carte d'essai --")
	var joueur := root.get_node("Joueur")
	joueur.personnage.immortel = true
	for id in ["pain", "fromage"]:
		joueur.inventaire.ajouter(id, 1)
	var pains: int = joueur.inventaire.compter("pain")
	# Le pays derrière la porte se prépare à la vraie heure, l'essai court plus vite : on l'attend.
	var pays := get_first_node_in_group("pays_voisins")
	var fin := Time.get_ticks_msec() + 120000
	while not pays.est_la() and Time.get_ticks_msec() < fin:
		OS.delay_msec(5)
		await physics_frame
	_verifier(pays.est_la(), "le pays est posé derrière la porte de guerre")
	for etape: String in ROUTE:
		_verifier(d.cle_de_l_etape() == "11_la_nuit_du_grand_siege/" + etape, "étape « %s » (%s)" % [etape, d.cle_de_l_etape()])
		var images := 0
		for point: Array in ROUTE[etape]:
			while str(d.etape_en_cours().get("id", "")) == etape and images < 60 * 60 and not _marcher_vers(pilote, Vector3(point[0], 0.0, point[1])):
				images += 1
				await physics_frame
		pilote.lacher_tout()
		_verifier(str(d.etape_en_cours().get("id", "")) != etape, "« %s » faite à pied en %d s, en %s" % [etape, images / 60.0, current_scene.get_node("Player").global_position.round()])
	_verifier(joueur.inventaire.compter("pain") == pains - 1 and joueur.histoire.sait("paye:portions"), "une portion de chaque est laissée au gué (pain : %d, puis %d)" % [pains, joueur.inventaire.compter("pain")])
	_verifier(_lignes.filter(func(l: String) -> bool: return "figurant posé : captif_du_nord" in l).size() == 3, "trois réfugiés autour du feu")
	var enfouis := current_scene.get_children().filter(func(n: Node) -> bool: return n.name == "FeuDuGue" or "Figurant_captif" in str(n.name)).filter(func(n: Node3D) -> bool:
		var touche := n.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(n.global_position + Vector3.UP * 3.0, n.global_position + Vector3.DOWN * 3.0, 1))
		return touche.is_empty() or absf(touche["position"].y - n.global_position.y) > 0.25)
	_verifier(enfouis.is_empty(), "ils ont les pieds au sol, et le feu aussi %s" % [enfouis.map(func(n: Node3D) -> Vector3: return n.global_position)])
	_verifier(d.cle_de_l_etape() == "11_la_nuit_du_grand_siege/abbaye", "puis l'abbaye, dont les morts sont à test_lieux_relies.gd (%s)" % d.cle_de_l_etape())
	d.finir_etape("abbaye")
	for i in 60 * 40:
		if str(d.etape_en_cours().get("id", "")) == "nuit":
			break
		await physics_frame
	_verifier(d.cle_de_l_etape() == "11_la_nuit_du_grand_siege/nuit" and _au_journal("il part de essai pour grand_siege"), "de là, la nuit de la gorge commence (%s)" % d.cle_de_l_etape())


const COPIE := "user://test_histoire_acte2b.json"


func _ouvrir_les_feux() -> PiloteFeux:
	var auto := root.get_node("Sauvegarde")
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	auto.demarrer()
	change_scene_to_file("res://scenes/essai.tscn")
	for i in 120:
		await physics_frame
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	var lieu := LieuVivant.trouver(self, "feux")
	for i in 60 * 60:
		if Navigation.pour(lieu).est_prete():
			break
		await physics_frame
	return PiloteFeux.new(current_scene.get_node("Player"), lieu)


# Une pièce peu commune à son niveau à chaque emplacement : le héros pour lequel les gardes sont réglés.
func _equiper() -> void:
	var joueur := root.get_node("Joueur")
	var niveau: int = joueur.personnage.obtenir_niveau()
	for emplacement in Catalogue.lister_emplacements():
		var pieces := Catalogue.filtrer_objets(func(o) -> bool: return o["emplacement"] == emplacement["accepte"] and int(o["armure"]) > 0)
		pieces.sort_custom(func(a, b) -> bool: return int(a["armure"]) > int(b["armure"]))
		var id: String = {"arme": "epee", "bouclier": "ecu"}.get(emplacement["id"], pieces[0]["id"] if not pieces.is_empty() else "")
		if id != "":
			var cle := Butin.cle(id, "peu_commun", niveau)
			joueur.inventaire.ajouter(cle, 1)
			joueur.equiper(emplacement["id"], cle)
	joueur.personnage.restaurer_tout()


# Le pilote joue jusqu'à l'étape [param voulue], cinq minutes au plus. Le héros ne peut pas mourir : le
# combat des gardes est jugé par test_lieu_feux, ici c'est l'histoire. Sa vie la plus basse est dite.
func _piloter(pilote: PiloteFeux, voulue: String) -> bool:
	var d = root.get_node("Histoire").deroulement
	var perso: Personnage = root.get_node("Joueur").personnage
	perso.immortel = true
	var plus_bas := 1.0
	for i in 60 * 300:
		if i == 60 * 120:  # deux minutes : le combat n'est pas jugé ici, ses gardes s'en vont
			print("   deux minutes sur la colline : les gardes s'en vont, pour la suite de l'essai")
			for garde: Variant in pilote._gardes():
				garde.queue_free()
		plus_bas = minf(plus_bas, float(perso.obtenir_pv()) / perso.obtenir_pv_max())
		if str(d.etape_en_cours().get("id", "")) == voulue:
			pilote.lacher_tout()
			print("   jusqu'à « %s » : %d s, vie la plus basse %d %%" % [voulue, i / 60.0, roundi(plus_bas * 100.0)])
			return true
		pilote.jouer()
		await physics_frame
	pilote.lacher_tout()
	return false


# Le haut plateau, loin de la route : une phrase la première fois, puis plus rien.
func _tester_les_paroles_du_pays() -> void:
	print("\n-- Les paroles du pays --")
	_lignes.clear()
	var pays := Node3D.new()
	pays.position = Vector3(165.0, 0.0, -715.0)  # pays_voisin.json, « decalage »
	pays.add_to_group(&"pays_voisins")
	root.add_child(pays)
	var heros := CharacterBody3D.new()
	heros.add_to_group("joueur")
	root.add_child(heros)
	var d := _nouveau(root.get_node("Joueur"))
	d.note.connect(func(m: String) -> void: root.get_node("Debug").noter("histoire", m))
	d.preparer(11)
	var decor: Dictionary = Recit.par_numero(11)["decor"][0]
	_verifier(d.verifie(decor["si"]), "les feux pris, le pays parle")
	for fois in 2:
		var paroles: Node = load(str(decor["script"])).new()
		root.add_child(paroles)
		paroles.poser(d, decor)
		heros.global_position = Vector3(0.0, 0.0, 0.0)
		await _attendre(0.7)
		if fois == 0:
			_verifier(not _au_journal("Le haut plateau"), "de loin, rien")
		heros.global_position = Vector3(55.0, 0.0, -905.0)
		await _attendre(0.7)
		paroles.queue_free()
	_verifier(_lignes.filter(func(l: String) -> bool: return "dit :  : Le haut plateau" in l).size() == 1, "sur le haut plateau, sa phrase, une seule fois")
	heros.queue_free()
	pays.queue_free()
	await _attendre(0.1)


# --- La nuit, regardée par nuit_de_la_gorge.gd ---------------------------------------------

const FAUX_DEFENSEUR := """extends Node3D
signal tombe
signal releve
var releves := 0
func relever() -> void:
	releves += 1
"""

const FAUSSE_SUITE := """extends Node3D
var mur_tombe := false
"""

const FAUSSE_NUIT := """extends Node3D
signal acte_change(acte: int)
var heure := 120.0
var defenseurs: Array[Node3D] = []
var poterne: Node3D
var suite: Node3D
func vraie_mort() -> bool:
	return true
func en_cours() -> bool:
	return true
func hauteur(_x: float, _z: float) -> float:
	return 0.0
"""

const FAUSSE_POTERNE := """extends Node3D
var ouverte := false
func basculer() -> bool:
	ouverte = not ouverte
	return true
"""


func _tester_la_nuit() -> void:
	print("\n-- La nuit de la gorge, en jeu --")
	var joueur := root.get_node("Joueur")
	var d := _nouveau(joueur)
	d.note.connect(func(m: String) -> void: root.get_node("Debug").noter("histoire", m))
	d.preparer(11)
	for avant: String in ["defile", "gue", "village", "abbaye"]:
		d.finir_etape(avant)
	joueur.histoire.noter("paye:mercenaires", 300)
	d.sur_trace("[carte] il part de essai pour grand_siege, avec sa partie")
	var etape := d.etape_en_cours()
	_verifier(etape.get("id", "") == "nuit", "la route mène à la nuit")
	var scene := Node3D.new()
	scene.set_script(_script_avec("extends Node3D\nvar nuit: Node3D\n"))
	root.add_child(scene)
	current_scene = scene
	var nuit: Node3D = _faux(FAUSSE_NUIT)
	nuit.poterne = _faux(FAUSSE_POTERNE)
	nuit.suite = _faux(FAUSSE_SUITE)
	nuit.add_child(nuit.poterne)
	nuit.add_child(nuit.suite)
	for i in 3:
		var homme: Node3D = _faux(FAUX_DEFENSEUR)
		nuit.add_child(homme)
		nuit.defenseurs.append(homme)
	scene.add_child(nuit)
	scene.nuit = nuit
	var heros := CharacterBody3D.new()
	heros.add_to_group("joueur")
	scene.add_child(heros)
	var script: Node = NuitDeLaGorge.new()
	var reglages: Dictionary = etape["reglages"].duplicate()
	for cle in ["relever_s", "gaspard_apres_s", "gaspard_tombe_s", "entre_deux_phrases_s"]:
		reglages[cle] = 0.05
	var court := etape.duplicate()
	court["reglages"] = reglages
	root.add_child(script)
	# D'abord sans la nuit : la partie rouverte sur sa carte, le jeu fermé dans la gorge.
	reglages["retour_s"] = 0.05
	scene.remove_child(nuit)
	scene.nuit = null
	var departs := [0]
	script.repartir = func() -> bool:
		departs[0] += 1
		scene.add_child(nuit)
		scene.nuit = nuit
		return true
	script.commencer(d, court)
	await _attendre(0.5)
	_verifier(departs[0] == 1 and script.nuit == nuit, "rouverte ailleurs, la partie repart d'elle-même dans la gorge, une fois (%d)" % departs[0])
	await _attendre(0.3)
	nuit.defenseurs[0].tombe.emit()
	nuit.acte_change.emit(2)  # le bélier
	await _attendre(0.5)
	_verifier(nuit.defenseurs[0].releves == 1, "un mercenaire relève le défenseur tombé")
	_verifier(nuit.poterne.ouverte and joueur.histoire.est_mort("gaspard"), "Gaspard ouvre la poterne de l'intérieur, et ne revient pas")
	nuit.suite.mur_tombe = true
	await _attendre(0.2)
	var personnage = joueur.personnage
	personnage.modifier_pv(-personnage.obtenir_pv() + roundi(personnage.obtenir_pv_max() * 0.2))
	await _attendre(0.2)
	_verifier(joueur.histoire.est_mort("roland") and personnage.obtenir_pv() >= roundi(personnage.obtenir_pv_max() * 0.55),
		"Roland prend le coup : le héros se relève (%d / %d)" % [personnage.obtenir_pv(), personnage.obtenir_pv_max()])
	await _attendre(1.0)
	for motif in ["\\[histoire\\] la nuit de la gorge : l'histoire la suit", "\\[histoire\\] dans la gorge : mercenaires payés",
			"\\[histoire\\] un mercenaire relève un défenseur", "\\[histoire\\] Gaspard ouvre la poterne de l'intérieur",
			"\\[histoire\\] figurant posé : pnj_marchand", "\\[histoire\\] Gaspard ne se relève pas", "\\[histoire\\] le mur tombe : les mercenaires s'en vont",
			"\\[histoire\\] Roland prend le coup destiné au héros", "\\[histoire\\] dit : roland : Reste près de moi",
			"\\[histoire\\] dit : gaspard : Mon fils"]:
		_verifier(_au_journal(motif), "au journal : %s" % motif)
	root.get_node("Debug").noter("siege", "6:00 l'aube : la nuit est tenue")
	d.sur_trace("[siege] 6:00 l'aube : la nuit est tenue")
	_verifier(d.etape_en_cours().get("id", "") == "coffre" and _au_journal("dit : draugr : Ce n'est pas vous qu'il veut"),
		"l'aube : le seigneur draugr parle, un coffre attend")
	script.queue_free()
	_scene_nuit = scene


var _scene_nuit: Node3D


func _script_avec(source: String) -> GDScript:
	var script := GDScript.new()
	script.source_code = source
	script.reload()
	return script


# La nuit pose son coffre quatorze secondes après l'aube : l'étape l'attend, puis attend qu'on l'ouvre.
func _tester_le_coffre_qui_tarde(d: Deroulement) -> void:
	var avant := current_scene
	var scene: Node3D = _script_avec("extends Node3D\nvar nuit: Node3D\n").new()
	root.add_child(scene)
	current_scene = scene
	scene.nuit = _script_avec("extends Node3D\nvar coffre: Node3D\nvar reglages := {\"recompense\": {\"apres_s\": 14}}\n").new()
	scene.add_child(scene.nuit)
	var script: Node = CoffreDuMatin.new()
	root.add_child(script)
	script.set_physics_process(false)
	script.commencer(d, d.etape_en_cours())
	for i in 14:
		script._physics_process(1.0)
	_verifier(d.etape_en_cours().get("id", "") == "coffre", "quatorze secondes sans coffre : il peut encore venir, on l'attend")
	scene.nuit.coffre = _script_avec("extends Node3D\nvar _vide := false\n").new()
	scene.nuit.add_child(scene.nuit.coffre)
	for i in 60:
		script._physics_process(1.0)
	_verifier(d.etape_en_cours().get("id", "") == "coffre", "il est là, plein : l'étape attend qu'on l'ouvre")
	scene.nuit.coffre._vide = true
	script._physics_process(1.0)
	_verifier(d.etape_en_cours().get("id", "") == "roland", "vidé : la suite (%s)" % d.etape_en_cours().get("id", ""))
	script.queue_free()
	current_scene = avant
	scene.queue_free()
	await process_frame


# --- La pierre, graver.gd ------------------------------------------------------------------

func _tester_la_pierre() -> void:
	print("\n-- Le nom de Roland --")
	var joueur := root.get_node("Joueur")
	var d := _nouveau(joueur)
	d.note.connect(func(m: String) -> void: root.get_node("Debug").noter("histoire", m))
	var sauvegarde := root.get_node("Sauvegarde")
	var mur_avant := Compte.mur(sauvegarde.compte).size()
	d.preparer(11)
	for avant: String in ["defile", "gue", "village", "abbaye", "route", "nuit"]:
		d.finir_etape(avant)
	await _tester_le_coffre_qui_tarde(d)
	d.preparer(11)
	for avant: String in ["defile", "gue", "village", "abbaye", "route", "nuit"]:
		d.finir_etape(avant)
	var coffre: Node = CoffreDuMatin.new()
	root.add_child(coffre)
	coffre.commencer(d, d.etape_en_cours())
	coffre._sans = 5.8
	await _attendre(0.5)
	_verifier(d.cle_de_l_etape() == "11_la_nuit_du_grand_siege/roland" and _au_journal("passage : coffre de l'aube, aucun coffre ici"), "sans coffre sur la carte, l'étape n'attend pas")
	var etape := d.etape_en_cours()
	var script: Node = Graver.new()
	var reglages: Dictionary = etape["reglages"].duplicate()
	reglages["graver_s"] = 0.1
	var court := etape.duplicate()
	court["reglages"] = reglages
	root.add_child(script)
	script.commencer(d, court)
	await _attendre(0.2)
	var pierre := _scene_nuit.get_node_or_null("PierreDeRoland") as Node3D
	_verifier(pierre != null, "une pierre attend devant le héros")
	if pierre != null:
		var heros := get_first_node_in_group("joueur") as Node3D
		heros.global_position = pierre.global_position
	root.get_node("Debug").ligne_notee.connect(d.sur_trace)
	await _attendre(0.4)
	var mur := Compte.mur(sauvegarde.compte)
	_verifier(mur.size() == mur_avant + 1 and mur[-1]["nom"] == "Roland" and mur[-1]["quoi"] == "roland", "le nom de Roland est sur le mur des noms du compte")
	_verifier(d.quete_en_cours().get("numero", 0) == 12, "la quête 11 est finie")
	_verifier(_au_journal("\\[histoire\\] le héros grave le nom de Roland") and _au_journal("\\[histoire\\] retour de la gorge dans"),
		"au journal : le nom gravé, le retour")
	root.get_node("Debug").ligne_notee.disconnect(d.sur_trace)
	script.queue_free()


# Le héros en haut d'un escalier, contre un mur, au bord du vide : la pierre est au sol, dehors du
# mur, et on y va. Elle flottait au-dessus de l'escalier de la cour haute (graver.gd).
func _tester_la_place_de_la_pierre() -> void:
	var lui := CharacterBody3D.new()
	_scene_nuit.add_child(lui)
	var cas := {
		"en haut d'un escalier": [[Vector3(0, -1, 4), Vector3(12, 2, 8)], [Vector3(0, -2.0, -1), Vector3(12, 2, 2)],
			[Vector3(0, -3.0, -3), Vector3(12, 2, 2)], [Vector3(0, -4.0, -7), Vector3(12, 2, 6)]],
		"devant un mur": [[Vector3(0, -1, 0), Vector3(20, 2, 20)], [Vector3(0, 2, -4), Vector3(20, 4, 3)]],
		"au bord du vide": [[Vector3(0, -1, 4), Vector3(12, 2, 9)]],
	}
	var rang := 0
	for ou: String in cas:
		rang += 1
		var milieu := Vector3(300.0 * rang, 50.0, 300.0)
		for bloc: Array in cas[ou]:
			var corps := StaticBody3D.new()
			var forme := CollisionShape3D.new()
			var boite := BoxShape3D.new()
			boite.size = bloc[1]
			forme.shape = boite
			corps.add_child(forme)
			_scene_nuit.add_child(corps)
			corps.global_position = milieu + bloc[0]
		lui.global_transform = Transform3D(Basis.IDENTITY, milieu + Vector3(0, 0, 0.6))  # tourné vers -z
		for i in 3:
			await physics_frame
		var script: Node = Graver.new()
		script.set_physics_process(false)
		root.add_child(script)
		script.reglages = {"devant_m": 4.0}
		script._poser_la_pierre(lui)
		var la: Vector3 = script._pierre.global_position
		var espace := _scene_nuit.get_world_3d().direct_space_state
		var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(la + Vector3.UP * 0.3, la + Vector3.DOWN * 20.0))
		_verifier(not sol.is_empty() and absf(sol["position"].y - la.y) < 0.05, "%s : la pierre est posée au sol (%s du héros)" % [ou, (la - lui.global_position).snappedf(0.1)])
		var point := PhysicsPointQueryParameters3D.new()
		point.position = la + Vector3.UP
		_verifier(espace.intersect_point(point).is_empty(), "%s : la pierre n'est pas dans un mur" % ou)
		_verifier(absf(la.y - lui.global_position.y) <= 2.0 and la.distance_to(lui.global_position) <= 4.6,
			"%s : la pierre est à portée du héros" % ou)
		script._pierre.free()
		script.free()
	lui.free()


# --- Qui vend, qui entraîne ----------------------------------------------------------------

func _tester_apres_la_nuit() -> void:
	print("\n-- Après la nuit --")
	var m = (load("res://scripts/histoire/memoire_du_monde.gd") as GDScript).new()
	_verifier(ApresLaNuit.voulu(m) == "", "avant la nuit : chacun à sa place")
	m.noter("mort:gaspard")
	m.noter("mort:roland")
	_verifier(ApresLaNuit.voulu(m) == "isaure+thibault", "Thibault vivant : Isaure vend ses armures, il entraîne")
	m.noter("mort:thibault")
	_verifier(ApresLaNuit.voulu(m) == "isaure", "Thibault mort : Isaure vend ses armures, personne n'entraîne")
	var avant_la_gorge = (load("res://scripts/histoire/memoire_du_monde.gd") as GDScript).new()
	avant_la_gorge.noter("mort:thibault")
	_verifier(ApresLaNuit.voulu(avant_la_gorge) == "isaure", "Thibault mort dans la brèche, Gaspard encore là : Isaure vend déjà ses armures")
	var joueur := root.get_node("Joueur")
	joueur.histoire.charger_dictionnaire({"faits": {"mort:gaspard": true, "mort:roland": true}})
	var veilleur: Node = ApresLaNuit.new()
	root.add_child(veilleur)
	veilleur.appliquer()
	var rayons: Dictionary = Catalogue.reglages_marchand()["rayons"]
	var thibault := Catalogue.obtenir_pnj(ApresLaNuit.THIBAULT)
	_verifier("equipement" in rayons.get(ApresLaNuit.ISAURE) and "arme" in rayons.get(ApresLaNuit.ISAURE) and thibault.get("maitre_d_armes", false) and not thibault.get("marchand", true),
		"le catalogue suit : Isaure vend les armures, Thibault est maître d'armes")
	_verifier(Marchand.vendeur_de("sac_64") == ApresLaNuit.ISAURE and Marchand.vendeur_de("potion_vie") == "pnj_marchand",
		"le sac de Thibault se vend chez Isaure ; les potions restent à l'étal de Gaspard, qu'elle a repris")
	joueur.histoire.charger_dictionnaire({})
	veilleur.appliquer()
	_verifier("equipement" not in rayons.get(ApresLaNuit.ISAURE) and Catalogue.obtenir_pnj(ApresLaNuit.THIBAULT).get("marchand", false),
		"un autre héros : tout redevient comme avant")
	_verifier(_au_journal("\\[histoire\\] après la nuit : Isaure vend les armures de Thibault, il entraîne") and _au_journal("\\[histoire\\] après la nuit : chacun à sa place"),
		"au journal : qui vend, qui entraîne")
	veilleur.free()
