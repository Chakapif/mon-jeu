extends SceneTree
## =============================================================================
## test_lieu_orages.gd — Le cercle des orages : la foudre n'obéit qu'au fer
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_orages.gd
##   ... -- seulement=combats     une seule partie (voir PARTIES)
## Affiche « DUREE PILOTE » : le temps d'un combat gagné par le pilote.

const Pilote := preload("res://scripts/lieux/orages/pilote_orages.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const Butin := preload("res://scripts/butin.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const LIEU := "res://scenes/essais/cercle_des_orages.tscn"
const PARTIES := ["cartes", "seule", "loin", "ricoche", "signe", "genou", "charge", "revers", "touche", "plantee", "imprudent", "jette", "fente", "quitte", "vague", "calme", "mort", "combats", "fautifs"]
const PAS := 1.0 / 60.0

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _heros: CharacterBody3D
var _combat: Node
var _lieu: Node3D
var _lui: CharacterBody3D
var _faits: Array[String] = []
var _facons: Node


var _parties := {"epee": 5, "arc": 5, "tisseombre": 5}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le cercle des orages ===")
	var choix := PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("seulement="):
			choix = Array(argument.trim_prefix("seulement=").split(","))
		if argument.begins_with("parties="):  # « epee:2,tisseombre:3 » : ces façons-là, tant de parties
			_parties.clear()
			for mot: String in argument.trim_prefix("parties=").split(","):
				_parties[mot.get_slice(":", 0)] = int(mot.get_slice(":", 1))
	if "cartes" in choix:
		_cartes()
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.obtenir_pnj("gardien_orages")["niveaux_donnes"] = 0  # tous les combats au même niveau
	root.get_node("Joueur").reinitialiser()
	_monde = Node3D.new()
	root.add_child(_monde)
	_poser_le_sol()
	_heros = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_heros)
	_combat = _heros.get_node("CombatJoueur")
	_equiper()
	await _attendre(0.2)
	for partie: String in choix:
		if partie == "cartes":
			continue
		print("--- ", partie)
		await call("_" + partie)
	Pilote.tout_relacher()
	_monde.free()
	Catalogue.choisir_reglages("")
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


# --- Outils ---------------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _attendre(duree: float) -> void:
	for i in maxi(roundi(duree / PAS), 1):
		await physics_frame


func _jusqu_a(condition: Callable, limite: float) -> float:
	var temps := 0.0
	while not condition.call() and temps < limite:
		await physics_frame
		temps += PAS
	return temps


func _poser_le_sol() -> void:
	var fiche := LieuVivant.lire("orages")
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(320.0, 2.0, 320.0)
	sol.add_child(forme)
	sol.position = Vector3(fiche["x"], -1.0, fiche["z"])
	_monde.add_child(sol)


func _equiper() -> void:
	var joueur := root.get_node("Joueur")
	joueur.personnage.gagner_niveaux(4)
	var rarete := RegleDegats.rarete_de_reference("gardien_orages", "gardien")
	for id: String in ["epee", "casque", "collier", "epaulieres", "cape", "cuirasse", "brassards", "gantelets",
			"ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit"]:
		var objet: String = Butin.cle(id, rarete, 5)
		joueur.inventaire.ajouter(objet, 1)
		joueur.equiper(Catalogue.obtenir_objet(id).get("emplacement", ""), objet)


func _neuf(graine := 1, etape := "") -> void:
	Pilote.tout_relacher()
	if is_instance_valid(_lieu):
		_lieu.free()
	var porteur := _heros.get_node_or_null(Porteur.NOM)
	if porteur != null:
		porteur.free()
	root.get_node("Sauvegarde").lieux.clear()
	if etape != "":
		root.get_node("Sauvegarde").lieux["orages"] = {"etape": etape, "memoire": {}}
	_combat.interrompre()
	_combat._recharges.clear()
	root.get_node("Joueur").personnage.restaurer_tout()
	_faits.clear()
	var fiche := LieuVivant.lire("orages")
	_heros.global_position = Vector3(fiche["x"], 0.1, fiche["z"] + 30.0)
	_heros.velocity = Vector3.ZERO
	_lieu = load(LIEU).instantiate()
	_monde.add_child(_lieu)
	await _attendre(0.3)
	_lieu.tirage.seed = graine
	seed(graine)
	load("res://scripts/ennemi.gd").tirage.seed = graine
	_lui = _lieu.gardien
	if _lui != null:
		_lui.fait.connect(func(quoi: String, coup: String) -> void: _faits.append(("%s %s" % [quoi, coup]).strip_edges()))


## Le combat est engagé ; le gardien ne frappe pas de lui-même.
func _engage(ecart := Vector3(0.0, 0.0, 7.0)) -> void:
	await _neuf()
	_lieu.premier_eclair_montre = false
	_heros.global_position = _lui.global_position + Vector3(0.0, 0.1, 6.0)
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Gardien.MARCHE, 5.0)
	_lui._reste = 1000.0
	_lui.global_position = _lui.centre
	_heros.global_position = _lui.centre + ecart + Vector3.UP * 0.1


func _part_perdue() -> float:
	var lui: Personnage = root.get_node("Joueur").personnage
	return 1.0 - float(lui.obtenir_pv()) / lui.obtenir_pv_max()


func _prendre(lance: Node3D) -> bool:
	_heros.global_position = lance.global_position + Vector3(1.0, 0.4, 0.0)
	await _attendre(0.1)
	var pris: bool = Porteur.de(_heros).prendre(lance)
	await _attendre(0.1)
	_lieu._retirer_l_annonce()
	_lieu._prochaine = 0.0  # le nuage est prêt
	return pris


# --- Les parties ----------------------------------------------------------------------

func _cartes() -> void:
	print("--- cartes")
	for carte: String in ["", "essai", "jeanzantest"]:
		Catalogue.choisir_reglages(carte)
		_verifier(Catalogue.systeme_actif("lieu_orages") == (carte == "essai"),
			"carte « %s » : %s" % [carte if carte != "" else "jeu", "allumé" if carte == "essai" else "éteint"])


