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
const PARTIES := ["cartes", "seule", "loin", "ricoche", "signe", "genou", "revers", "touche", "plantee", "imprudent", "jette", "fente", "quitte", "vague", "calme", "mort", "combats", "fautifs"]
const PAS := 1.0 / 60.0

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _heros: CharacterBody3D
var _combat: Node
var _lieu: Node3D
var _lui: CharacterBody3D
var _faits: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le cercle des orages ===")
	var choix := PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("seulement="):
			choix = Array(argument.trim_prefix("seulement=").split(","))
	if "cartes" in choix:
		_cartes()
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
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
	_verifier(_lui.personnage.obtenir_pv() == avant, "sur sa roche, rien ne passe")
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
	await _attendre(0.1)
	_verifier(_eclat() > 1.0 and _terne() > 0.0, "ses fentes luisent (%.1f) et sa pierre se ternit (%.2f)" % [_eclat(), _terne()])
	_lui.subir_degats(20)
	await _jusqu_a(func() -> bool: return _lui.fait_quoi != _lui.Gardien.FENDU, fend + 2.0)
	_verifier(not signe.allume and _eclat() == 0.0 and _terne() == 0.0, "sa roche refermée, tout s'éteint d'un coup")
	await _attendre(1.0)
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
	Porteur.de(_heros).poser(_lui.centre + Vector3(0.0, 0.1, 2.6))
	await _attendre(4.0)
	_verifier(eclairs[0] == 0, "replantée tout de suite : il se recharge encore")
	await _jusqu_a(func() -> bool: return eclairs[0] > 0, 8.0)
	_verifier(eclairs[0] == 1, "puis elle retombe")


func _imprudent() -> void:
	await _engage()
	_lui.regles["marche_m_s"] = 0.0
	await _prendre(_lieu.lances[0])
	_heros.global_position = _lui.centre + Vector3(12.0, 0.2, 0.0)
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
		await _jusqu_a(func() -> bool: return _combat.est_vivant() and not retour.en_cours(), 20.0)
		await _attendre(0.5)
		_verifier(_heros.global_position.distance_to(depart.position) < 1.5,
			"%s : il revient au départ (à %.1f m)" % [ou, _heros.global_position.distance_to(depart.position)])
	abri.free()
	depart.free()


func _un_combat(style: String, graine: int, rate := 0.0, limite := 360.0) -> Dictionary:
	await _neuf(graine)
	var pilote := Pilote.new(_heros, _lieu, style)
	pilote.rate = rate
	pilote.hasard.seed = graine
	var temps := 0.0
	var perdu := 0.0
	var regles := {}
	var duree := 0.0
	var coups: Array[String] = []  # chaque perte de vie : quand, combien, ce qu'il faisait
	var avant := 0.0
	while _combat.est_vivant() and _lieu.etape != "calme" and temps < limite:
		pilote.jouer(PAS)
		await physics_frame
		temps += PAS
		if _lieu.engage:
			regles = _lieu.regles.duplicate()
			duree = _lieu.duree
		if _combat.est_vivant():
			perdu = maxf(perdu, _part_perdue())
			if _part_perdue() > avant + 0.03:
				coups.append("%.0fs -%.0f%% %s" % [temps, (_part_perdue() - avant) * 100.0, _lui.nom_du_coup if _lui.coup != {} else "sans coup"])
			avant = _part_perdue()
	Pilote.tout_relacher()
	var gagne: bool = _lieu.etape == "calme"
	regles["lances prises"] = pilote.prises
	print("     %s, graine %d : %s en %.0f s, il lui restait %d %%, vie perdue au pire %d %% ; %s %s" % [style, graine,
		"gagné" if gagne else "perdu" if not _combat.est_vivant() else "sans fin", duree,
		roundi(_lui.part_de_vie() * 100.0), roundi(perdu * 100.0), regles, coups])
	if not _combat.est_vivant():
		await _jusqu_a(func() -> bool: return _combat.est_vivant(), 15.0)
	return {"gagne": gagne, "duree": duree}


func _combats() -> void:
	var durees := []
	for graine in range(1, 6):
		var issue := await _un_combat("lances", graine, 0.05)
		if issue["gagne"]:
			durees.append(issue["duree"])
	_verifier(durees.size() >= 3, "le pilote gagne au moins 3 fois sur 5 (%d) : le combat est dur, c'est voulu" % durees.size())
	if durees.is_empty():
		return
	durees.sort()
	print("DUREE PILOTE : de %.0f à %.0f s, au milieu %.0f s" % [durees[0], durees[-1], durees[durees.size() / 2]])
	_verifier(durees[durees.size() / 2] > 90.0 and durees[durees.size() / 2] < 150.0, "environ deux minutes")


# Sans la foudre, ou en gardant la lance en main, on ne gagne pas.
func _fautifs() -> void:
	for style: String in ["hasard", "colle"]:
		var issue := await _un_combat(style, 1, 0.0, 200.0)
		_verifier(not issue["gagne"], "« %s » ne gagne pas" % style)
