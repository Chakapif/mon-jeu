extends Node3D
## =============================================================================
## nature.gd — La haute lande froide : arbres et rochers réalistes
## =============================================================================
## Posé sur la carte d'essai seulement (scenes/essai.tscn, nœud Essais/Nature),
## éteint par le système « nature_lande ». Il cache l'ancien dessin des arbres,
## des buissons et des rochers, et dessine le nouveau à la même place. Les corps
## qui bloquent (troncs, rochers) ne changent pas : couper, miner, les chemins des
## ennemis et la caméra marchent comme avant.
##
## Peu de dessins à la fois : un paquet MultiMesh par modèle et par distance.
## Godot sait couper un paquet selon la distance (visibility_range), mais
## seulement en entier : il faudrait des centaines de petits paquets. Ici on
## range chaque arbre dans le paquet de sa distance quand la caméra bouge.
## Tous les réglages sont dans bdd/data/nature.json.

const SYSTEME := "nature_lande"
const CHEMIN_REGLAGES := "res://scripts/bdd/data/nature.json"
const Arbres := preload("res://scripts/arbres.gd")
const HorsDesRoutes := preload("res://scripts/hors_des_routes.gd")
const Paysage := preload("res://scripts/lieux/paysage.gd")
const MarcheVersLeNord := preload("res://scripts/marche_vers_le_nord.gd")
const PlanMaison := preload("res://scripts/plan_maison.gd")
## Le relief de la carte : une grille de points, un tous les PAS_RELIEF mètres.
const PAS_RELIEF := 2.5
## Champ de vision de la caméra du jeu. La longue-vue, plus étroite, rapproche tout.
const CHAMP := 70.0
const ARBRES_PAR_MORCEAU := 100  # au pied desquels on sème d'un coup


## Tout ce qui partage un modèle.
class Groupe:
	var reperes: Array[Transform3D] = []
	var lieux := PackedVector2Array()
	var tampons: Array[PackedFloat32Array] = []
	var corps := {}  # rang -> ce qui bloque : tronc ou rocher
	var absents := {}  # rang -> true : coupé, cassé, ou secoué par le bûcheron
	var niveaux: Array[MultiMeshInstance3D] = []  # près, moyen, loin ; ou un seul
	var ombre: MultiMeshInstance3D
	var petit := false


## La carte où prendre le relief et le décor. Vide : la scène où ce nœud est posé.
@export var carte: NodePath

## Un pays posé pendant le jeu (scripts/monde/pays_voisin.gd) appelle lui-même etapes().
var par_etapes := false

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
var groupes := {}  # modèle -> Groupe

var _anciens := {}  # place -> [nœud d'avant, rang dans son paquet ou -1]
var _maillages := {}
var _matieres := {}
var _hauteurs := PackedFloat32Array()
var _cote := 0
var _terrain: Node3D  # une carte décrite par des données (scripts/monde) donne elle-même ses hauteurs
var _decalage := Vector3.ZERO  # où est son repère sur la carte : ici, toutes les places sont celles de la carte
var _hasard := RandomNumberGenerator.new()
var _oeil := Vector3.INF
var _zoom := 1.0
var _a_trier: Array = []
## Les routes de la carte, ou null : voir « routes » de nature.json.
var routes: HorsDesRoutes
## Ce que les routes ont fait bouger : {modele, rang, de, vers, corps}. « vers » INF : pas de place libre.
var ecartes: Array[Dictionary] = []
var _pieds := {}  # modèle -> le rayon de son pied (m), à l'échelle 1
var _formes_posees := {}  # case de « voisins_m » -> [[modèle d'avant, lieu, forme choisie]]
var _bases := {}  # « forme/rang » -> le modèle d'avant, pour garder ses mesures
var _formes_comptees := {}  # forme -> combien en ont été posées dans les zones


func _ready() -> void:
	set_process(false)
	if not Catalogue.systeme_actif(SYSTEME) or par_etapes:
		return
	_tout_faire(etapes())


