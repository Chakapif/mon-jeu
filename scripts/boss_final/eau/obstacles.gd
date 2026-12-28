extends Node3D
## =============================================================================
## obstacles.gd — Des obstacles dans les courants : jaune à parer, rouge à dasher
## =============================================================================
## Ils apparaissent au hasard devant le joueur, et disparaissent une fois passés.
## Jaune, une bête ronde : le bouclier la fait éclater. Rouge, des cristaux pointus :
## on les traverse au dash. Sans le bon geste, on se cogne (plateforme_eau.gd).
##
## Jamais injuste : avant d'en poser un, on regarde toutes les routes que le joueur
## peut prendre, et tout ce qui y demandera le même geste (tentacule, oursin à
## pousser, sortie de la gueule). Il n'apparaît que si la recharge, lue dans les
## capacités, sera finie à temps. permis() sert aussi aux tentacules.

signal passe(joueur: Node3D, sorte: String)
signal cogne(joueur: Node3D, sorte: String)
signal apparu(joueur: Node3D, sorte: String, dans_s: float)

const GESTES := {"jaune": "blocage", "rouge": "dash"}
const PAS_S := 0.1            # l'avenir est regardé par petits pas


class Obstacle:
	var sorte: String
	var branche: int
	var distance: float
	var conduite: Node3D
	var visuel: Node3D
	var age := 0.0


var fiche: Dictionary         # « obstacles » dans eau.json
var plateforme: Node3D
var liste: Array[Obstacle] = []
var hasard := RandomNumberGenerator.new()

var _essai := 0.0             # secondes avant de retenter
var _poses := {}              # conduite -> secondes depuis chacun des derniers
var _dernier := {}            # conduite -> [courant, mètres] du précédent


func preparer(valeurs: Dictionary, la_plateforme: Node3D) -> void:
	fiche = valeurs
	plateforme = la_plateforme


func tout_effacer() -> void:
	for o in liste:
		o.visuel.queue_free()
	liste.clear()


func avancer(delta: float, conduites: Array) -> void:
	for conduite in _poses.keys():
		if not is_instance_valid(conduite):
			_poses.erase(conduite)
			_dernier.erase(conduite)
			continue
		_poses[conduite] = _poses[conduite].map(func(s: float) -> float: return s + delta) \
			.filter(func(s: float) -> bool: return s < float(fiche["tour_s"]))
	for o in liste.duplicate():
		o.age += delta
		_montrer(o)
		_juger(o)
	_essai -= delta
	if _essai > 0.0:
		return
	_essai = 0.2
	for conduite in conduites:
		_semer(conduite)


# --- Ce qui attend le joueur --------------------------------------------------

## Secondes entre deux usages de ce geste, telles que le jeu les règle, plus la marge.
func recharge_s(joueur: Node3D, geste: String) -> float:
	var arme: String = joueur.get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	var capacite := Catalogue.capacite_selon_arme(geste, arme)
	return float(capacite["delai_recharge"]) + float(capacite.get("duree_blocage", 0.0)) + float(fiche["marge_s"])


## Vrai si le joueur pourra faire ce geste dans [param dans] secondes, quelle que soit
## la route qu'il prend. [param sur] : seulement les routes qui passent par ce courant.
func permis(conduite: Node3D, geste: String, dans: float, sur := -1) -> bool:
	var combat: Node = conduite.joueur.get_node("CombatJoueur")
	var recharge := recharge_s(conduite.joueur, geste)
	var pret: float = combat.recharge_restante(geste)
	if geste == "blocage" and combat.bouclier_leve():
		pret = recharge
	if dans < pret + float(fiche["marge_s"]):
		return false
	for route: Array in routes(conduite, dans + recharge):
		if sur >= 0 and not route.any(func(etape: Array) -> bool: return etape[0] == sur):
			continue
		for demande: Array in demandes(conduite, route, dans + recharge):
			var ecart := absf(demande[0] - dans)
			if demande[1] == geste and ecart < recharge or ecart < float(fiche["entre_gestes_s"]):
				return false
	return true


## Toutes les routes possibles pendant [param secondes] : [[courant, mètres d'ici à son
## début], ...]. Celui d'ici compte aussi, avec un début négatif.
func routes(conduite: Node3D, secondes: float) -> Array:
	var trouvees: Array = []
	if conduite.branche >= 0:
		_prolonger([[conduite.branche, -conduite.distance]], secondes * _allure(conduite), trouvees)
	return trouvees


func _prolonger(route: Array, horizon: float, trouvees: Array) -> void:
	var reseau: Node3D = plateforme.reseau
	var fin: float = route[-1][1] + reseau.longueur(route[-1][0])
	var suite: Array = reseau.suivantes(route[-1][0])
	if fin >= horizon or suite.is_empty() or reseau.branches[route[-1][0]].sorte == "but":
		trouvees.append(route)
		return
	for i: int in suite:
		_prolonger(route + [[i, fin]], horizon, trouvees)


