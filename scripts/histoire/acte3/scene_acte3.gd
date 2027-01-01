extends Node3D
## =============================================================================
## scene_acte3.gd — Ce que partagent les scènes de l'acte 3 (quêtes 12 à 15)
## =============================================================================
## Une étape « script » d'une fiche (scripts/bdd/data/essai/histoire/1N_*.json) crée l'un
## de ces nœuds sous /root/Histoire ; histoire.gd appelle commencer(deroulement, etape).
## Ici : les réglages (data/essai/histoire/acte3/scenes.json), les phrases dites l'une après
## l'autre (les sous-titres ne s'écrasent pas), le héros, le sol où l'on marche (jamais un toit
## ni le haut d'un mur : sous les pieds du héros, et atteint à pied), et tout au journal.
## Le système « histoire » n'est pas changé : on se sert de ses signaux.

const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const SCENES := "res://scripts/bdd/data/essai/histoire/acte3/scenes.json"
const HAUT_M := 40.0
const PIED_M := 3.0          # le sol se cherche sous ce plafond, au-dessus des pieds du héros
const MONTEE_M := 4.0        # plus haut ou plus bas que le héros : un toit, un rempart, une fosse
const PROFONDEUR_M := 1.2    # l'épaisseur du passage d'un portail, pour voir s'il est libre
const RAYONS_M := [2.0, 4.0, 6.0, 9.0, 12.0]  # autour de la place voulue, si elle ne va pas
const HorlogeDuMonde := preload("res://scripts/horloge_du_monde.gd")
const DRAGONS := "dragons"

## Le nom de la scène dans scenes.json (« visiteur », « lac »...).
var nom_scene := ""
var deroulement  # deroulement.gd
var etape := {}
var reglages := {}
var _journal := ""        # l'objectif de la fiche, pendant que les dragons s'annoncent
var _dit := ""            # ce que l'objectif dit à la place, « » : celui de la fiche
var _deja_mort := false
var _a_dire: Array = []   # [{"qui", "texte", "voix", "apres_s"}]
var _prochaine := 0.0
var _finie := false
var _dragons_reessai := 0.0
var _dragons_essais := 0
var _dragons_la := false       # au dernier regard, ils étaient là ou en chemin
var _dragons_refus := ""


static func lire(nom: String) -> Dictionary:
	var tout: Variant = JSON.parse_string(FileAccess.get_file_as_string(SCENES))
	return tout.get(nom, {}) if tout is Dictionary else {}


func commencer(le_deroulement, l_etape: Dictionary) -> void:
	deroulement = le_deroulement
	etape = l_etape
	reglages = lire(nom_scene)
	name = "Acte3_" + nom_scene.capitalize().replace(" ", "")
	noter("scène %s : commence (étape %s)" % [nom_scene, etape.get("id", "?")])
	_debuter()


## À redéfinir : la scène commence.
func _debuter() -> void:
	pass


## Une ligne au journal de partie, catégorie « histoire ».
func noter(message: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("histoire", message)


## Dit [param phrases] l'une après l'autre, [param ecart_s] entre deux.
func dire(phrases: Array, ecart_s := 4.5) -> void:
	for phrase: Variant in phrases:
		if phrase is Dictionary:
			var une: Dictionary = phrase.duplicate()
			une["apres_s"] = ecart_s
			_a_dire.append(une)


func encore_a_dire() -> bool:
	return not _a_dire.is_empty()


## L'étape est faite, puis le nœud s'en va : histoire.gd ne relance pas une scène dont le nœud
## existe encore, et un autre héros de la même partie doit pouvoir la rejouer. Ce qui doit
## durer (les portails, le livre) est rangé à côté avant, dans _avant_de_partir().
func finir() -> void:
	if _finie:
		return
	_finie = true
	noter("scène %s : finie" % nom_scene)
	if deroulement != null and not etape.is_empty():
		deroulement.finir_etape(str(etape.get("id", "")))
	_avant_de_partir()
	if not etape.is_empty():
		queue_free()


## À redéfinir : ranger ce qui doit rester quand la scène s'en va.
func _avant_de_partir() -> void:
	pass


func est_finie() -> bool:
	return _finie


func heros() -> Node3D:
	return get_tree().get_first_node_in_group("joueur") as Node3D if is_inside_tree() else null


func carte() -> String:
	var sauvegarde := get_node_or_null("/root/Sauvegarde")
	return str(sauvegarde.carte) if sauvegarde != null else ""


## Le sol sous [param point], cherché sous un plafond à PIED_M au-dessus de [param depuis_y]
## (par défaut : les pieds du héros). Un rayon lancé de très haut garderait un toit ou le haut
## d'un mur. null : aucun sol.
func sol_sous(point: Vector3, depuis_y: Variant = null) -> Variant:
	var espace := get_world_3d().direct_space_state if is_inside_tree() else null
	if espace == null:
		return null
	var corps := heros()
	var y := float(depuis_y) if depuis_y != null else (corps.global_position.y if corps != null else point.y)
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(point.x, y + PIED_M, point.z), Vector3(point.x, y - HAUT_M, point.z))
	if corps is CollisionObject3D:
		rayon.exclude = [(corps as CollisionObject3D).get_rid()]
	var touche := espace.intersect_ray(rayon)
	return touche["position"] if not touche.is_empty() else null


