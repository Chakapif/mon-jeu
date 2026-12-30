extends "res://scripts/boss_final/eau/oursins.gd"
## =============================================================================
## oursins_a_frapper.gd — Les oursins du Kraken : on les frappe pour les faire avancer
## =============================================================================
##   - Deux oursins attendent, immobiles, de part et d'autre du Kraken.
##   - Un coup le lance dans le courant : il file devant, puis ralentit. Porté par le
##     même courant, le joueur le rejoint juste quand SON attaque est de nouveau
##     prête. La recharge est la vraie, lue dans le jeu. Il refrappe : il repart.
##   - Pas de coup à temps : on le dépasse. Il coule et revient à sa place. C'est la
##     seule punition.
##   - Un sort qui s'incante part d'avant l'oursin et touche parfois quand on l'a déjà
##     doublé : le coup compte, l'oursin a le temps de repasser devant.
##   - Le coup automatique soutient l'oursin qui file, sans jamais suffire seul.
##   - Bouclier levé, dash, étourdi : on ne peut pas attaquer, ce temps ne compte pas.
##   - Au carrefour il suit le courant le plus fort. Une fois dans celui de la gueule,
##     elle l'aspire.
## Un oursin ne quitte jamais les courants.

## Un joueur l'a touché avec cette attaque : à la plateforme de dire si le coup compte.
signal touche(oursin: int, sort: String)
## Avec l'élan qu'il a, il ira tout seul jusque dans la gueule.
signal engage(oursin: int, conduite: Node3D)
## Le joueur l'a dépassé : perdu pour ce tour.
signal depasse(oursin: int, conduite: Node3D)

enum Etat { ATTEND, LANCE, ASPIRE, PARTI }

const Cible := preload("res://scripts/boss_final/eau/cible_oursin.gd")
const Kraken := preload("res://scripts/boss_final/eau/kraken.gd")
const BULLE_DU_COUP := preload("res://scripts/boss_final/eau/bulle_du_coup.gdshader")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const SOUS_LE_CENTRE := Vector3(0.0, -1.0, 0.0)  # une cible se vise un mètre au-dessus d'elle
const GRANDIT_S := 0.5
const REPRISE_S := 0.3       # après un coup, le temps qu'il repasse devant
const VISE_S := 5.0          # une boule de feu en vol touche encore un oursin sorti de la vue
const VOL_M := 3.0           # une flèche ou une boule de feu vole encore un peu avant de toucher


## Ce qu'un coup donne à un oursin : son avance sur le joueur, seconde après seconde.
class Elan:
	var etat := Etat.ATTEND
	var cible: Node3D
	var conduite: Node3D     # qui l'a frappé en dernier
	var seul := false        # il n'a plus besoin de personne
	var depuis := 0.0        # mètres d'avance au moment du coup
	var bond := 0.0          # mètres par seconde de plus que le joueur, juste après
	var fin := 0.0           # et de moins que lui, quand il le rejoint
	var duree := 1.0         # secondes avant d'être rejoint
	var ecoule := 0.0
	var vise := 0.0          # secondes pendant lesquelles un sort peut encore l'atteindre
	var reprise := REPRISE_S  # secondes pour repasser devant, sans être perdu

	## Mètres d'avance [param quand] secondes après le coup (courbe de Hermite).
	func avance(quand: float) -> float:
		var s := clampf(quand / duree, 0.0, 1.0)
		return depuis * (2.0 * s * s * s - 3.0 * s * s + 1.0) \
			+ bond * duree * (s * s * s - 2.0 * s * s + s) + fin * duree * (s * s - s * s * s) \
			- fin * maxf(quand - duree, 0.0)

	## Sa vitesse par rapport au joueur, au même instant.
	func pente(quand: float) -> float:
		var s := quand / duree
		if s >= 1.0:
			return -fin
		return depuis / duree * (6.0 * s * s - 6.0 * s) + bond * (3.0 * s * s - 4.0 * s + 1.0) \
			+ fin * (2.0 * s - 3.0 * s * s)


var places: Array = []       # [[courant, mètres], ...] : une par oursin
var elans: Array[Elan] = []
var _epine: StandardMaterial3D
## Vitesse du courant le plus fort, en mètres par seconde.
var vitesse_courant := 25.0


## Un oursin à chacune de ces places.
func attendre(les_places: Array) -> void:
	places = les_places
	while liste.size() < places.size():
		var o := Oursin.new()
		o.noeud = _modele()
		add_child(o.noeud)
		liste.append(o)
		var e := Elan.new()
		e.cible = Cible.new({"nom": reglages["nom"], "niveau": 1, "points_de_vie": 100,
			"rayon_corps": reglages["touche_m"]})
		add_child(e.cible)
		e.cible.frappe.connect(func(sort: String) -> void: touche.emit(elans.find(e), sort))
		elans.append(e)
	for rang in liste.size():
		_remettre(rang)


