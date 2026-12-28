extends RefCounted
## =========================================================================
## vie_selon_niveau.gd — Des monstres qui durent le même temps à tout niveau
## =========================================================================
## La vie d'un monstre = ce qu'un joueur moyen lui retire en tant de secondes,
## avec son niveau, son arme et la barre de référence du fichier de réglages
## ("barre_de_reference"). Pas celle du joueur : la vider affaiblirait les boss.
##
##   const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
##   if Catalogue.systeme_actif("vie_selon_niveau"):
##       var pv := VieSelonNiveau.vie_pour(joueur, 10.0)
##
## « Moyen » : la part « part_reelle » de ce que donnerait la barre enchaînée
## sans faute, mesurée dans les journaux (bdd/data/vie_selon_niveau.json). Les
## explosions et la mana ne comptent pas.
##
## L'auto-attaque du joueur (réglages "auto_attaque_degats" et
## "auto_attaque_intervalle_s", quand son système est allumé) part toute seule : on ne lui applique pas « part_reelle » mais la part
## du temps où le joueur est au contact ("part_contact", elle aussi mesurée).
## Elle s'arrête pendant les incantations.

const CHEMIN := "res://scripts/bdd/data/vie_selon_niveau.json"
const SYSTEME_AUTO := "auto_attaque_joueur"


static func reglage(nom: String) -> float:
	return float(_reglages()[nom])


static func _reglages() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))


## Points de vie qu'un joueur moyen retire en [param duree] secondes.
## [param joueur] : le corps du joueur (il porte CombatJoueur).
static func vie_pour(joueur: Node, duree: float) -> int:
	var degats := possible(joueur, duree, reglage("part_contact"))
	return maxi(roundi(reglage("part_reelle") * degats.x
			+ reglage("part_contact") * degats.y), 1)


## La vie du dragon vert : [param vols] vols à "dragon_part_du_vol" de la barre.
## En vol il vient au contact : l'auto-attaque compte "part_contact_en_vol".
static func vie_dragon(joueur: Node, vols := 3) -> int:
	var contact := reglage("part_contact_en_vol")
	var degats := possible(joueur, reglage("dragon_vol_s"), contact)
	return maxi(roundi(vols * (reglage("dragon_part_du_vol") * degats.x + contact * degats.y)), 1)


## Ce qu'un joueur sans faute fait en [param duree] secondes : x par sa barre,
## y par l'auto-attaque s'il restait tout le temps au contact. [param contact] :
## la part du temps au contact, qui dit ce que coûte une incantation.
static func possible(joueur: Node, duree: float, contact: float) -> Vector2:
	var combat := joueur.get_node("CombatJoueur")
	var personnage = joueur.get_node("/root/Joueur").personnage
	# Avec les styles, l'arme ne compte pas : bien s'équiper doit raccourcir le
	# combat, et les trois styles affrontent le même dragon.
	if Styles.actif():
		return Vector2(personnage.degats_au_niveau(roundi(
			float(Styles.reglages()["degats_par_seconde"]) * duree)), 0.0)
	var fiches: Array = []
	for id: String in _reglages()["barre_de_reference"]:
		var fiche: Dictionary = Catalogue.obtenir_capacite(id)
		if not fiche.has("degats"):
			continue
		var copie := fiche.duplicate()
		copie["degats"] = _degats(personnage, combat, int(fiche["degats"]))
		fiches.append(copie)
	var degats := 0
	var intervalle := 0.0
	if Catalogue.systeme_actif(SYSTEME_AUTO):
		intervalle = Catalogue.reglage("auto_attaque_intervalle_s")
		degats = _degats(personnage, combat, int(Catalogue.reglage("auto_attaque_degats")))
	var compte := {}
	var barre := enchainer(fiches, duree, compte,
			contact * degats / intervalle if degats > 0 else 0.0)
	return Vector2(barre, auto_attaques(degats, intervalle,
			duree - compte.get("incantation_s", 0.0)))


static func _degats(personnage: Personnage, combat: Node, base: int) -> int:
	return personnage.degats_de(base, combat.bonus_degats)


## Dégâts de l'auto-attaque pendant [param duree] secondes au contact.
static func auto_attaques(degats: int, intervalle: float, duree: float) -> float:
	if intervalle <= 0.0:
		return 0.0
	return degats * floorf(duree / intervalle + 0.001)


## Dégâts de [param fiches] enchaînées pendant [param duree] secondes : à chaque
## fois la capacité prête qui rend le plus par seconde de geste. [param compte]
## reçoit le temps passé à incanter ("incantation_s") ; [param perte_par_s] est
## ce que chaque seconde d'incantation coûte en auto-attaques. La recharge part
## quand le sort part.
static func enchainer(fiches: Array, duree: float, compte := {}, perte_par_s := 0.0) -> float:
	var pret := {}
	var temps := 0.0
	var total := 0.0
	while temps < duree - 0.001:
		var choix := {}
		var meilleur := 0.0
		for fiche in fiches:
			var geste := maxf(float(fiche.get("duree_action", 0.0))
					+ float(fiche.get("incantation_s", 0.0)), 0.1)
			var gain: float = (fiche["degats"]
					- perte_par_s * float(fiche.get("incantation_s", 0.0))) / geste
			if pret.get(fiche["id"], 0.0) <= temps + 0.001 and gain > meilleur:
				meilleur = gain
				choix = fiche
		if choix.is_empty():
			temps += 0.05
			continue
		total += choix["degats"]
		compte["incantation_s"] = compte.get("incantation_s", 0.0) \
				+ float(choix.get("incantation_s", 0.0))
		pret[choix["id"]] = temps + float(choix.get("incantation_s", 0.0)) \
				+ float(choix.get("delai_recharge", 0.0))
		temps += maxf(float(choix.get("duree_action", 0.0))
				+ float(choix.get("incantation_s", 0.0)), 0.1)
	return total
