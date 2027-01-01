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
##   - les ennemis de la carte sont tous à leur poste.
## Tout ce qui ne se prête pas à cela recharge la carte, comme avant (possible()) : le grand siège, et une
## mort dans les premières secondes, avant que la carte soit posée.
## Preuve : test_mort_sur_place.gd compare, quête par quête, avec la carte rechargée.

const Refaire := preload("res://scripts/histoire/refaire_la_quete.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const Etalement := preload("res://scripts/etalement.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const CorpsBoss := preload("res://scripts/corps_boss.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")

const D_ORIGINE := &"enfants_d_origine"  # sur la carte : ce qu'elle contenait, une fois posée
const HABITANTS := &"habitants_d_origine"  # sur la carte : où était chacun, et comment
const POSEE_APRES := 60                  # images de physique après le dernier lieu posé
const LIEUX_MAX := 600                   # au plus, en images, l'attente des lieux refaits
## Ajoutés plus tard par le jeu lui-même, pas par une quête : ils restent. De même les cartes des chemins,
## calculées à la première venue d'un gros, et partagées (navigation_ennemis.gd).
const RESTENT := ["PassageMonde"]
## Retirés même s'ils étaient là à l'ouverture de la carte : l'histoire les repose quand c'est leur moment.
const DE_L_HISTOIRE := ["PortailsDeMorvan"]  # portes_qui_restent.gd
## Refaits à neuf : ils lisent la partie quand ils s'ouvrent, ou retiennent ce que la quête leur a fait.
const A_REFAIRE := ["Essais/HistoireActe1a", "LieuxActe1b", "OeufDeLaCarte", "LoupDeLaCarte", "ElephantsGuerre", "Essais/RochersRoulants", "Essais/ButinLaisse"]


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
	for pnj: Node in arbre.get_nodes_in_group("pnj_amicaux") + _caches(arbre):
		if pnj is Node3D:
			var vu: Array = pnj.get_meta(&"histoire_avant", [pnj.process_mode, pnj.visible])  # mort : histoire.gd l'a caché
			habitants[pnj] = [pnj.global_transform, vu[0], vu[1]]
	carte.set_meta(HABITANTS, habitants)


static func _caches(arbre: SceneTree) -> Array:
	var histoire := arbre.root.get_node_or_null("Histoire")
	return histoire._caches.values().filter(func(n: Variant) -> bool: return is_instance_valid(n)) if histoire != null else []


# Chacun à sa place, debout et visible : une scène a pu le déplacer, ou vider la forteresse. Ceux que
# l'histoire sait morts sont cachés juste après (histoire.gd, carte_ouverte()).
static func _ramener_les_habitants(carte: Node, histoire: Node) -> void:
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


## Faux : il faut recharger la carte.
static func possible(arbre: SceneTree, sauvegarde: Node, regles: Dictionary) -> bool:
	return sauvegarde.quete_refaite() and not sauvegarde.en_visite() and regles["chateau"].has(sauvegarde.carte) \
		and arbre.current_scene != null and arbre.current_scene.has_meta(D_ORIGINE)


## L'écran est noir. [param apres] : ce que sauvegarde.gd a écrit, {"joueur", "lieux", "chateau", "position"}.
## Rend la main quand la carte est prête à être vue.
static func relever(arbre: SceneTree, apres: Dictionary) -> void:
	var debut := Time.get_ticks_msec()
	var carte := arbre.current_scene
	var sauvegarde := arbre.root.get_node("Sauvegarde")
	var heros := arbre.get_first_node_in_group("joueur") as CharacterBody3D
	_poser_le_heros_a_terre(arbre, heros)
	for i in 2:  # ce qui attendait le noir, et se fait à la fin de l'image
		await arbre.process_frame
	_fermer_l_autre_monde(carte)
	_finir_les_evenements(arbre)
	await arbre.process_frame
	var histoire := arbre.root.get_node_or_null("Histoire")
	if histoire != null:
		histoire.retirer_de_la_carte()
	var retires := _retirer_les_restes(arbre, carte)
	_rendre_la_partie(arbre, sauvegarde, apres)
	heros.global_position = apres["position"]
	heros.velocity = Vector3.ZERO
	heros.reset_physics_interpolation()
	var fiche := Refaire.en_cours(arbre.root.get_node("Joueur").quetes.vers_dictionnaire())
	_refaire_les_noeuds(arbre, carte, fiche)
	_ramener_les_habitants(carte, histoire)
	_remettre_le_chateau(arbre, apres["chateau"])
	_remettre_les_dragons(arbre)
	for bulle: Node in arbre.get_nodes_in_group("postes_ennemis"):
		bulle.tout_remettre()
	var images := 0
	while images < 3 or Etalement.en_attente() > 0 and images < LIEUX_MAX:
		await arbre.physics_frame
		images += 1
	if histoire != null:
		histoire.carte_ouverte()
	var abri: Node = arbre.get_first_node_in_group("retour_sur")
	if abri != null:
		abri.proteger("relevé au château")
		abri.mettre_a_l_abri(heros, heros.global_position)
	arbre.root.get_node("Debug").noter("carte", "relevé au château sans recharger la carte : %d ms, %d restes de la quête retirés (%s)" % [
		Time.get_ticks_msec() - debut, retires.size(), ", ".join(retires)])


static func _poser_le_heros_a_terre(arbre: SceneTree, heros: CharacterBody3D) -> void:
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


static func _fermer_l_autre_monde(carte: Node) -> void:
	var passage := carte.get_node_or_null("PassageMonde")
	if passage != null and passage.ailleurs():
		passage._quitter_le_monde()
		passage._en_route = false


# Comme /stop (arret_general.gd), y compris ce qui vient à son heure.
static func _finir_les_evenements(arbre: SceneTree) -> void:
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


# Ce qui n'était pas là quand la carte s'est ouverte : figurants, corps, tirs, feux, portails, sons.
static func _retirer_les_restes(arbre: SceneTree, carte: Node) -> PackedStringArray:
	var origine: Dictionary = carte.get_meta(D_ORIGINE)
	var noms: PackedStringArray = []
	for enfant: Node in carte.get_children():
		if origine.has(enfant.get_instance_id()) and not str(enfant.name) in DE_L_HISTOIRE or str(enfant.name) in RESTENT \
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
	return noms


# La partie écrite, dans le jeu en marche. L'horloge du monde et ses nœuds tiennent sa mémoire : elle est
# changée sur place.
static func _rendre_la_partie(arbre: SceneTree, sauvegarde: Node, apres: Dictionary) -> void:
	var horloge := arbre.get_first_node_in_group("horloge_du_monde")
	if horloge != null and apres["lieux"].has(Horloge.SYSTEME):
		_verser(horloge.memoire, apres["lieux"][Horloge.SYSTEME]["memoire"])
		apres["lieux"][Horloge.SYSTEME]["memoire"] = horloge.memoire
	sauvegarde.lieux = apres["lieux"]
	sauvegarde.chateau = apres["chateau"]
	var joueur := arbre.root.get_node("Joueur")
	joueur.vague = 0
	joueur.dragon = apres["joueur"].get("dragon", {}).duplicate(true)
	joueur.compagnon = apres["joueur"].get("compagnon", {}).duplicate(true)
	joueur.histoire.charger_dictionnaire(apres["joueur"].get("histoire"))
	joueur.quetes.charger_dictionnaire(apres["joueur"]["quetes"])


static func _verser(dans: Dictionary, lu: Dictionary) -> void:
	for cle: Variant in dans.keys():
		if not lu.has(cle):
			dans.erase(cle)
	for cle: Variant in lu:
		if dans.get(cle) is Dictionary and lu[cle] is Dictionary:
			_verser(dans[cle], lu[cle])
		else:
			dans[cle] = lu[cle]


static func _refaire_les_noeuds(arbre: SceneTree, carte: Node, fiche: Dictionary) -> void:
	for chemin: String in A_REFAIRE:
		_a_neuf(carte.get_node_or_null(chemin))
	for nom in Refaire.lieux_de(fiche) if not fiche.is_empty() else []:
		_a_neuf(LieuVivant.trouver(arbre, nom))
	for combat: Node in arbre.get_nodes_in_group("boss_final"):
		combat._deja_gagne = false  # le portail noir se rouvre, comme sur une carte neuve
	for trone: Node in carte.find_children("*", "Node3D", true, false):
		if trone.get_script() != null and trone.get_script().resource_path == "res://scripts/trone_grande_salle.gd" and "_vu" in trone:
			trone._vu = false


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
static func _remettre_le_chateau(arbre: SceneTree, chateau: Dictionary) -> void:
	var cassable := arbre.get_first_node_in_group("chateau_cassable")
	if cassable == null:
		return
	for nom: String in cassable.murs:
		var coups: Array = chateau.get("murs", {}).get(nom, [0, 0])
		if cassable.murs[nom].etat() != coups.map(func(n: Variant) -> int: return int(n)):
			cassable.murs[nom].remettre(coups)
	for nom: String in cassable.portes:
		var voulue: Dictionary = chateau.get("portes", {}).get(nom, {"coups": 0, "ouverte": true})
		if str(cassable.portes[nom].etat()) != str({"coups": int(voulue["coups"]), "ouverte": voulue["ouverte"]}):
			cassable.portes[nom].remettre(voulue)


# evenement_manche.gd a tout oublié au noir, les îles et la victoire comprises : il relit la partie, comme à
# l'ouverture de la carte.
static func _remettre_les_dragons(arbre: SceneTree) -> void:
	for evenement: Node in arbre.get_nodes_in_group("evenement_manche"):
		if not evenement._reprendre_a_l_horloge():
			evenement.demarrer(0)
	# Remis à neuf, un boss pas fouillé laisse son corps dans le monde (corps_boss.gd). Comme sur une carte
	# neuve, ce qu'il devait au héros l'attend dans un coffre (butin_laisse.gd).
	for corps: Node in arbre.get_nodes_in_group("ennemis"):
		if is_instance_valid(corps) and corps.get_parent() is CorpsBoss:
			corps.get_parent().queue_free()
