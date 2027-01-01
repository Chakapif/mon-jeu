extends RefCounted
## =============================================================================
## coup_dore.gd — Un coup doré (à parer) qui touche sans être paré étourdit le héros
## =============================================================================
## La seule règle, pour tous les ennemis et tous les boss : la couleur dorée et
## l'étourdissement viennent du même réglage, « gestes » → « parer » dans
## data/effets_zone.json (« lisere » et « etourdi_s »). Un nouveau coup doré ne peut
## pas l'oublier :
##   - une zone au sol (effet_zone.gd) au geste « parer » l'applique toute seule quand
##     elle frappe, à qui est dedans ;
##   - un coup doré qui n'a pas de zone (morsure, boule, griffe sur le corps) appelle
##     toucher() là où il blesse, avec « paré » ou non.
## L'étourdissement est celui du jeu (etourdissement.gd) : ni déplacement, ni attaque, ni
## parade, et l'incantation est coupée. Déjà étourdi, un coup ne le rallonge ni ne le
## relance : jamais de blocage sans fin. Rien sous une protection totale (combat.protege()),
## ni pendant la Dispersion du Tisseombre.
## L'immortel ne meurt pas, mais il est étourdi comme les autres.
## Système « coups_dores_etourdissent », réservé à la carte d'essai (systemes_reserves.json).
## Au journal (catégorie « coup doré ») : quel coup, quel ennemi, paré ou non, la durée,
## puis les dégâts reçus pendant.
##   CoupDore.toucher(joueur, "morsure", self, combat.bouclier_leve())

const Etourdissement := preload("res://scripts/etourdissement.gd")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const COMBAT_FINAL := &"punitions_boss_final"  # le même signe que sorts_talents.gd : là seulement
const SYSTEME := "coups_dores_etourdissent"  # systemes.json, réservé à « essai »
const DIT := &"parade_expliquee"  # sur le héros : quand l'écran l'a dit
const RAPPEL_MS := 60000
const SON := "choc"   # un bruit sourd de pierre, choix provisoire (data/sons.json)


## Allumé sur la carte d'essai seulement (son grand siège et son combat final compris) :
## ailleurs, la carte de jeu comprise, rien ne change, pas même le journal.
static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


## Secondes d'étourdissement d'un coup doré non paré.
static func duree() -> float:
	return float(EffetZone._lire("gestes")["parer"].get("etourdi_s", 0.0))


## La couleur des coups dorés : la même source que leur étourdissement.
static func couleur(laquelle := "lisere") -> Color:
	return EffetZone.couleur_du_geste("parer", laquelle)


## Le coup doré [param attaque] de [param qui] vient d'atteindre [param joueur] ;
## [param pare] : arrêté par sa garde. Vrai s'il vient d'être étourdi.
static func toucher(joueur: Node, attaque: String, qui: Variant, pare: bool) -> bool:
	if not actif() or not is_instance_valid(joueur) or not joueur.is_inside_tree():
		return false
	var debug := joueur.get_node_or_null("/root/Debug")
	var combat := joueur.get_node_or_null("CombatJoueur")
	var de := _nom(debug, qui)
	var ou: String = str((joueur as Node3D).global_position.snappedf(0.1)) if joueur is Node3D else "?"
	var raison := ""
	if pare or (combat != null and combat.bouclier_leve()):
		raison = "paré"
	elif combat != null and not combat.est_vivant():
		raison = "mort"
	elif combat != null and combat.protege():
		raison = "protégé (immunité totale)"
	elif combat != null and combat.get("facon") != null and combat.facon.has_method("disperse") and combat.facon.disperse():
		raison = "en Dispersion (tisseombre.gd)"
	elif Etourdissement.est_etourdi(joueur):
		raison = "déjà étourdi : ni rallongé ni relancé"
	if raison != "":
		_noter(debug, "« %s » de %s, à %s : %s" % [attaque, de, ou, raison])
		return false
	var secondes := duree()
	var vie_avant := _vie(joueur)
	Etourdissement.appliquer(joueur, secondes)
	if not Etourdissement.est_etourdi(joueur):
		_noter(debug, "« %s » de %s, à %s : non paré, mais l'étourdissement n'a pas pris" % [attaque, de, ou])
		return false
	_noter(debug, "« %s » de %s, à %s : non paré, étourdi %.1f s" % [attaque, de, ou, secondes])
	_dire_la_parade(joueur, debug)
	var sons := joueur.get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(SON, (joueur as Node3D).global_position if joueur is Node3D else null)
	joueur.get_tree().create_timer(secondes, false).timeout.connect(func() -> void:
		if is_instance_valid(joueur):
			_noter(debug, "fin de l'étourdissement par « %s » de %s : %d de vie perdue pendant" % [
				attaque, de, maxi(vie_avant - _vie(joueur), 0)]))
	return true


# Il ne sait pas encore parer (arbre de talents) : l'écran dit pourquoi il est étourdi et où
# la parade s'apprend, une fois par RAPPEL_MS au plus ; jamais pendant le combat final, seul le journal l'écrit.
static func _dire_la_parade(joueur: Node, debug: Node) -> void:
	var donnees := joueur.get_node_or_null("/root/Joueur")
	var ciblage := joueur.get_node_or_null("Ciblage")
	if donnees == null or ciblage == null or not Catalogue.systeme_actif("arbre_talents") or donnees.talents.sait_parer():
		return
	var ici := Time.get_ticks_msec()
	if joueur.has_meta(DIT) and ici - int(joueur.get_meta(DIT)) < RAPPEL_MS:
		return
	joueur.set_meta(DIT, ici)
	if joueur.get_tree().get_node_count_in_group(COMBAT_FINAL) > 0:
		_noter(debug, "parade pas apprise : rien de dit à l'écran pendant le combat final")
		return
	ciblage.message("Étourdi : un coup doré se pare. La parade s'apprend dans tes talents", 4.0)
	_noter(debug, "dit à l'écran : la parade s'apprend dans les talents")


## Une zone au geste « parer » qui frappe (effet_zone.gd) : chaque héros dedans, debout
## sur elle ou presque, est touché par elle.
static func zone_frappe(zone: Node3D, attaque: String) -> void:
	if not actif():
		return
	for joueur: Node in zone.get_tree().get_nodes_in_group("joueur"):
		if not joueur is Node3D or not joueur.has_node("CombatJoueur"):
			continue
		var ici: Vector3 = zone.to_local((joueur as Node3D).global_position)
		if absf(ici.y) < 2.5 and zone.jusqu_au_bord(ici) > 0.0:
			toucher(joueur, attaque, zone.get("boss"), false)


static func _vie(joueur: Node) -> int:
	var donnees := joueur.get_node_or_null("/root/Joueur")
	return donnees.personnage.obtenir_pv() if donnees != null else 0


static func _nom(debug: Node, qui: Variant) -> String:
	if qui is Node and is_instance_valid(qui):
		return debug.id_de(qui) if debug != null and debug.has_method("id_de") else str(qui.name)
	return str(qui) if qui != null and str(qui) != "" else "?"


static func _noter(debug: Node, texte: String) -> void:
	if debug != null:
		debug.noter("coup doré", texte)