## Le sol sous [param point] (le point tel quel s'il n'y en a pas).
func au_sol(point: Vector3, depuis_y: Variant = null) -> Vector3:
	var sol: Variant = sol_sous(point, depuis_y)
	return sol if sol != null else point


## La carte des chemins de la carte ouverte (navigation_ennemis.gd), null si elle n'est pas prête.
func chemins() -> Node:
	var corps := heros()
	if corps == null:
		return null
	var carte_des_chemins: Node = Navigation.pour(corps)
	return carte_des_chemins if is_instance_valid(carte_des_chemins) and carte_des_chemins.est_prete() else null


## Vrai si le héros va à pied de [param depuis] à [param point] : par la carte des chemins si elle
## est prête, sinon tout droit, sans marche ni mur (place_de_combat.gd).
func a_pied(depuis: Vector3, point: Vector3) -> bool:
	var carte_des_chemins := chemins()
	if carte_des_chemins != null:
		return carte_des_chemins.mene_a(depuis, point)
	return PlaceDeCombat.accessible(self, depuis, point)


## Rien dans le volume [param largeur] × [param hauteur] posé sur [param sol], tourné de
## [param cap] (radians), et le sol à plat dessous à un mètre près.
func degage(sol: Vector3, largeur: float, hauteur: float, cap: float) -> bool:
	if not is_inside_tree():
		return false
	var travers := Vector3.RIGHT.rotated(Vector3.UP, cap)
	for cote: float in [-0.5, 0.5]:
		var bord: Variant = sol_sous(sol + travers * largeur * cote, sol.y)
		if bord == null or absf(bord.y - sol.y) > 1.0:
			return false
	var boite := BoxShape3D.new()
	boite.size = Vector3(largeur, maxf(hauteur - 0.4, 0.5), PROFONDEUR_M)
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boite
	demande.transform = Transform3D(Basis(Vector3.UP, cap), sol + Vector3.UP * (0.4 + boite.size.y / 2.0))
	return get_world_3d().direct_space_state.intersect_shape(demande, 16).all(
		func(t: Dictionary) -> bool: return t["collider"] is CharacterBody3D)


## La place la plus proche de [param voulu] où l'on va à pied depuis [param depuis], avec la
## place d'une chose de [param largeur] × [param hauteur] qui regarde [param depuis], à
## [param ecart_m] au moins de chacune des [param prises]. null s'il n'y en a pas.
## Parti d'entre les murs (« murs » des réglages), on n'en sort pas, même par une porte ouverte.
func place_a_pied(voulu: Vector3, depuis: Vector3, largeur: float, hauteur: float, prises: Array = [], ecart_m := 0.0) -> Variant:
	var candidats: Array[Vector3] = [voulu]
	for rayon: float in RAYONS_M:
		for i in 12:
			candidats.append(voulu + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 12.0) * rayon)
	for part: float in [0.25, 0.5, 0.75]:
		candidats.append(voulu.lerp(depuis, part))
	return _la_premiere(candidats, voulu, depuis, largeur, hauteur, prises, ecart_m)


