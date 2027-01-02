extends RefCounted
## =============================================================================
## relever_sur_place.gd — Relever le héros au château sans recharger la grande carte
## =============================================================================
## Mort sur la carte qui a un château (data/mort.json) : recharger la carte prendrait vingt secondes, à
## chaque mort. Ici, derrière le même écran noir, seul ce que la quête ratée a changé est remis comme
## dans la partie que sauvegarde.gd vient d'écrire (refaire_la_quete.gd) :
##   - ce qui attendait le noir s'arrête (vagues, combat final, gardiens des îles) ; l'autre monde se ferme ;
##   - les événements en cours de l'horloge du monde finissent, ce qui est acquis reste ;
##   - ce que l'histoire a posé s'en va, avec tout ce qui a été ajouté à la carte depuis son ouverture ;
##   - ce qui lit la partie en s'ouvrant (les lieux de la quête, le phare, l'œuf, le loup…) est refait à neuf,
##     par le même code qu'à l'ouverture de la carte ;
##   - les ennemis de la carte sont tous à leur poste, et le héros est ce qu'il était au coup mortel : rien
##     de ce qui arrive pendant sa chute ne compte, ni gain ni perte.
## Un morceau qui casse, ou qui ne répond plus (relever() rend faux, arretee(), silence_ms()) : retour_au_spawn.gd
## refait tout d'une traite (refaire_d_une_traite()). Recharger la carte prend à elle seule plus que les dix secondes
## permises à une mort.
## Tout ce qui ne se prête pas à cela recharge la carte, comme avant (possible()) : le grand siège, et une
## mort dans les premières secondes, avant que la carte soit posée.
## Preuve : test_mort_sur_place.gd compare, quête par quête, avec la carte rechargée.