## Le rang de l'oursin que porte cette cible, ou -1.
func rang_de(cible: Node) -> int:
	for rang in elans.size():
		if elans[rang].cible == cible:
			return rang
	return -1


## Vrai s'il attend à sa place.
func attend(rang: int) -> bool:
	return elans[rang].etat == Etat.ATTEND


## Vrai si on peut le frapper.
func a_frapper(rang: int) -> bool:
	return elans[rang].etat in [Etat.ATTEND, Etat.LANCE] and not elans[rang].seul


## Vrai si l'un d'eux entre dans la gueule.
func arrive() -> bool:
	return elans.any(func(e: Elan) -> bool: return e.etat == Etat.ASPIRE)


## Vrai si l'un d'eux y va tout seul : plus rien ne doit changer sa route.
func en_chemin() -> bool:
	return elans.any(func(e: Elan) -> bool: return e.etat == Etat.ASPIRE or e.seul)


## Mètres d'avance de cet oursin sur ce joueur, le long des courants ; négatif s'il est
## derrière lui, INF s'ils ne sont pas sur la même route.
func ecart(rang: int, conduite: Node3D) -> float:
	var o := liste[rang]
	var ici: int = conduite.branche
	if ici < 0 or o.branche < 0:
		return INF
	if ici == o.branche:
		return o.distance - conduite.distance
	if o.branche in reseau.suivantes(ici):
		return reseau.longueur(ici) - conduite.distance + o.distance
	if ici in reseau.suivantes(o.branche):
		return -(reseau.longueur(o.branche) - o.distance + conduite.distance)
	return INF


## Secondes pour qu'une attaque porte, une fois lancée.
static func preparation(attaque: Dictionary, conduite: Node3D) -> float:
	var combat: Node = conduite.joueur.get_node("CombatJoueur")
	return float(attaque.get("incantation_s", 0.0)) * (1.0 - combat.incantation_en_moins) \
		+ float(attaque.get("delai_impact", 0.0)) + VOL_M / float(attaque.get("vitesse_projectile", INF))


## Secondes avant qu'on le dépasse, après un coup de cette attaque : sa recharge qui
## reste, le temps qu'elle porte, et une marge.
func delai(attaque: Dictionary, conduite: Node3D) -> float:
	var combat: Node = conduite.joueur.get_node("CombatJoueur")
	return combat.recharge_restante(attaque.get("remplace", attaque.get("id", ""))) \
		+ preparation(attaque, conduite) + float(reglages["elan"]["marge_s"])


## Le coup : [param attaque] est sa fiche. Il n'enlève jamais d'élan.
func frapper(rang: int, conduite: Node3D, attaque: Dictionary) -> void:
	var o := liste[rang]
	var e := elans[rang]
	if not a_frapper(rang) or o.heurt > 0.0:
		return
	var reglage: Dictionary = reglages["elan"]
	var avance := ecart(rang, conduite)
	if avance == INF:
		avance = conduite.joueur.global_position.distance_to(reseau.to_global(o.noeud.position))
	var double := maxf(-avance, 0.0)
	avance = maxf(avance, 0.0)
	var duree := delai(attaque, conduite)
	if e.etat == Etat.LANCE and e.conduite == conduite:
		duree = maxf(duree, e.duree - e.ecoule)
	# Frappé de loin, il ne s'arrête pas pour l'attendre : le rejoindre prend plus de temps.
	e.duree = maxf(duree, avance / float(reglage["rejoint_au_plus_m_s"]))
	e.depuis = avance
	e.fin = float(reglage["fin_m_s"])
	e.ecoule = 0.0
	# Il bondit autant qu'il peut, mais il sera à portée quand l'attaque reviendra.
	var pret := duree - float(reglage["marge_s"]) - preparation(attaque, conduite)
	var portee := (float(attaque.get("portee", 2.4)) + float(reglages["touche_m"])) * 0.9
	e.bond = float(reglage["bond_m_s"])
	while e.bond > float(reglage["bond_min_m_s"]) and e.avance(pret) > portee:
		e.bond -= 1.0
	# Frappé alors qu'on le doublait déjà : il a le temps de repasser devant.
	e.reprise = REPRISE_S + double / (float(reglage["bond_m_s"]) if attaque.has("incantation_s") else e.bond)
	e.etat = Etat.LANCE
	e.conduite = conduite
	# Le choc le lance d'un coup : même frappé au dernier moment, il repasse devant.
	o.vitesse = maxf(o.vitesse, vitesse_courant * reseau.facteur(o.branche) + e.bond)
	o.heurt = 0.25
	o.elan_restant = e.duree
	_eclabousser(o.noeud.position, 40)
	pousse.emit(rang)
	if _ira_seul(o, e):
		e.seul = true
		e.cible.touchable = false
		engage.emit(rang, conduite)