func _tout_faire(liste: Array[Callable]) -> void:
	for etape in liste:
		var suite: Variant = etape.call()
		if suite is Array:
			_tout_faire(suite)


## Le travail en morceaux, dans l'ordre. Un morceau qui rend une liste la fait passer avant le reste.
func etapes() -> Array[Callable]:
	return [_reprendre_les_decors, _semer_au_pied, _dessiner_tout]


func _reprendre_les_decors() -> Array[Callable]:
	var liste: Array[Callable] = []
	var racine := owner if carte.is_empty() else get_node(carte)
	var terrain := racine.get_node("Terrain")
	if terrain.has_method("hauteur"):
		_terrain = terrain
		_decalage = terrain.global_position
	else:
		_lire_le_relief(terrain.get_node("Sol/Mesh"))
	for nom: String in reglages["decors"]:
		var decor := racine.get_node_or_null(nom)
		if decor != null:
			liste.append_array(_reprendre(decor))
	liste.append(_dire_les_formes)
	if _terrain == null:
		liste.append(_planter.bind(racine))  # paysage.gd, avant d'écarter des routes
	liste.append(_degager_les_routes.bind(racine))
	return liste


func _dessiner_tout() -> Array[Callable]:
	var liste: Array[Callable] = []
	for modele: String in groupes:
		liste.append(_dessiner.bind(modele))
	liste.append(set_process.bind(true))
	return liste


# --- Pour arbres.gd : un arbre ou un rocher en particulier ---------------------

func maillage(modele: String) -> Mesh:
	if not _maillages.has(modele):
		var scene := (load(reglages["dossier"] + modele + ".glb") as PackedScene).instantiate()
		var dessin: MeshInstance3D = ([scene] + scene.find_children("*", "MeshInstance3D", true, false)).filter(
			func(n: Node) -> bool: return n is MeshInstance3D)[0]
		_maillages[modele] = dessin.mesh
		dessin.mesh.surface_set_material(0, _matiere(_nom_de_matiere(modele)))
		scene.free()
	return _maillages[modele]


func repere(modele: String, rang: int) -> Transform3D:
	return groupes[modele].reperes[rang]


func montrer(modele: String, rang: int, montre: bool) -> void:
	var groupe: Groupe = groupes[modele]
	if montre:
		groupe.absents.erase(rang)
	else:
		groupe.absents[rang] = true
	_trier(modele)


func est_montre(modele: String, rang: int) -> bool:
	return not groupes[modele].absents.has(rang)


## Pour nommer ce qu'on voit (longue_vue.gd) : l'objet de la carte dessiné à cette
## place, [nœud, rang dans son paquet ou -1]. Vide pour ce qui a été semé en plus.
func objet_de_la_carte(pied: Vector3) -> Array:
	return _anciens.get(_case(pied), [])


## Ce qui reste au sol d'un arbre coupé (« arbre ») ou d'un rocher cassé (« rocher »).
func restes(famille: String) -> Array:
	return reglages["restes"][famille].map(maillage)


# --- Reprendre l'ancien décor --------------------------------------------------

# Un morceau par paquet : chacun relit sa part d'arbres.
func _reprendre(decor: Node) -> Array[Callable]:
	var liste: Array[Callable] = []
	# Les troncs et rochers qui bloquent, par place : leur dessin leur est rattaché.
	var corps := {}
	for c: StaticBody3D in decor.find_children("*", "StaticBody3D", true, false):
		corps[_case(c.global_position)] = c
	for paquet: MultiMeshInstance3D in decor.find_children("*", "MultiMeshInstance3D", true, false):
		var modele := _modele(paquet.name)
		if modele != "":
			liste.append(_reprendre_un_paquet.bind(paquet, modele, corps))
	liste.append(_reprendre_les_dessins.bind(decor))
	return liste


