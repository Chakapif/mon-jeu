extends RefCounted
## =============================================================================
## emmene_moi.gd — /lieu : emmène le héros, toujours en lieu sûr
## =============================================================================
## Les noms sont dans data/emmene_moi.json, les places dans la carte. On arrive au plus
## près du lieu, sur un sol plat et sec, sans toit ni mur sur soi, et sans ennemi à côté
## (retour_sur.gd). S'il n'y a pas de telle place, on ne bouge pas, et on dit pourquoi.
## Un nom de boss ou de plateforme se traduit en commande (traduire()).
##
## Un lieu qui a une « carte » est sur une autre : on y va comme par le menu, chacune gardant sa
## propre partie. Il n'est proposé que « depuis » la carte dite. De là-bas, un lieu de la carte
## d'essai y ramène directement : elle s'ouvre, puis « /lieu … » part une fois arrivé.
##
## avant() prépare aussi les autres commandes qui déplacent : elle finit l'essai en cours
## et pose le héros qui vole (fiches « hors_essai » et « au_sol » de chat_lisible.json).

const Mots := preload("res://scripts/mots_proches.gd")
const Cartes := preload("res://scripts/cartes.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const CHEMIN := "res://scripts/bdd/data/emmene_moi.json"
const MarcheVersLeNord := preload("res://scripts/marche_vers_le_nord.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const AU_PAYS := Vector3(-75.0, 0.0, -330.0)  # un point de l'autre côté de la porte de guerre
const RECONNU := 0.7      # « chateu » : se tromper de lieu n'abîme rien
const RETOUR_MAX_MS := 20000
const CONTRE_M := 2.0     # pas dans la chose elle-même
const NIVEAU_EAU := -0.5
const PENTE := 0.6        # jusqu'où le sol peut monter ou descendre, par mètre d'écart
const PLAT_M := 0.6       # dénivelé toléré autour des pieds
const TETE_M := 2.2       # à laisser libre au-dessus

static var _donnees := {}


static func donnees() -> Dictionary:
	if _donnees.is_empty():
		_donnees = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _donnees


## Le lieu de ce nom, avec ou sans accents et petites fautes ; {} s'il n'y en a pas.
static func trouver(arbre: SceneTree, nom: String) -> Dictionary:
	var voulu := Mots.simple(nom)
	var trouve := {}
	var mieux := RECONNU
	for lieu: Dictionary in lieux(arbre):
		var ressemble := _ressemblance(lieu, voulu)
		if ressemble > mieux or ressemble == mieux and trouve.is_empty():
			trouve = lieu
			mieux = ressemble
	return trouve if voulu != "" else {}


## Ceux du fichier, puis les lieux vivants de la carte qui n'y sont pas.
static func lieux(arbre: SceneTree) -> Array:
	var ici: String = arbre.root.get_node("Sauvegarde").carte
	var ailleurs: Array = donnees()["lieux"].filter(func(l: Dictionary) -> bool: return l.get("depuis", "") == ici)
	if String(Cartes.CARTES[ici]["scene"]).contains("/mondes/"):
		return ailleurs  # une carte à part : les lieux de l'autre n'y sont pas
	var tous: Array = donnees()["lieux"].filter(func(l: Dictionary) -> bool: return not l.has("carte")) + ailleurs
	for vivant: Node3D in arbre.get_nodes_in_group(LieuVivant.GROUPE):
		if not tous.any(func(l: Dictionary) -> bool: return l.get("vivant") == vivant.id):
			tous.append({"id": vivant.id, "nom": "devant : " + vivant.fiche["nom"], "vivant": vivant.id})
	return tous


static func _ressemblance(lieu: Dictionary, voulu: String) -> float:
	var noms: Array = [Mots.simple(lieu["id"])] + lieu.get("noms", [])
	return noms.map(func(nom: String) -> float: return Mots.ressemblance(nom, voulu)).max()


## La commande que ce lieu veut dire (« sauron » -> « /phase 1 »), "" si c'est un vrai lieu.
static func traduire(arbre: SceneTree, nom: String) -> String:
	return trouver(arbre, nom).get("commande", "")


## Vrai si la réponse est une liste à lire : /lieu seul, ou un nom inconnu.
static func se_lit(arbre: SceneTree, nom: String) -> bool:
	return trouver(arbre, nom).is_empty() and not _est_une_etape(arbre, nom) and _sur_l_autre_carte(arbre, nom).is_empty() \
		and _monde_de(nom) == ""


# « /lieu sorcier ouvert » : l'étape d'un lieu vivant (lieu_vivant.gd).
static func _est_une_etape(arbre: SceneTree, nom: String) -> bool:
	return not _etape(arbre, nom).is_empty()


# [id du lieu vivant, étape], vide si ce n'en est pas une. Le lieu s'écrit aussi sous ses
# autres noms (« /lieu orage orage »), sauf si les deux mots sont eux-mêmes un lieu.
static func _etape(arbre: SceneTree, nom: String) -> PackedStringArray:
	var mots := nom.to_lower().split(" ", false)
	if mots.size() != 2:
		return PackedStringArray()
	if LieuVivant.trouver(arbre, mots[0]) != null:
		return mots
	if not trouver(arbre, nom).is_empty():
		return PackedStringArray()
	var vivant := str(trouver(arbre, mots[0]).get("vivant", ""))
	return PackedStringArray([vivant, mots[1]]) if vivant != "" and LieuVivant.trouver(arbre, vivant) != null \
		else PackedStringArray()


# Hors de la carte d'essai, sur une carte à part : un lieu qui n'existe que là-bas y ramène,
# puis y mène. {"carte": le lieu qui y ramène, "lieu": celui où aller} ; {} sinon.
static func _sur_l_autre_carte(arbre: SceneTree, nom: String) -> Dictionary:
	var voulu := Mots.simple(nom)
	var ici: String = arbre.root.get_node("Sauvegarde").carte
	var la_leur: String = donnees()["carte_des_lieux"]
	if voulu == "" or ici == la_leur or not Cartes.CARTES.has(ici):
		return {}
	var retours := lieux(arbre).filter(func(l: Dictionary) -> bool: return l.get("carte", "") == la_leur)
	if retours.is_empty() and not String(Cartes.CARTES[ici]["scene"]).contains("/mondes/"):
		return {}  # le même monde : ses lieux y sont déjà
	var retour: Dictionary = retours[0] if not retours.is_empty() else {"id": la_leur, "carte": la_leur}
	var trouve := {}
	var mieux := RECONNU
	for lieu: Dictionary in donnees()["lieux"]:
		var ressemble := _ressemblance(lieu, voulu)
		if not lieu.has("carte") and (ressemble > mieux or ressemble == mieux and trouve.is_empty()):
			trouve = lieu
			mieux = ressemble
	return {"carte": retour, "lieu": trouve} if not trouve.is_empty() else {}


static func commande(arbre: SceneTree, mots: PackedStringArray) -> String:
	var nom := " ".join(mots)
	if _est_une_etape(arbre, nom):
		return LieuVivant.commande(_etape(arbre, nom), arbre)
	var lieu := trouver(arbre, nom)
	if lieu.has("carte"):
		return _changer_de_carte(arbre, lieu)
	var la_bas := _sur_l_autre_carte(arbre, nom)
	if not la_bas.is_empty():
		return _changer_de_carte(arbre, la_bas["carte"], la_bas["lieu"])
	if not lieu.is_empty():
		var passage := PassageMonde.de(arbre.get_first_node_in_group("joueur"))
		if passage.ailleurs():
			_rentrer_puis_emmener(arbre, passage, lieu)
			return "Je te ramène sur la carte, puis %s." % lieu["nom"]
		return _emmener(arbre, lieu)
	var monde := _monde_de(nom)
	if monde != "":
		return _commandes().executer("/monde " + monde)  # d'un monde à l'autre aussi (passage_monde.gd)
	if nom.strip_edges() == "":
		return _liste("Où veux-tu aller ? Clique, puis Entrée :", lieux(arbre))
	var voulu := Mots.simple(nom)
	var tries := lieux(arbre)
	tries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _ressemblance(a, voulu) > _ressemblance(b, voulu))
	return _liste("Je ne connais pas « %s ». Le plus proche d'abord :" % nom, tries)


# « /lieu clairiere » : un autre monde (data/mondes.json), par son id ou son nom ; "" sinon.
static func _monde_de(nom: String) -> String:
	var voulu := Mots.simple(nom)
	if voulu == "" or not _commandes().a_une_fonction("monde"):
		return ""
	var mondes := PassageMonde.mondes()
	for id: String in mondes:
		if id.begins_with("_") or not mondes[id] is Dictionary:
			continue
		var noms := [Mots.simple(id.replace("_", " ")), Mots.simple(str(mondes[id].get("nom", "")))]
		if noms.any(func(n: String) -> bool: return Mots.ressemblance(n, voulu) >= RECONNU):
			return id
	return ""


# Comme « Changer de carte » dans le menu, sans y passer. Jamais en pleine mort ni pendant un combat
# qu'on ne peut pas fuir : partir y coûterait la partie.
## [param puis] : le lieu où aller une fois là-bas ; le chat le lance à l'arrivée (terminal_test.gd).
static func _changer_de_carte(arbre: SceneTree, lieu: Dictionary, puis := {}) -> String:
	var heros := arbre.get_first_node_in_group("joueur")
	if heros == null or heros.get_node("RetourAuSpawn").en_cours() or arbre.root.get_node("Sauvegarde").quitter_tue:
		return "Pas maintenant : partir te coûterait ta partie."
	var scene: String = Cartes.CARTES[lieu["carte"]]["scene"]
	var chat := arbre.get_first_node_in_group("terminal")
	if not puis.is_empty() and (chat == null or not chat.has_method("lancer_a_l_arrivee")):
		return "Va d'abord sur la carte d'essai : /lieu %s, puis /lieu %s." % [lieu["id"], puis["id"]]
	arbre.root.get_node("Debug").noter("carte", "/lieu %s : la partie est gardée, on change de carte%s" % [
		lieu["id"] if puis.is_empty() else puis["id"], "" if puis.is_empty() else " (%s), puis on y va" % lieu["carte"]])
	if not puis.is_empty():
		chat.lancer_a_l_arrivee("/lieu " + puis["id"], scene)
	_partir.call_deferred(arbre, scene)
	if not puis.is_empty():
		return "Ta partie est gardée. J'ouvre la carte d'essai, puis je t'emmène %s." % puis["nom"]
	return "Ta partie est gardée. En route : %s." % lieu["nom"]


static func _partir(arbre: SceneTree, scene: String) -> void:
	var chat := arbre.get_first_node_in_group("terminal")
	if chat != null and chat.est_ouvert():
		chat.fermer()
	arbre.root.get_node("Sauvegarde").conclure()
	arbre.paused = false
	arbre.change_scene_to_file(scene)


static func _liste(titre: String, tous: Array) -> String:
	return "\n".join([titre] + tous.map(func(lieu: Dictionary) -> String: return "/lieu %s : %s" % [lieu["id"], lieu["nom"]]))


# Le retour d'un autre monde prend le temps d'un fondu (passage_monde.gd).
static func _rentrer_puis_emmener(arbre: SceneTree, passage: Node, lieu: Dictionary) -> void:
	passage.revenir(arbre.get_first_node_in_group("joueur"))
	var fin := Time.get_ticks_msec() + RETOUR_MAX_MS
	while is_instance_valid(passage) and (passage.ailleurs() or passage._en_route):
		if Time.get_ticks_msec() > fin:
			return
		await arbre.process_frame
	if not is_instance_valid(passage):
		return  # carte quittée entre-temps
	var dit := _emmener(arbre, lieu)
	var abri: Node = arbre.get_first_node_in_group("retour_sur")
	if abri != null:
		abri.proteger("retour d'un autre monde")
	arbre.root.get_node("Debug").noter("terminal", "/lieu %s, depuis un autre monde -> %s" % [lieu["id"], dit])


static func _emmener(arbre: SceneTree, lieu: Dictionary) -> String:
	var heros := arbre.get_first_node_in_group("joueur") as CharacterBody3D
	var abri: Node = arbre.get_first_node_in_group("retour_sur")
	if heros == null or abri == null:
		return "Impossible ici : il n'y a pas de quoi vérifier que la place est sûre."
	var iles := arbre.get_first_node_in_group("iles_volantes")
	# Rentrées, elles attendent sous la carte.
	var iles_la: bool = iles != null and iles.presentes and iles.is_visible_in_tree() and iles.global_position.y > -1.0
	if lieu.has("pont") and not iles_la:
		return "Le pont des îles n'existe pas encore : les îles sortent du lac quand les dragons viennent.\n/lieu cethiel : pour l'essayer tout de suite"
	if lieu.has("au_pays"):
		preparer_le_pays(arbre, AU_PAYS)
	var cibles := _cibles(arbre, lieu, iles)
	if cibles.is_empty():
		return lieu.get("absent", "« %s » n'est pas sur cette carte en ce moment." % lieu["id"])
	for cible: Vector3 in cibles:
		var place: Variant = _place_sure(heros, abri, cible, float(lieu.get("de_m", 0.0 if lieu.has("decale") or lieu.has("lieu") else CONTRE_M)))
		if place == null and lieu.has("au_pays"):
			place = cible + Vector3.UP * 0.5  # tout juste posé, son sol ne répond pas encore aux rayons
		if place == null:
			continue
		var vers: Vector3 = (cible - place) * Vector3(1, 0, 1)
		var vue: Basis = Basis.looking_at(vers) if vers.length() > 0.5 else Basis(Vector3.UP, heros.cap + PI)
		OutilsJoueur.poser(heros, Transform3D(vue, place))
		arbre.root.get_node("Debug").noter("sécurité", "/lieu %s : posé en %s, à %.0f m" % [lieu["id"], place.snappedf(0.1), vers.length()])
		var vivant := LieuVivant.trouver(arbre, lieu.get("vivant", ""))
		if vivant != null:
			vivant.essayer_ici()
		var dit := "Tu es %s." % lieu["nom"]
		if lieu.get("soigne", false):
			var personnage: Personnage = arbre.root.get_node("Joueur").personnage
			arbre.root.get_node("Debug").annoncer_soin(personnage, "/lieu %s" % lieu["id"])
			personnage.restaurer_tout()
		if lieu.get("iles", false) and not iles_la:
			dit += " Les îles sortent du lac quand les dragons viennent ; pour l'essayer : /lieu cethiel."
		if lieu.has("puis"):
			_commandes().executer(lieu["puis"])
			dit += " %s lancé : %s stop pour arrêter." % [lieu["puis"], lieu["puis"].get_slice(" ", 0)]
		return dit
	return "Aucune place sûre à moins de %.0f m, %s : il y a trop d'ennemis. Tu n'as pas bougé." % [donnees()["cherche_m"], lieu["nom"]]


# Chargé à l'emploi : commandes_terminal.gd manque aux versions publiées.
static func _commandes() -> GDScript:
	return load("res://scripts/commandes_terminal.gd")


static func _cibles(arbre: SceneTree, lieu: Dictionary, iles: Node3D) -> Array:
	var points := []
	if lieu.has("noeud"):
		var noeud := arbre.current_scene.get_node_or_null(lieu["noeud"]) as Node3D
		if noeud != null:
			points.append(noeud.global_position)
	elif lieu.has("au_pays"):  # un lieu du pays derrière la porte de guerre, par son id
		var pays := arbre.get_first_node_in_group("pays_voisins") as Node3D
		var la := Monde.lieu(pays.nom, str(lieu["au_pays"])) if pays != null else {}
		if not la.is_empty():
			var x := float(la["x"]) + pays.position.x
			var z := float(la["z"]) + pays.position.z
			points.append(Vector3(x, hauteur_au_pays(arbre, Vector3(x, 0.0, z)), z))
	elif lieu.has("groupe"):
		for noeud: Node3D in arbre.get_nodes_in_group(lieu["groupe"]):
			points.append(noeud.global_position)
	elif lieu.has("vivant"):
		var vivant := LieuVivant.trouver(arbre, lieu["vivant"])
		if vivant != null:
			var ecart: Array = vivant.fiche.get("arrivee_m", [0.0, 0.0, float(vivant.fiche["rayon_m"]) + 4.0])
			points.append(vivant.to_global(Vector3(ecart[0], 0.0, ecart[2])))
	elif lieu.has("pont"):
		points.append(iles.to_global(iles._calculer_trajets()[int(lieu["pont"])][0]))
	else:
		for autre: Dictionary in MarcheVersLeNord.lieux():
			if autre["id"] == lieu["lieu"]:
				points.append(Vector3(autre["x"], 0.0, autre["z"]))
	var decale: Array = lieu.get("decale", [0.0, 0.0])
	return points.map(func(p: Vector3) -> Vector3:
		# Un repère caché sous la carte (l'escalier des îles rentré) : au niveau du sol.
		return Vector3(p.x + decale[0], maxf(p.y, 0.0), p.z + decale[1]))


## Le pays derrière la porte de guerre, prêt tout de suite si [param point] y est (monde/pays_voisin.gd).
## Le jeu s'arrête alors quelques secondes : seulement pour un essai.
static func preparer_le_pays(arbre: SceneTree, point: Vector3) -> void:
	var pays := arbre.get_first_node_in_group("pays_voisins")
	if pays != null and pays.chez_lui(point):
		pays.etre_pret(point)


## La hauteur du sol là-bas, lue dans son relief ; 0 ailleurs.
static func hauteur_au_pays(arbre: SceneTree, point: Vector3) -> float:
	var pays := arbre.get_first_node_in_group("pays_voisins") as Node3D
	if pays == null or not pays.chez_lui(point):
		return 0.0
	return Monde.hauteur(pays.nom, point.x - pays.position.x, point.z - pays.position.z) + pays.position.y


# En anneaux autour de [param cible], du plus près au plus loin. null : rien de sûr.
static func _place_sure(heros: CharacterBody3D, abri: Node, cible: Vector3, de_m: float) -> Variant:
	var rayon := de_m
	while rayon <= float(donnees()["cherche_m"]) + de_m:
		for i in (16 if rayon > 0.0 else 1):
			var point := cible + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0) * rayon
			var sol: Variant = _sol(heros, point, 2.5 + PENTE * rayon, 3.0 + PENTE * rayon)
			if sol == null or sol < NIVEAU_EAU:
				continue
			point.y = sol + 0.05
			if _plat_et_degage(heros, point) and abri.pourquoi_pas_sur(heros, point) == "":
				return point
		rayon += 1.5 if rayon < 12.0 else 3.0
	return null