# Personne n'est là : la foudre passe d'une lance à une pierre, et ne frappe jamais ailleurs.
func _seule() -> void:
	await _neuf()
	var sur := []
	_lieu.tombee.connect(func(zone: Dictionary, _touches: Array) -> void: sur.append(zone["sur"]))
	await _attendre(40.0)
	var lances := sur.filter(func(n: Node3D) -> bool: return n in _lieu.lances).size()
	_verifier(sur.size() >= 7 and lances > 0 and lances < sur.size(), "en 40 s, %d éclairs, dont %d sur les lances" % [sur.size(), lances])
	_verifier(_lieu.etape == "orage" and _lui.fait_quoi == _lui.Gardien.ETEINT, "le gardien reste de pierre")


# Loin de tout, il ne coûte rien ; à mi-chemin, on voit la foudre sans qu'elle annonce au sol.
func _loin() -> void:
	await _neuf()
	var d := float(_lieu.fiche["dort_au_dela_m"])
	_heros.global_position = _lui.centre + Vector3(0.0, 0.2, d - 45.0)
	var vues := [0]
	_lieu.annoncee.connect(func(_zone: Dictionary) -> void: vues[0] += 1)
	await _attendre(9.0)
	_verifier(vues[0] == 0 and _lieu.zone.is_empty() and not _lieu._dort, "à %.0f m : aucune annonce au sol" % (d - 45.0))
	_heros.global_position = _lui.centre + Vector3(0.0, 0.2, d + 20.0)
	await _attendre(1.0)
	_verifier(_lieu._dort and not _lui.can_process() and _lieu.lances.all(func(l: Node) -> bool: return not l.can_process()),
		"à %.0f m : gardien et lances ne calculent plus" % (d + 20.0))
	_heros.global_position = _lui.centre + Vector3(0.0, 0.2, 30.0)
	await _attendre(4.0)
	_verifier(not _lieu._dort and _lui.can_process() and vues[0] > 0, "il revient : tout reprend")


# D'or : le bouclier l'arrête et le fait tituber. Il ne le demande pas à qui porte une lance.
func _revers() -> void:
	for pare: bool in [false, true]:
		await _engage(Vector3(0.0, 0.0, 3.0))
		_lui.regles["marche_m_s"] = 0.0
		await _attendre(0.6)
		_verifier(_lui._peut_parer(1.0), "les mains libres : il peut donner son revers")
		_lui._annoncer("revers")
		await _attendre(0.75)
		if pare:
			_combat.lancer("blocage")
		await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Gardien.SOUFFLE, 2.0)
		if pare:
			_verifier("pare revers" in _faits and _part_perdue() == 0.0 and _lui._reste > 2.0, "paré : rien, et il titube %.1f s" % _lui._reste)
		else:
			_verifier("touche revers" in _faits and absf(_part_perdue() - 0.15) < 0.06, "sans bouclier : %d %% de vie" % roundi(_part_perdue() * 100.0))
	await _engage()
	await _prendre(_lieu.lances[0])
	_verifier(not _lui._peut_parer(1.0), "une lance en main : pas de revers")


func _ricoche() -> void:
	await _engage()
	var avant: int = _lui.personnage.obtenir_pv()
	_lui.subir_degats(200)
	var part := float(_lui.regles["armure"]["hors_fenetre_part"])
	_verifier(avant - _lui.personnage.obtenir_pv() == roundi(200 * part) and part > 0.0,
		"sur son armure, une part passe quand même : %d sur 200" % (avant - _lui.personnage.obtenir_pv()))
	avant = _lui.personnage.obtenir_pv()
	_lui.foudroyer(6.0)
	_lui.subir_degats(20)
	_verifier(_lui.personnage.obtenir_pv() == avant - 20, "fendu par la foudre, tout passe")
	await _jusqu_a(func() -> bool: return _lui.fait_quoi != _lui.Gardien.FENDU, 8.0)
	_verifier(_lui.fait_quoi == _lui.Gardien.MARCHE, "sa roche se referme")


# Le signe « frappe maintenant » (signe_vulnerable.gd) : allumé pendant toute la fenêtre, jamais
# en dehors, aussi long que la fenêtre des données, et son battement accélère à la fin.
func _signe() -> void:
	await _engage()
	var signe: Node3D = _lui.signe_vulnerable
	var lignes: Array[String] = []
	var noter := func(ligne: String) -> void:
		if "vulnérable" in ligne:
			lignes.append(ligne)
	root.get_node("Debug").ligne_notee.connect(noter)
	var faux := [0]
	var allume_s := [0.0]
	var periodes: Array[float] = []
	var compter := func() -> void:
		if signe.allume != (_lui.fait_quoi == _lui.Gardien.FENDU):
			faux[0] += 1
		if signe.allume:
			allume_s[0] += PAS
			periodes.append(signe.periode)
	physics_frame.connect(compter)
	await _attendre(1.0)
	_verifier(not signe.allume and _eclat() == 0.0, "sur sa roche, aucun signe")
	var fend := float(LieuVivant.lire("orages")["foudre"]["fend_s"])
	_lui.foudroyer(fend)
	_verifier(signe.allume, "foudroyé : le signe s'allume aussitôt")
	var effets: Array = _lieu._barre.ligne_effets().en_cours()
	_verifier(effets.size() == 1 and effets[0]["nom"] == "À découvert" and absf(float(effets[0]["reste"]) - fend) < 0.1,
		"sous sa barre : « À découvert », pour le temps de la fenêtre %s" % [effets])
	await _attendre(0.1)
	_verifier(_eclat() > 1.0 and _terne() > 0.0, "ses fentes luisent (%.1f) et sa pierre se ternit (%.2f)" % [_eclat(), _terne()])
	_lui.subir_degats(20)
	await _jusqu_a(func() -> bool: return _lui.fait_quoi != _lui.Gardien.FENDU, fend + 2.0)
	_verifier(not signe.allume and _eclat() == 0.0 and _terne() == 0.0, "sa roche refermée, tout s'éteint d'un coup")
	await _attendre(1.0)
	_verifier(_lieu._barre.ligne_effets().en_cours().is_empty(), "et plus rien sous sa barre")
	physics_frame.disconnect(compter)
	_verifier(faux[0] == 0, "allumé pendant toute la fenêtre, et jamais en dehors (%d image(s) fausse(s))" % faux[0])
	_verifier(absf(allume_s[0] - fend) < 0.1, "allumé %.2f s : la fenêtre des données (%.1f s)" % [allume_s[0], fend])
	var lent: float = periodes[0] if not periodes.is_empty() else 0.0
	var vite: float = periodes[-1] if not periodes.is_empty() else 0.0
	_verifier(lent > 1.0 and vite < lent * 0.4, "un battement lent (%.2f s), plus vif sur la dernière seconde (%.2f s)" % [lent, vite])
	_verifier(lignes.size() == 2 and "début" in lignes[0] and "fin" in lignes[1] and "20 dégâts" in lignes[1],
		"au journal : le début, la fin et les dégâts reçus pendant %s" % [lignes])
	lignes.clear()
	_lui.foudroyer(fend)
	_lui.subir_degats(_lui.personnage.obtenir_pv())
	_verifier(not signe.allume and lignes.size() == 2 and "il tombe" in lignes[1], "il tombe pendant la fenêtre : le signe s'éteint %s" % [lignes])
	root.get_node("Debug").ligne_notee.disconnect(noter)