## La même chose, dans toute la cour (« murs » des réglages), tous les deux mètres : quand il n'y a plus
## de place près de l'endroit voulu. null aussi si [param depuis] n'est pas entre les murs.
func place_dans_la_cour(voulu: Vector3, depuis: Vector3, largeur: float, hauteur: float, prises: Array, ecart_m: float) -> Variant:
	if not entre_les_murs(depuis):
		return null
	var murs: Dictionary = reglages["murs"]
	var candidats: Array[Vector3] = []
	for x in range(ceili(murs["x"][0]), floori(murs["x"][1]) + 1, 2):
		for z in range(ceili(murs["z"][0]), floori(murs["z"][1]) + 1, 2):
			candidats.append(Vector3(x, voulu.y, z))
	return _la_premiere(candidats, voulu, depuis, largeur, hauteur, prises, ecart_m)


func _la_premiere(candidats: Array[Vector3], voulu: Vector3, depuis: Vector3, largeur: float, hauteur: float, prises: Array, ecart_m: float) -> Variant:
	candidats.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return Vector2(a.x - voulu.x, a.z - voulu.z).length_squared() < Vector2(b.x - voulu.x, b.z - voulu.z).length_squared())
	var dedans := entre_les_murs(depuis)
	for candidat: Vector3 in candidats:
		if dedans and not entre_les_murs(candidat):
			continue
		var plat := Vector2(candidat.x - depuis.x, candidat.z - depuis.z)
		if plat.length() < largeur * 0.5 + 1.5:
			continue  # pas sur le héros
		if prises.any(func(p: Vector3) -> bool: return Vector2(p.x - candidat.x, p.z - candidat.z).length() < ecart_m):
			continue
		var sol: Variant = sol_sous(candidat, depuis.y)
		if sol == null or absf(sol.y - depuis.y) > MONTEE_M:
			continue
		var cap := atan2(depuis.x - sol.x, depuis.z - sol.z)
		if degage(sol, largeur, hauteur, cap) and a_pied(depuis, sol):
			return sol
	return null


## Vrai entre les « murs » des réglages (x et z, de l'un à l'autre en mètres) ; faux s'ils n'y sont pas.
func entre_les_murs(ici: Vector3) -> bool:
	var murs: Dictionary = reglages.get("murs", {})
	return not murs.is_empty() and ici.x >= float(murs["x"][0]) and ici.x <= float(murs["x"][1]) \
			and ici.z >= float(murs["z"][0]) and ici.z <= float(murs["z"][1])


## À plat, du héros au milieu du lac (« centre » [x, z] des réglages) ; INF sans héros.
func loin_du_lac() -> float:
	var corps := heros()
	if corps == null:
		return INF
	var centre: Array = reglages.get("centre", [100.0, -105.0])
	return Vector2(corps.global_position.x - float(centre[0]), corps.global_position.z - float(centre[1])).length()


## Le héros est au lac : les dragons y sont, ou on les appelle (horloge du monde, sans attendre
## leur heure). Repartis (le héros est mort, la carte a été quittée, personne n'est venu) : on
## les rappelle quand il revient. Une vague libre ne les retient pas (horloge_du_monde.gd).
## Refusé (un combat, une scène) : on réessaie toutes les « reessai_s ». Chaque changement est au journal.
func garder_les_dragons(delta: float) -> void:
	_dragons_reessai -= delta
	if _dragons_reessai > 0.0:
		return
	_dragons_reessai = float(reglages.get("reessai_s", 10.0))
	var horloge := HorlogeDuMonde.de(self)
	if horloge == null:
		if _dragons_essais == 0:
			noter("lac : pas d'horloge du monde ici, les dragons viendront à leur heure")
		_dragons_essais = 1
		return
	if horloge.en_cours() == DRAGONS:
		if not _dragons_la:
			noter("lac : les dragons sont déjà en chemin (%s)" % horloge.etat(DRAGONS))
		_dragons_la = true
		if horloge.etat(DRAGONS) == HorlogeDuMonde.LA:  # avant, la venue d'avant est encore en mémoire
			_rappeler_le_mort()
		return
	if _dragons_la:
		noter("lac : les dragons sont repartis, ils sont rappelés au retour du héros")
		_dragons_la = false
	_dragons_essais += 1
	var refus: String = horloge.appeler(DRAGONS, float(reglages.get("signes_s", -1.0)))
	if refus == "":
		noter("lac : les dragons sont appelés (essai %d)" % _dragons_essais)
		_dragons_la = true
		_dragons_refus = ""
	elif refus != _dragons_refus:
		noter("lac : dragons pas encore, essai %d : %s" % [_dragons_essais, refus])
		_dragons_refus = refus


