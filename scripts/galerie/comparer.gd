extends RefCounted
## =============================================================================
## comparer.gd — L'avant/après de l'arène : ce qui est dans le jeu, à côté du nouveau
## =============================================================================
## Les sujets viennent de data/comparer.json (son mode d'emploi y est). Chacun a deux
## candidats : n° 1 à gauche, ce qui est dans le jeu ; n° 2 à droite, le nouveau.
## exposition.gd les pose comme les autres, un sujet à la fois, et leur fait faire le même
## geste ; ici, on dit seulement quoi poser et comment.
## La galerie ne connaît pas ces sujets : une réponse part avec ce qu'on avait sous les
## yeux (« vu »), et elle l'écrit comme les autres, dans ses propres fichiers. Le jeu garde
## dans user:// ce qu'il a envoyé, pour savoir ce qui est déjà répondu.

const Montrer := preload("res://scripts/montrer.gd")
const ArmeEnMain := preload("res://scripts/arme_en_main.gd")
const VIGNETTES := "res://assets/interface/montreur/%s.webp"
const COTES := ["avant", "apres"]
const NUMEROS := ["1", "2"]
const DU_JEU := "Il est dans le jeu aujourd'hui."
const LE_NOUVEAU := "Le nouveau."
const SANS_CREDIT := "pas encore noté"  # jamais un chemin de fichier : le joueur le lit
const VERSION := "jeu-comparer"   # aucune version de la galerie ne s'appelle ainsi
const CHOIX := ["prends", "peut-etre", "non"]

## Les tests en changent.
static var chemin := "res://scripts/bdd/data/comparer.json"
static var memoire := "user://galerie_comparer.json"

static var _lu := {}
static var _lu_de := ""


static func donnees() -> Dictionary:
	if _lu_de != chemin:
		var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
		_lu = lu if lu is Dictionary else {"sujets": []}
		_lu_de = chemin
	return _lu


## Les sujets à montrer, comme ceux de la galerie : un sujet dont aucun côté n'existe
## n'est pas là.
static func sujets() -> Array:
	var reponses := _lire_la_memoire()
	var faits := []
	for ligne: Dictionary in donnees().get("sujets", []):
		if not ligne.has_all(["id", "titre", "question", "avant", "apres"]) \
				or not COTES.any(func(cote: String) -> bool: return existe(ligne[cote])):
			continue
		faits.append(_sujet(ligne, reponses.get(ligne["id"], {})))
	return faits


static func _sujet(ligne: Dictionary, sienne: Dictionary) -> Dictionary:
	var choix: Dictionary = sienne.get("choix", {})
	var candidats := []
	for i in 2:
		var cote: Dictionary = ligne[COTES[i]]
		candidats.append({"numero": NUMEROS[i], "nom": cote.get("nom", "Dans le jeu" if i == 0 else "Le nouveau"),
			"explication": cote.get("explication", DU_JEU if i == 0 else LE_NOUVEAU), "fiche": [],
			"auteur": cote.get("auteur", ""), "licence": cote.get("licence", ""), "cote": cote,
			"reponse": choix.get(NUMEROS[i]), "commentaire": sienne.get("commentaires", {}).get(NUMEROS[i], "")})
	var aucun: bool = sienne.get("aucun", false)
	var reponses := candidats.map(func(c: Dictionary) -> Variant: return c["reponse"])
	var sujet := {"id": ligne["id"], "titre": ligne["titre"], "question": ligne["question"],
		"groupe": ligne.get("groupe", ""), "comparer": true, "multiple": false, "aucun": aucun,
		"complet": aucun or not null in reponses or "prends" in reponses, "candidats": candidats}
	var image := _image(ligne)
	if image != "":
		sujet["image"] = image
	return sujet


static func _image(ligne: Dictionary) -> String:
	if ligne.has("image"):
		return ligne["image"]
	for cote: String in COTES:
		if ligne[cote].has("montrer"):
			return VIGNETTES % ligne[cote]["montrer"]
	return ""


## Vrai si ce côté a de quoi être posé, sans rien charger.
static func existe(cote: Dictionary) -> bool:
	if cote.has("glb"):
		return ResourceLoader.exists(cote["glb"]) or FileAccess.file_exists(cote["glb"])
	var fiche := fiche_montrer(cote)
	if fiche.has("scene"):
		return ResourceLoader.exists(fiche["scene"])
	if fiche.has("objet"):
		return ResourceLoader.exists(str(Catalogue.obtenir_objet(fiche["objet"]).get("modele", "")))
	return not fiche.is_empty()


## Ce côté écrit comme une ligne de montrer.json ; {} s'il ne dit pas où le prendre.
static func fiche_montrer(cote: Dictionary) -> Dictionary:
	if cote.has("montrer"):
		return Montrer.trouver(cote["montrer"])
	for source: String in ["pnj", "objet", "decor", "scene", "boss", "dragon", "loup", "corps"]:
		if cote.has(source):
			return cote
	return {}


# --- Poser ------------------------------------------------------------------------------------

## Le fichier à charger avant de poser ce côté, "" s'il n'en a pas.
static func fichier(cote: Dictionary) -> String:
	return cote.get("glb", "")


