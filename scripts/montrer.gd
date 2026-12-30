extends Node3D
## =============================================================================
## montrer.gd — /montrer : des modèles du jeu, posés devant le héros pour les regarder
## =============================================================================
##     /montrer cethiel vorndrak          l'un à côté de l'autre, tournés vers le héros
##     /montrer vorndrak geste=vol
##     /montrer rien                      les enlève
## Ce ne sont que des corps à voir : ni vie, ni attaque, ni collision, dans aucun groupe
## du combat. Rien n'est enregistré ; ils partent avec la carte.
## La liste est fermée : data/montrer.json. Déclaré par actions_essai.gd.
## Aucun modèle n'est écrit là-bas : chacun est pris où le jeu prend le sien, à sa taille.

const Mots := preload("res://scripts/mots_proches.gd")
const Calques := preload("res://scripts/calques.gd")
const PNJ := "res://scenes/pnj.tscn"  # chargés à l'emploi
const BOSS := "res://scripts/boss.gd"
const DRAGON := "res://scripts/dragon.gd"
const LOUP := "res://scripts/loup.gd"
const PeauVorndrak := preload("res://scripts/peau_vorndrak.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const Matieres := preload("res://scripts/lieux/matieres_pierre.gd")
const CHEMIN := "res://scripts/bdd/data/montrer.json"
const GROUPE := &"montres"
const RIEN := "rien"
const RECONNU := 0.7
const PIERRE := Vector3(1.3, 0.95, 0.7)  # m : ce qui porte une arme
const PENTE := 0.6             # jusqu'où le sol peut monter ou descendre, par mètre d'écart
const PART_DE_RECUL := 0.4     # de la largeur du rang : il tient tout entier à l'écran
## Gestes d'un personnage de pnjs.json -> clé de ses « animations ».
const GESTES_PNJ := {"repos": "repos", "marche": "poursuite", "attaque": "attaque", "mort": "mort"}

static var _donnees := {}


static func donnees() -> Dictionary:
	if _donnees.is_empty():
		_donnees = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _donnees


## La fiche de ce nom, avec ou sans accents et petites fautes ; {} s'il n'y en a pas.
static func trouver(nom: String) -> Dictionary:
	var voulu := Mots.simple(nom)
	var trouvee := {}
	var mieux := RECONNU
	for fiche: Dictionary in donnees()["modeles"]:
		for sien: String in [fiche["id"]] + fiche.get("noms", []):
			var ressemble := Mots.ressemblance(Mots.simple(sien), voulu)
			if ressemble > mieux:
				trouvee = fiche
				mieux = ressemble
	return trouvee


## Enlève ce qui est montré, puis pose [param noms]. Rend {"ok", "texte"}.
static func commande(heros: Node3D, noms: Array, geste: String) -> Dictionary:
	if noms.is_empty():
		return _dire(true, "Que veux-tu voir ? Clique, puis Entrée :\n" + _liste())
	if Mots.simple(noms[0]) == RIEN:
		return _dire(true, "Enlevé." if enlever(heros.get_tree()) > 0 else "Rien n'était montré.")
	var fiches := []
	for nom: String in noms:
		var fiche := trouver(nom)
		if fiche.is_empty():
			return _dire(false, "Je ne sais pas montrer « %s ». Il y a :\n%s" % [nom, _liste()])
		fiches.append(fiche)
	enlever(heros.get_tree())
	var rang: Node3D = (load("res://scripts/montrer.gd") as GDScript).new()
	heros.get_parent().add_child(rang)
	return rang._montrer(heros, fiches, geste)


static func enlever(arbre: SceneTree) -> int:
	var montres := arbre.get_nodes_in_group(GROUPE)
	for rang in montres:
		rang.free()
	return montres.size()


static func _liste() -> String:
	return "\n".join(donnees()["modeles"].map(func(f: Dictionary) -> String: return "/montrer %s : %s" % [f["id"], f["nom"]]))


static func _dire(ok: bool, texte: String) -> Dictionary:
	return {"ok": ok, "texte": texte}


func _init() -> void:
	name = "Montres"
	add_to_group(GROUPE)


# De gauche à droite, vus par le héros.
func _montrer(heros: Node3D, fiches: Array, geste: String) -> Dictionary:
	var places := []
	var x := 0.0
	for i in fiches.size():
		var large: float = fiches[i]["largeur_m"]
		if i > 0:
			x += maxf(_vide(fiches[i - 1]), _vide(fiches[i]))
		places.append(x + large / 2.0)
		x += large
	var plus_gros: float = fiches.map(func(f: Dictionary) -> float: return f["largeur_m"]).max()
	var recul := maxf(float(donnees()["devant_m"]) + plus_gros / 2.0, x * PART_DE_RECUL)
	var devant := Vector3(sin(heros.cap), 0.0, cos(heros.cap))
	var droite := devant.cross(Vector3.UP)
	var dits := []
	for i in fiches.size():
		var ou: Vector3 = heros.global_position + devant * recul + droite * (places[i] - x / 2.0)
		ou.y = _sol(heros, ou)
		var fait := fabriquer(self, fiches[i], geste)
		if fait.is_empty():
			dits.append("%s (son modèle manque)" % fiches[i]["nom"])
			continue
		var corps: Node3D = fait["corps"]
		corps.global_position = ou + Vector3.UP * float(fait.get("monte_m", 0.0))
		corps.rotation.y = heros.cap + PI
		dits.append(fiches[i]["nom"] + fait["dit"])
	var texte := "Voilà, de gauche à droite : %s." % ", ".join(dits) if dits.size() > 1 else "Voilà : %s." % dits[0]
	get_node("/root/Debug").noter("montrer", "%s, à %.0f m" % [", ".join(dits), recul])
	return _dire(true, texte + "\n/montrer rien : pour l'enlever")


static func _vide(fiche: Dictionary) -> float:
	return fiche.get("vide_m", donnees()["vide_m"])


## Le corps de cette fiche, ajouté sous [param ou] : {"corps", "dit", "monte_m", "version"} ;
## {} si aucun fichier n'est là.
static func fabriquer(ou: Node3D, fiche: Dictionary, geste := "") -> Dictionary:
	if fiche.has("pnj"):
		return _poser_un_pnj(ou, fiche, geste)
	if fiche.has("objet") or fiche.has("decor"):
		return _poser_une_chose(ou, fiche)
	if fiche.has("corps"):
		return _poser_le_sorcier(ou, fiche)
	if fiche.has("montre"):
		return _poser_un_montre(ou, fiche)
	var vrai := _modele_du_jeu(fiche)
	if not ResourceLoader.exists(vrai["fichier"]):
		push_warning("montrer.gd : modèle absent, %s" % vrai["fichier"])
		return {}
	var corps: Node3D = (load(vrai["fichier"]) as PackedScene).instantiate()
	if fiche.has("dragon") and vrai["fichier"] == load(DRAGON).MODELES["vorndrak"]["scene"]:
		PeauVorndrak.habiller(corps, fiche.get("peau", ""), "montré : %s" % fiche["id"])
	corps.scale = Vector3.ONE * float(vrai.get("echelle", 1.0))
	ou.add_child(corps)
	if corps is CollisionObject3D:
		corps.collision_layer = 0
	return {"corps": corps, "version": _credit(fiche, vrai["fichier"]), "monte_m": vrai.get("monte_m", 0.0),
		"dit": _jouer(corps, fiche.get("gestes", {}), geste)}


# Le fichier et la taille, lus là où le jeu les lit pour lui.
static func _modele_du_jeu(fiche: Dictionary) -> Dictionary:
	if fiche.has("boss"):
		var boss := Catalogue.obtenir_pnj(fiche["boss"])
		return {"fichier": load(BOSS).fichier_du_corps(boss, boss["modele"])}
	if fiche.has("dragon"):
		var dragon: GDScript = load(DRAGON)
		var sien: String = dragon.corps_du_jeu(dragon.get_property_default_value(&"modele"))
		var modele: Dictionary = dragon.MODELES[sien]
		var vrai := {"fichier": modele["scene"], "echelle": dragon.echelle_du_corps(sien, dragon.get_property_default_value(&"envergure"))}
		if not modele.has("sol"):
			vrai["monte_m"] = float(modele["centre"]) * float(vrai["echelle"])  # il ne sait que voler
		return vrai
	if fiche.has("loup"):
		var loup: Dictionary = load(LOUP).reglages()
		return {"fichier": loup["modele"], "echelle": loup["taille"]}
	return {"fichier": fiche["scene"]}


# Auteur et licence du modèle montré, par son nom de fichier ou de dossier ; sinon, ceux de
# assets/CREDITS.md.
static func _credit(fiche: Dictionary, fichier: String) -> Dictionary:
	var credits: Dictionary = fiche.get("credits", {})
	var note: Dictionary = credits.get(fichier.get_file().get_basename(), credits.get(fichier.get_base_dir().get_file(), {}))
	return note if not note.is_empty() else credit_du_fichier(fichier)


const CREDITS := "res://assets/CREDITS.md"
static var _credits_lus: Array = []  # [chemin sous assets/, auteur, licence], le plus long chemin d'abord


## Auteur et licence d'un fichier de assets/, lus dans assets/CREDITS.md : la ligne dont le
## chemin est le plus long début du sien. Jamais un chemin ni un renvoi (« voir… ») : {} alors.
static func credit_du_fichier(fichier: String) -> Dictionary:
	if _credits_lus.is_empty():
		_lire_les_credits()
	var chemin := fichier.trim_prefix("res://assets/")
	for ligne: Array in _credits_lus:
		if chemin == ligne[0] or chemin.begins_with(ligne[0] if ligne[0].ends_with("_") else ligne[0] + "/"):
			return {"auteur": ligne[1], "licence": ligne[2]} if ligne[1] != "" else {}
	return {}


# Une ligne du tableau : | `chemin`, `autre` — ce que c'est | Auteur | Licence | Obligation |
static func _lire_les_credits() -> void:
	var texte := FileAccess.get_file_as_string(CREDITS)
	var guillemets := RegEx.create_from_string("`([^`]+)`")
	for ligne: String in texte.split("\n"):
		var cases := ligne.split("|")
		if cases.size() < 5 or not ligne.begins_with("| `"):
			continue
		var element := cases[1].split(" — ")[0]
		var auteur := cases[2].replace("`", "").replace("**", "").strip_edges()
		# Un renvoi vers une page ou un fichier n'est pas un nom.
		if "voir" in auteur or "/" in auteur or ".md" in auteur:
			auteur = "Poly Haven" if "Poly Haven" in cases[1] else ""
		var dossier := ""
		for trouve: RegExMatch in guillemets.search_all(element):
			var nom := trouve.get_string(1).trim_suffix("/").trim_suffix("*")
			if "/" in nom:
				dossier = nom.get_base_dir()
			elif dossier != "":
				nom = dossier + "/" + nom
			else:
				continue
			_credits_lus.append([nom, auteur, cases[3].replace("`", "").strip_edges()])
	_credits_lus.sort_custom(func(a: Array, b: Array) -> bool: return a[0].length() > b[0].length())
	if _credits_lus.is_empty():
		_credits_lus.append(["\u0000", "", ""])  # lu une fois, même absent


# À la taille qu'il a la première fois qu'on le voit, au bord du lac.
static func _poser_le_sorcier(ou: Node3D, fiche: Dictionary) -> Dictionary:
	var corps: Node3D = (load(fiche["corps"]) as GDScript).new()
	var sienne: Dictionary = corps.fiche()
	corps.entier = true
	corps.scale = Vector3.ONE * float(sienne["mise_en_scene"]["taille_m"]["lac"]) / float(sienne["hauteur_m"])
	ou.add_child(corps)
	return {"corps": corps, "dit": "", "version": _credit(fiche, sienne["modele"])}


# Un corps qui a sa façon d'être montré (scripts/galerie/montre_*.gd) : il se prépare lui-même,
# avec ce que son combat lit.
static func _poser_un_montre(ou: Node3D, fiche: Dictionary) -> Dictionary:
	var corps: Node3D = (load(fiche["montre"]) as GDScript).new()
	ou.add_child(corps)
	corps.pour_le_montreur()
	var credits: Dictionary = fiche.get("credits", {})
	return {"corps": corps, "dit": "", "version": credits.values()[0] if not credits.is_empty() else {}}


# Une arme ou un objet du sac, couché sur une pierre ; un décor, à même le sol. Le modèle est
# celui que le jeu lui donne sur cette carte.
static func _poser_une_chose(ou: Node3D, fiche: Dictionary) -> Dictionary:
	var fichier: String = Catalogue.obtenir_objet(fiche["objet"]).get("modele", "") if fiche.has("objet") \
		else ObjetsRealistes.fiche()["decors"][fiche["decor"]]
	if not ResourceLoader.exists(fichier):
		push_warning("montrer.gd : modèle absent, « %s »" % fichier)
		return {}
	var tout := Node3D.new()
	ou.add_child(tout)
	var chose: Node3D = (load(fichier) as PackedScene).instantiate()
	var tenue := Node3D.new()
	tenue.add_child(chose)
	tout.add_child(tenue)
	if fiche.has("objet"):
		ObjetsRealistes.coucher(chose)
		var pierre := MeshInstance3D.new()
		pierre.mesh = BoxMesh.new()
		pierre.mesh.size = PIERRE
		pierre.material_override = Matieres.pierre("mur")
		pierre.material_override.vertex_color_use_as_albedo = false
		pierre.position.y = PIERRE.y / 2.0
		tout.add_child(pierre)
		var boite := ObjetsRealistes._boite(tenue, Transform3D())
		tenue.position = Vector3(-boite.get_center().x, PIERRE.y - boite.position.y, -boite.get_center().z)
	return {"corps": tout, "dit": "", "version": _credit(fiche, fichier)}


# Le personnage tel que le jeu l'habille ; il ne garde ni corps, ni place parmi les autres.
static func _poser_un_pnj(ou: Node3D, fiche: Dictionary, geste: String) -> Dictionary:
	var corps: CharacterBody3D = (load(PNJ) as PackedScene).instantiate()
	if fiche.has("script"):
		corps.set_script(load(fiche["script"]))
	corps.id_pnj = fiche["pnj"]
	ou.add_child(corps)
	corps.remove_from_group("pnj")
	corps.collision_layer = 0
	corps.collision_mask = 0
	if corps.donnees["taille_m"] > 0.0:
		corps._mettre_a_la_taille(corps.donnees["taille_m"])
	corps.modele_racine.rotation.y = corps.decalage_orientation
	var clip: String = corps.donnees["animations"].get(GESTES_PNJ.get(geste, ""), "")
	var sait: bool = corps.lecteur.has_animation(corps.bibliotheque_animations + "/" + clip)
	if sait:
		corps._jouer(clip)
	var modele: Node = corps.modele_racine.get_child(0) if corps.modele_racine.get_child_count() > 0 else null
	return {"corps": corps, "dit": "" if sait or geste == "" else " (il n'a pas ce geste)",
		"version": _credit(fiche, modele.scene_file_path if modele != null else "")}


# En boucle, sauf la mort. Rend ce qu'il faut en dire.
static func _jouer(corps: Node3D, gestes: Dictionary, geste: String) -> String:
	if gestes.is_empty():
		return ""
	var lecteurs := corps.find_children("*", "AnimationPlayer", true, false)
	var su := gestes.has(geste)
	var clip: String = gestes[geste] if su else gestes.values()[0]
	if not lecteurs.is_empty() and lecteurs[0].has_animation(clip):
		if geste != "mort" and lecteurs[0].get_animation(clip).loop_mode == Animation.LOOP_NONE:
			_en_boucle(lecteurs[0], clip)
		else:
			lecteurs[0].play(clip)
	return "" if su or geste == "" else " (gestes : %s)" % ", ".join(gestes.keys())


# Sans toucher à l'animation : le vrai dragon joue la même.
static func _en_boucle(lecteur: AnimationPlayer, clip: String) -> void:
	lecteur.play(clip)
	lecteur.animation_finished.connect(func(_fini: StringName) -> void: lecteur.play(clip))


# Le sol sous ce point, ou la hauteur du héros s'il n'y en a pas.
static func _sol(heros: Node3D, ou: Vector3) -> float:
	var ecart := 2.5 + PENTE * Vector2(ou.x - heros.global_position.x, ou.z - heros.global_position.z).length()
	var touche := heros.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		ou + Vector3.UP * ecart, ou + Vector3.DOWN * ecart, Calques.DECOR, [heros.get_rid()]))
	return touche["position"].y if not touche.is_empty() else heros.global_position.y
