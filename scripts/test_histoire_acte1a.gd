extends SceneTree
## =============================================================================
## test_histoire_acte1a.gd — Quêtes 1 à 3 : la porte, le mur des noms, le village vide
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_acte1a.gd
## Sur la vraie carte d'essai, en jouant : le héros va où il faut, parle à qui il faut,
## et tout doit être au journal de partie. Code 1 si échec ; à la première erreur de
## script, d'où qu'elle vienne, il s'arrête aussitôt (code 1).

const Cartes := preload("res://scripts/cartes.gd")
const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
const Compte := preload("res://scripts/histoire/histoire_du_compte.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Village := preload("res://scripts/histoire/acte1a/village_vide.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Ecran := preload("res://scripts/histoire/ecran_histoire.gd")
const MarcheAuClavier := preload("res://scripts/marche_au_clavier.gd")

## Les erreurs de script : la première arrête l'essai.
class Oreille extends Logger:
	var erreurs: Array[String] = []

	func _log_error(fonction: String, fichier: String, ligne: int, _code: String, raison: String,
			_notifier: bool, sorte: int, _piles: Array[ScriptBacktrace]) -> void:
		if sorte == ERROR_TYPE_SCRIPT:
			erreurs.append("%s:%d %s : %s" % [fichier, ligne, fonction, raison])


var _oreille := Oreille.new()
var _echecs := 0
var _lignes: Array[String] = []
var _heros: CharacterBody3D
var _histoire: Node
var _acte: Node


func _initialize() -> void:
	OS.add_logger(_oreille)
	_lancer.call_deferred()


func _process(_delta: float) -> bool:
	if _oreille.erreurs.is_empty():
		return false
	print("[ECHEC] erreur de script, l'essai s'arrête : ", _oreille.erreurs[0])
	print("=== %d échec(s) ===" % (_echecs + 1))
	quit(1)
	return true


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(_lignes.append)
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	await _secondes(2.0)
	_histoire = root.get_node_or_null("Histoire")
	_acte = Acte.ici(carte)
	_heros = get_first_node_in_group("joueur")
	_verifier(_histoire != null and _acte != null, "l'histoire et l'acte 1 sont sur la carte d'essai")
	if _histoire == null or _acte == null:
		_finir()
		return
	_heros.get_node("CombatJoueur").intouchable = true
	root.get_node("Joueur").personnage.immortel = true
	_verifier(_etape() == "01_trois_tas_d_os/reveil" and _acte.pluie.tombe, "quête 1, au réveil : il pleut (%s)" % _etape())
	_verifier(not _acte.village.tables[0].visible and not _acte.village.plancher.visible, "hors de la quête 3, rien d'elle n'est posé")
	# Sans ses maisons, la quête 3 est « à venir » dans main : le test la joue comme si elles étaient là.
	Recit.quete("03_le_village_vide").erase("a_venir")
	for numero in [1, 2, 3]:
		var essai: Dictionary = Recit.par_numero(numero).get("a_tester", {})
		_verifier(str(essai.get("commande", "")) != "" or essai.get("lieu") is Array, "quête %d : « Y aller » mène sur place (%s)" % [numero, essai])
	await _le_mur()
	await _la_porte()
	await _les_portes_visees()
	await _les_torches()
	await _le_village(true)
	await _le_village(false)
	_le_journal()
	_finir()


func _finir() -> void:
	Horloge.imposee = 0
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _le_mur() -> void:
	print("\n-- Le mur des noms --")
	var mur: Node3D = _acte.mur
	_verifier(mur.noms.size() == _acte.reglages["mur"]["anciens"].size(), "cent ans de noms, aucun des tiens (%d)" % mur.noms.size())
	_verifier(mur.global_position.distance_to(Vector3(81, mur.global_position.y, 9)) < 0.1, "dans la cour, près de Roland")
	Compte.graver(root.get_node("Sauvegarde").compte, "Le Veilleur")
	await _secondes(2.5)
	_verifier("LE VEILLEUR" in mur.textes(), "un héros tombé y est gravé : %s" % [mur.textes().slice(-2)])


func _la_porte() -> void:
	print("\n-- La porte --")
	var d = _histoire.deroulement
	d.tout_jouer = true  # la 3 est « à venir » tant que le village manque : on la joue quand même
	var r: Dictionary = _acte.reglages["vague"]
	var vagues := get_first_node_in_group("vagues")
	var horloge := Horloge.de(_acte)
	var roland: Node3D = _acte.porte.roland()
	var sa_place := roland.global_position
	# Sans l'horloge (un test l'arrête) : la cloche, la nuit, une porte qu'on ferme, puis une
	# vague simple au bout de quelques secondes.
	d.preparer(2)
	_verifier(_etape() == "02_la_porte/route", "quête 2 : la route (%s)" % _etape())
	r["roland_vitesse"] = 8.0  # le test ne marche pas au pas de Roland
	# À pied, la touche avancer tenue, par les chemins de la carte : jusqu'à la porte.
	_verifier(await MarcheAuClavier.par_les_chemins(_heros, Vector3(68, 0, -2), "jusqu'à la porte", 90.0,
		func() -> bool: return _etape() == "02_la_porte/bombes"), "à pied jusqu'à la porte")
	await _secondes(1.0)  # le jeu regarde où est le héros toutes les demi-secondes (histoire.gd, INTERVALLE_S)
	await _le_calme_d_avant()
	await _secondes(1.5)
	_verifier(_etape() == "02_la_porte/portes" and _vu("[histoire] la porte : la nuit tombe, la cloche sonne")
		and _vu("[château] la cloche sonne"), "à la porte : la cloche, « Ferme les portes » (%s)" % _etape())
	await _secondes(1.0)
	_verifier(_acte.nuit.tombee and not _acte.pluie.tombe, "la nuit tombe, la pluie a cessé")
	var chateau := get_first_node_in_group("chateau_cassable")
	var ouvertes: Array = chateau.portes.values().filter(func(p: Node) -> bool: return p.ouverte) if chateau != null else []
	ouvertes.sort_custom(func(a: Node3D, b: Node3D) -> bool:  # la plus loin : personne sur son seuil
		return a.global_position.distance_to(_heros.global_position) > b.global_position.distance_to(_heros.global_position))
	# Le héros y va à pied et la ferme avec F, la vraie touche.
	if not ouvertes.is_empty():
		var porte: Node3D = ouvertes[0]
		_verifier(await MarcheAuClavier.par_les_chemins(_heros, porte.global_position, "jusqu'à une porte ouverte", 90.0,
			func() -> bool: return porte.a_portee()) and porte.a_portee(), "à pied, jusqu'à une porte ouverte")
		await MarcheAuClavier.touche(self, "fouiller")
	_verifier(not ouvertes.is_empty() and not ouvertes[0].ouverte, "le héros ferme une porte avec F (%d ouvertes)" % ouvertes.size())
	await _secondes(1.0)
	_verifier(_etape() == "02_la_porte/vague", "une porte fermée : la vague (%s)" % _etape())
	await _secondes(float(r["secours_s"]) + 1.5)
	_verifier(_vu("[histoire] la porte : la vague attend : ") and _vu("une vague simple est lancée")
		and vagues != null and vagues.en_cours(), "l'horloge refuse : une vague simple part")
	root.get_node("Debug").noter("vagues", "vague 1 finie en 40 s : 6 ennemis")
	await _secondes(1.0)
	_verifier(_etape() == "02_la_porte/os_des_morts" and not vagues.en_cours() and _vu("la série de vagues s'arrête"),
		"tenue : la série s'arrête (%s)" % _etape())
	d.finir_etape("os_des_morts")  # test_histoire_quete2 dépèce un corps
	await _secondes(8.0)
	_verifier(not _acte.nuit.tombee and _vu("[histoire] nuit : le jour se lève"), "le jour se lève")
	_verifier(_vu("[histoire] la porte : l'aube, Roland vient vers le héros") and roland.global_position.distance_to(_heros.global_position) < 4.0,
		"Roland vient vers le héros (à %.1f m)" % roland.global_position.distance_to(_heros.global_position))
	var dite: String = _histoire.replique("pnj_maitre_d_armes")
	_verifier("Je grave ton nom" in dite, "Roland : « %s »" % dite)
	await _secondes(2.5)
	var nom: String = root.get_node("Joueur").personnage.obtenir_nom().to_upper()
	_verifier(nom in _acte.mur.textes(), "le nom du héros est sur le mur (%s)" % nom)
	_verifier(_vu("[histoire] mur des noms : ") and _vu(" gravé maintenant"), "au journal : le mur, le nom gravé")
	_verifier(_etape() == "02_la_porte/coffre", "puis le coffre du donjon (%s)" % _etape())
	d.finir_etape("coffre")
	_verifier(_etape() == "03_le_village_vide/isaure", "la quête 3 commence (%s)" % _etape())
	await _secondes(12.0)
	_verifier(_vu("[histoire] la porte : Roland retourne à sa place") and roland.global_position.distance_to(sa_place) < 0.5,
		"Roland retourne à sa place")
	# Avec l'horloge du monde, comme en jeu : la cloche, sa vague s'annonce ; sans porte fermée,
	# elle arrive au bout de « minute_s », pour la porte, et frappe. On mesure.
	d.preparer(2)
	_jusqu_aux_portes(d)
	_aller(Vector3(0, 0, 0))
	await _secondes(1.0)
	Horloge.imposee = 1  # un test l'arrête, d'ordinaire
	var deja := _lignes.size()
	_aller(Vector3(68, 0, -2))
	var annonce := -1.0
	var arrivee := -1.0
	var coup := -1.0
	var t := 0.0
	while t < 120.0 and coup < 0.0:
		await physics_frame
		t += 1.0 / 60.0
		if annonce < 0.0 and _vu("[histoire] la porte : la nuit tombe, la cloche sonne", deja):
			annonce = t
		if arrivee < 0.0 and _vu("dit : roland : Ils viennent", deja):  # l'annonce, sans côté écrit
			arrivee = t
		if coup < 0.0 and _vu("[vagues] coup 1 au château", deja):
			coup = t
	var venus := _nombre_venus()
	print("        mesuré : cloche à %.1f s, « Ils viennent … » à %.1f s, premier coup à la porte à %.1f s, %d ennemis" % [annonce, arrivee, coup, venus])
	_verifier(_vu("la vague est appelée, elle s'annonce, %d ennemis, par " % int(r["ennemis"])) and venus >= 10 and venus <= 12,
		"dix à douze ennemis (%d)" % venus)
	_verifier(_vu("dit : roland : Ils viennent", deja), "Roland annonce la vague, sans côté écrit")
	_verifier(annonce >= 0.0 and coup >= 0.0 and arrivee >= 0.0 and coup - arrivee <= 30.0, "trente secondes au plus de l'annonce au premier coup (%.1f s)" % (coup - arrivee))
	_verifier(_etape() == "02_la_porte/vague", "la porte est frappée, l'étape tient (%s)" % _etape())
	for ennemi in vagues.ennemis_vivants():
		if is_instance_valid(ennemi):
			ennemi.subir_degats(10000000)
	await _secondes(4.0)
	Horloge.imposee = 0
	_verifier(_etape() == "02_la_porte/os_des_morts" and _lignes.slice(deja).any(func(l: String) -> bool: return l.begins_with("[vagues] vague ") and " finie " in l),
		"repoussée : les morts devant la porte (%s)" % _etape())
	d.finir_etape("os_des_morts")
	_histoire.replique("pnj_maitre_d_armes")
	d.finir_etape("coffre")
	_verifier(_etape() == "03_le_village_vide/isaure", "la quête 3 commence (%s)" % _etape())


# À la grande porte, avant la cloche : Gaspard et ses trois bombes, puis un point de talent.
func _le_calme_d_avant() -> void:
	var joueur := root.get_node("Joueur")
	_verifier(_etape() == "02_la_porte/bombes" and not _vu("[histoire] la porte : la nuit tombe"), "à la porte, Gaspard d'abord : pas de cloche encore (%s)" % _etape())
	var avant: int = joueur.inventaire.compter("bombe_feu")
	var dite: String = _histoire.replique("pnj_marchand")
	_verifier("Trois bombes" in dite and _etape() == "02_la_porte/point", "Gaspard : « %s »" % dite.replace("\n", " / "))
	await _secondes(1.0)
	_verifier(joueur.inventaire.compter("bombe_feu") == avant + 3 and _vu("[histoire] reçu : bombe_feu ×3"), "trois bombes dans le sac, au journal")
	if _etape() == "02_la_porte/point":
		_histoire.deroulement.finir_etape("point")
	_verifier(_etape() == "02_la_porte/portes", "le point placé : les portes (%s)" % _etape())


# La grande porte, Gaspard, le point de talent : joués pour de bon par
# test_histoire_quete2 ; ici, ils sont faits, et les portes attendent.
func _jusqu_aux_portes(d) -> void:
	for etape: String in ["route", "bombes", "point"]:
		d.finir_etape(etape)


func _nombre_venus() -> int:
	var lecteur := RegEx.create_from_string("\\[vagues\\] vague \\d+ venue seule : (\\d+) ennemis")
	for ligne in _lignes:
		var trouve := lecteur.search(ligne)
		if trouve != null:
			return int(trouve.get_string(1))
	return 0


var _pas_de_l_enfant := -1.0  # m/s, celui de la fiche


func _le_village(emmene: bool) -> void:
	print("\n-- Le village vide, l'enfant %s --" % ("emmené" if emmene else "laissé"))
	var d = _histoire.deroulement
	var village: Village = _acte.village
	if not emmene:
		d.preparer(3)
	# Emmené : le test ne marche pas au pas d'un enfant. Laissé : son vrai pas, le héros le distance.
	if _pas_de_l_enfant < 0.0:
		_pas_de_l_enfant = float(village.reglages["enfant"]["vitesse"])
	village.reglages["enfant"]["vitesse"] = 40.0 if emmene else _pas_de_l_enfant
	var dite: String = _histoire.replique("pnj_marchande_armes")
	_verifier("Ma sœur" in dite and _etape() == "03_le_village_vide/sac", "Isaure : « %s »" % dite)
	_histoire.replique("pnj_marchand")  # test_histoire_quete3 y va à pied
	_histoire.replique("pnj_chauffeur")
	_verifier(_etape() == "03_le_village_vide/route", "Gaspard et le chauffeur ont parlé : la route du village (%s)" % _etape())
	# L'entrée du village, loin des tables : à pied depuis la forge, par les chemins de la carte.
	var entree: Vector3 = village.to_global(Vector3(2.2, 0, 22))
	_verifier(await MarcheAuClavier.par_les_chemins(_heros, entree, "jusqu'au village", 120.0), "à pied, de la forge au village")
	var t := 0.0
	while _etape() == "03_le_village_vide/route" and t < 4.0:
		await _secondes(0.25)
		t += 0.25
	await _secondes(0.5)  # le décor suit l'étape au quart de seconde
	_verifier(_etape() == "03_le_village_vide/tables" and village.tables[0].visible and village.plancher.visible,
		"au village, les tables et la trappe sont là (%s, %.2f s, héros à %.1f m de l'entrée)" % [_etape(), t, Acte.a_plat(_heros.global_position, entree)])
	_verifier(await MarcheAuClavier.par_les_chemins(_heros, village.tables[0].global_position + village.tables[0].global_basis.z * 1.5,
		"jusqu'aux tables", 40.0, func() -> bool: return _etape() == "03_le_village_vide/portes"), "à pied, jusqu'aux tables")
	await _secondes(0.6)
	_verifier(_etape() == "03_le_village_vide/portes", "les tables mises (%s)" % _etape())
	_verifier(await MarcheAuClavier.par_les_chemins(_heros, village.portes[0].global_position + village.portes[0].global_basis.z * 1.5,
		"jusqu'aux portes griffées", 40.0, func() -> bool: return _etape() == "03_le_village_vide/plancher"), "à pied, jusqu'aux portes griffées")
	await _secondes(0.6)
	_verifier(_etape() == "03_le_village_vide/plancher", "les portes griffées (%s)" % _etape())
	_verifier(not village.enfant.visible, "l'enfant est caché")
	_verifier(await MarcheAuClavier.par_les_chemins(_heros, village.trappe.global_position + village.plancher.global_basis.z * 1.2,
		"jusqu'à la trappe", 40.0, func() -> bool: return village.etat == Village.Etat.SORT), "à pied, jusqu'à la trappe")
	await _secondes(0.6)
	_verifier(village.enfant.visible and village.etat == Village.Etat.SORT, "la trappe : l'enfant est là")
	var isaure := Vector3(77, 0, -15.2)
	var dehors: Vector3 = village.to_global(Vector3(2.2, 0, 34))  # sur la route, passé l'entrée
	if emmene:
		await _secondes(3.0)
		_verifier(village.etat == Village.Etat.SUIT, "il suit le héros")
	if emmene:
		var palissade := _la_palissade(village)
		_dans_la_palissade = 0
		_sortie = Vector3.INF
		var suivi := func() -> bool: return _suivre_l_enfant(village, palissade)
		# Comme on est venu : par la route, qui passe l'entrée du village, puis jusqu'à la forge.
		var sorti: bool = await MarcheAuClavier.par_les_chemins(_heros, dehors, "par l'entrée du village", 40.0, suivi)
		var rendu := false
		if sorti:
			rendu = await MarcheAuClavier.par_les_chemins(_heros, isaure + Vector3(4, 0, 4), "l'enfant ramené à la forge", 150.0, suivi)
		_verifier(sorti and rendu, "à pied, l'enfant derrière, par l'entrée du village jusqu'à la forge")
		# La palissade du village (lieu « village_abandonne ») barre le nord-est ; la route passe à côté.
		_verifier(not palissade.is_empty() and _dans_la_palissade == 0 and _sortie != Vector3.INF,
			"l'enfant sort par l'entrée, pas à travers la palissade (%d pièce(s) de palissade, %d images dedans, passé en x %.1f z %.1f du village)" % [
			palissade.size(), _dans_la_palissade, _sortie.x, _sortie.z])
		var venus := _acte.get_children().filter(func(n: Node) -> bool: return n.get_meta("origine", "") == "village vide")
		_verifier(venus.size() == 3, "en chemin, ils sortent des maisons (%d)" % venus.size())
		for ennemi in venus:
			ennemi.queue_free()
		await _secondes(1.0)
		_verifier(_etape() == "03_le_village_vide/retour" and _memoire().valeur("choix:enfant") == "emmene" and _memoire().sait("sauve:enfant"),
			"l'enfant ramené à Isaure : emmené (%s, %s)" % [_etape(), _memoire().valeur("choix:enfant")])
		await _secondes(3.5)
		_verifier(village.etat == Village.Etat.ASSIS and village.enfant.global_position.distance_to(Vector3(79.4, village.enfant.global_position.y, -13.2)) < 0.5,
			"il reste à la forge")
	else:
		# Il repart dès que la trappe s'ouvre, en courant : l'enfant sort, le voit loin, et attend.
		var seul_dehors: bool = await MarcheAuClavier.par_les_chemins(_heros, dehors, "seul, par l'entrée du village", 40.0)
		var seul_rendu := false
		if seul_dehors:
			seul_rendu = await MarcheAuClavier.par_les_chemins(_heros, isaure + Vector3(4, 0, 4), "seul jusqu'à la forge", 150.0)
		_verifier(seul_dehors and seul_rendu, "à pied, seul, par l'entrée du village jusqu'à la forge")
		_verifier(_vu("[histoire] village vide : l'enfant attend"), "en chemin, l'enfant l'a vu partir et attend")
		await _secondes(1.0)
		_verifier(_etape() == "03_le_village_vide/retour" and _memoire().valeur("choix:enfant") == "laisse" and _memoire().sait("perdu:enfant"),
			"revenu seul : laissé (%s, %s)" % [_etape(), _memoire().valeur("choix:enfant")])
		_verifier(not village.enfant.visible, "il est retourné sous le plancher")
	dite = _histoire.replique("pnj_marchande_armes")
	_verifier(("Ce n'est pas le sien" in dite) == emmene and ("Personne d'autre" in dite) != emmene, "Isaure : « %s »" % dite.replace("\n", " / "))
	_verifier(_memoire().sait("fait:03_le_village_vide"), "la quête 3 est finie")


var _dans_la_palissade := 0  # images où l'enfant est dans une pièce de la palissade
var _sortie := Vector3.INF   # là où il a passé la ligne de la palissade, dans le repère du village
const LIGNE_DE_LA_PALISSADE_Z := 27.0  # village_abandonne.json, la pièce « duppel_palissade »


# Les formes de la palissade du lieu, si le lieu est là.
func _la_palissade(village: Village) -> Array[MeshInstance3D]:
	var formes: Array[MeshInstance3D] = []
	for lieu: Node in get_nodes_in_group(&"lieux_vivants"):
		if lieu.get("id") != village.reglages["lieu"]:
			continue
		for piece: Node in lieu.find_children("*", "Node3D", true, false):
			if piece.scene_file_path.ends_with("duppel_palissade.glb"):
				for forme: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
					formes.append(forme)
	return formes


# À chaque image de la marche : l'enfant est-il dans la palissade, et où passe-t-il sa ligne.
func _suivre_l_enfant(village: Village, palissade: Array[MeshInstance3D]) -> bool:
	var pied: Vector3 = village.enfant.global_position + Vector3.UP * 0.5
	for forme in palissade:
		if forme.get_aabb().grow(0.25).has_point(forme.global_transform.affine_inverse() * pied):
			_dans_la_palissade += 1
	var ici: Vector3 = village.to_local(village.enfant.global_position)
	if _sortie == Vector3.INF and ici.z > LIGNE_DE_LA_PALISSADE_Z:
		_sortie = ici
	return false


func _le_journal() -> void:
	print("\n-- Au journal --")
	for attendue: String in ["[histoire] quête 2 commencée", "[histoire] quête 2 finie", "[histoire] quête 3 finie",
			"[histoire] village vide : les tables", "[histoire] village vide : les portes",
			"[histoire] village vide : la trappe", "[histoire] village vide : l'enfant sort",
			"[histoire] village vide : enfant emmené", "[histoire] village vide : enfant laissé",
			"[histoire] village vide : ils sortent des maisons, 3", "[histoire] choix enfant : emmene",
			"[histoire] choix enfant : laisse", "[histoire] dit :  : Un enfant. Vivant.",
			"[histoire] dit : roland : Je grave ton nom", "[histoire] village vide : ", "[histoire] place : l'enfant",
			"[histoire] pluie : elle tombe", "[histoire] pluie : elle cesse",
			"[histoire] nuit : elle tombe sur la forteresse", "[porte] refermée : ", "[histoire] dit : roland : Ferme les portes."]:
		_verifier(_vu(attendue), "au journal : %s" % attendue)


# --- Outils -------------------------------------------------------------------------

func _etape() -> String:
	var d = _histoire.deroulement
	return "%s/%s" % [d.quete_en_cours().get("id", "aucune"), d.etape_en_cours().get("id", "aucune")]


func _memoire():
	return root.get_node("Joueur").histoire


# Pour chaque porte : la vague la vise ; l'objectif la nomme, le repère est dessus, Roland
# la dit, et le premier coup tombe sur elle. Un côté d'essai, devant elle, toutes fermées.
func _les_portes_visees() -> void:
	print("\n-- La porte visée : l'objectif, le repère, Roland et le premier coup --")
	var d = _histoire.deroulement
	var chateau := get_first_node_in_group("chateau_cassable")
	var horloge := Horloge.de(_acte)
	var vagues := get_first_node_in_group("vagues")
	var ecran := Ecran.ici(_acte)
	var cotes: Array = Catalogue.reglages_horloge()["vague"]["cotes"]
	for porte: Node3D in chateau.portes.values():
		var nom: String = porte.reglages["nom"]
		if horloge.en_cours() != "":
			horloge.arreter()
		d.preparer(2)
		_jusqu_aux_portes(d)
		_aller(Vector3(0, 0, 0))
		await _secondes(1.0)
		Horloge.imposee = 1
		var deja := _lignes.size()
		_aller(Vector3(68, 0, -2))
		await _secondes(1.5)
		var devant := porte.global_position + porte.global_basis.z.normalized() * 50.0
		cotes.append({"nom": "l'essai", "x": devant.x, "z": devant.z})
		horloge.garde("vagues")["cote"] = cotes.size() - 1
		# Toutes fermées et entières : la vague d'avant en a peut-être percé une.
		for une: Node in chateau.portes.values():
			une.remettre({"coups": 0, "ouverte": une == porte})
		for mur: Node in chateau.murs.values():
			mur.remettre([0, 0])
		porte.basculer()  # la dernière, comme le héros : « [porte] refermée »
		var coup := ""
		var t := 0.0
		# Lus jusqu'au premier coup : juste après, la vague peut changer de but (un étal), et l'objectif la suit.
		var objectif := ""
		var loin := INF
		while t < 120.0 and coup == "":
			await _secondes(0.5)
			t += 0.5
			if ecran != null and (objectif == "" or not nom in objectif or nom in ecran.objectif_ecrit()):
				objectif = ecran.objectif_ecrit()
				var repere: Variant = ecran.ou_aller()
				loin = (repere as Vector3).distance_to(porte.global_position) if repere is Vector3 else INF
			for ligne: String in _lignes.slice(deja):
				if ligne.begins_with("[vagues] coup 1 au château : "):
					coup = ligne.trim_prefix("[vagues] coup 1 au château : ")
		var dit := _vu("dit : roland : Ils viennent sur %s." % nom, deja)
		print("        %s : premier coup sur « %s » en %.0f s ; objectif « %s » ; repère à %.1f m d'elle ; Roland %s" % [nom, coup, t, objectif, loin, "la nomme" if dit else "ne la nomme pas"])
		_verifier(coup == nom and nom in objectif and loin < 1.5 and dit,
			"%s : l'objectif, le repère et Roland disent la porte que frappe la vague" % nom)
		for ennemi in vagues.ennemis_vivants():
			if is_instance_valid(ennemi):
				ennemi.subir_degats(10000000)
		horloge.garde("vagues")["cote"] = 0  # la vague vit encore : elle ne doit pas lire un côté ôté
		cotes.pop_back()
		await _secondes(2.0)
	if horloge.en_cours() != "":
		horloge.arreter()
	Horloge.imposee = 0
	var fiche_vague: Dictionary = Recit.quete("02_la_porte", d.dossier)["etapes"].filter(func(e: Dictionary) -> bool: return e["id"] == "vague")[0]
	d.preparer(3)
	await _secondes(1.0)
	_verifier(not fiche_vague.has("repere") and str(fiche_vague["journal"]) == "Tiens les portes jusqu'au matin.", "la nuit passée, la fiche redevient la sienne (%s)" % fiche_vague["journal"])


func _les_torches() -> void:
	print("\n-- Les torches --")
	var d = _histoire.deroulement
	await _secondes(4.0)  # le jour revenu, elles s'éteignent en « allume_s »
	_verifier(not _acte.torches.allumees and not _acte.torches.visible, "le jour : pas de torches")
	d.preparer(2)
	_jusqu_aux_portes(d)
	_aller(Vector3(68, 0, -2))
	await _secondes(2.0)
	await _secondes(4.0)
	var lumieres: Array = _acte.torches.find_children("*", "OmniLight3D", true, false)
	var attendues: int = _acte.reglages["torches"]["cour"].size() + 4 * get_first_node_in_group("chateau_cassable").portes.size()
	_verifier(_acte.torches.allumees and lumieres.size() == attendues and lumieres.all(func(l: OmniLight3D) -> bool: return l.light_energy > 1.0),
		"la nuit : %d torches allumées, dans la cour et à chaque porte" % lumieres.size())
	_verifier(_vu("[histoire] torches : %d allumées" % attendues), "au journal : les torches allumées")
	d.preparer(3)
	await _secondes(5.0)
	_verifier(not _acte.torches.allumees and not _acte.torches.visible and _vu("[histoire] torches : éteintes"), "le jour revient : elles s'éteignent")


func _vu(debut: String, depuis := 0) -> bool:
	return _lignes.slice(depuis).any(func(l: String) -> bool: return debut in l)


func _aller(ou: Vector3) -> void:
	var y: Variant = PlaceDeCombat.terrain(_acte, Vector3(ou.x, 60.0, ou.z))
	_heros.global_position = Vector3(ou.x, (y if y != null else ou.y) + 0.3, ou.z)
	_heros.velocity = Vector3.ZERO


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame
