extends Node3D
## =============================================================================
## corps_boss.gd — Le corps d'un boss attend d'être fouillé
## =============================================================================
## Une durée de corps à 0 dans les données : il reste tant que son butin n'a pas
## été pris (duree()). Quand ce qui le porte s'en va (fin de l'évènement, îles
## retirées), recueillir() le garde dans le monde, posé là où le joueur peut
## aller. Il part « duree_cadavre_fouille » secondes après (data/butin.json).

const Butin := preload("res://scripts/butin.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Calques := preload("res://scripts/calques.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const EspaceLibre := preload("res://scripts/duel_dragons/espace_libre.gd")
const Metiers := preload("res://scripts/metiers.gd")
const ECART_SOL := 1.5  # m : plus haut que ça au-dessus du sol, il est en l'air
const PROFONDEUR := 200.0

var _corps: Node3D
var _essai_dans := 0.1  # le temps que ce qui le portait ait disparu


## Secondes avant que le corps parte : [param reglee], ou jamais si elle est à 0.
static func duree(reglee: float) -> float:
	return INF if reglee <= 0.0 else reglee


## L'argent d'un boss ([param noeud] : son corps) va droit dans la bourse, avec un message.
static func recompenser(noeud: Node, nom: String, argent: Array, tirage: RandomNumberGenerator) -> void:
	var montant := GainsFixes.milieu(argent) if GainsFixes.actif() else tirage.randi_range(int(argent[0]), int(argent[1]))
	noeud.get_node("/root/Joueur").inventaire.gagner_pieces(montant)
	noeud.get_node("/root/Debug").noter("butin", "reçu : %s, de %s" % [
		Butin.texte_monnaie(montant), noeud.get_node("/root/Debug").id_et_lieu(noeud)])
	JournalObjets.noter({Butin.MONNAIE: montant}, "victoire contre " + nom)
	var messages := noeud.get_tree().root.find_child("ButinJoueur", true, false)
	if messages != null:
		messages.message("%s est vaincu ! + %s" % [nom, Butin.texte_monnaie(montant)],
				Color(1.0, 0.85, 0.3))
	var sauvegarde := noeud.get_node_or_null("/root/Sauvegarde")
	if sauvegarde != null:
		sauvegarde.demander_sauvegarde()


## À appeler avant de retirer [param partant] : les corps qu'il contient et qui
## attendent encore la fouille restent dans le monde.
static func recueillir(partant: Node) -> void:
	partant.propagate_call("finir_la_chute")  # le dragon volant qui tombe encore
	for corps: Node in partant.get_tree().get_nodes_in_group("ennemis"):
		if not partant.is_ancestor_of(corps) or not corps.has_method("est_vivant") \
				or corps.est_vivant() or corps.butin.is_empty() or is_finite(corps.duree_cadavre):
			continue
		var abri: Node3D = (load("res://scripts/corps_boss.gd") as GDScript).new()
		abri.name = "CorpsBoss"
		abri._corps = corps
		partant.get_parent().add_child(abri, true)
		# Le dragon volant : ce qu'on fouille et ce qu'on voit sont deux nœuds.
		for noeud: Node3D in [corps, corps.get("apparence")]:
			if noeud != null:
				noeud.reparent(abri)
		corps.remove_from_group("dragons_volants")
		corps.butin_pris.connect(abri._sur_fouille)


func _physics_process(delta: float) -> void:
	_essai_dans -= delta
	if _essai_dans > 0.0:
		return
	_essai_dans = 0.5
	if not is_instance_valid(_corps) or _a_portee_du_joueur():
		set_physics_process(false)


# Vrai quand il est à sa place. En l'air, sous l'eau ou loin de tout chemin, il
# va au plus proche endroit où l'on arrive à pied depuis le point de départ.
func _a_portee_du_joueur() -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur == null:
		return true
	var boss: Dictionary = Catalogue.obtenir_pnj("dragon_boss")["boss"]
	var eau: float = boss["niveau_eau"]
	var chemins := Navigation.pour_un_gros(self, boss["rayon_corps"], boss["hauteur"],
			EspaceLibre.fond_praticable(eau))  # la carte du boss, gués compris
	if not chemins.est_prete():
		return false
	var ici := _corps.global_position
	var sol: Variant = _sol(ici)
	var depart := joueur.get_parent().get_node_or_null("SpawnPoint") as Node3D
	var route: PackedVector3Array = chemins.chemin(
		(depart if depart != null else joueur).global_position, sol if sol != null else ici)
	if route.is_empty():
		return true
	var arrivee := _dernier_point_sec(route, eau)
	var au_sec: bool = sol != null and sol.y >= eau
	if au_sec and _corps.distance_bord(arrivee) <= float(Catalogue.reglages_butin()["portee_fouille"]):
		if ici.y - sol.y <= ECART_SOL:
			return true
		arrivee = sol
	else:
		var dessous: Variant = _sol(arrivee)
		arrivee = dessous if dessous != null else arrivee
	for noeud: Node3D in get_children():
		noeud.global_position += arrivee - ici
		noeud.reset_physics_interpolation()
	return true


# Un gué se traverse, mais un corps n'y reste pas : on recule le long du chemin.
func _dernier_point_sec(route: PackedVector3Array, eau: float) -> Vector3:
	for i in range(route.size() - 1, 0, -1):
		var pas := maxi(ceili(route[i].distance_to(route[i - 1])), 1)
		for k in pas:
			var point := route[i].lerp(route[i - 1], float(k) / pas)
			var sol: Variant = _sol(point)
			if sol != null and sol.y >= eau:
				return point
	return route[0]


func _sol(point: Vector3) -> Variant:
	var haut := point + Vector3.UP
	var touche := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		haut, haut + Vector3.DOWN * PROFONDEUR, Calques.DECOR))
	return null if touche.is_empty() else touche["position"]


func _sur_fouille() -> void:
	get_tree().create_timer(Metiers.corps_fouille_s(), false) \
			.timeout.connect(queue_free)