func _reprendre_un_paquet(paquet: MultiMeshInstance3D, modele: String, corps: Dictionary) -> void:
	var tampon := paquet.multimesh.buffer
	var des_arbres := String(paquet.name).begins_with("Arbres_")  # comme arbres.gd
	for i in paquet.multimesh.instance_count:
		var t := paquet.global_transform * Arbres.lire_dans(tampon, paquet.multimesh.instance_count, i)
		var bloc: StaticBody3D = corps.get(_case(t.origin))
		var haut := 0.0
		if des_arbres and bloc != null and not bloc.has_node("Mesh") and not bloc.has_meta(Arbres.DESSIN):
			haut = (t * paquet.multimesh.mesh.get_aabb()).end.y - bloc.global_position.y
		_ajouter(_forme(modele, t.origin), t, bloc, haut)
		_anciens[_case(t.origin)] = [paquet, i]
	paquet.visible = false


func _reprendre_les_dessins(decor: Node) -> void:
	for dessin: Node3D in decor.find_children("Mesh", "Node3D", true, false):
		var modele := _modele(dessin.scene_file_path.get_file())
		if modele == "":
			continue
		var pied := dessin.get_parent() as StaticBody3D
		_ajouter(_forme(modele, dessin.global_position), dessin.global_transform, pied, 0.0 if pied == null else Arbres.hauteur(pied))
		_anciens[_case(dessin.global_position)] = [dessin.get_parent(), -1]
		dessin.visible = false


# Une chose qui revient a plusieurs formes (« formes » de nature.json) : sa place donne la sienne,
# toujours la même, et jamais celle d'une voisine de même sorte, à moins de « voisins_m ».
# Hors des « zones », la première forme seule, comme avant.
func _forme(modele: String, ou: Vector3) -> String:
	var r: Dictionary = reglages.get("formes", {})
	var liste: Array = r.get("listes", {}).get(modele, [])
	if liste.size() < 2 or not _dans_les_zones(r, ou):
		return modele
	var pres := float(r.get("voisins_m", 8.0))
	var case := Vector2i(floori(ou.x / pres), floori(ou.z / pres))
	var proches: Array = []
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for vu: Array in _formes_posees.get(case + Vector2i(dx, dz), []):
				if Vector2(ou.x, ou.z).distance_to(vu[1]) < pres:
					proches.append(vu[2])
	var debut := absi(hash(_case(ou))) % liste.size()
	var choisie: String = liste[debut]
	for k in liste.size():
		var essai: String = liste[(debut + k) % liste.size()]
		if not essai in proches:
			choisie = essai
			break
	if not _formes_posees.has(case):
		_formes_posees[case] = []
	_formes_posees[case].append([modele, Vector2(ou.x, ou.z), choisie])
	_formes_comptees[choisie] = int(_formes_comptees.get(choisie, 0)) + 1
	# Écarté d'une route, il garde la place que lui aurait donnée sa première forme : ses collisions ne bougent pas.
	_bases["%s/%d" % [choisie, groupes[choisie].reperes.size() if groupes.has(choisie) else 0]] = modele
	return choisie


static func _dans_les_zones(r: Dictionary, ou: Vector3) -> bool:
	for z: Array in r.get("zones", []):
		if Rect2(z[0], z[1], z[2], z[3]).has_point(Vector2(ou.x, ou.z)):
			return true
	return false


static func _case(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x * 10.0), roundi(p.z * 10.0))


# « Arbres_TreeBare1 » ou « Tree_Bare_1_A_Color1.gltf » -> le nouveau modèle.
func _modele(nom: String) -> String:
	var net := nom.replace("_", "")
	for famille: String in ["arbres", "buissons", "rochers"]:
		for ancien: String in reglages[famille]:
			if net.contains(ancien.replace("_", "")):
				return reglages[famille][ancien]
	return ""