const Refaire := preload("res://scripts/histoire/refaire_la_quete.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const Etalement := preload("res://scripts/etalement.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const CorpsBoss := preload("res://scripts/corps_boss.gd")
const Reapparition := preload("res://scripts/reapparition.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")

const D_ORIGINE := &"enfants_d_origine"  # sur la carte : ce qu'elle contenait, une fois posée
const ENNEMIS := &"ennemis_d_origine"  # sur la carte : ceux qu'elle pose elle-même, hors des postes
const SANS_L_HISTOIRE := &"sans_l_histoire"  # sur un habitant : sa place, son process_mode, s'il se voit
const HABITANTS := &"habitants_d_origine"  # sur la carte : où était chacun, et comment
const POSEE_APRES := 60                  # images de physique après le dernier lieu posé
const LIEUX_MAX_MS := 4000               # au plus, l'attente des lieux refaits
## Ajoutés plus tard par le jeu lui-même, pas par une quête : ils restent. De même les cartes des chemins,
## calculées à la première venue d'un gros, et partagées (navigation_ennemis.gd).
const RESTENT := ["PassageMonde"]
## Posé par l'histoire sur la carte, même à l'ouverture : ce n'est pas à la carte. Il s'en va, et l'histoire le
## repose quand c'est son moment. Tout ce qu'elle ajoute à la scène porte ce groupe ; ses scripts se
## reconnaissent à leur dossier (test_mort_sur_place.gd relit le code).
const DE_L_HISTOIRE := &"de_l_histoire"
## Refaits à neuf : ils lisent la partie quand ils s'ouvrent, ou retiennent ce que la quête leur a fait.
const A_REFAIRE := ["Essais/HistoireActe1a", "LieuxActe1b", "OeufDeLaCarte", "LoupDeLaCarte", "ElephantsGuerre", "Essais/RochersRoulants", "Essais/ButinLaisse", "Essais/ObjetsAuSol"]

## Pour un test : la remise en place ne finit jamais.
static var muette := false
## Chaque remise en place a son numéro : une autre a commencé, ou le secours (annuler()), et elle s'arrête là.
static var _tour := 0
## Une longue image n'est pas un silence : il en faut plusieurs sans un signe de relever().
const IMAGES_SANS_SIGNE := 5
static var _signe := [0, 0]  # le dernier : [milliseconde, image]
static var _vivante: WeakRef  # ne tient qu'à relever() : une erreur qui l'arrête la fait disparaître


## À l'ouverture de la carte (retour_au_spawn.gd) : retient ce qu'elle contient, une fois tout posé.
static func retenir(carte: Node) -> void:
	var arbre := carte.get_tree()
	var calmes := 0
	while calmes < POSEE_APRES:
		await arbre.physics_frame
		if not is_instance_valid(carte) or not carte.is_inside_tree():
			return
		calmes = calmes + 1 if Etalement.en_attente() == 0 and arbre.get_first_node_in_group("prechauffage") == null else 0
	var la := {}
	for enfant: Node in carte.get_children():
		la[enfant.get_instance_id()] = true
	carte.set_meta(D_ORIGINE, la)
	var habitants := {}
	retenir_les_places(arbre)  # ceux qui sont arrivés depuis
	for pnj: Node in carte.find_children("*", "Node3D", true, false):  # pas par leur groupe : la fin de l'histoire les en sort
		if pnj.has_meta(SANS_L_HISTOIRE):
			habitants[pnj] = pnj.get_meta(SANS_L_HISTOIRE)
	carte.set_meta(HABITANTS, habitants)
	carte.set_meta(ENNEMIS, arbre.get_nodes_in_group("ennemis").filter(_pose_par_la_carte.bind(carte)).map(Reapparition.recette))


# Un mannequin, une bête… Les postes, les boss et ce qui est refait à neuf ont chacun leur façon de revenir.
static func _pose_par_la_carte(ennemi: Node, carte: Node) -> bool:
	return ennemi.scene_file_path != "" and not ennemi.is_in_group(DE_L_HISTOIRE) and ennemi.has_method("est_vivant") and not ennemi.has_meta("poste_bulle") \
		and not ennemi.is_in_group("boss") and carte.is_ancestor_of(ennemi) \
		and not A_REFAIRE.any(func(c: String) -> bool: return carte.has_node(c) and carte.get_node(c).is_ancestor_of(ennemi)) \
		and not carte.get_tree().get_nodes_in_group(LieuVivant.GROUPE).any(func(l: Node) -> bool: return l.is_ancestor_of(ennemi))


static func _ramener_les_ennemis(carte: Node) -> bool:
	for recette: Dictionary in carte.get_meta(ENNEMIS, []):
		if not is_instance_valid(recette["parent"]):
			continue
		var la: Node = recette["parent"].get_node_or_null(NodePath(String(recette["nom"])))
		if la != null and la.est_vivant():
			continue
		if la != null:
			la.free()
		Reapparition.refaire(recette)
	return true


## Où la carte a mis chacun, et comment : histoire.gd l'appelle avant de toucher à quoi que ce soit. Ensuite,
## une étape reprise en route a pu en déplacer un, et la fin de l'histoire les cacher.
static func retenir_les_places(arbre: SceneTree) -> void:
	for pnj: Node in arbre.get_nodes_in_group("pnj_amicaux"):
		if pnj is Node3D and not pnj.has_meta(SANS_L_HISTOIRE):
			pnj.set_meta(SANS_L_HISTOIRE, [pnj.global_transform, pnj.process_mode, pnj.visible])


# Chacun à sa place, debout et visible : une scène a pu le déplacer, ou vider la forteresse. Ceux que
# l'histoire sait morts sont cachés juste après (histoire.gd, carte_ouverte()).
static func _ramener_les_habitants(carte: Node, histoire: Node) -> bool:
	var habitants: Dictionary = carte.get_meta(HABITANTS, {})
	for pnj: Variant in habitants:
		if not is_instance_valid(pnj):
			continue
		pnj.remove_meta(&"histoire_avant")
		pnj.process_mode = habitants[pnj][1]
		pnj.visible = habitants[pnj][2]
		pnj.global_transform = habitants[pnj][0]
		pnj.add_to_group("pnj_amicaux")
	if histoire != null:
		histoire._caches.clear()
	return true


## Faux : il faut recharger la carte.
static func possible(arbre: SceneTree, sauvegarde: Node, regles: Dictionary) -> bool:
	return sauvegarde.quete_refaite() and not sauvegarde.en_visite() and regles["chateau"].has(sauvegarde.carte) \
		and arbre.current_scene != null and arbre.current_scene.has_meta(D_ORIGINE)


## Vrai : une erreur de script a arrêté relever() en route, elle ne rendra jamais la main.
static func arretee() -> bool:
	return _vivante != null and _vivante.get_ref() == null


## Depuis combien de millisecondes relever() ne donne plus signe de vie.
static func silence_ms() -> int:
	return Time.get_ticks_msec() - _signe[0] if Engine.get_process_frames() - _signe[1] >= IMAGES_SANS_SIGNE else 0


## L'écran est noir. [param apres] : ce que sauvegarde.gd a écrit, {"joueur", "lieux", "chateau", "position"…}.
## Rend la main quand la carte est prête à être vue ; faux si elle ne l'est pas : au secours de finir.
## Chaque morceau rend vrai à sa dernière ligne : coupé par une erreur, il rend faux.
static func relever(arbre: SceneTree, apres: Dictionary) -> bool:
	var temoin := RefCounted.new()
	_vivante = weakref(temoin)
	_tour += 1
	var tour := _tour
	_signe = [Time.get_ticks_msec(), Engine.get_process_frames()]
	var debut := Time.get_ticks_msec()
	var carte := arbre.current_scene
	var retires: Array[String] = []
	for morceau: Variant in _morceaux(arbre, apres, retires):
		if morceau is Array:
			if not morceau[1].call():
				return false
			continue
		for i: int in morceau:
			await arbre.process_frame
		while muette and tour == _tour:
			await arbre.process_frame
		if _trop_tard(arbre, carte, tour):
			return false
	var images := 0
	var attend := Time.get_ticks_msec()
	while images < 3 or lieux_en_attente() and Time.get_ticks_msec() - attend < LIEUX_MAX_MS:
		await arbre.physics_frame
		if _trop_tard(arbre, carte, tour):
			return false
		images += 1
	if not rouvrir(arbre):
		return false
	arbre.root.get_node("Debug").noter("carte", "relevé au château sans recharger la carte : %d ms, %d restes de la quête retirés (%s)" % [
		Time.get_ticks_msec() - debut, retires.size(), ", ".join(retires)])
	return true


# Ce qui se remet en place, dans l'ordre : [son nom, ce qui le fait]. Un nombre : tant d'images à laisser passer,
# pour ce qui se fait à la fin d'une image. [param secours] : la partie se rend coûte que coûte.
static func _morceaux(arbre: SceneTree, apres: Dictionary, retires: Array[String], secours := false) -> Array:
	var carte := arbre.current_scene
	var heros := arbre.get_first_node_in_group("joueur") as CharacterBody3D
	var histoire := arbre.root.get_node_or_null("Histoire")
	return [
		["le héros à terre", _poser_le_heros_a_terre.bind(arbre, heros)],
		2,  # ce qui attendait le noir
		["l'autre monde", _fermer_l_autre_monde.bind(carte)],
		["les événements", _finir_les_evenements.bind(arbre)],
		1,
		["l'histoire", _retirer_l_histoire.bind(histoire)],
		["les restes de la quête", _retirer_les_restes.bind(arbre, carte, retires)],
		["la partie", _rendre_la_partie.bind(arbre, apres, secours)],
		["le héros au château", _poser_au_chateau.bind(heros, apres)],
		["les lieux", _refaire_les_noeuds.bind(arbre, carte)],
		["les habitants", _ramener_les_habitants.bind(carte, histoire)],
		["les ennemis", _ramener_les_ennemis.bind(carte)],
		["les murs et les portes", _remettre_le_chateau.bind(arbre)],
		["les dragons", _remettre_les_dragons.bind(arbre)],
		["les postes", _remettre_les_postes.bind(arbre)],
	]


## Le secours : les mêmes morceaux, dans la même image, et chacun pour soi. L'un casse : les autres se font, comme dans
## le programme livré, qui saute une ligne en faute. Rend le nom de ceux qui ont cassé. Ensuite, quand lieux_en_attente()
## est faux ou que le temps presse : rouvrir().
static func refaire_d_une_traite(arbre: SceneTree, apres: Dictionary) -> Array[String]:
	annuler()
	var casses: Array[String] = []
	var retires: Array[String] = []
	for morceau: Variant in _morceaux(arbre, apres, retires, true):
		if morceau is Array and not morceau[1].call():
			casses.append(morceau[0])
	return casses


## La remise en place en cours s'arrête à sa prochaine image, si elle en voit une.
static func annuler() -> void:
	_tour += 1


## Des lieux refaits se posent encore, un peu à chaque image (etalement.gd).
static func lieux_en_attente() -> bool:
	return Etalement.en_attente() > 0


## Tout est en place : l'histoire reprend, et rien ne frappe le héros au réveil.
static func rouvrir(arbre: SceneTree) -> bool:
	var heros := arbre.get_first_node_in_group("joueur") as CharacterBody3D
	var histoire := arbre.root.get_node_or_null("Histoire")
	if histoire != null:
		histoire.carte_ouverte()
	var abri: Node = arbre.get_first_node_in_group("retour_sur")
	if abri != null:
		abri.proteger("relevé au château")
		abri.mettre_a_l_abri(heros, heros.global_position)
	return true


# Après chaque attente : relever() vit encore, est-ce toujours son tour, et la carte est-elle toujours la sienne ?
static func _trop_tard(arbre: SceneTree, carte: Variant, tour: int) -> bool:
	_signe = [Time.get_ticks_msec(), Engine.get_process_frames()]
	return tour != _tour or not is_instance_valid(carte) or arbre.current_scene != carte


static func _poser_le_heros_a_terre(arbre: SceneTree, heros: CharacterBody3D) -> bool:
	for dragon: Node in arbre.get_nodes_in_group("dragon_allie"):
		if dragon.en_selle:
			dragon.quitter_la_selle("le héros est mort")
	for nom: String in ["VolPlane", "VolMJ"]:
		var vol := heros.get_node_or_null(nom)
		if vol != null and vol.actif():
			if nom == "VolPlane":
				vol.arreter("le héros est mort")
			else:
				vol.eteindre()
	if heros.has_meta(&"position_a_ecrire"):  # dans le train (gare.gd)
		heros.remove_meta(&"position_a_ecrire")
	OutilsJoueur.relever(heros)
	return true


static func _fermer_l_autre_monde(carte: Node) -> bool:
	var passage := carte.get_node_or_null("PassageMonde")
	if passage != null and passage.ailleurs():
		passage._quitter_le_monde()
		passage._en_route = false
	return true


# Comme /stop (arret_general.gd), y compris ce qui vient à son heure.
static func _finir_les_evenements(arbre: SceneTree) -> bool:
	for duel: Node in arbre.get_nodes_in_group("duel_dragons"):
		duel._tout_lacher()
	for vagues: Node in arbre.get_nodes_in_group("vagues"):
		if vagues.en_cours():
			vagues.arreter()
	var horloge := arbre.get_first_node_in_group("horloge_du_monde")
	if horloge != null:
		for id: String in horloge.memoire["evenements"]:
			if horloge.etat(id) != Horloge.ATTENTE:
				horloge.finir(id)
	for navire: Node in arbre.get_nodes_in_group(&"navire_fantome"):
		navire.brume.lever()
	for groupe: String in ["projectiles_ennemis", "projectiles_joueur"]:
		for tir: Node in arbre.get_nodes_in_group(groupe):
			tir.queue_free()
	return true


static func _retirer_l_histoire(histoire: Node) -> bool:
	if histoire != null:
		histoire.retirer_de_la_carte()
	return true


static func _poser_au_chateau(heros: CharacterBody3D, apres: Dictionary) -> bool:
	heros.global_position = apres["position"]
	heros.velocity = Vector3.ZERO
	heros.reset_physics_interpolation()
	return true


static func _remettre_les_postes(arbre: SceneTree) -> bool:
	for bulle: Node in arbre.get_nodes_in_group("postes_ennemis"):
		bulle.tout_remettre()
	return true


# Ce qui n'était pas là quand la carte s'est ouverte : figurants, corps, tirs, feux, portails, sons.
static func _retirer_les_restes(arbre: SceneTree, carte: Node, noms: Array[String]) -> bool:
	var origine: Dictionary = carte.get_meta(D_ORIGINE)
	for enfant: Node in carte.get_children():
		if origine.has(enfant.get_instance_id()) and not _de_l_histoire(enfant) or str(enfant.name) in RESTENT \
				or enfant is Navigation or enfant.is_queued_for_deletion():
			continue
		if enfant.has_method("eclaircir"):  # une nuit en plein jour (ciel_sombre.gd) : le ciel d'abord
			enfant.eclaircir(0.0)
		noms.append(str(enfant.name))
		enfant.free()
	for ennemi: Node in arbre.get_nodes_in_group("ennemis"):
		if ennemi.has_method("est_vivant") and not ennemi.est_vivant() and not ennemi.has_meta("poste_bulle") \
				and not ennemi.is_in_group("boss"):
			ennemi.queue_free()
	return true


# La partie écrite, dans le jeu en marche. L'horloge du monde et ses nœuds tiennent sa mémoire : elle est
# changée sur place. [param secours] : si la photo ne se relit pas, ce que la mort a gardé en mémoire.
static func _rendre_la_partie(arbre: SceneTree, apres: Dictionary, secours: bool) -> bool:
	var sauvegarde := arbre.root.get_node("Sauvegarde")
	if not sauvegarde.rendre_le_coup_mortel(apres):
		if not secours:
			return false
		sauvegarde.rendre_de_memoire(apres)
	var horloge := arbre.get_first_node_in_group("horloge_du_monde")
	if horloge != null and sauvegarde.lieux.has(Horloge.SYSTEME):
		_verser(horloge.memoire, sauvegarde.lieux[Horloge.SYSTEME]["memoire"])
		sauvegarde.lieux[Horloge.SYSTEME]["memoire"] = horloge.memoire
	return true


static func _de_l_histoire(noeud: Node) -> bool:
	var script := noeud.get_script() as Script
	return noeud.is_in_group(DE_L_HISTOIRE) or script != null and script.resource_path.begins_with("res://scripts/histoire") \
		and not str(noeud.name) in A_REFAIRE


static func _verser(dans: Dictionary, lu: Dictionary) -> void:
	for cle: Variant in dans.keys():
		if not lu.has(cle):
			dans.erase(cle)
	for cle: Variant in lu:
		if dans.get(cle) is Dictionary and lu[cle] is Dictionary:
			_verser(dans[cle], lu[cle])
		else:
			dans[cle] = lu[cle]


static func _refaire_les_noeuds(arbre: SceneTree, carte: Node) -> bool:
	var fiche := Refaire.en_cours(arbre.root.get_node("Joueur").quetes.vers_dictionnaire())
	for chemin: String in A_REFAIRE:
		_a_neuf(carte.get_node_or_null(chemin))
	for nom in Refaire.lieux_de(fiche) if not fiche.is_empty() else []:
		_a_neuf(LieuVivant.trouver(arbre, nom))
	for combat: Node in arbre.get_nodes_in_group("boss_final"):
		combat._deja_gagne = false  # le portail noir se rouvre, comme sur une carte neuve
	for trone: Node in carte.find_children("*", "Node3D", true, false):
		if trone.get_script() != null and trone.get_script().resource_path == "res://scripts/trone_grande_salle.gd" and "_vu" in trone:
			trone._vu = false
	return true


# Le même nœud, à la même place, refait par sa scène ou son script.
static func _a_neuf(ancien: Node) -> void:
	if ancien == null:
		return
	var parent := ancien.get_parent()
	var rang := ancien.get_index()
	var nom := ancien.name
	var neuf: Node = (load(ancien.scene_file_path) as PackedScene).instantiate() if ancien.scene_file_path != "" \
		else (ancien.get_script() as GDScript).new()
	var carte := parent.get_tree().current_scene
	var origine: Dictionary = carte.get_meta(D_ORIGINE)
	ancien.free()
	neuf.name = nom
	parent.add_child(neuf)
	parent.move_child(neuf, rang)
	origine[neuf.get_instance_id()] = true


# Un mur ou une porte dont la partie ne dit rien est intact, et la porte ouverte, comme sur une carte neuve.
static func _remettre_le_chateau(arbre: SceneTree) -> bool:
	var chateau: Dictionary = arbre.root.get_node("Sauvegarde").chateau
	var cassable := arbre.get_first_node_in_group("chateau_cassable")
	if cassable == null:
		return true
	for nom: String in cassable.murs:
		var coups: Array = chateau.get("murs", {}).get(nom, [0, 0])
		if cassable.murs[nom].etat() != coups.map(func(n: Variant) -> int: return int(n)):
			cassable.murs[nom].remettre(coups)
	for nom: String in cassable.portes:
		var voulue: Dictionary = chateau.get("portes", {}).get(nom, {"coups": 0, "ouverte": true})
		if str(cassable.portes[nom].etat()) != str({"coups": int(voulue["coups"]), "ouverte": voulue["ouverte"]}):
			cassable.portes[nom].remettre(voulue)
	return true


# evenement_manche.gd a tout oublié au noir, les îles et la victoire comprises : il relit la partie, comme à
# l'ouverture de la carte.
static func _remettre_les_dragons(arbre: SceneTree) -> bool:
	for evenement: Node in arbre.get_nodes_in_group("evenement_manche"):
		if not evenement._reprendre_a_l_horloge():
			evenement.demarrer(0)
	for boss: Node in arbre.get_nodes_in_group("boss"):
		if "duel" in boss and not is_instance_valid(boss.duel):
			boss.duel = null  # son combat à deux est parti : boss.gd demande seulement s'il est vide
	# Remis à neuf, un boss pas fouillé laisse son corps dans le monde (corps_boss.gd). Comme sur une carte
	# neuve, ce qu'il devait au héros l'attend dans un coffre (butin_laisse.gd).
	for corps: Node in arbre.get_nodes_in_group("ennemis"):
		if is_instance_valid(corps) and corps.get_parent() is CorpsBoss:
			corps.get_parent().queue_free()
	return true
