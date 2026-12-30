extends Node3D
## =============================================================================
## magie.gd — Ce que partagent les trois magies du Sorcier
## =============================================================================
## Une magie a des attaques rouges (à esquiver), des jaunes (à parer) et parfois un
## grand sort. Le Sorcier (sorcier_neant.gd) décide quand ; la magie sait comment.
## Ajouter l'attaque « nom » :
##   1. sa fiche dans sorcier.json, avec sa « couleur » et ses nombres ;
##   2. dans la magie, _annoncer_nom(), _frapper_nom(), et si elle bouge pendant
##      l'annonce _suivre_nom(part, delta), avec part de 0 à 1.
## En plusieurs coups : « temps » dans sa fiche ; _frapper_nom() est appelée à chacun, et
## sorcier.coup dit lequel.
## Une attaque de zone (« efface ») détruit le sol où elle tombe : _zones_nom(ici) rend ses
## zones, pour un joueur qui est là ; annoncer_la_zone() les fixe et les montre, frapper_la_zone() les fait tomber.
## Ce qu'on voit vient de scenes/effets_zone/ (mode d'emploi : effet_zone.gd). L'effet ne
## décide de rien : la zone, l'instant et les dégâts restent ici.

const CoupDore := preload("res://scripts/coup_dore.gd")
const Dalle := preload("res://scripts/gestes/dalle.gd")
const Terrain := preload("res://scripts/boss_final/sorcier/terrain.gd")
const DalleEnMorceaux := preload("res://scripts/gestes/dalle_en_morceaux.gd")
const Annonces := preload("res://scripts/boss_final/sorcier/annonces.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const EFFETS := "res://scenes/effets_zone/%s.tscn"
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const AU_SOL := 0.08

## Le Sorcier (sorcier_neant.gd).
var sorcier: Node3D
var reglages: Dictionary

## L'allure de ses zones : une scène de scenes/effets_zone/. La seconde, pour les îlots pris
## dans la même zone : l'attaque, elle, n'a qu'une boule noire ou qu'un rayon.
var allure := "annonce"
var allure_des_ilots := "annonce"

var _visee: CharacterBody3D  # celui que l'attaque vise
var _dessins: Array = []
var _au_sol: Array = []      # l'effet de chaque sol que la zone annoncée va emporter : [l'effet, ce qui porte ce sol]
var _allumees: Array = []    # les dalles en morceaux qui annoncent ce qui va tomber
var _plan: Terrain.Effondrement  # le sol que l'attaque annoncée va emporter
var _vise := Vector3.ZERO        # où : sous le joueur, ou au plus près de lui


# --- Les attaques ----------------------------------------------------------------

## Celles de cette couleur, disponibles ou non.
func attaques(sorte: String) -> Array:
	return reglages.keys().filter(func(nom: String) -> bool:
		return reglages[nom] is Dictionary and reglages[nom].get("couleur", "") == sorte)


func annoncer(attaque: String) -> void:
	_visee = cible()
	call("_annoncer_" + attaque)


func suivre(attaque: String, part: float, delta: float) -> void:
	if _plan != null and _plan.dalle is DalleEnMorceaux:
		var lueur: Dictionary = sorcier.reglages["lueur_du_sol"]
		allumer(_plan.dalle, _plan.numeros, lerpf(float(lueur["debut"]), float(lueur["fin"]), part) * float(reglages[attaque].get("sol_souleve", 1.0)))
	for sol: Array in _au_sol:
		if is_instance_valid(sol[1]):
			sol[0].global_transform = sol[1].global_transform
		sol[0].suivre(part)
	if has_method("_suivre_" + attaque):
		call("_suivre_" + attaque, part, delta)


func frapper(attaque: String) -> void:
	call("_frapper_" + attaque)


# --- À écrire dans une magie qui en a besoin -----------------------------------------

## Faux : pas disponible maintenant, le Sorcier en prendra une autre.
func prete(attaque: String) -> bool:
	return not reglages[attaque].get("efface", false) or _peut_s_ecarter(cible())


## Le temps qu'il faut sans bascule pour lancer le grand sort.
func duree_du_grand() -> float:
	return 0.0


## Faux si ce n'est pas possible maintenant.
func lancer_le_grand() -> bool:
	return false


## Vrai si le Sorcier ne peut rien faire d'autre pendant ce grand sort.
func l_occupe() -> bool:
	return false


## Arrête l'attaque en cours et retire ce qu'elle a dessiné.
func interrompre() -> void:
	_plan = null
	effacer_les_dessins()


## Arrête tout, son grand sort aussi.
func couper() -> void:
	interrompre()


# --- Les zones, qui effacent le sol ------------------------------------------------------

# Pas de zone sous un joueur étourdi : il ne pourrait pas s'écarter.
func _peut_s_ecarter(joueur: Node3D) -> bool:
	return joueur != null and OutilsJoueur.vivant(joueur) and not Etourdissement.est_etourdi(joueur)


## Où cette attaque tomberait, pour un joueur en [param ici].
func zones(attaque: String, ici: Vector3) -> Array:
	return call("_zones_" + attaque, ici)


## Fixe et peint ce qui va tomber. Faux : impossible, rien n'est annoncé.
func annoncer_la_zone(attaque: String) -> bool:
	var joueur := cible()
	if not _peut_s_ecarter(joueur):
		_plan = null
		return false
	# Elle vise le joueur ; s'il est au-dessus d'un trou, le sol le plus proche de lui.
	_vise = sous(joueur)
	var sol: Vector3 = _vise if sorcier.terrain.porte(_vise) else sorcier.terrain.sol_le_plus_proche(_vise)
	if sol != Vector3.INF:
		_vise = Vector3(sol.x, _vise.y, sol.z)
	_plan = sorcier.terrain.prevoir(zones(attaque, _vise))
	_montrer_la_zone(float(reglages[attaque].get("hauteur", 0.0)))
	return true


# Le sol qui va partir se fend et se borde de braise : lui, et rien d'autre.
func _montrer_la_zone(hauteur: float) -> void:
	_au_sol.clear()
	for sol: Array in _plan.par_porteur():
		var effet := nouvel_effet(allure if _au_sol.is_empty() else allure_des_ilots, "esquiver")
		effet.sol_casse_seul = _plan.dalle is DalleEnMorceaux
		effet.hauteur = hauteur
		effet.milieu_du_coup = _vise
		effet.annoncer_morceaux(sol[0].global_transform, _plan.zones, sol[1].map(_vu_de_dessus), sorcier.global_position)
		_au_sol.append([effet, sol[0]])


func _vu_de_dessus(contour: PackedVector3Array) -> PackedVector2Array:
	var plat := PackedVector2Array()
	for point in contour:
		plat.append(Vector2(point.x, point.z))
	return plat


## Ces morceaux de cette dalle s'éclairent, eux seuls : ils vont tomber. effacer_les_dessins() éteint.
func allumer(dalle: DalleEnMorceaux, numeros: PackedInt32Array, force: float) -> void:
	dalle.allumer(numeros, force)
	if dalle not in _allumees:
		_allumees.append(dalle)


## Le coup tombe : il blesse, puis le sol part. Le touché est jeté à côté, il ne tombe pas
## en plus. Avec « chute » dans sa fiche, ou sans « erreur », c'est l'inverse : il tombe
## dans le trou, et c'est la seule punition.
func frapper_la_zone(fiche: Dictionary, cause := "sol_efface") -> void:
	var plan := _plan
	_plan = null
	if plan == null:
		effacer_les_dessins()
		return
	# Étourdi entre-temps par autre chose, il ne peut plus s'écarter : le sol reste.
	if vivants().any(func(joueur: Node3D) -> bool:
			return Etourdissement.est_etourdi(joueur) and plan.emporte(joueur.global_position)):
		sorcier.noter("le sol tient : le joueur est étourdi")
		effacer_les_dessins()
		return
	for sol: Array in _au_sol:
		laisser_finir(sol[0])
	effacer_les_dessins()
	var touches := vivants().filter(func(joueur: Node3D) -> bool:
		return plan.touche(joueur.global_position) \
			and joueur.global_position.y - sorcier.terrain.hauteur_du_sol(joueur.global_position) < float(fiche.get("hauteur", 100.0)))
	var tombe: bool = fiche.get("chute", not fiche.has("erreur"))
	for joueur in touches:
		if not tombe:
			punir(joueur, fiche["erreur"])
		elif fiche.has("erreur"):
			sorcier.conseiller(fiche["erreur"])
	sorcier.effondrer(plan, cause)
	if sorcier.get("entrainement"):  # le sol tient : on lui dit seulement qu'il serait tombé
		for joueur in touches:
			if tombe:
				sorcier.noter("entraînement : le joueur serait tombé")
				joueur.get_node("Ciblage").message("Pris dedans : tu serais tombé.")
			else:
				sorcier.terrain.jeter_a_l_abri(joueur)
		return
	# Pris dedans les pieds au sol, on tombe : sans cette poussée, en courant, on remontait sur
	# le bord du trou. Celui qui saute par-dessus à cet instant garde son élan.
	for joueur in touches:
		if not tombe:
			sorcier.terrain.jeter_a_l_abri(joueur)
		elif joueur.is_on_floor() or sorcier.terrain.porte(joueur.global_position):  # ou au pied d'une arche
			sorcier.terrain.pousser_dans_le_vide(joueur)


## Lancée maintenant sur ce joueur, cette zone lui laisserait-elle de quoi en sortir ?
func laisse_une_issue(joueur: Node3D, attaque: String) -> bool:
	var fiche: Dictionary = reglages[attaque]
	var issue: Dictionary = sorcier.reglages["rythme"]["issue"]
	var secondes: float = sorcier._temps_de(attaque)[0] - float(issue["reaction_s"])
	var vitesse: float = (joueur.vitesse - float(fiche.get("aspiration", 0.0))) * float(issue["part_de_la_course"])
	return sorcier.terrain.peut_en_sortir(sorcier.terrain.prevoir(zones(attaque, joueur.global_position)),
		joueur, secondes, vitesse, OutilsJoueur.elan_du_dash(joueur, secondes))


## Le sol que l'attaque annoncée va emporter, ou null.
func plan_annonce() -> Terrain.Effondrement:
	return _plan


## Un rond, en zone : autant de côtés que dessinés.
func zone_ronde(centre: Vector3, rayon: float, cotes := 12) -> Array[Plane]:
	var contour := PackedVector3Array()
	var ici: Vector3 = sorcier.terrain.bas.to_local(centre) * Vector3(1, 0, 1)
	for i in cotes:
		contour.append(ici + Vector3(rayon, 0.0, 0.0).rotated(Vector3.UP, TAU * i / cotes))
	return Dalle.contour_en_zone(contour)


## Une bande du monde, depuis [param depart] le long de [param sens], en zone.
func zone_droite(depart: Vector3, sens: Vector3, largeur: float, longueur: float) -> Array[Plane]:
	var bas: Dalle = sorcier.terrain.bas
	return Dalle.rectangle(bas.to_local(depart + sens * longueur / 2.0) * Vector3(1, 0, 1),
		bas.global_basis.inverse() * sens, largeur, longueur)


## Du Sorcier vers ce point, à plat. S'il est juste dessus : là où il regarde. Une bande sans
## direction toucherait toute la dalle.
func vers(point: Vector3) -> Vector3:
	var ecart: Vector3 = (point - sorcier.global_position) * Vector3(1, 0, 1)
	return ecart.normalized() if ecart.length() > 0.5 else ((sorcier.apparence as Node3D).global_basis.z * Vector3(1, 0, 1)).normalized()


## Un nombre d'une attaque, qui grandit d'un duel à l'autre : « largeur » + « largeur_par_metre »
## fois l'« ampleur » de ce duel. Pas de sa taille à lui, qui ne change rien à ce qui blesse.
func a_sa_taille(fiche: Dictionary, nom: String) -> float:
	return float(fiche[nom]) + float(fiche.get(nom + "_par_metre", 0.0)) * sorcier.ampleur()


# --- Outils --------------------------------------------------------------------

func cible() -> CharacterBody3D:
	return OutilsJoueur.plus_proche(sorcier.joueurs, sorcier.global_position)


func vivants() -> Array:
	return sorcier.joueurs.filter(OutilsJoueur.vivant)


## Vrai s'il arrête le coup. Avec une arme à deux mains, une petite part du prix de
## [param erreur] (comme punir()) passe quand même ; vide : ce coup-là ne prend pas de vie.
func pare(joueur: Node3D, erreur := []) -> bool:
	if not OutilsJoueur.combat(joueur).bloque_le_coup():
		CoupDore.toucher(joueur, "magie dorée", "Sorcier", false)
		return false
	if not erreur.is_empty():
		sorcier.punitions.payer_la_parade(joueur, erreur[0], erreur[1], sorcier)
	return true


## [param erreur] : [l'esprit concerné, le nom de l'erreur], tel que dans les réglages.
func punir(joueur: Node3D, erreur: Array) -> void:
	sorcier.punitions.appliquer(joueur, erreur[0], erreur[1], sorcier)


func sonner(cle: String, point: Vector3) -> void:
	sorcier.sonner(cle, point)


func couleur(nom: String) -> Color:
	return Color(sorcier.reglages["couleurs"][nom])


## Un effet de scenes/effets_zone/, à annoncer. [param geste] : « esquiver » ou « parer ».
func nouvel_effet(style: String, geste: String) -> EffetZone:
	var effet: EffetZone = load(EFFETS % style).instantiate()
	effet.boss = "sorcier"
	effet.geste = geste
	effet.teinte_du_sol = couleur("roche")
	montrer(effet)
	return effet


## La lumière à parer, sous celui qu'il vise. À chaque image : la reposer au_sol(), puis suivre().
func eclairer_la_visee(rayon: float, style := "annonce") -> EffetZone:
	var effet := nouvel_effet(style, "parer")
	var rond := EffetZone.rond(rayon)
	effet.annoncer(Transform3D(Basis.IDENTITY, au_sol(_visee)), rond[0], rond[1], sorcier.global_position)
	return effet


## Le coup est là : cet effet frappe, puis s'efface tout seul.
func laisser_finir(effet: Node3D) -> void:
	_dessins.erase(effet)
	effet.frapper()


## Retiré par effacer_les_dessins().
func montrer(dessin: Node3D) -> void:
	add_child(dessin)
	_dessins.append(dessin)


## Une forme sans ombre ni lumière, retirée par effacer_les_dessins().
func dessiner(forme: Mesh, teinte: Color) -> MeshInstance3D:
	var image := MeshInstance3D.new()
	image.mesh = forme
	image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	image.material_override = Annonces.matiere(teinte)
	image.top_level = true
	montrer(image)
	return image


func effacer_les_dessins() -> void:
	for image in _dessins:
		if is_instance_valid(image):
			image.queue_free()
	_dessins.clear()
	_au_sol.clear()
	for dalle: DalleEnMorceaux in _allumees:
		if is_instance_valid(dalle):
			dalle.allumer(PackedInt32Array(), 0.0)
	_allumees.clear()


## Le sol sous ce joueur, même s'il saute.
func au_sol(joueur: Node3D) -> Vector3:
	var ici := joueur.global_position
	return Vector3(ici.x, sorcier.terrain.hauteur_du_sol(ici), ici.z)


## Juste au-dessus : là où l'on dessine.
func sous(joueur: Node3D) -> Vector3:
	return au_sol(joueur) + Vector3.UP * AU_SOL