# [param haut] : la hauteur de l'ancien dessin si on la connaît déjà ; la chercher dans tous les
# paquets, arbre par arbre, prenait plus d'une demi-seconde à chaque ouverture.
func _ajouter(modele: String, t: Transform3D, corps: StaticBody3D = null, haut := 0.0) -> void:
	if not groupes.has(modele):
		groupes[modele] = Groupe.new()
		groupes[modele].petit = modele in reglages["petits"]
	var groupe: Groupe = groupes[modele]
	if corps != null:
		# La hauteur d'avant : elle fixe le nombre de bûches, de pierres et de coups.
		var hauteur := haut if haut > 0.0 else Arbres.hauteur(corps)
		corps.set_meta(Arbres.DESSIN, {"nature": self, "modele": modele,
			"rang": groupe.reperes.size(), "hauteur": hauteur})
	groupe.reperes.append(t)
	groupe.lieux.append(Vector2(t.origin.x, t.origin.z))
	groupe.tampons.append(_tampon(t))


# --- Les routes restent libres --------------------------------------------------

# Un arbre ou un rocher qui déborde sur une route glisse juste à côté, son corps avec lui.
# Il garde son nom, son rang et son bois : seule sa place change, et toujours de la même façon.
func _degager_les_routes(racine: Node) -> void:
	var r: Dictionary = reglages["routes"]
	var image: Texture2D = load(reglages["dossier"] + MarcheVersLeNord.image(r["masque"]))
	if _terrain != null or image == null or image.get_image() == null:
		return  # une carte décrite par des données a ses propres routes
	var z: Array = r["zone"]
	routes = HorsDesRoutes.new(image.get_image(), Rect2(z[0], z[1], z[2], z[3]), r["seuil"])
	for nom: String in reglages["decors"]:
		var decor := racine.get_node_or_null(nom)
		if decor == null:
			continue
		for corps: StaticBody3D in decor.find_children("*", "StaticBody3D", true, false):
			if corps.has_meta(Arbres.DESSIN):
				var fiche: Dictionary = corps.get_meta(Arbres.DESSIN)
				groupes[fiche["modele"]].corps[fiche["rang"]] = corps
	var ronds: Array[Vector3] = []  # ce qui bloque : x, z, rayon
	for modele: String in groupes:
		for rang: int in groupes[modele].corps:
			var lieu := groupes[modele].lieux[rang] as Vector2
			ronds.append(Vector3(lieu.x, lieu.y, _ce_qui_bloque(modele, rang)))
	for case: Vector2i in _cases_de_la_maison():
		var milieu := PlanMaison.centre(PlanMaison.sol(case))
		ronds.append(Vector3(milieu.x, milieu.z, PlanMaison.CASE * 0.75))
	for modele: String in groupes:
		for rang in groupes[modele].reperes.size():
			var rayon := rayon_au_sol(modele, rang)
			var ici: Vector2 = groupes[modele].lieux[rang]
			if routes.deborde(ici, rayon + float(r["marge"])):
				_ecarter(modele, rang, ici, rayon, ronds)
	var bloques := ecartes.filter(func(e: Dictionary) -> bool: return e["corps"] != null)
	get_node("/root/Debug").noter("carte", "routes dégagées : %d arbres et rochers écartés, %d buissons et cailloux, %d sans place" % [
		bloques.size(), ecartes.size() - bloques.size(), ecartes.filter(func(e: Dictionary) -> bool: return e["vers"] == Vector2.INF).size()])