## Un coup automatique sur l'oursin qui file : un peu plus de temps avant d'être rejoint.
## [param intervalle] : secondes jusqu'au coup automatique suivant. Faux s'il n'y peut rien.
func soutenir(rang: int, conduite: Node3D, intervalle: float) -> bool:
	var o := liste[rang]
	var e := elans[rang]
	var avance := ecart(rang, conduite)
	# Déjà rejoint, il est trop tard : il faut un vrai coup.
	if e.etat != Etat.LANCE or e.seul or e.conduite != conduite or avance == INF or e.ecoule >= e.duree:
		return false
	var reglage: Dictionary = reglages["elan"]
	e.bond = maxf(e.pente(e.ecoule), float(reglage["bond_min_m_s"]))
	e.duree += intervalle * float(reglage["auto_prolonge"]) - e.ecoule
	e.depuis = maxf(avance, 0.0)
	e.fin = float(reglage["fin_m_s"])
	e.ecoule = 0.0
	e.reprise = REPRISE_S + maxf(-avance, 0.0) / e.bond
	o.elan_restant = e.duree
	_eclabousser(o.noeud.position, 12)
	return true


# Il atteindra le prochain carrefour avant d'être rejoint, et de là, la gueule.
func _ira_seul(o: Oursin, e: Elan) -> bool:
	var reste: float = reseau.longueur(o.branche) - o.distance
	if reste + e.depuis > vitesse_courant * e.duree:
		return false
	return reseau.au_fond(reseau.la_plus_forte(reseau.branches[o.branche].vers))


func avancer(delta: float) -> void:
	for rang in liste.size():
		var o := liste[rang]
		var e := elans[rang]
		o.heurt = maxf(o.heurt - delta, 0.0)
		e.vise = maxf(e.vise - delta, 0.0)
		match e.etat:
			Etat.PARTI:
				o.retour -= delta
				if o.retour < 0.0:
					_remettre(rang)
				continue
			Etat.ATTEND:
				o.noeud.rotate_y(0.5 * delta)
			Etat.LANCE:
				_filer(o, e, delta)
			Etat.ASPIRE:
				var reglage: Dictionary = reglages["aspire"]
				o.vitesse = move_toward(o.vitesse, float(reglage["maximum"]), float(reglage["acceleration"]) * delta)
		o.distance += o.vitesse * delta
		while e.etat != Etat.PARTI and o.distance >= reseau.longueur(o.branche):
			_passer(rang)
		if e.etat == Etat.PARTI:
			continue
		_placer(rang, delta)
		if e.etat == Etat.LANCE and _est_depasse(rang):
			_eclabousser(o.noeud.position, 24)
			depasse.emit(rang, e.conduite)
			partir(rang, float(reglages["retour_s"]))


# Le même courant les porte : l'oursin va comme le joueur, plus ce que dit son élan.
func _filer(o: Oursin, e: Elan, delta: float) -> void:
	var reglage: Dictionary = reglages["elan"]
	var courant: float = vitesse_courant * reseau.facteur(o.branche)
	var porte := courant
	var vrai := INF
	var libre := true
	if not e.seul and is_instance_valid(e.conduite) and is_instance_valid(e.conduite.joueur):
		var c := e.conduite
		vrai = ecart(liste.find(o), c)
		if vrai < INF:
			porte = clampf(c.elan.dot(reseau.tangente(c.branche, c.distance)), courant * 0.6, courant * 2.0)
		libre = peut_attaquer(c)
	if libre:
		e.ecoule += delta
	var voulue := porte
	if libre and not (e.seul and e.ecoule > e.duree):
		voulue += e.pente(e.ecoule)
	if vrai < INF:
		voulue += clampf((e.avance(e.ecoule) - vrai) * float(reglage["rappel"]), -8.0, 8.0)
	o.vitesse = move_toward(o.vitesse, maxf(voulue, courant * 0.35), float(reglage["acceleration"]) * delta)


## Faux pendant un dash, sous le bouclier ou étourdi : ce temps-là ne compte pas.
static func peut_attaquer(conduite: Node3D) -> bool:
	return not conduite.fonce() and not conduite.joueur.get_node("CombatJoueur").bouclier_leve() \
		and not Etourdissement.est_etourdi(conduite.joueur)


func _est_depasse(rang: int) -> bool:
	var e := elans[rang]
	if e.seul:
		return false
	var vrai := ecart(rang, e.conduite) if is_instance_valid(e.conduite) else INF
	if vrai < INF:
		return e.ecoule > e.reprise and vrai < -float(reglages["elan"]["depasse_m"])
	# Il est parti ailleurs : l'oursin l'attend un moment.
	return e.ecoule > e.duree + float(reglages["elan"]["patience_s"])