## Ce que cette route demandera : [[secondes, geste], ...].
func demandes(conduite: Node3D, route: Array, horizon_s: float) -> Array:
	var trouvees: Array = []
	var allure := _allure(conduite)
	var reseau: Node3D = plateforme.reseau
	for coup in plateforme.coups.en_cours:
		if coup.conduite == conduite and coup.sorte != "crispation":
			trouvees.append([coup.restant, "blocage" if coup.sorte == "etreinte" else "dash"])
	for etape: Array in route:
		for o in liste:
			if o.conduite == conduite and o.branche == etape[0] and etape[1] + o.distance > 0.0:
				trouvees.append([(etape[1] + o.distance) / allure, GESTES[o.sorte]])
		# Pris dans un courant qui mène à la gueule, il lui faudra un dash avant le bout.
		if reseau.branches[etape[0]].sorte == "but":
			trouvees.append([(etape[1] + reseau.longueur(etape[0])
				- float(plateforme.fiche["kraken"]["gueule_m"])) / allure, "dash"])
	for rang: int in plateforme.oursins.liste.size():
		var quand := rattrape_dans(conduite, route, rang, horizon_s)
		if quand < INF:
			trouvees.append([quand, "dash"])
	return trouvees


## Dans combien de secondes il rattrape cet oursin sur cette route ; INF sinon.
func rattrape_dans(conduite: Node3D, route: Array, rang: int, horizon_s: float) -> float:
	var oursins: Node3D = plateforme.oursins
	var absent := 0.0
	if not oursins.en_place(rang):
		absent = maxf(oursins.liste[rang].retour, 0.0) if oursins.liste[rang].branche < 0 \
			else float(oursins.reglages["retour_s"])
	var allure := _allure(conduite)
	var quand := absent
	while quand <= horizon_s:
		var ici: Array = oursins.place(rang, quand)
		for etape: Array in route:
			if etape[0] == ici[0] and absf(etape[1] + ici[1] - quand * allure - 1.0) < 3.0:
				return quand
		quand += PAS_S
	return INF


func _allure(conduite: Node3D) -> float:
	return float(conduite.reglages["vitesse_courant"])


# --- Poser, passer --------------------------------------------------------------

func _semer(conduite: Node3D) -> void:
	if conduite.branche < 0 or not plateforme.a_viser(conduite) \
			or liste.any(func(o: Obstacle) -> bool: return o.conduite == conduite) \
			or _poses.get(conduite, []).size() >= int(fiche["par_tour"]):
		return
	var dans := hasard.randf_range(float(fiche["vu_s"][0]), float(fiche["vu_s"][1]))
	var choix := routes(conduite, dans)
	var metres := dans * _allure(conduite)
	# Plus souvent là où passent les oursins : c'est la route qu'il cherche.
	var utiles := choix.filter(func(r: Array) -> bool: return plateforme.trajet_des_oursins(r[-1][0]))
	if not utiles.is_empty() and hasard.randf() < float(fiche["part_utile"]):
		choix = utiles
	var route: Array = choix[hasard.randi() % choix.size()]
	var branche: int = route[-1][0]
	var distance: float = metres - route[-1][1]
	var reseau: Node3D = plateforme.reseau
	var bord := float(fiche["loin_du_carrefour_m"])
	if reseau.branches[branche].sorte == "but" or reseau.branches[branche].est_deviee \
			or distance < bord or distance > reseau.longueur(branche) - bord:
		return
	var avant: Array = _dernier.get(conduite, [-1, 0.0])
	if branche == avant[0] and absf(distance - avant[1]) < float(fiche["ailleurs_m"]):
		return
	var sortes := ["jaune", "rouge"]
	if hasard.randf() < 0.5:
		sortes.reverse()
	for sorte: String in sortes:
		if permis(conduite, GESTES[sorte], dans, branche):
			poser(conduite, sorte, branche, distance)
			apparu.emit(conduite.joueur, sorte, dans)
			return


func poser(conduite: Node3D, sorte: String, branche: int, distance: float) -> Obstacle:
	var o := Obstacle.new()
	o.sorte = sorte
	o.branche = branche
	o.distance = distance
	o.conduite = conduite
	o.visuel = _dessiner(sorte)
	add_child(o.visuel)
	var reseau: Node3D = plateforme.reseau
	o.visuel.position = reseau.point(branche, distance)
	o.visuel.basis = Basis.looking_at(-reseau.tangente(branche, distance))
	o.visuel.reset_physics_interpolation()
	_montrer(o)
	liste.append(o)
	_dernier[conduite] = [branche, distance]
	_poses[conduite] = _poses.get(conduite, []) + [0.0]
	return o


# Sur lui : le bon geste, ou le choc. Hors de sa route : il disparaît.
func _juger(o: Obstacle) -> void:
	var c := o.conduite
	if not is_instance_valid(c) or not is_instance_valid(c.joueur):
		_retirer(o, false)
		return
	if c.branche != o.branche:
		if c.branche >= 0 and not routes(c, float(fiche["vu_s"][1]) + 1.0).any(func(route: Array) -> bool:
				return route.any(func(etape: Array) -> bool: return etape[0] == o.branche)):
			_retirer(o, false)
			_poses.get(c, []).pop_back()  # il a pris l'autre route : celui-là ne compte pas
		return
	if c.distance < o.distance - 1.5:
		return
	var ici: Vector3 = plateforme.reseau.to_local(c.joueur.global_position + Vector3.UP * 0.9)
	if c.distance > o.distance + 6.0 or ici.distance_to(o.visuel.position) > float(fiche["rayon_m"]) + 2.0:
		_retirer(o, false)
		return
	var bon: bool = c.fonce() if o.sorte == "rouge" else c.joueur.get_node("CombatJoueur").bloque_le_coup()
	_retirer(o, true)
	if bon:
		passe.emit(c.joueur, o.sorte)
	else:
		cogne.emit(c.joueur, o.sorte)


func _retirer(o: Obstacle, eclate: bool) -> void:
	liste.erase(o)
	if eclate:
		_eclater(o)
	o.visuel.queue_free()


# --- Ce qu'on voit ------------------------------------------------------------

func _couleur(sorte: String) -> Color:
	return Color(plateforme.fiche["coups"]["couleur_" + sorte])


# Il grandit en un instant, puis respire.
func _montrer(o: Obstacle) -> void:
	var taille := minf(o.age / 0.3, 1.0)
	if o.sorte == "jaune":
		taille *= 1.0 + 0.08 * sin(o.age * 6.0)
	o.visuel.scale = Vector3.ONE * maxf(taille, 0.05)


# Éclairés de l'intérieur et sans brouillard : dans l'encre, leur lueur les montre.
func _dessiner(sorte: String) -> Node3D:
	var racine := Node3D.new()
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = _couleur(sorte)
	matiere.emission_enabled = true
	matiere.emission = _couleur(sorte)
	matiere.emission_energy_multiplier = 0.7
	matiere.disable_fog = true
	var rayon := float(fiche["rayon_m"])
	if sorte == "jaune":
		racine.add_child(_modele(fiche["jaune"], rayon * 1.7, matiere))
	else:
		# Une couronne de cristaux, pointes vers le milieu.
		for n in 7:
			var branche := Node3D.new()
			branche.rotation.z = TAU * n / 7.0
			var pointe := _modele(fiche["rouge"], rayon * 1.15, matiere)
			pointe.position.y = -rayon * 1.1
			branche.add_child(pointe)
			racine.add_child(branche)
	return racine


# Le modèle, à [param hauteur] mètres, tout entier dans cette matière.
func _modele(chemin: String, hauteur: float, matiere: Material) -> Node3D:
	var modele: Node3D = (load(chemin) as PackedScene).instantiate()
	var boite := AABB()
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		maille.material_override = matiere
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sienne: AABB = _dans(modele, maille) * maille.get_aabb()
		boite = sienne if boite.size == Vector3.ZERO else boite.merge(sienne)
	var echelle := hauteur / maxf(boite.size.y, 0.01)
	modele.scale = Vector3.ONE * echelle
	var centre := Node3D.new()
	modele.position = -boite.get_center() * echelle
	centre.add_child(modele)
	return centre


static func _dans(racine: Node3D, noeud: Node3D) -> Transform3D:
	var ici := Transform3D.IDENTITY
	var n: Node3D = noeud
	while n != racine:
		ici = n.transform * ici
		n = n.get_parent()
	return ici


func _eclater(o: Obstacle) -> void:
	var eclat := BoxMesh.new()
	eclat.size = Vector3.ONE * 0.35
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = _couleur(o.sorte)
	matiere.disable_fog = true
	eclat.material = matiere
	var gerbe := CPUParticles3D.new()
	gerbe.mesh = eclat
	gerbe.amount = 36
	gerbe.one_shot = true
	gerbe.explosiveness = 1.0
	gerbe.lifetime = 0.7
	gerbe.spread = 180.0
	gerbe.initial_velocity_min = 10.0
	gerbe.initial_velocity_max = 26.0
	gerbe.damping_min = 15.0
	gerbe.damping_max = 25.0
	gerbe.gravity = Vector3.ZERO
	gerbe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gerbe.position = o.visuel.position
	add_child(gerbe)
	gerbe.finished.connect(gerbe.queue_free)
	gerbe.emitting = true