static func _plat_et_degage(heros: CharacterBody3D, point: Vector3) -> bool:
	for cote: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if _sol(heros, point + cote * 0.8, PLAT_M, PLAT_M) == null:
			return false
	return _rayon(heros, point + Vector3.UP * 0.3, point + Vector3.UP * TETE_M).is_empty()


static func _sol(heros: CharacterBody3D, point: Vector3, haut: float, bas: float) -> Variant:
	var touche := _rayon(heros, point + Vector3.UP * haut, point + Vector3.DOWN * bas)
	return touche["position"].y if not touche.is_empty() and touche["collider"] is StaticBody3D else null


static func _rayon(heros: CharacterBody3D, de: Vector3, vers: Vector3) -> Dictionary:
	return heros.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(de, vers, heros.collision_mask, [heros.get_rid()]))


# --- Avant une commande qui déplace ---------------------------------------------

## Finit l'essai en cours et pose le héros, si [param fiche] le demande. Renvoie pourquoi
## la commande ne peut pas partir, "" si tout va bien.
static func avant(arbre: SceneTree, fiche: Dictionary) -> String:
	var heros := arbre.get_first_node_in_group("joueur") as CharacterBody3D
	if heros == null or not (fiche.get("hors_essai", false) or fiche.get("au_sol", false)):
		return ""
	if not arbre.root.get_node("Joueur").personnage.est_vivant() or heros.get_node("RetourAuSpawn").en_cours():
		return "Tu es mort : attends d'être revenu, puis recommence."
	if fiche.get("hors_essai", false):
		var refus := _quitter_l_essai(arbre, heros, fiche)
		if refus != "":
			return refus
	if fiche.get("au_sol", false):
		_poser_les_pieds(arbre, heros)
	return ""