func _passer(rang: int) -> void:
	var o := liste[rang]
	var e := elans[rang]
	var ici = reseau.branches[o.branche]
	if ici.sorte == "but":
		partir(rang, float(reglages["retour_s"]))
		au_but.emit(rang)
		return
	o.distance -= reseau.longueur(o.branche)
	o.branche = reseau.la_plus_forte(ici.vers)
	if reseau.au_fond(o.branche) and e.etat != Etat.ASPIRE:
		if not e.seul:
			engage.emit(rang, e.conduite)
		e.etat = Etat.ASPIRE
		e.cible.touchable = false


func _placer(rang: int, delta: float) -> void:
	var o := liste[rang]
	o.noeud.position = reseau.point(o.branche, o.distance)
	o.noeud.rotate_x(o.vitesse * delta * 0.4)
	elans[rang].cible.position = o.noeud.position + SOUS_LE_CENTRE


## Il n'est plus là ; de retour à sa place dans [param delai_s] secondes.
func partir(rang: int, delai_s: float) -> void:
	var o := liste[rang]
	var e := elans[rang]
	o.branche = -1
	o.vitesse = 0.0
	o.retour = delai_s
	o.elan_restant = 0.0
	o.noeud.visible = false
	e.etat = Etat.PARTI
	e.seul = false
	e.vise = 0.0
	e.conduite = null
	e.cible.touchable = false
	e.cible.position = Vector3.DOWN * 500.0  # hors de vue : Tab ne le prend plus


func retirer(rang: int) -> void:
	partir(rang, INF)


## [param vises] : les cibles des sorts en préparation. Commencé sur un oursin qu'on
## voyait, un sort l'atteint même dans le noir.
func montrer_pres_de(points: Array, distance: float, vises: Array = []) -> void:
	for rang in liste.size():
		var e := elans[rang]
		var o := liste[rang]
		o.noeud.visible = e.etat != Etat.PARTI and points.any(
			func(p: Vector3) -> bool: return p.distance_to(o.noeud.position) <= distance)
		if e.cible in vises:
			e.vise = VISE_S
		e.cible.touchable = (o.noeud.visible or e.vise > 0.0) and a_frapper(rang)


# À sa place, il grandit en un instant : on le voit revenir.
func _remettre(rang: int) -> void:
	var o := liste[rang]
	var e := elans[rang]
	o.branche = int(places[rang][0])
	o.distance = float(places[rang][1])
	o.elan_restant = 0.0
	o.retour = -1.0
	o.vitesse = 0.0
	e.etat = Etat.ATTEND
	e.seul = false
	e.conduite = null
	e.cible.touchable = true
	o.noeud.visible = true
	o.noeud.scale = Vector3.ONE * 0.1
	o.noeud.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS) \
		.tween_property(o.noeud, "scale", Vector3.ONE, GRANDIT_S)
	_placer(rang, 0.0)
	o.noeud.reset_physics_interpolation()
	e.cible.reset_physics_interpolation()


# Avec le vieux poulpe : la coque d'un vrai oursin et ses épines, dont le bout luit.
func _modele() -> Node3D:
	var apparence: Dictionary = Kraken.vieux_poulpe()
	if apparence.is_empty():
		return super()
	var racine := Node3D.new()
	var oursin: Node3D = (load(apparence["oursin"]) as PackedScene).instantiate()
	oursin.scale = Vector3.ONE * float(apparence["oursin_echelle"])
	racine.add_child(oursin)
	for maille: MeshInstance3D in oursin.find_children("Epines*", "MeshInstance3D", true, false):
		if _epine == null:
			_epine = maille.get_active_material(0).duplicate()
			_epine.disable_fog = true  # dans l'encre, on voit ses pointes de près
		maille.material_override = _epine
	return racine


# Le coup se voit : une gerbe de bulles.
func _eclabousser(ici: Vector3, bulles: int) -> void:
	var bulle := QuadMesh.new()
	bulle.size = Vector2.ONE * 0.44
	var air := ShaderMaterial.new()
	air.shader = BULLE_DU_COUP
	bulle.material = air
	var gerbe := CPUParticles3D.new()
	gerbe.mesh = bulle
	gerbe.scale_amount_min = 0.35
	gerbe.scale_amount_max = 1.3
	gerbe.amount = bulles
	gerbe.one_shot = true
	gerbe.explosiveness = 1.0
	gerbe.lifetime = 0.6
	gerbe.spread = 180.0
	gerbe.initial_velocity_min = 8.0
	gerbe.initial_velocity_max = 20.0
	gerbe.damping_min = 20.0
	gerbe.damping_max = 30.0
	gerbe.gravity = Vector3.ZERO
	gerbe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gerbe.position = ici
	add_child(gerbe)
	gerbe.finished.connect(gerbe.queue_free)
	gerbe.emitting = true