func _ecarter(modele: String, rang: int, ici: Vector2, rayon: float, ronds: Array[Vector3]) -> void:
	var r: Dictionary = reglages["routes"]
	var groupe: Groupe = groupes[modele]
	var tronc: StaticBody3D = groupe.corps.get(rang)  # ou un rocher ; jamais le héros
	var loin: float = r["au_plus"]
	var bloque := _ce_qui_bloque(modele, rang)
	var voisins: Array = [] if tronc == null else ronds.filter(func(v: Vector3) -> bool:
		var ecart := Vector2(v.x, v.y).distance_to(ici)
		return ecart > 0.05 and ecart < loin + bloque + v.z)
	var la := routes.a_cote(ici, rayon + float(r["marge"]), loin, func(p: Vector2) -> float:
		if hauteur_du_sol(p.x, p.y) <= float(r["au_sec"]):
			return -1.0
		return voisins.reduce(func(vide: float, v: Vector3) -> float:
			return minf(vide, Vector2(v.x, v.y).distance_to(p) - v.z - bloque - float(r["marge"])), loin))
	ecartes.append({"modele": modele, "rang": rang, "de": ici, "vers": la, "corps": tronc})
	if la == Vector2.INF:
		return
	var t: Transform3D = groupe.reperes[rang]
	var pas := Vector3(la.x - ici.x, hauteur_du_sol(la.x, la.y) - hauteur_du_sol(ici.x, ici.y), la.y - ici.y)
	var ancien := _case(t.origin)
	t.origin += pas
	groupe.reperes[rang] = t
	groupe.lieux[rang] = la
	groupe.tampons[rang] = _tampon(t)
	if _anciens.has(ancien):
		_anciens[_case(t.origin)] = _anciens[ancien]
		_anciens.erase(ancien)
	if tronc != null:
		tronc.global_position += pas
		for i in ronds.size():
			if Vector2(ronds[i].x, ronds[i].y).distance_to(ici) < 0.05:
				ronds[i] = Vector3(la.x, la.y, ronds[i].z)


## Le rayon au sol d'un arbre (tronc et racines) ou d'un rocher, dessin et collision compris.
func rayon_au_sol(modele: String, rang: int) -> float:
	var groupe: Groupe = groupes[modele]
	var base: String = _bases.get("%s/%d" % [modele, rang], modele)
	return maxf(_pied(base) * groupe.reperes[rang].basis.x.length(), _ce_qui_bloque(modele, rang))


# Le rayon de son pied (m), à l'échelle 1.
func _pied(modele: String) -> float:
	if not _pieds.has(modele):
		var bas: float = reglages["routes"]["pied"] if _est_un_arbre(modele) else INF
		var large := 0.0
		for p: Vector3 in maillage(modele).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if p.y < bas:
				large = maxf(large, Vector2(p.x, p.z).length())
		_pieds[modele] = large
	return _pieds[modele]


# Le rayon de ce qu'on heurte. Des racines voisines peuvent se mêler, pas des troncs.
func _ce_qui_bloque(modele: String, rang: int) -> float:
	var corps: StaticBody3D = groupes[modele].corps.get(rang)
	if corps == null or not (Arbres.est_un_arbre(corps) or Arbres.est_un_arbre(corps, Arbres.ROCHER)):
		return 0.4
	return Arbres.rayon_tronc(corps)


# Ce que le joueur a bâti : aucun arbre ne vient se poser dedans.
func _cases_de_la_maison() -> Array[Vector2i]:
	var plan := PlanMaison.new()
	plan.lire(get_node("/root/Sauvegarde").compte.get("maison"))
	var cases: Array[Vector2i] = []
	for ou: Vector3i in plan.pieces:
		if ou.z == PlanMaison.SOL:
			cases.append(Vector2i(ou.x, ou.y))
	return cases