# La lance que la foudre frappe garde l'éclair ; reprise, le héros le porte : ses coups le lancent
# sur le gardien, il attire l'éclair suivant, puis il le perd. Le gardien n'en est pas plus faible.
func _charge() -> void:
	var journal: Array[String] = []
	var noter := func(texte: String) -> void: journal.append(texte)
	root.get_node("Debug").ligne_notee.connect(noter)
	await _neuf()
	var reglage: Dictionary = _lieu.fiche["charge"]
	var tombees: Array[Node3D] = []
	_lieu.tombee.connect(func(z: Dictionary, _t: Array) -> void: tombees.append(z["sur"]))
	# Il arrive : avant tout combat, l'éclair tombe sur la lance la plus proche de lui.
	var temps := await _jusqu_a(func() -> bool: return not tombees.is_empty(), 6.0)
	_verifier(not tombees.is_empty() and tombees[0] == _la_plus_proche(0.0) and _lieu.etape == "orage" and _dans(journal, "il arrive : l'éclair sur la lance"),
		"il arrive : l'éclair tombe d'abord sur la lance la plus proche de lui (%.1f s)" % temps)
	await _attendre(float(_lieu.fiche["foudre"]["brule_s"]))
	tombees.clear()
	_heros.global_position = _lui.global_position + Vector3(0.0, 0.1, 6.0)
	temps = await _jusqu_a(func() -> bool: return not tombees.is_empty(), 6.0)
	var premiere: Node3D = tombees[0] if not tombees.is_empty() else null
	_verifier(premiere != null and premiere == _la_plus_proche(float(_lieu.fiche["premier_eclair"]["loin_du_heros_m"])) and temps < 3.0,
		"le combat commence : l'éclair tombe tout de suite (%.1f s) sur la lance la plus proche, loin du héros" % temps)
	var charge: Node3D = _lieu.chargees.get(premiere)
	_verifier(charge != null and _lumiere(charge) > 0.5 and not charge.find_children("*", "AudioStreamPlayer3D", true, false).is_empty()
		and _dans(journal, "lance chargée : l'éclair y reste"), "elle reste chargée : lumière, bourdonnement, journal")
	var portee_lance := _portee(charge)
	_verifier(_part_perdue() == 0.0 and _lui.fait_quoi != _lui.Gardien.FENDU, "ni le héros ni lui n'ont rien")
	# Plantée à 6 m de lui : son rayon se voit au sol, la foudre y tombe et le fend.
	_lui._reste = 1000.0
	_lui.regles["marche_m_s"] = 0.0
	_lui.global_position = _lui.centre
	var autre: Node3D = _lieu.lances[0] if _lieu.lances[0] != premiere else _lieu.lances[1]
	await _prendre(autre)
	Porteur.de(_heros).poser(_lui.centre + Vector3(6.0, 0.1, 0.0))
	_heros.global_position = _lui.centre + Vector3(-9.0, 0.1, 0.0)
	await _attendre(0.2)
	var anneau: Node3D = _lieu._anneau
	_verifier(is_instance_valid(anneau) and anneau.suivi == autre and absf(anneau.rayon_m - float(_lieu.fiche["foudre"]["rayon_m"])) < 0.01,
		"plantée : son rayon de %.0f m se voit au sol" % float(_lieu.fiche["foudre"]["rayon_m"]))
	await _jusqu_a(func() -> bool: return tombees.size() >= 2, 5.0)
	await _attendre(0.1)
	_verifier(tombees.size() >= 2 and tombees[1] == autre and _lui.fait_quoi == _lui.Gardien.FENDU and _part_perdue() == 0.0,
		"à 6 m de lui, dans le rayon : la foudre le fend ; le héros, à 15 m, n'a rien")
	_verifier(_lieu.chargees.size() == int(reglage["a_la_fois"]) and _lieu.chargees.has(autre) and _dans(journal, "lance déchargée : une autre a pris l'éclair"),
		"une seule lance allumée à la fois : la dernière")
	# Il passe près de la lance allumée : sa pierre se fend un instant, sans s'ouvrir.
	_lui._reste = 0.0
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Gardien.MARCHE, 2.0)
	_lui._reste = 1000.0
	_lui.global_position = autre.global_position + Vector3(0.0, 0.0, 3.0)
	await _attendre(0.2)
	_verifier(float(_matiere_du_gardien().get_shader_parameter("fendille")) > 0.5 and _lui.fait_quoi != _lui.Gardien.FENDU
		and _dans(journal, "sa pierre se fend : il passe à"), "près de la lance allumée : ses fentes brillent un instant, sans l'ouvrir")
	_lui.global_position = _lui.centre
	# Frapper longtemps son armure sans foudre : le journal le dit.
	_lui.subir_degats(10)
	_lui._horloge += float(_lui.regles["sans_effet_s"]) + 1.0
	_lui.subir_degats(10)
	_verifier(_dans(journal, "coups sur l'armure : ") and _lui.fait_quoi != _lui.Gardien.FENDU, "frapper son armure longtemps sans foudre : une ligne au journal")
	# Reprise : il porte l'éclair, et l'éclair suivant le cherche.
	await _jusqu_a(func() -> bool: return autre.prenable, 4.0)
	_heros.global_position = autre.global_position + Vector3(1.0, 0.4, 0.0)
	await _attendre(0.1)
	Porteur.de(_heros).prendre(autre)
	var eclair: Node3D = _lieu.eclair_du_heros
	_verifier(eclair != null and _lieu.chargees.is_empty() and _lumiere(eclair) > 0.2 and _portee(eclair) < portee_lance
		and _dans(journal, "lance chargée reprise"), "reprise, l'éclair passe au héros, plus doux que sur la lance")
	_verifier(_lieu._prochaine > 5.0, "le nuage se recharge comme avant : pas plus tôt pour lui (encore %.1f s)" % _lieu._prochaine)
	_heros.global_position = _lui.centre + Vector3(0.0, 0.1, 3.5)
	_lieu._prochaine = 0.0  # le nuage est prêt
	await _attendre(1.0)
	_verifier(_lieu.zone.is_empty(), "prêt, le nuage attend comme toujours : rien de plus tôt pour lui")
	_lieu._prochaine = -float(_lieu.fiche["foudre"]["patiente_s"])  # il a fini d'attendre
	temps = await _jusqu_a(func() -> bool: return _lieu.zone.get("sur") == _heros, 4.0)
	_verifier(_lieu.zone.get("sur") == _heros and temps < 0.3, "puis l'éclair est pour lui (%.1f s)" % temps)
	_heros.global_position += Vector3(2.0, 0.0, 0.0)
	await _attendre(0.2)
	_verifier(Pilote._a_plat(_lieu.zone["point"] - _heros.global_position).length() < 0.3, "l'annonce le suit")
	_lieu._retirer_l_annonce()
	_lieu._prochaine = 1000.0
	# Son premier coup, quel qu'il soit, fend l'armure ; dans la fente, ses coups doublent.
	var pv: int = _lui.personnage.obtenir_pv()
	_lui.subir_degats(10)
	_verifier(_lui.fait_quoi == _lui.Gardien.FENDU and pv - _lui.personnage.obtenir_pv() == 20 and _dans(journal, "le coup porte l'éclair")
		and absf(_lui._reste - float(_lui.regles["armure"]["fend_par_l_eclair_s"])) < 0.1,
		"l'éclair en main : le coup fend l'armure pour %.0f s, et compte double (%d)" % [_lui._reste, pv - _lui.personnage.obtenir_pv()])
	_combat.coup_porte.emit(_lui, 1)
	_verifier(_dans(journal, "éclair du héros : dans sa fente"), "chaque coup lance un arc vers lui")
	_lui._reste = 0.0
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Gardien.MARCHE, 2.0)
	_lui._reste = 1000.0
	# Il le perd : avec le temps, en changeant d'arme, en quittant le cercle.
	await _attendre(0.3)
	eclair.reste = 0.05
	await _attendre(0.2)
	_verifier(_lieu.eclair_du_heros == null and _dans(journal, "éclair du héros déchargé : épuisé"), "puis il s'épuise")
	var joueur := root.get_node("Joueur")
	var arme: String = joueur.personnage.equipement.obtenir("arme")
	for pourquoi: String in ["il change d'arme", "il quitte le cercle"]:
		_lieu._charger(autre)
		_lieu._sur_prise(autre)
		await _attendre(0.1)
		if pourquoi == "il change d'arme":
			joueur.desequiper("arme")
		else:
			_heros.global_position = _lui.centre + Vector3(0.0, 0.1, float(_lieu.fiche["rayon_m"]) + 3.0)
		await _attendre(0.2)
		# Sorti du cercle, le combat peut s'arrêter avant : il le perd aussi.
		_verifier(_lieu.eclair_du_heros == null and (_dans(journal, "éclair du héros déchargé : %s" % pourquoi)
			or pourquoi == "il quitte le cercle" and _dans(journal, "éclair du héros déchargé : le combat s'arrête")), "%s : il le perd" % pourquoi)
		joueur.equiper("arme", arme)
	await _neuf(1, "orage")
	_verifier(_lieu.chargees.is_empty() and _lieu.eclair_du_heros == null, "une partie reprise n'en garde rien")
	root.get_node("Debug").ligne_notee.disconnect(noter)