## Pose [param cote] sous [param ou] ; [param charge] : son GLB, déjà chargé. Rend ce que
## rend Montrer.fabriquer() ({"corps", …}), {} si rien n'est venu.
static func poser(ou: Node3D, cote: Dictionary, charge: Node3D) -> Dictionary:
	var tenu: bool = cote.get("tenu", false)
	var chose: Node3D = charge
	if chose == null and tenu and cote.has("objet"):
		chose = ArmeEnMain.modele(Catalogue.obtenir_objet(cote["objet"]))
	if chose != null:
		if tenu:
			_redresser(chose, cote)
		chose.scale *= float(cote.get("echelle", 1.0))
		chose.rotation_degrees.y += float(cote.get("tourne_deg", 0.0))
		chose.position.y += float(cote.get("monte_m", 0.0))
	if tenu:
		return _porter(ou, chose) if chose != null else {}
	if chose != null:
		ou.add_child(chose)
		return {"corps": chose}
	var fiche := fiche_montrer(cote)
	return Montrer.fabriquer(ou, fiche) if not fiche.is_empty() else {}


# Comme le héros tient cet objet : « rotation_degres » du côté, sinon de l'objet « comme ».
static func _redresser(chose: Node3D, cote: Dictionary) -> void:
	var comme: String = cote.get("comme", cote.get("objet", ""))
	if cote.has("rotation_degres"):
		ArmeEnMain.redresser(chose, cote)
	elif comme != "":
		ArmeEnMain.redresser(chose, Catalogue.obtenir_objet(comme))


# Le porteur, sans ses armes, tient [param chose] : celui des deux côtés est le même.
static func _porter(ou: Node3D, chose: Node3D) -> Dictionary:
	var porteur: Dictionary = donnees().get("porteur", {})
	var fait := Montrer.fabriquer(ou, {"pnj": porteur.get("pnj", "fantome_heros")})
	if fait.is_empty():
		chose.free()
		return {}
	var squelettes: Array = fait["corps"].find_children("*", "Skeleton3D", true, false)
	var os := ""
	if not squelettes.is_empty():
		for sien: BoneAttachment3D in squelettes[0].find_children("*", "BoneAttachment3D", false, false):
			sien.free()
		for nom: String in porteur.get("os", ["handslot.r"]):
			if squelettes[0].find_bone(nom) >= 0:
				os = nom
				break
	if os == "":  # rien pour le tenir : ni lui ni l'objet, et le panneau le dit
		chose.free()
		fait["corps"].free()
		return {}
	var main := BoneAttachment3D.new()
	main.name = "Tenu"
	main.bone_name = os
	squelettes[0].add_child(main)
	main.add_child(chose)
	fait["tenu"] = chose
	return fait


## Le geste de [param siens] qui ressemble à [param geste] : le même nom, sinon le même nom
## en français (« gestes » de galerie.json) ; "" s'il n'en a pas.
static func meme_geste(geste: String, siens: Array, reglages: Dictionary) -> String:
	if geste in siens:
		return geste
	var dit: String = reglages["gestes"].get(geste.get_file(), geste.get_file().to_lower())
	for sien: String in siens:
		if sien.get_file().to_lower() == geste.get_file().to_lower() or reglages["gestes"].get(sien.get_file(), "") == dit:
			return sien
	return ""


# --- Les réponses -----------------------------------------------------------------------------

## Ce qu'on avait sous les yeux : la galerie écrit la réponse pour ce sujet qu'elle n'a pas.
static func vu(sujet: Dictionary) -> Dictionary:
	var noms := {}
	for fiche: Dictionary in sujet["candidats"]:
		noms[fiche["numero"]] = fiche["nom"]
	return {"version": VERSION, "titre": sujet["titre"], "multiple": false, "noms": noms}


## Retient une réponse que la galerie a écrite. Les mêmes règles qu'elle : la dernière compte.
static func retenir(reponse: Dictionary) -> void:
	var toutes := _lire_la_memoire()
	var sienne: Dictionary = toutes.get_or_add(reponse["sujet"], {"aucun": false, "choix": {}, "commentaires": {}})
	var numero = reponse.get("candidat")
	var dit: String = reponse["reponse"]
	if dit == "commentaire":
		sienne["commentaires"][numero] = str(reponse.get("texte", "")).strip_edges()
	elif dit == "aucun" or dit == "prends":  # un seul à prendre : l'autre est remplacé
		for n: String in sienne["choix"].keys():
			if sienne["choix"][n] == "prends":
				sienne["choix"].erase(n)
		sienne["aucun"] = dit == "aucun"
	if dit in CHOIX:
		sienne["choix"][numero] = dit
		if dit != "non":
			sienne["aucun"] = false
	var fichier_memoire := FileAccess.open(memoire, FileAccess.WRITE)
	if fichier_memoire == null:
		push_warning("comparer.gd : réponse pas gardée, %s (%s)" % [memoire, error_string(FileAccess.get_open_error())])
		return
	fichier_memoire.store_string(JSON.stringify(toutes, "\t"))
	var debug: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Debug")
	if debug != null:
		debug.noter("galerie", "avant / après, réponse gardée : %s, %s sur %s" % [reponse["sujet"], dit, numero if numero != null else "le sujet"])


static func _lire_la_memoire() -> Dictionary:
	if not FileAccess.file_exists(memoire):
		return {}
	var lu = JSON.parse_string(FileAccess.get_file_as_string(memoire))
	return lu if lu is Dictionary else {}