# Les arbres et les buissons de paysage.gd. Un arbre a un tronc qui arrête, comme les nôtres : on
# le coupe, et il s'écarte des routes.
func _planter(racine: Node) -> void:
	var rang := 0
	for p: Array in Paysage.a_planter():
		var modele: String = p[0]
		var taille := float(p[4])
		var place := Transform3D(Basis(Vector3.UP, deg_to_rad(p[3])), Vector3(p[1], hauteur_du_sol(p[1], p[2]), p[2]))
		if not _est_un_arbre(modele):
			_ajouter(modele, place.scaled_local(Vector3.ONE * taille))
			continue
		var tronc := CapsuleShape3D.new()  # arbres.gd (rayon_tronc) attend cette forme
		tronc.radius = 0.17 * taille
		tronc.height = 3.5
		var forme := CollisionShape3D.new()
		forme.name = "Collision"
		forme.shape = tronc
		forme.position.y = 1.75
		var corps := StaticBody3D.new()
		corps.name = "TreePaysage_%03d" % rang
		corps.collision_layer = 4
		corps.transform = place
		corps.add_child(forme)
		racine.get_node("ForestFar").add_child(corps)
		_ajouter(modele, place.scaled_local(Vector3.ONE * taille), corps, maillage(modele).get_aabb().end.y * taille)
		rang += 1


# Une place dans un paquet : douze nombres, les trois lignes du repère.
static func _tampon(t: Transform3D) -> PackedFloat32Array:
	var b := t.basis
	var o := t.origin
	return PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z])


# Des cailloux, des buissons et du bois tombé, jamais loin d'un tronc : le milieu
# des clairières reste nu, on y voit les ennemis et leurs annonces.
func _semer_au_pied() -> Array[Callable]:
	_hasard.seed = int(reglages["au_pied"]["graine"])
	var liste: Array[Callable] = []
	for modele: String in groupes.keys().filter(_est_un_arbre):
		for debut in range(0, groupes[modele].reperes.size(), ARBRES_PAR_MORCEAU):
			liste.append(_semer_au_pied_de.bind(modele, debut))
	return liste


func _semer_au_pied_de(modele: String, debut: int) -> void:
	var r: Dictionary = reglages["au_pied"]
	for t: Transform3D in groupes[modele].reperes.slice(debut, debut + ARBRES_PAR_MORCEAU):
		for i in int(r["essais"]):
			var ecart := Vector2.from_angle(_hasard.randf() * TAU) * _hasard.randf_range(r["distance"][0], r["distance"][1])
			var tirage := _hasard.randf()
			var base := Basis(Vector3.UP, _hasard.randf() * TAU).scaled(Vector3.ONE * _hasard.randf_range(0.7, 1.25))
			var x := t.origin.x + ecart.x
			var z := t.origin.z + ecart.y
			if _terrain == null and maxf(absf(x), absf(z)) > float(r["bord"]):
				continue
			for chose: Dictionary in r["choses"]:
				tirage -= float(chose["chance"])
				if tirage < 0.0:
					var forme := base.scaled(Vector3.ONE * float(chose["taille"]))
					# Un tronc couché est plus long que la marge : c'est sa longueur qui compte.
					if routes != null and routes.deborde(Vector2(x, z), maxf(float(reglages["routes"]["semis"]),
							_pied(chose["genre"]) * forme.x.length())):
						break
					var pied := Vector3(x, hauteur_du_sol(x, z) - 0.03, z)
					_ajouter(_forme(chose["genre"], pied), Transform3D(forme, pied))
					break


func _dire_les_formes() -> void:
	if not _formes_comptees.is_empty():
		get_node("/root/Debug").noter("carte", "formes du décor (départ et grand chemin) : %s" % ", ".join(
			_formes_comptees.keys().map(func(f: String) -> String: return "%s ×%d" % [f, _formes_comptees[f]])))


func _lire_le_relief(sol: MeshInstance3D) -> void:
	var points: PackedVector3Array = sol.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_cote = roundi(sqrt(points.size()))
	_hauteurs.resize(points.size())
	for i in points.size():
		_hauteurs[i] = points[i].y


func hauteur_du_sol(x: float, z: float) -> float:
	if _terrain != null:
		return _terrain.hauteur(x - _decalage.x, z - _decalage.z) + _decalage.y
	var demi := (_cote - 1) * PAS_RELIEF / 2.0
	var u := clampf((x + demi) / PAS_RELIEF, 0.0, _cote - 1.01)
	var v := clampf((z + demi) / PAS_RELIEF, 0.0, _cote - 1.01)
	var i := int(v) * _cote + int(u)
	return lerpf(lerpf(_hauteurs[i], _hauteurs[i + 1], u - int(u)),
		lerpf(_hauteurs[i + _cote], _hauteurs[i + _cote + 1], u - int(u)), v - int(v))