# La lance libre la plus proche du héros, à plus de [param loin] mètres de lui.
func _la_plus_proche(loin: float) -> Node3D:
	var choisie: Node3D = null
	for lance: Node3D in _lieu.lances:
		var d := Pilote._a_plat(lance.global_position - _heros.global_position).length()
		if d > loin and (choisie == null or d < Pilote._a_plat(choisie.global_position - _heros.global_position).length()):
			choisie = lance
	return choisie


# Comme main.gd : les façons de jouer et le Tisseombre, à côté du héros ; l'écran n'est pas là,
# un nœud « Hud » le remplace pour ce qu'il lui demande.
func _poser_les_facons() -> void:
	var ecran := GDScript.new()
	# Ce que l'écran du Tisseombre touche du vrai Hud (hud.gd), rien de plus.
	ecran.source_code = "\n".join(["extends Node", "var barre_pv := ProgressBar.new()", "var barre_mana := ProgressBar.new()",
		"var emplacements_sorts := []", "func rendre_la_mana() -> void:", "\tpass",
		"func montrer_ressource(_v: float, _m: float, _t: String, _c: Color) -> void:", "\tpass",
		"func faire_briller(_i: int, _o: bool, _m := \"\", _t := Color.WHITE) -> void:", "\tpass",
		"func _fermer_tous_les_panneaux() -> void:", "\tpass"]) + "\n"
	ecran.reload()
	var hud := Node.new()
	hud.set_script(ecran)
	hud.name = "Hud"
	_monde.add_child(hud)
	_facons = load("res://scripts/facons_de_jouer.gd").new()
	_monde.add_child(_facons)
	_facons.add_child(load("res://scripts/tisseombre.gd").new())