static func _quitter_l_essai(arbre: SceneTree, heros: CharacterBody3D, fiche: Dictionary) -> String:
	var combat := arbre.get_first_node_in_group("boss_final")
	if combat != null and combat.en_cours():
		if not combat.essai.peut_sortir():
			return "Tu es dans le vrai combat contre le Sorcier : aucune commande n'en fait sortir."
		combat.essai.sortir()
	var gestes := arbre.get_first_node_in_group("gestes_boss")
	if gestes != null and gestes.en_cours():
		gestes.arreter("commande")
	# Tout autre essai : un nœud de ce groupe, avec sa fonction arreter(raison).
	for essai: Node in arbre.get_nodes_in_group("essai_en_cours"):
		essai.arreter("commande")
	var passage := PassageMonde.de(heros)
	if passage != null and passage.ailleurs() and not fiche.get("depuis_un_monde", false):
		return "Tu es dans un autre monde. Rentre d'abord :\n/monde : te ramène sur la carte"
	return ""


# En vol, tout est refusé, et retomber de haut tuerait : au sol d'abord. La longue-vue reste en main.
static func _poser_les_pieds(arbre: SceneTree, heros: CharacterBody3D) -> void:
	var plane := heros.get_node_or_null("VolPlane")
	var mj := heros.get_node_or_null("VolMJ")
	var planait: bool = plane != null and plane.actif()
	var volait: bool = mj != null and mj.actif()
	if not planait and not volait:
		return
	if volait:
		mj.eteindre()
		var combat := heros.get_node("CombatJoueur")
		mj.etat = mj.Etat.SOL  # sans attendre la chute
		combat.intouchable = false
		combat.ignore_des_ennemis = false
		mj.change.emit(false)
	if planait:
		plane.arreter()
	var abri: Node = arbre.get_first_node_in_group("retour_sur")
	if abri != null:
		abri.mettre_a_l_abri(heros, heros.global_position)