# --- Dessiner ------------------------------------------------------------------

func _est_un_arbre(modele: String) -> bool:
	var listes: Dictionary = reglages.get("formes", {}).get("listes", {})
	return reglages["arbres"].values().any(func(m: String) -> bool: return m == modele or modele in listes.get(m, []))


func _nom_de_matiere(modele: String) -> String:
	if modele.ends_with("_ombre"):
		return "ombre"
	# Une forme qui a sa propre image la garde dans toutes ses versions (_leger, _loin).
	var de: Dictionary = reglages["matiere_de"]
	if de.has(modele):
		return de[modele]
	if modele.ends_with("_loin"):
		return "loin"
	var base := modele.trim_suffix("_leger")
	if de.has(base):
		return de[base]
	if _est_un_arbre(base):
		return "arbre"
	return "rocher"


func _matiere(nom: String) -> Material:
	if nom == "ombre" and not _matieres.has(nom):
		var silhouette := StandardMaterial3D.new()
		silhouette.cull_mode = BaseMaterial3D.CULL_DISABLED
		_matieres[nom] = silhouette
	if not _matieres.has(nom):
		var r: Dictionary = reglages["matieres"][nom]
		var matiere := ShaderMaterial.new()
		matiere.shader = load("res://scripts/nature_%s.gdshader" % r["shader"])
		for cle: String in r:
			var valeur: Variant = r[cle]
			if cle == "shader":
				continue
			if valeur is String:
				valeur = load(reglages["dossier"] + valeur)
			elif valeur is Array:
				valeur = Vector3(valeur[0], valeur[1], valeur[2])
			matiere.set_shader_parameter(cle, valeur)
		_matieres[nom] = matiere
	return _matieres[nom]


func _dessiner(modele: String) -> void:
	var groupe: Groupe = groupes[modele]
	var arbre := _est_un_arbre(modele)
	var noms := [modele]
	for suite: String in ["_leger", "_loin"]:
		# Un arbre mort et un gros rocher se passent de panneau, une petite chose n'a qu'une version.
		if not groupe.petit and ResourceLoader.exists(reglages["dossier"] + modele + suite + ".glb"):
			noms.append(modele + suite)
	for i in noms.size():
		# « Arbres_… » : c'est à ce nom que fondu_arbres.gd reconnaît un arbre.
		var paquet := _paquet(noms[i], groupe.reperes.size(),
			("Arbres_%s_%d" if arbre else "Nature_%s_%d") % [modele, i])
		paquet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		groupe.niveaux.append(paquet)
	if not groupe.petit:
		# Un paquet couvre toute la carte : sans tri, chaque rocher ferait de l'ombre, même à l'horizon.
		# L'ombre d'un arbre vient d'une silhouette pleine, sans image : découper des branches transparentes
		# dans les ombres coûtait plusieurs millisecondes par image en forêt.
		groupe.ombre = _paquet(modele + "_ombre" if arbre else modele, groupe.reperes.size(), "Ombre_" + modele)
		groupe.ombre.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_trier(modele)


func _paquet(modele: String, nombre: int, nom: String) -> MultiMeshInstance3D:
	var paquet := MultiMeshInstance3D.new()
	paquet.name = nom
	paquet.multimesh = MultiMesh.new()
	paquet.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	paquet.multimesh.mesh = maillage(modele)
	paquet.multimesh.instance_count = nombre
	paquet.custom_aabb = _etendue()
	# Rien ne bouge ici, mais les rangs changent à chaque tri. L'interpolation physique mélange l'ancien et
	# le nouveau contenu rang par rang : chaque arbre glisserait un instant depuis la place d'un autre.
	paquet.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(paquet)
	return paquet