func _dans(journal: Array[String], texte: String) -> bool:
	for ligne in journal:
		if texte in ligne:
			return true
	return false


func _lumiere(charge: Node3D) -> float:
	var lampes := charge.find_children("*", "OmniLight3D", true, false)
	return 0.0 if lampes.is_empty() else (lampes[0] as OmniLight3D).light_energy


func _portee(charge: Node3D) -> float:
	var lampes: Array = charge.find_children("*", "OmniLight3D", true, false) if charge != null else []
	return 0.0 if lampes.is_empty() else (lampes[0] as OmniLight3D).omni_range


# Fendu, il chancelle, tombe sur un genou, y reste, et se relève une seconde avant la fin.
func _genou() -> void:
	await _engage()
	var r: Dictionary = _lui.regles["a_genou"]
	var fend := float(LieuVivant.lire("orages")["foudre"]["fend_s"])
	var vus: Array[int] = []
	var releve_a := [-1.0]
	var suivre := func() -> void:
		if _lui.fait_quoi == _lui.Gardien.FENDU:
			if vus.is_empty() or vus[-1] != _lui.genou:
				vus.append(_lui.genou)
				if _lui.genou == _lui.Genou.RELEVE:
					releve_a[0] = _lui._reste
	physics_frame.connect(suivre)
	_lui.foudroyer(fend)
	await _attendre(float(r["chancelle_s"]) + float(r["descend_s"]) + 0.3)
	_verifier(_lui.genou == _lui.Genou.A_GENOU and not _lui.lecteur.is_playing(), "il chancelle, puis tombe sur un genou et y reste")
	var tete: int = _lui._os.find_bone("head")
	var avant: Quaternion = _lui._os.get_bone_pose_rotation(tete) if tete >= 0 else Quaternion.IDENTITY
	await _attendre(float(r["souffle_s"]) * 0.25)
	_verifier(tete < 0 or not _lui._os.get_bone_pose_rotation(tete).is_equal_approx(_lui._pose_a_genou.get(tete, avant)), "tête basse, il respire")
	var duree := await _jusqu_a(func() -> bool: return _lui.fait_quoi != _lui.Gardien.FENDU, fend + 2.0)
	physics_frame.disconnect(suivre)
	_verifier(vus == [_lui.Genou.CHANCELLE, _lui.Genou.DESCEND, _lui.Genou.A_GENOU, _lui.Genou.RELEVE], "dans l'ordre : chancelle, descend, à genou, se relève %s" % [vus])
	_verifier(absf(releve_a[0] - float(r["releve_avant_s"])) < 0.05, "il se relève %.2f s avant la fin" % releve_a[0])
	_verifier(_lui.fait_quoi == _lui.Gardien.MARCHE and is_equal_approx(_lui.lecteur.speed_scale, 1.0), "la fenêtre a sa durée, puis il repart (%.1f s de plus)" % duree)


func _matiere_du_gardien() -> ShaderMaterial:
	var maille: MeshInstance3D = _lui.modele_racine.find_children("*", "MeshInstance3D", true, false)[0]
	return maille.get_surface_override_material(0) as ShaderMaterial


func _eclat() -> float:
	return float(_matiere_du_gardien().get_shader_parameter("vulnerable"))


func _terne() -> float:
	return float(_matiere_du_gardien().get_shader_parameter("terne"))


# La vraie touche F, dès la première lance : rien ne l'a préparée.
func _touche() -> void:
	await _engage()
	_heros.global_position = _lieu.lances[0].global_position + Vector3(1.0, 0.4, 0.0)
	await _attendre(0.2)
	var lance: Node3D = _lieu.lances[0]
	var avant := "à %.1f m, libre %s, prenable %s, à portée %s, mains libres %s, porteur %s" % [_heros.global_position.distance_to(lance.global_position),
		lance.libre(), lance.prenable, lance.zone.a_portee(), _combat.mains_libres(), _heros.has_node(Porteur.NOM)]
	var passe: Array[String] = []
	lance.pris.connect(func(_qui: Node) -> void: passe.append("prise"))
	lance.pose.connect(func(_ou: Vector3) -> void: passe.append("posée"))
	await _appuyer_sur_f()
	_verifier(_lieu._en_main() == lance, "F prend la première lance (avant : %s ; ensuite : %s)" % [avant, passe])
	await _appuyer_sur_f()
	_verifier(_lieu._en_main() == null and _lieu._plantee == _lieu.lances[0], "F la plante : la foudre la veut")
	await _appuyer_sur_f()
	_lieu.free()
	await _attendre(0.1)
	_verifier(Porteur.de(_heros).porte() == null and get_nodes_in_group("objets_portes").is_empty() and _combat.mains_libres(),
		"le cercle éteint, la lance en main part avec lui")


func _appuyer_sur_f() -> void:
	for presse: bool in [true, false]:
		var touche: InputEvent = InputMap.action_get_events("fouiller")[0].duplicate()
		touche.pressed = presse
		Input.parse_input_event(touche)
		await _attendre(0.1)


func _plantee() -> void:
	await _engage()
	var pris := await _prendre(_lieu.lances[0])
	_verifier(pris and _lieu._en_main() == _lieu.lances[0], "il arrache une lance")
	_heros.global_position = _lui.global_position + Vector3(0.0, 0.2, 2.6)
	await _attendre(0.1)
	Porteur.de(_heros).poser()
	_heros.global_position = _lui.global_position + Vector3(0.0, 0.2, 12.0)
	_lui.global_position = _lui.centre
	_lui.regles["marche_m_s"] = 0.0
	var temps := await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Gardien.FENDU, 5.0)
	_verifier(_lui.fait_quoi == _lui.Gardien.FENDU and absf(temps - 2.0) < 0.4, "plantée près de lui : la foudre le fend %.1f s après" % temps)
	_verifier(_part_perdue() == 0.0, "écarté de 12 m, le héros n'a rien")
	_verifier(not _lieu.lances[0].prenable, "la lance brûle encore")
	await _attendre(3.0)
	_verifier(_lieu.lances[0].prenable, "puis elle se reprend")
	# Replantée aussitôt : le nuage n'est pas prêt, il faut tenir.
	var eclairs := [0]
	_lieu.tombee.connect(func(_z: Dictionary, _t: Array) -> void: eclairs[0] += 1)
	Porteur.de(_heros).prendre(_lieu.lances[0])
	_lieu.decharger_le_heros("ici, on ne regarde que le nuage")  # chargée, la foudre irait sur lui
	Porteur.de(_heros).poser(_lui.centre + Vector3(0.0, 0.1, 2.6))
	await _attendre(4.0)
	_verifier(eclairs[0] == 0, "replantée tout de suite : il se recharge encore")
	await _jusqu_a(func() -> bool: return eclairs[0] > 0, 8.0)
	_verifier(eclairs[0] == 1, "puis elle retombe")


