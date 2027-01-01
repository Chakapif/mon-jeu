extends RefCounted
## =============================================================================
## cibles_des_ennemis.gd — À qui un ennemi s'en prend, et qui ses coups touchent
## =============================================================================
## Le seul endroit qui en décide. Par défaut : le héros, le plus proche s'ils sont plusieurs.
## Un allié déclaré (allie_vise.gd) peut attirer des ennemis un moment ; ils reviennent ensuite
## au héros. Tant que personne n'attire, chaque fonction rend ce que le jeu faisait déjà.
##
##     Cibles.le_heros(ennemi)        # celui qu'il vise d'ordinaire
##     Cibles.touchables(ennemi)      # à parcourir pour tout coup de zone, au lieu du groupe « joueur »
##     Cibles.refus(ennemi)           # pourquoi il ne se laisse pas attirer, "" s'il le peut
##
## L'ennemi garde sa cible dans « _joueur », quel que soit son nom, et l'allié qui l'attire dans
## « attire_par » (ennemi.gd). Réglages : data/cibles_des_ennemis.json. Code maison : Godot n'a rien de tel.

const DONNEES := "res://scripts/bdd/data/cibles_des_ennemis.json"
const GROUPE := &"allies_vises"
const BUSTE := 1.0  # m au-dessus des pieds : là où un tireur vise (ennemi.gd, HAUTEUR_TIR)

static var _lus := {}


static func reglages() -> Dictionary:
	if _lus.is_empty():
		_lus = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	return _lus


## Le héros le plus proche de [param ennemi], un vivant de préférence ; null s'il n'y en a pas.
static func le_heros(ennemi: Node3D) -> Node3D:
	if not ennemi.is_inside_tree():
		return null
	var tous := ennemi.get_tree().get_nodes_in_group("joueur")
	if tous.size() < 2:
		return tous[0] as Node3D if not tous.is_empty() else null
	var choisi: Node3D = null
	var au_mieux := INF
	for heros: Node3D in tous:
		var combat := heros.get_node_or_null("CombatJoueur")
		var loin := ennemi.global_position.distance_to(heros.global_position) \
			+ (0.0 if combat == null or combat.est_vivant() else 100000.0)
		if loin < au_mieux:
			au_mieux = loin
			choisi = heros
	return choisi


## Tous ceux qu'un coup de [param ennemi] peut blesser : les héros, et l'allié qui l'attire.
static func touchables(ennemi: Node) -> Array[Node]:
	if not ennemi.is_inside_tree():
		return []
	var tous := ennemi.get_tree().get_nodes_in_group("joueur")
	if attire(ennemi):
		tous.append(ennemi.attire_par.corps)
	return tous


## Vrai si un allié attire [param ennemi] et qu'il est toujours là. Un allié libéré avec sa carte ne
## doit jamais être lu : dans le jeu livré, cela peut le fermer net.
static func attire(ennemi: Node) -> bool:
	return is_instance_valid(ennemi.attire_par) and is_instance_valid(ennemi.attire_par.corps) \
		and ennemi.attire_par.is_inside_tree()


static func est_un_allie(corps: Variant) -> bool:
	return is_instance_valid(corps) and corps is Node and (corps as Node).is_in_group(GROUPE)


## Le point que vise un tireur : le buste du héros, le milieu d'un allié plus petit.
static func point_vise(cible: Node3D) -> Vector3:
	if not est_un_allie(cible):
		return cible.global_position + Vector3.UP * BUSTE
	var allie := cible.get_node_or_null("CombatJoueur")
	return cible.global_position + Vector3.UP * (minf(BUSTE, allie.hauteur / 2.0) if allie != null else BUSTE)


## Les corps qu'un regard ou un pas de [param ennemi] vers sa cible ne doit pas prendre pour un mur.
## Le héros est sur le calque du décor ; un allié n'a pas toujours de corps.
static func corps_a_ignorer(ennemi: Node3D) -> Array[RID]:
	var exclus: Array[RID] = []
	for corps: Variant in touchables(ennemi) if attire(ennemi) else [ennemi._joueur]:
		if is_instance_valid(corps) and corps is CollisionObject3D:
			exclus.append((corps as CollisionObject3D).get_rid())
	return exclus


## Pourquoi [param ennemi] ne se laisse pas attirer en ce moment ; "" s'il le peut.
static func refus(ennemi: Node) -> String:
	if not ennemi.has_method("prendre_pour_cible"):
		return "il a sa propre conduite"
	if not ennemi.est_vivant():
		return "il est mort"
	var id: String = ennemi.id_pnj
	var regles := reglages()
	if regles["jamais"].has(id):
		return regles["jamais"][id]
	if regles["boss"].has(id) or ennemi.is_in_group("boss") or ennemi.donnees.get("rang", "") == "boss":
		if not regles["boss"].get(id, false):
			return "boss : non"
		if id in regles["pas_prets"]:
			return "boss : pas encore prêt"
	return ennemi.refus_d_etre_attire()