# Tout le relief, avec de la marge pour les arbres.
func _etendue() -> AABB:
	if _terrain != null:
		var relief: RefCounted = _terrain.relief
		return AABB(Vector3(relief.coin.x, -50.0, relief.coin.y) + _decalage, Vector3(relief.largeur(), 350.0, relief.largeur()))
	var demi := _cote * PAS_RELIEF / 2.0
	return AABB(Vector3(-demi, -50.0, -demi), Vector3(demi, 100.0, demi) * 2.0)


# Range chaque arbre du modèle dans le paquet de sa distance à la caméra.
func _trier(modele: String) -> void:
	var groupe: Groupe = groupes[modele]
	var d: Dictionary = reglages["distances"]
	# Au-delà de la dernière limite, une petite chose ne se dessine plus ; un arbre, si.
	var limites: Array = []
	if groupe.petit:
		limites = [float(d["petits"]) * _zoom]
	elif groupe.niveaux.size() > 1 and not _est_un_arbre(modele):
		limites = [float(d["rochers"]) * _zoom]
	elif groupe.niveaux.size() > 1:
		limites = [float(d["pres"]) * _zoom, float(d["moyen"]) * _zoom].slice(0, groupe.niveaux.size() - 1)
	var oeil := Vector2(_oeil.x, _oeil.z) if _oeil.is_finite() else Vector2.ZERO
	# Du plus proche au plus loin : la carte graphique saute ce que les premiers cachent déjà.
	# Un nombre par arbre, la distance (cm) puis le rang : le tri de Godot est alors immédiat.
	var ordre := PackedInt64Array()
	for i in groupe.lieux.size():
		if not groupe.absents.has(i):
			ordre.append(int(groupe.lieux[i].distance_to(oeil) * 100.0) << 16 | i)
	ordre.sort()
	var tas: Array[PackedFloat32Array] = []
	for i in limites.size() + 1:
		tas.append(PackedFloat32Array())
	var ombres := PackedFloat32Array()
	var niveau := 0
	for place in ordre:
		var loin := (place >> 16) / 100.0
		while niveau < limites.size() and loin >= limites[niveau]:
			niveau += 1
		var tampon := groupe.tampons[place & 0xFFFF]
		tas[niveau].append_array(tampon)
		if loin < float(d["ombres"]):
			ombres.append_array(tampon)
	for i in groupe.niveaux.size():
		_remplir(groupe.niveaux[i], tas[i])
	if groupe.ombre != null:
		_remplir(groupe.ombre, ombres)


static func _remplir(paquet: MultiMeshInstance3D, places: PackedFloat32Array) -> void:
	@warning_ignore("integer_division")
	var nombre := places.size() / 12
	var tampon := places.duplicate()
	tampon.resize(paquet.multimesh.instance_count * 12)
	paquet.visible = nombre > 0
	paquet.multimesh.visible_instance_count = nombre
	paquet.multimesh.buffer = tampon


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var zoom := tan(deg_to_rad(CHAMP / 2.0)) / tan(deg_to_rad(camera.fov / 2.0))
	var bouge := camera.global_position.distance_to(_oeil) if _oeil.is_finite() else INF
	if bouge > float(reglages["distances"]["pas"]) or absf(zoom - _zoom) > 0.1:
		var saut := bouge > float(reglages["distances"]["pres"]) / 2.0 or absf(zoom - _zoom) > 0.1
		_oeil = camera.global_position
		_zoom = zoom
		if saut:  # retour au départ, longue-vue : tout de suite
			groupes.keys().map(_trier)
			_a_trier.clear()
		elif _a_trier.is_empty():
			_a_trier = groupes.keys()
	if not _a_trier.is_empty():  # un modèle par image : aucun à-coup
		_trier(_a_trier.pop_back())