func _imprudent() -> void:
	await _engage()
	_lui.regles["marche_m_s"] = 0.0
	await _prendre(_lieu.lances[0])
	_heros.global_position = _lui.centre + Vector3(float(_lieu.fiche["foudre"]["rayon_m"]) + 4.0, 0.2, 0.0)
	await _attendre(0.1)
	Porteur.de(_heros).poser()
	await _attendre(2.4)
	_verifier(absf(_part_perdue() - 0.25) < 0.08, "resté à côté de sa lance : %d %% de vie" % roundi(_part_perdue() * 100.0))
	_verifier(_lui.fait_quoi != _lui.Gardien.FENDU, "loin du gardien, elle ne le fend pas")


func _jette() -> void:
	await _engage(Vector3(0.0, 0.0, 9.0))
	_lui.personnage.definir_pv(roundi(_lui.pv_max * 0.45))
	_lui._reste = 0.0
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Gardien.LANCE, 4.0)
	_verifier(_lui.fait_quoi == _lui.Gardien.LANCE, "à la moitié, il arrache une lance")
	var jetee: Node3D = _lui._lance
	_heros.global_position += _lui._sens.cross(Vector3.UP) * 3.0
	await _jusqu_a(func() -> bool: return _lui.fait_quoi != _lui.Gardien.LANCE, 3.0)
	_verifier("evite lance" in _faits and _part_perdue() == 0.0, "trois mètres de côté : rien")
	await _attendre(0.5)
	_verifier(jetee != null and jetee.libre() and jetee.prenable, "la lance jetée se ramasse")
	# Au bord, vers dehors : ni lui ni sa lance ne sortent du cercle.
	_lui.global_position = _lui.centre + Vector3(0.0, 0.0, 19.0)
	_heros.global_position = _lui.centre + Vector3(0.0, 0.1, 27.0)
	_lui._changer(_lui.Gardien.MARCHE, 0.0)
	_lui._prochaine_lance = 0.0
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Gardien.LANCE, 4.0)
	jetee = _lui._lance
	await _jusqu_a(func() -> bool: return _lui.fait_quoi != _lui.Gardien.LANCE, 3.0)
	await _attendre(0.5)
	_verifier(jetee != null and Pilote._a_plat(jetee.global_position - _lui.centre).length() < 20.5
		and Pilote._a_plat(_lui.global_position - _lui.centre).length() < 14.5, "au bord : la lance et lui restent dans le cercle")


func _fente() -> void:
	await _engage(Vector3(0.0, 0.0, 9.0))
	_lui.regles["marche_m_s"] = 0.0
	_lui.personnage.definir_pv(roundi(_lui.pv_max * 0.3))
	await _prendre(_lieu.lances[0])
	_heros.global_position = _lui.global_position + Vector3(0.0, 0.2, 9.0)
	await _jusqu_a(func() -> bool: return _lieu.zone.get("sur") == _heros, 4.0)
	_verifier(_lieu.zone.get("sur") == _heros, "au dernier tiers, la foudre cherche celui qui porte la lance")
	Porteur.de(_heros).lancer(_lui.global_position)
	await _jusqu_a(func() -> bool: return _lieu.fichee != null, 2.0)
	_verifier(_lieu.fichee == _lieu.lances[0], "lancée sur lui, elle reste dans sa fente")
	await _jusqu_a(func() -> bool: return _lui.fait_quoi == _lui.Gardien.FENDU, 3.0)
	_verifier(_lui.fait_quoi == _lui.Gardien.FENDU and _part_perdue() == 0.0, "l'orage est pour lui")
	await _jusqu_a(func() -> bool: return _lieu.fichee == null, 6.0)
	_verifier(_lieu.fichee == null and _lieu.lances[0].libre() and _lieu.lances[0].get_parent() == _lieu, "elle retombe, on peut la reprendre")


func _quitte() -> void:
	await _engage()
	_lui.personnage.definir_pv(roundi(_lui.pv_max * 0.4))
	await _prendre(_lieu.lances[1])
	_heros.global_position = _lui.centre + Vector3(0.0, 0.2, 60.0)
	await _jusqu_a(func() -> bool: return _lieu.etape == "orage", 10.0)
	_verifier(_lieu.etape == "orage" and _lui.fait_quoi == _lui.Gardien.ETEINT and _lui.personnage.obtenir_pv() == _lui.pv_max,
		"parti : il redevient pierre, entier")
	await _attendre(1.0)
	_verifier(_lieu._en_main() == null, "la lance ne sort pas du cercle")


