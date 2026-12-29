extends RefCounted
## =============================================================================
## effet_objet.gd — Ce que fait un objet lancé quand il arrive (sans image ni son)
## =============================================================================
## Le champ « lancer » de l'objet (objets.json) dit quoi, sur quel rayon et combien
## de temps. Les contrôles sont ceux de controles_ennemi.gd : c'est lui qui refuse
## pour un boss et baisse l'effet s'il se répète. Seuls les ennemis sont touchés.

const Explosion := preload("res://scripts/explosion.gd")
const MiseATerre := preload("res://scripts/mise_a_terre.gd")
const ControlesEnnemi := preload("res://scripts/controles_ennemi.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const SigneAlerte := preload("res://scripts/signe_alerte.gd")
const CAMP := "ennemis"
const AU_CENTRE := 0.5   # plus près que cela, l'aimant n'a plus rien à tirer
const PAR_IMAGE := 4      # projetés par image : le souffle va du centre au bord, et le jeu ne se fige pas
const POURSUITE := 8.0   # secondes : secoué au repos, il vient voir qui a lancé


## Dégâts d'un objet lancé par [param personnage], calculés comme ceux des sorts.
static func degats(personnage: Personnage, lancer: Dictionary) -> int:
	if not lancer.has("degats"):
		return 0
	return personnage.degats_de(int(lancer["degats"]), personnage.bonus_de_degats())


## Applique l'effet autour de [param point]. [param depuis] : d'où il a été lancé.
## Renvoie les touchés, chacun sous la forme [nœud, dégâts, distance].
static func appliquer(monde: Node3D, lancer: Dictionary, coup: int, point: Vector3, depuis: Vector3) -> Array:
	var touches: Array = []
	if lancer["effet"] == "degats":
		# Les nouveaux effets montrent déjà leur explosion (effets_objets.gd).
		var ancien := monde.get_tree().get_first_node_in_group("effets_lances") == null
		var blesses := Explosion.declencher(monde, point, lancer["rayon"], coup, CAMP, null, lancer.get("effet_visuel", "")) \
			if ancien else Explosion.blesser_autour(monde, point, lancer["rayon"], coup, CAMP)
		for blesse in blesses:
			touches.append([blesse[0], blesse[2], blesse[1]])
		return touches
	if lancer["effet"] == "repousser" and MiseATerre.actif():
		return _projeter_autour(monde, lancer, point, depuis)
	for ennemi in dans_la_zone(monde, point, lancer["rayon"]):
		if _controler(ennemi, lancer, point, depuis):
			touches.append([ennemi, 0, Explosion.distance_au_corps(point, ennemi)])
	return touches


## Les ennemis vivants à moins de [param rayon], qu'aucun mur n'abrite.
static func dans_la_zone(monde: Node3D, point: Vector3, rayon: float) -> Array[Node3D]:
	var trouves: Array[Node3D] = []
	for ennemi: Node3D in monde.get_tree().get_nodes_in_group(CAMP):
		if not ennemi.est_vivant() or Coulisses.y_est(ennemi) \
				or Explosion.distance_au_corps(point, ennemi) > rayon:
			continue
		var pieds := ennemi.global_position
		if Explosion.voit(monde, point, pieds + Explosion.HAUTEUR_CORPS, ennemi) \
				or Explosion.voit(monde, point, pieds + Explosion.HAUTEUR_TETE, ennemi):
			trouves.append(ennemi)
	return trouves


# Vrai si l'effet a pris.
static func _controler(ennemi: Node3D, lancer: Dictionary, point: Vector3, depuis: Vector3) -> bool:
	var controles := ControlesEnnemi.de(ennemi)
	if controles == null:
		return false
	var pris := false
	var du_centre := _a_plat(ennemi.global_position - point)
	match lancer["effet"]:
		"repousser":
			# En plein sur lui : il part dans le sens du lancer.
			var sens := du_centre if du_centre.length() > 0.1 else _a_plat(point - depuis)
			pris = controles.repousser(sens.normalized(), lancer["metres"])
		"attirer":
			var loin := du_centre.length()
			var tire: bool = loin > AU_CENTRE and controles.repousser(
				-du_centre.normalized(), minf(lancer["metres"], loin), false)
			# Planté pour un gros coup, il refuse un petit recul : tout près, retenu quand même.
			if tire or loin <= Catalogue.reglages_controles()["repousser"]["petit_recul_m"]:
				pris = controles.immobiliser(lancer["immobiliser_s"]) or tire
		"givre":
			pris = controles.ralentir(lancer["part_vitesse"], lancer["ralentir_s"])
			if pris:
				# Lié à l'ennemi : la suite disparaît avec lui.
				ennemi.create_tween().tween_callback(
					controles.immobiliser.bind(lancer["immobiliser_s"], true)).set_delay(lancer["ralentir_s"])
		"fumee":
			if controles.resiste():
				controles.montrer_resiste()
				return false
			ennemi.perdre_de_vue(lancer["duree_s"])
			SigneAlerte.poser(ennemi, "?", Color(0.85, 0.9, 1.0))
			return true
	# Secoué au repos, il ne reste pas planté loin de son poste.
	if pris and ennemi.has_method("rejoindre"):
		ennemi.rejoindre(POURSUITE)
	return pris


# Système « mise_a_terre » : chacun prend un peu de mal, puis part en l'air, d'autant plus
# haut et plus loin qu'il était près du centre.
static func _projeter_autour(monde: Node3D, lancer: Dictionary, point: Vector3, depuis: Vector3) -> Array:
	var touches: Array = []
	var heros: Personnage = monde.get_node("/root/Joueur").personnage
	var coup := MiseATerre.degats(heros, Catalogue.reglages_controles()["a_terre"]["degats"])
	for ennemi in dans_la_zone(monde, point, lancer["rayon"]):
		var ecart := Explosion.distance_au_corps(point, ennemi)
		touches.append([ennemi, Explosion.blesser(ennemi, coup, true, "", true), ecart])
	touches.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
	for rang in touches.size():
		var ennemi: Node3D = touches[rang][0]
		var sens := _a_plat(ennemi.global_position - point)
		if sens.length() <= 0.1:  # en plein sur lui : il part dans le sens du lancer
			sens = _a_plat(point - depuis)
		var force := 1.0 - clampf(touches[rang][2] / float(lancer["rayon"]), 0.0, 1.0)
		var images := rang / PAR_IMAGE
		if images == 0:
			_projeter(ennemi, sens, lancer["metres"], force)
		else:  # lié à l'ennemi : la suite disparaît avec lui
			ennemi.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_callback(
				_projeter.bind(ennemi, sens, lancer["metres"], force)).set_delay(images / 60.0)
	return touches


static func _projeter(ennemi: Node3D, sens: Vector3, metres: float, force: float) -> void:
	var controles := ControlesEnnemi.de(ennemi)
	if controles != null:
		controles.projeter(sens, metres, force)
		if ennemi.has_method("rejoindre"):
			ennemi.rejoindre(POURSUITE)


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