# La quête recommencée : celui qu'elle demande (« demande », scenes.json) est encore mort dans la
# venue d'avant. Deux regards de suite : sa vraie mort, elle, finit l'étape tout de suite.
func _rappeler_le_mort() -> void:
	var evenement := get_tree().get_first_node_in_group("evenement_manche")
	if evenement == null or not evenement.has_method("deja_mort") or not evenement.deja_mort(str(reglages.get("demande", ""))):
		_deja_mort = false
		return
	_dragons_reessai = minf(_dragons_reessai, 2.0)
	if _deja_mort:
		noter("lac : %s est déjà mort dans cette venue, la quête le redemande" % reglages["demande"])
		evenement.recommencer()
	_deja_mort = not _deja_mort


# Tant que leurs signes durent, l'objectif dit ce qui se passe (« signes_journal ») ; pendant la
# scène de l'arrivée aussi (« scene_journal »). Ensuite, ou repartis, il redevient celui de la fiche.
func _dire_qu_ils_viennent() -> void:
	var horloge := HorlogeDuMonde.de(self)
	if etape.is_empty() or not reglages.has("signes_journal"):
		return
	var voulu := ""
	if horloge != null and horloge.etat(DRAGONS) == HorlogeDuMonde.SIGNES:
		voulu = str(reglages["signes_journal"])
	elif horloge != null and horloge.etat(DRAGONS) == HorlogeDuMonde.LA:
		var evenement := get_tree().get_first_node_in_group("evenement_manche")
		if evenement != null and evenement.scene_en_cours():
			voulu = str(reglages.get("scene_journal", ""))
	if voulu == _dit:
		return
	_dit = voulu
	_rendre_l_objectif()
	if voulu != "":
		_journal = str(etape["journal"])
		etape["journal"] = voulu
	noter("étape %s : l'objectif dit « %s »" % [etape.get("id", "?"), etape["journal"]])
	deroulement.change.emit()


func _rendre_l_objectif() -> void:
	if _journal != "":
		etape["journal"] = _journal
		_journal = ""


func _exit_tree() -> void:
	_rendre_l_objectif()


## Devant la vue du héros, à plat, à [param distance] mètres.
func devant(distance: float) -> Vector3:
	var corps := heros()
	if corps == null:
		return global_position
	var camera := get_viewport().get_camera_3d()
	var vers := -camera.global_transform.basis.z if camera != null else -corps.global_transform.basis.z
	vers.y = 0.0
	if vers.length() < 0.01:
		vers = Vector3.FORWARD
	return au_sol(corps.global_position + vers.normalized() * distance)


func _process(delta: float) -> void:
	var ici := carte() in ["", "essai"]
	if visible != ici:
		visible = ici  # le nœud vit sous /root/Histoire : rien de lui ne se voit sur une autre carte
		noter("%s %s (carte %s)" % [name, "de nouveau là" if ici else "caché", carte()])
	_dire_qu_ils_viennent()  # où que soit le héros : il a pu partir pendant l'annonce
	_prochaine -= delta
	if _prochaine <= 0.0 and not _a_dire.is_empty():
		var phrase: Dictionary = _a_dire.pop_front()
		_prochaine = float(phrase["apres_s"])
		var texte := str(phrase.get("texte", ""))
		noter("dit : %s : %s" % [phrase.get("qui", ""), texte])
		if deroulement != null:
			deroulement.dit.emit(str(phrase.get("qui", "")), texte, str(phrase.get("voix", "")))
	_vivre(delta)


## À redéfinir : chaque image.
func _vivre(_delta: float) -> void:
	pass