# Les vagues viennent d'elles-mêmes : celle qui s'annonce attend la fin du combat, et le
# gardien ne se réveille pas tant qu'une autre est là.
func _vague() -> void:
	await _neuf()
	Horloge.imposee = 1
	var horloge := Horloge.new()
	_monde.add_child(horloge)
	horloge.est_la.connect(func(_id: String, _rang: int) -> void: pass)
	horloge._commencer_les_signes("vagues")
	var annoncee: float = horloge.dans("vagues")
	await _attendre(3.0)
	_verifier(horloge.dans("vagues") < annoncee - 1.0, "une vague s'annonce, là dans %.0f s" % horloge.dans("vagues"))
	_heros.global_position = _lui.global_position + Vector3(0.0, 0.1, 6.0)
	await _jusqu_a(func() -> bool: return _lieu.engage, 5.0)
	root.get_node("Joueur").personnage.restaurer_tout()
	var alors: float = horloge.dans("vagues")
	_lui._reste = 1000.0
	await _attendre(6.0)
	_verifier(_lieu.engage and horloge.pourquoi_arretee() == "combat de boss" and is_equal_approx(horloge.dans("vagues"), alors),
		"le combat commence : la vague attend, toujours à %.0f s" % alors)
	_heros.global_position = _lui.centre + Vector3(0.0, 0.2, 60.0)
	await _jusqu_a(func() -> bool: return not _lieu.engage, 10.0)
	await _attendre(2.0)
	_verifier(horloge.dans("vagues") < alors, "le combat fini, elle reprend sa route")
	horloge._faire_arriver("vagues")
	_heros.global_position = _lui.global_position + Vector3(0.0, 0.1, 6.0)
	await _attendre(3.0)
	_verifier(not _lieu.engage and _lui.fait_quoi == _lui.Gardien.ETEINT, "une vague est là : le gardien reste de pierre")
	horloge.finir("vagues")
	await _jusqu_a(func() -> bool: return _lieu.engage, 5.0)
	_verifier(_lieu.engage, "elle est finie : il se réveille")
	Horloge.imposee = 0
	horloge.free()


# Gagné une fois, le lieu reste changé.
func _calme() -> void:
	await _neuf(1, "calme")
	await _attendre(5.0)
	_verifier(_lieu.etape == "calme" and not is_instance_valid(_lui), "relu dans la partie : plus de gardien")
	_verifier(_lieu.zone.is_empty(), "ni de foudre")
	_verifier(_lieu.lances.all(func(l: Node3D) -> bool: return not l.prenable and l._ce_qu_on_lit() == "" and l.zone.refus.call() == ""),
		"plus de gardien : les lances ne se proposent plus, ni « prendre », ni refus")
	var lignes: Array[String] = []
	var noter := func(texte: String) -> void: lignes.append(texte)
	root.get_node("Debug").ligne_notee.connect(noter)
	_heros.global_position = _lieu.global_position + Vector3(0.0, 0.1, 15.0)
	await _attendre(0.3)
	_heros.global_position = _lieu.global_position + Vector3(0.0, 0.1, 10.0)
	await _attendre(0.3)
	root.get_node("Debug").ligne_notee.disconnect(noter)
	_verifier(lignes.filter(func(l: String) -> bool: return "le gardien déjà vaincu" in l).size() == 1,
		"en entrant, une ligne dit qu'il est tombé, une seule fois")
	_lieu.passer_a("orage")
	await _attendre(5.0)
	_verifier(is_instance_valid(_lieu.gardien) and _lieu.etape == "orage", "la commande remet l'orage et son gardien")


# Mourir ici coûte exactement ce que coûte une mort loin de tout, et ramène au même endroit.
func _mort() -> void:
	var depart := Marker3D.new()
	depart.name = "SpawnPoint"
	depart.position = Vector3(LieuVivant.lire("orages")["x"], 0.1, LieuVivant.lire("orages")["z"] + 60.0)
	_monde.add_child(depart)
	var abri: Node = load("res://scripts/retour_sur.gd").new()
	_monde.add_child(abri)
	var retour := _heros.get_node("RetourAuSpawn")
	for en_combat: bool in [false, true]:
		var ou := "en combat" if en_combat else "loin de tout"
		if en_combat:
			await _neuf()
			abri.proteger("test")
			_heros.global_position = _lui.global_position + Vector3(0.0, 0.1, 6.0)
			await _jusqu_a(func() -> bool: return _lieu.engage, 5.0)
			_verifier(_lieu.engage and not root.get_node("Joueur").personnage.repit, "il se réveille : la protection de l'arrivée tombe")
		else:
			await _neuf()
		Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
		root.get_node("Joueur").personnage.modifier_pv(-1000000)
		await _attendre(0.2)
		_verifier(retour._perdue and not abri.mort_gratuite(), "%s : la mort fait perdre la partie" % ou)
		retour._perdue = false  # la carte se rechargerait ; ici, seul le retour nous intéresse
		Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
		Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
		await _jusqu_a(func() -> bool: return _combat.est_vivant() and not retour.en_cours(), 20.0)
		await _attendre(0.5)
		_verifier(_heros.global_position.distance_to(depart.position) < 1.5,
			"%s : il revient au départ (à %.1f m)" % [ou, _heros.global_position.distance_to(depart.position)])
	abri.free()
	depart.free()


