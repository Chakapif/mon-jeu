extends SceneTree
## =============================================================================
## test_objets_realistes.gd — Objets, coffres et mannequins de la carte d'essai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_objets_realistes.gd
## Sur la carte d'essai : chaque objet a un modèle, posé par terre et non flottant, à la
## hauteur de l'ancien ; le couvercle du coffre personnel s'ouvre ; le mannequin de paille
## bouge quand on le frappe. La carte de jeu, Jeanzantest et une carte qui hérite de
## l'essai gardent tout comme avant.

const Cartes := preload("res://scripts/cartes.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const Mannequin := preload("res://scripts/mannequin.gd")
const ObjetAuSol := preload("res://scripts/objet_au_sol.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const NOUVEAUX := "res://assets/objets/"
const DONNEES := "res://scripts/bdd/data/"
## Les anciens modèles : [largeur, hauteur] en m, mesurés dans leur fichier.
const TAILLES := {"potion_vie": [0.37, 0.89], "grande_potion_vie": [0.37, 0.89], "potion_mana": [0.37, 0.89],
	"grande_potion_mana": [0.37, 0.89], "potion_vitesse": [0.37, 0.89], "potion_resistance": [0.37, 0.89],
	"potion_force": [0.37, 0.89], "potion_regeneration": [0.37, 0.89],
	"fiole_givre": [0.74, 0.91], "bombe_feu": [0.38, 0.42], "bombe_choc": [0.38, 0.42], "piece": [0.36, 0.13],
	"livre_magicien": [0.42, 0.58]}
## Une fiole ronde est plus large que l'ancienne, toute droite : c'est sa forme qui la fait
## reconnaître. Elle garde sa hauteur (à 10 cm près) et ne dépasse pas cette largeur, en m.
const LARGE_AU_PLUS := 0.65
## Les outils se tiennent au même endroit : la même longueur au-dessus et au-dessous de la main.
const OUTILS := {"hache_bucheron": [-0.27, 0.97], "pioche": [-0.32, 1.40]}
const TIRS_DU_HEROS := ["tir_rapide", "tir_puissant", "tir_multiple", "pluie_fleches", "fleche_explosive", "tir_en_eventail"]

var _echecs := 0
var _joueur: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	await _ouvrir("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute %s" % [Catalogue.lister_erreurs()])
	_tester_les_fichiers()
	_tester_les_photos()
	_tester_les_tailles()
	_tester_au_sol()
	_tester_les_coffres()
	await _tester_les_mannequins()
	await _tester_le_maitre_d_armes()
	# La Forteresse du Nord a ses propres étals : le marché d'ici se voit sans elle.
	Catalogue.forcer_systeme("chateau_nord", false)
	await _ouvrir("essai")
	_tester_les_etals()
	Catalogue.revenir_aux_differences()
	for carte: String in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		_garder_les_anciens(carte)
	CarteHeritiere.preparer()
	await _ouvrir("essai")
	_garder_les_anciens("carte qui hérite de l'essai")
	CarteHeritiere.ranger()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _ouvrir(carte: String) -> void:
	print("\n-- Carte : %s --" % carte)
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin and current_scene.is_node_ready():
			break
	await _images(20)
	_joueur = get_first_node_in_group("joueur")


func _sac_du_gobelin() -> String:
	return Catalogue.obtenir_pnj("gobelin_voleur")["voleur"]["sac"]


# --- La carte d'essai -------------------------------------------------------------

func _tester_les_fichiers() -> void:
	var fiche := ObjetsRealistes.fiche()
	var chemins: Array = fiche["modeles"].values() + fiche["decors"].values() + fiche["projectiles"].values() \
		+ fiche["projectiles"].keys() + fiche["au_sol"].values().map(func(p: Dictionary) -> String: return p["modele"])
	chemins += fiche["portes"].values() + fiche["portes_ternis"].keys()
	var absents := chemins.filter(func(c: String) -> bool: return not ResourceLoader.exists(c))
	_verifier(absents.is_empty(), "%d modèles, tous là %s" % [chemins.size(), absents])
	var inconnus: Array = (fiche["modeles"].keys() + fiche["au_sol"].keys()).filter(
		func(id: String) -> bool: return Catalogue.obtenir_objet(id).is_empty())
	_verifier(inconnus.is_empty(), "chacun pour un objet qui existe %s" % [inconnus])
	var plats := Catalogue.lister_objets().filter(func(o: Dictionary) -> bool:
		return str(ObjetsRealistes.au_sol(o).get("modele", o["modele"])) == "").map(func(o: Dictionary) -> String: return o["id"])
	_verifier(plats.is_empty(), "plus aucun objet n'est une icône plate par terre %s" % [plats])
	var dessines := Catalogue.lister_objets().filter(func(o: Dictionary) -> bool:
		if str(o["emplacement"]) in ["arme", "bouclier"]:
			return false  # les armes ont leur propre système
		var chemin := str(ObjetsRealistes.au_sol(o).get("modele", o["modele"]))
		return "kaykit" in chemin or "quaternius" in chemin).map(func(o: Dictionary) -> String: return o["id"])
	_verifier(dessines.is_empty(), "plus aucun n'a un modèle de dessin animé %s" % [dessines])
	var tireurs := Catalogue.lister_pnjs().filter(func(p: Dictionary) -> bool: return "Skeleton_Arrow" in str(p["attaque"].get("modele", "")))
	_verifier(tireurs.is_empty(), "les ennemis tirent la vraie flèche")
	_verifier(_sac_du_gobelin() == NOUVEAUX + "sac_de_butin.glb", "le gobelin voleur emporte un vrai sac de toile")
	for id: String in TIRS_DU_HEROS:
		_verifier(not "kaykit" in str(Catalogue.obtenir_capacite(id)["modele"]), "%s : le héros tire la vraie flèche" % id)
	for id: String in ["casque", "anneau_elfique", "longue_vue"]:
		_verifier(Catalogue.obtenir_objet(id)["modele"] == "", "%s : rien de plus en main" % id)


# Sa petite image est la photo de son modèle, pas un dessin.
func _tester_les_photos() -> void:
	var sans := []
	for objet: Dictionary in Catalogue.lister_objets():
		if not ObjetsRealistes.est_une_photo(str(objet["icone"])) and ObjetsRealistes.modele_a_photographier(objet) != "":
			sans.append(objet["id"])
	_verifier(sans.is_empty(), "chaque objet a sa photo dans le sac %s" % [sans])
	for sorte: String in ["or", "argent", "cuivre"]:
		_verifier(ObjetsRealistes.image("piece_" + sorte, "") != "", "la pièce : %s" % sorte)


func _tester_les_tailles() -> void:
	for id: String in TAILLES:
		var scene := (load(Catalogue.obtenir_objet(id)["modele"]) as PackedScene).instantiate() as Node3D
		root.add_child(scene)
		var boite := _boite(scene)
		var large := maxf(boite.size.x, boite.size.z)
		var avant: Array = TAILLES[id]
		_verifier(large > float(avant[0]) * 0.75 and large < maxf(float(avant[0]) * 1.25, LARGE_AU_PLUS) and absf(boite.size.y - float(avant[1])) < 0.1,
			"%s : %.2f m de large, %.2f m de haut (avant : %.2f et %.2f)" % [id, large, boite.size.y, avant[0], avant[1]])
		scene.free()
	for id: String in OUTILS:
		var outil := (load(Catalogue.obtenir_objet(id)["modele"]) as PackedScene).instantiate() as Node3D
		root.add_child(outil)
		var boite := _boite(outil)
		_verifier(absf(boite.position.y - float(OUTILS[id][0])) < 0.08 and absf(boite.end.y - float(OUTILS[id][1])) < 0.08
			and boite.position.x < -boite.end.x * 0.95, "%s : de %.2f à %.2f m de la main, le fer du même côté" % [id, boite.position.y, boite.end.y])
		outil.free()


# Chaque objet, dans une rareté : posé (à 5 cm près), pas debout sur la tranche, avec son reflet.
func _tester_au_sol() -> void:
	var fautes := {"flotte": [], "icône": [], "reflet": [], "trop haut": []}
	for objet: Dictionary in Catalogue.lister_objets():
		var pose := ObjetAuSol.new({"cle": objet["id"], "quantite": 1, "position": Vector3.ZERO},
			{"nom": objet["nom"], "icone": objet["icone"], "couleur": "#ffffff"})
		root.add_child(pose)
		if not pose.find_children("*", "Sprite3D", true, false).is_empty():
			fautes["icône"].append(objet["id"])
		var boite := _boite(pose._visuel)
		if absf(boite.position.y) > 0.05:
			fautes["flotte"].append("%s (%.2f m)" % [objet["id"], boite.position.y])
		if (str(objet["emplacement"]) != "" or objet["type"] == "outil") and boite.size.y > 0.75:
			fautes["trop haut"].append("%s (%.2f m)" % [objet["id"], boite.size.y])
		if _mailles(pose._visuel).any(func(m: MeshInstance3D) -> bool: return m.material_overlay == null):
			fautes["reflet"].append(objet["id"])
		pose.free()
	for faute: String in fautes:
		_verifier(fautes[faute].is_empty(), "par terre, aucun objet en faute : %s %s" % [faute, fautes[faute]])


func _tester_les_coffres() -> void:
	var coffres := get_nodes_in_group("coffres")
	var attendus := {"CoffreDepart": "coffre_chene", "CoffrePlaine": "coffre_fer", "CoffreChateau": "coffre_chene"}
	var poses := coffres.map(func(c: Node) -> String: return "%s : %s" % [c.name if c.sorte == "" else c.sorte, c.get_node("Modele").scene_file_path.get_file()])
	_verifier(coffres.size() >= 4 and coffres.all(func(c: Node) -> bool:
			return _vient_de(c.get_node("Modele"), "coffre_ferrures" if c.sorte == "tour" else attendus.get(String(c.name), ""))),
		"%d coffres de butin, chacun le modèle de son endroit %s" % [coffres.size(), poses])
	var modeles := {}
	for coffre: Node in coffres:
		modeles[coffre.get_node("Modele").scene_file_path] = coffre
	_verifier(modeles.size() == 3, "les trois modèles servent")
	_verifier(ObjetsRealistes.coffre_de("un endroit jamais vu") == "coffre_fer", "un coffre ailleurs a le fer rouillé")
	_verifier(ObjetsRealistes.fiche()["coffres"].values().all(func(m: String) -> bool: return ObjetsRealistes.fiche()["decors"].has(m)),
		"chaque endroit nomme un modèle qui existe")
	var personnel := current_scene.get_node("Essais/CoffrePersonnel")
	_verifier(_vient_de(personnel.get_node("Modele"), "coffre_personnel"), "le coffre personnel aussi")
	var couvercle: Node3D = personnel._couvercle
	_verifier(couvercle != null and is_equal_approx(couvercle.rotation_degrees.x, personnel.COUVERCLE_AU_REPOS), "il reste entrouvert : on voit l'or")
	var ferme := _boite(couvercle).size.y
	couvercle.rotation_degrees.x = personnel.COUVERCLE_OUVERT
	_verifier(_boite(couvercle).end.y > _boite(personnel.get_node("Modele/coffre_personnel") if personnel.has_node("Modele/coffre_personnel") else personnel).position.y + ferme,
		"ouvert, le couvercle se dresse derrière")
	couvercle.rotation_degrees.x = personnel.COUVERCLE_AU_REPOS
	# Ce qu'on touche n'a pas changé, et le modèle le remplit.
	for cas: Array in modeles.values().map(func(c: Node) -> Array: return [c, Vector3(1.2, 0.9, 0.9)]) + [[personnel, Vector3(1.92, 1.2, 1.5)]]:
		var forme: BoxShape3D = cas[0].get_node("Forme").shape
		var boite := _boite(cas[0].get_node("Modele"))
		_verifier(forme.size == cas[1], "%s : la même collision, %s" % [cas[0].name, forme.size])
		_verifier(maxf(boite.size.x, boite.size.z) > forme.size.x * 0.85 and boite.size.y > forme.size.y * 0.85,
			"%s : le modèle la remplit, %s" % [cas[0].name, boite.size.snappedf(0.01)])


func _tester_les_mannequins() -> void:
	var tous := current_scene.get_node("Essais/Mannequins").get_children()
	_verifier(tous.size() == 3 and tous.all(func(m: Node) -> bool: return m._paille != null), "trois mannequins de paille")
	var un: Node3D = tous[0]
	var os: Array = un.modele_racine.find_children("*", "Skeleton3D", true, false)
	_verifier(os.all(func(s: Skeleton3D) -> bool: return s.find_children("*", "MeshInstance3D", true, false).all(
		func(m: MeshInstance3D) -> bool: return not m.is_visible_in_tree())), "le squelette ne se voit plus")
	un.subir_degats(12)
	var penche := 0.0
	un._secousse.pause()  # pas à pas : des images trop rapides ou trop lentes manqueraient le plus fort
	for i in 35:
		un._secousse.custom_step(0.02)
		penche = maxf(penche, rad_to_deg(un._paille.basis.y.angle_to(Vector3.UP)))
	_verifier(penche > 2.0 and penche < 12.0, "frappé, il penche de %.1f degrés" % penche)
	await _images(60)
	_verifier(un._paille.basis.is_equal_approx(Basis()), "puis il revient droit")
	_verifier(un.est_vivant(), "et ne meurt pas")


# Les deux mannequins de Roland : ceux qu'on frappe, à la taille et à la place des anciens. Un coup
# d'épée porte, le chiffre s'écrit, ils restent debout et ne sont pas un ennemi sur la carte.
func _tester_le_maitre_d_armes() -> void:
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var recus := {}
	var compter := func(cible: Node3D, _sort: String, voulu: int, pris: int, evite: String, _critique: bool) -> void:
		recus[cible.name] = [voulu, pris, evite]
	root.get_node("Joueur").coup_donne.connect(compter)
	for cote: String in ["MannequinGauche", "MannequinDroit"]:
		var mannequin: Node3D = current_scene.get_node("Essais/MaitreDArmes/" + cote)
		_verifier(mannequin is Mannequin and mannequin._paille != null and mannequin.is_in_group("ennemis"), "%s de Roland : en paille, et on peut le viser" % cote)
		var boite := _boite(mannequin._paille)
		_verifier(absf(boite.end.y - mannequin.global_position.y - 1.84) < 0.1, "%s : la taille de l'ancien (%.2f m)" % [cote, boite.end.y - mannequin.global_position.y])
		heros.global_position = mannequin.global_position + Vector3(-1.6, 0.1, 0.0)
		heros.velocity = Vector3.ZERO
		await _images(5)
		heros.get_node("Ciblage").choisir(mannequin)
		var combat := heros.get_node("CombatJoueur")
		combat._recharges.clear()
		combat.stats.mana_courante = combat.stats.mana_max
		_verifier(combat.lancer("coup_puissant"), "%s : le coup part" % cote)
		for i in 120:
			if recus.has(mannequin.name):
				break
			await physics_frame
		_verifier(recus.get(mannequin.name, [0, 1, ""])[0] > 0 and recus[mannequin.name][2] == "mannequin", "%s : frappé %s" % [cote, recus.get(mannequin.name)])
		await _images(60)
		_verifier(mannequin.est_vivant() and is_equal_approx(mannequin._paille.scale.y, 0.9), "%s : debout, à sa taille" % cote)
	root.get_node("Joueur").coup_donne.disconnect(compter)
	var vue: Node = current_scene.get_node("Minimap/ZoneMinimap/Cadre/Bord/Vue")
	var points := func() -> int: return vue.reperes().filter(func(r: Dictionary) -> bool: return r["genre"] == "ennemi").size()
	var sans: int = points.call()
	for cote: String in ["MannequinGauche", "MannequinDroit"]:
		current_scene.get_node("Essais/MaitreDArmes/" + cote).sur_la_carte = true
	_verifier(points.call() == sans + 2, "ni l'un ni l'autre n'est un point rouge sur la minimap")


# Les marchandises du marché : à la place des anciennes, posées sur leur étal.
func _tester_les_etals() -> void:
	var marche: Node3D = current_scene.find_child("EtalPotions", true, false).get_parent()
	var etals: Dictionary = ObjetsRealistes.fiche()["etals"]
	for chemin: String in etals:
		var objet := marche.get_node_or_null(chemin) as Node3D
		if etals[chemin]["modele"] == "":
			_verifier(objet == null, chemin + " : parti")
			continue
		var bas := _boite(objet).position.y - (objet.get_parent() as Node3D).global_position.y
		_verifier(objet.scene_file_path == etals[chemin]["modele"] and absf(bas - float(etals[chemin]["hauteur"])) < 0.03,
			"%s : %s, posé à %.2f m" % [chemin, objet.scene_file_path.get_file(), bas])


# --- Les autres cartes --------------------------------------------------------------

# Les données lues sans le catalogue : ce que la carte avait avant ce chantier.
func _garder_les_anciens(carte: String) -> void:
	_verifier("quaternius" in _sac_du_gobelin(), "%s : le gobelin garde son sac d'avant" % carte)
	_verifier(not ObjetsRealistes.actif(), "%s : système éteint" % carte)
	var avant := {}
	for objet: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(DONNEES + "objets.json")):
		avant[objet["id"]] = str(objet.get("modele", ""))
	var changes := Catalogue.lister_objets().filter(func(o: Dictionary) -> bool: return o["modele"] != avant.get(o["id"], "")).map(
		func(o: Dictionary) -> String: return o["id"])
	_verifier(changes.is_empty(), "%s : aucun objet n'a changé de modèle %s" % [carte, changes])
	_verifier(Catalogue.lister_objets().all(func(o: Dictionary) -> bool: return not ObjetsRealistes.est_une_photo(str(o["icone"]))),
		"%s : les petites images d'avant" % carte)
	_verifier(Catalogue.lister_pnjs().all(func(p: Dictionary) -> bool: return not NOUVEAUX in str(p["attaque"].get("modele", ""))),
		"%s : les ennemis gardent leur flèche" % carte)
	_verifier(TIRS_DU_HEROS.all(func(id: String) -> bool: return not NOUVEAUX in str(Catalogue.obtenir_capacite(id)["modele"])),
		"%s : le héros garde la sienne" % carte)
	var intrus := current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.scene_file_path.begins_with(NOUVEAUX))
	_verifier(intrus.is_empty(), "%s : aucun nouveau modèle posé %s" % [carte, intrus])
	for coffre: Node in get_nodes_in_group("coffres"):
		_verifier(coffre.get_node("Modele").scene_file_path.ends_with("chest.glb"), "%s : %s garde son modèle" % [carte, coffre.name])
	var casque := ObjetAuSol.new({"cle": "casque", "quantite": 1, "position": Vector3.ZERO},
		{"nom": "Casque", "icone": Catalogue.obtenir_objet("casque")["icone"], "couleur": "#ffffff"})
	root.add_child(casque)
	_verifier(casque.find_children("*", "Sprite3D", true, false).size() == 1, "%s : un casque par terre garde son icône" % carte)
	casque.free()


# --- Outils ---------------------------------------------------------------------------

func _vient_de(noeud: Node, quoi: String) -> bool:
	return noeud.scene_file_path == ObjetsRealistes.fiche()["decors"].get(quoi, "")


# Ses maillages, sans le signe qui flotte au-dessus (signes_realistes).
func _mailles(noeud: Node) -> Array:
	return (noeud.find_children("*", "MeshInstance3D", true, false) + ([noeud] if noeud is MeshInstance3D else [])) \
		.filter(func(maille: Node) -> bool: return maille.name != Signes.NOM)


# La boîte des maillages visibles, dans le monde, au plus juste.
func _boite(noeud: Node) -> AABB:
	var boite := AABB()
	for maille: MeshInstance3D in _mailles(noeud):
		for point in maille.mesh.get_faces():
			var ici := maille.global_transform * point
			boite = AABB(ici, Vector3.ZERO) if boite == AABB() else boite.expand(ici)
	return boite