func _un_combat(style: String, graine: int, rate := 0.0, limite := 360.0, arme := "epee") -> Dictionary:
	await _neuf(graine)
	# Chaque partie arrive d'un autre côté du cercle : les lances et ses coups tombent autrement.
	var arrivee := Vector3(0.0, 0.0, 30.0).rotated(Vector3.UP, (graine - 1) * TAU / 5.0)
	_heros.global_position = _lieu.global_position + arrivee + Vector3.UP * 0.1
	var pilote := Pilote.new(_heros, _lieu, style)
	pilote.rate = rate
	pilote.arme = arme
	pilote.hasard.seed = graine
	var temps := 0.0
	var perdu := 0.0
	var regles := {}
	var duree := 0.0
	var coups: Array[String] = []  # chaque perte de vie : quand, combien, ce qu'il faisait
	var avant := 0.0
	var attente := 0.0             # rien à faire : ni fenêtre, ni éclair en main, ni lance allumée à prendre
	var attente_max := 0.0
	var etait_engage := false
	var sorties := 0
	while _combat.est_vivant() and _lieu.etape != "calme" and temps < limite:
		pilote.jouer(PAS)
		await physics_frame
		temps += PAS
		if arme == "tisseombre" and fmod(temps, 5.0) < PAS:
			var t: Node = _facons.get_node_or_null("Tisseombre") if _facons != null else null
			print("       %.0f s : héros à %.1f m du milieu, gardien à %.1f m, vitesse %.1f, étape %s, engagé %s, incante %s (%s), pilote : %s, lance en main %s, éclair %s, Tisseombre %s" % [
				temps, (_heros.global_position - _lieu.global_position).length(), (_lui.global_position - _lieu.global_position).length(),
				Vector2(_heros.velocity.x, _heros.velocity.z).length(), _lieu.etape, _lieu.engage, _combat.incante(),
				_combat.incantation().get("id", ""), pilote.fait, _lieu._en_main() != null, _lieu.eclair_du_heros != null,
				"%s dispersé %s" % [t.etat, t.disperse()] if t != null else "absent"])
		if etait_engage and not _lieu.engage and sorties < 3:
			sorties += 1
			print("       dégagé à %.0f s : héros à %.1f m du milieu, gardien à %.1f m, étape %s, éclair en main %s, lance en main %s" % [
				temps, (_heros.global_position - _lieu.global_position).length(), (_lui.global_position - _lieu.global_position).length(),
				_lieu.etape, _lieu.eclair_du_heros != null, _lieu._en_main() != null])
		etait_engage = _lieu.engage
		if _lieu.engage:
			regles = _lieu.regles.duplicate()
			duree = _lieu.duree
			var rien: bool = _lui.fait_quoi != _lui.Gardien.FENDU and _lieu.eclair_du_heros == null \
				and not _lieu.chargees.keys().any(func(l: Node3D) -> bool: return l.libre() and l.prenable)
			attente = attente + PAS if rien else 0.0
			attente_max = maxf(attente_max, attente)
		if _combat.est_vivant():
			perdu = maxf(perdu, _part_perdue())
			if _part_perdue() > avant + 0.03:
				coups.append("%.0fs -%.0f%% %s" % [temps, (_part_perdue() - avant) * 100.0, _lui.nom_du_coup if _lui.coup != {} else "sans coup"])
			avant = _part_perdue()
	Pilote.tout_relacher()
	var gagne: bool = _lieu.etape == "calme"
	var mort: bool = not _combat.est_vivant()
	var entiers := int(_lui.compte["entiers"])
	var tous := entiers + int(_lui.compte["entames"])
	regles["lances prises"] = pilote.prises
	print("     %s %s, graine %d : %s en %.0f s, il lui restait %d %%, vie perdue au pire %d %%, coups entiers %d sur %d, attente au plus %.0f s ; %s %s" % [
		style, arme, graine, "gagné" if gagne else "mort" if mort else "sans fin", duree, roundi(_lui.part_de_vie() * 100.0),
		roundi(perdu * 100.0), entiers, tous, attente_max, regles, coups])
	if mort:
		await _jusqu_a(func() -> bool: return _combat.est_vivant(), 15.0)
	return {"gagne": gagne, "duree": duree, "mort": mort, "entiers": entiers, "tous": tous, "attente": attente_max}


# L'épée, l'arc, le Tisseombre : cinq parties chacun, sans immortalité.
func _combats() -> void:
	var morts_en_tout := 0
	for arme: String in _parties:
		_armer(arme)
		var durees := []
		var morts := 0
		var entiers := 0
		var tous := 0
		var attente := 0.0
		for graine in range(1, int(_parties[arme]) + 1):
			_armer(arme)  # mort, le Tisseombre se rend : il le reprend
			var issue := await _un_combat("lances", graine, 0.05, 360.0, arme)
			if issue["gagne"]:
				durees.append(issue["duree"])
			morts += 1 if issue["mort"] else 0
			entiers += int(issue["entiers"])
			tous += int(issue["tous"])
			attente = maxf(attente, float(issue["attente"]))
		durees.sort()
		var part := float(entiers) / maxi(tous, 1)
		print("ORAGES CHIFFRES %s : coups entiers %d %% (%d sur %d), gagné %d sur %d en %s s, attente la plus longue %.0f s, morts %d" % [
			arme, roundi(part * 100.0), entiers, tous, durees.size(), int(_parties[arme]), "-".join(durees.map(func(d: float) -> String: return "%.0f" % d)), attente, morts])
		_verifier(part > 0.5, "%s : plus de la moitié des coups comptent entiers (%d %%)" % [arme, roundi(part * 100.0)])
		_verifier(attente <= 15.5, "%s : jamais plus de 15 s sans rien à faire (%.0f s)" % [arme, attente])
		_verifier(durees.size() * 5 >= int(_parties[arme]) * 2, "%s : le pilote gagne au moins 2 fois sur 5 (%d sur %d)" % [arme, durees.size(), _parties[arme]])
		var milieu: float = durees[durees.size() / 2] if not durees.is_empty() else 0.0
		# Une cible d'équilibrage, pas une panne : mesurée et écrite, elle se règle plus tard.
		print("MESURE %s : un combat gagné dure %.0f s au milieu, cible 105 à 150 s%s" % [arme, milieu,
			"" if milieu >= 105.0 and milieu <= 150.0 else " : À RÉGLER"])
		morts_en_tout += morts
	print("MESURE : %d mort(s) du pilote en tout, cible au moins une%s" % [morts_en_tout, "" if morts_en_tout >= 1 else " : À RÉGLER"])
	_armer("epee")


func _armer(arme: String) -> void:
	var joueur := root.get_node("Joueur")
	if arme == "tisseombre" and _facons == null:
		_poser_les_facons()
	if _facons != null and _facons.en_cours != "":
		_facons.rendre()
	# Le Tisseombre se joue au bâton : ses sorts y sont réglés (force_des_sorts.json).
	var objet: String = Butin.cle({"arc": "arc", "tisseombre": "baton"}.get(arme, "epee"),
		RegleDegats.rarete_de_reference("gardien_orages", "gardien"), 5)
	if joueur.inventaire.compter(objet) == 0 and joueur.personnage.equipement.obtenir("arme") != objet:
		joueur.inventaire.ajouter(objet, 1)
	joueur.equiper("arme", objet)
	if arme == "tisseombre":
		var dit: String = _facons.prendre("tisseombre")
		_verifier(dit == "" and _facons.en_cours == "tisseombre", "le pilote prend le Tisseombre (%s)" % dit)
		return


# Sans la foudre, ou en gardant la lance en main, on ne gagne pas.
func _fautifs() -> void:
	for style: String in ["hasard", "colle"]:
		var issue := await _un_combat(style, 1, 0.0, 200.0)
		_verifier(not issue["gagne"], "« %s » ne gagne pas en 200 s : l'armure seule est trop longue" % style)
