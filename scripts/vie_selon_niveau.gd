extends RefCounted
## =========================================================================
## vie_selon_niveau.gd — Des monstres qui durent le même temps à tout niveau
## =========================================================================
## La vie d'un monstre = ce qu'un joueur moyen de ce niveau lui retire en tant de
## secondes, avec l'arme de référence du monstre (regle_degats.json) et la barre de
## référence du fichier de réglages ("barre_de_reference"). Ce que porte le joueur
## et ce qu'il pose dans sa barre n'y changent rien : mieux équipé, son combat est
## plus court ; moins bien, plus long. Sur une carte sans équipement de référence
## (rareté ""), c'est l'arme portée.
##
##   const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
##   if Catalogue.systeme_actif("vie_selon_niveau"):
##       var rarete := RegleDegats.rarete_de_reference(id, famille)
##       var pv := VieSelonNiveau.vie_pour(joueur, 10.0, rarete)
##
## « Moyen » : la part « part_reelle » de ce que donnerait la barre enchaînée
## sans faute, mesurée dans les journaux (bdd/data/vie_selon_niveau.json). Les
## explosions et la mana ne comptent pas.
##
## L'auto-attaque du joueur (réglages "auto_attaque_degats" et
## "auto_attaque_intervalle_s", quand son système est allumé) part toute seule : on
## ne lui applique pas « part_reelle » mais la part du temps où le joueur est au
## contact ("part_contact", elle aussi mesurée).
## Elle s'arrête pendant les incantations.

const CHEMIN := "res://scripts/bdd/data/vie_selon_niveau.json"
const RegleDegats := preload("res://scripts/regle_degats.gd")
const ForceDesSorts := preload("res://scripts/force_des_sorts.gd")
const SYSTEME_AUTO := "auto_attaque_joueur"
const Assaut := preload("res://scripts/assaut.gd")


static func reglage(nom: String) -> float:
	return float(_reglages()[nom])


static func _reglages() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))


## Points de vie qu'un joueur moyen retire en [param duree] secondes avec un
## équipement de cette [param rarete] ("" : le sien). [param joueur] : le corps du
## joueur (il porte CombatJoueur).
static func vie_pour(joueur: Node, duree: float, rarete: String) -> int:
	var degats := possible(joueur, duree, reglage("part_contact"), rarete)
	return maxi(roundi(reglage("part_reelle") * degats.x
			+ reglage("part_contact") * degats.y), 1)


## Le combat final des vagues de Luthien : un nombre au niveau 1 (assauts.json,
## « combat_final »), que seul le niveau du héros fait monter. Il remplace tout autre
## calcul : aucune hausse de vague ne s'y ajoute. 0 : ce système est éteint.
static func vie_du_final(joueur: Node, boss: String) -> int:
	if not Assaut.actif():
		return 0
	var source := joueur.get_tree().get_first_node_in_group("vagues")
	var ligne := Assaut.boss_de(int(source.get("numero")) if source != null else 0)
	var facteur := float(ligne.get("vie", 1.0)) if boss == "cethiel" else 1.0
	return joueur.get_node("/root/Joueur").personnage.degats_au_niveau(
			roundi(float(Assaut.reglages()["combat_final"][boss]) * facteur))


## Avec quelle part de sa vie Cethiel se relève, la [param fois]-ième fois.
static func part_relevee(fois: int) -> float:
	var parts: Array = Assaut.reglages()["combat_final"]["relevee"]
	return float(parts[clampi(fois, 1, parts.size()) - 1])


## La vie du dragon vert : [param vols] vols à "dragon_part_du_vol" de la barre.
## En vol il vient au contact : l'auto-attaque compte "part_contact_en_vol".
static func vie_dragon(joueur: Node, rarete: String, vols := 3) -> int:
	var contact := reglage("part_contact_en_vol")
	var degats := possible(joueur, reglage("dragon_vol_s"), contact, rarete)
	return maxi(roundi(vols * (reglage("dragon_part_du_vol") * degats.x + contact * degats.y)), 1)


## Ce qu'un joueur sans faute fait en [param duree] secondes avec un équipement de
## cette [param rarete] : x par la barre de référence, y par l'auto-attaque s'il
## restait tout le temps au contact. [param contact] : la part du temps au contact,
## qui dit ce que coûte une incantation. Sans rareté : son arme du moment.
static func possible(joueur: Node, duree: float, contact: float, rarete: String) -> Vector2:
	var personnage: Personnage = joueur.get_node("/root/Joueur").personnage
	# Avec les styles, l'arme ne compte pas : bien s'équiper doit raccourcir le
	# combat, et les trois styles affrontent le même dragon.
	if Styles.actif():
		return Vector2(personnage.degats_au_niveau(roundi(
			float(Styles.reglages()["degats_par_seconde"]) * duree)), 0.0)
	var arme: int = joueur.get_node("CombatJoueur").bonus_degats if rarete == "" else 0
	var un_coup := func(base: int, attaque: Dictionary) -> int:
		return personnage.degats_de(base, arme, personnage.caracteristique_de(attaque)) if rarete == "" \
			else RegleDegats.coup_de_reference(personnage, base, rarete, attaque)
	var fiches: Array = []
	for id: String in _reglages()["barre_de_reference"]:
		var fiche := fiche_de_reference(id)
		if not fiche.has("degats"):
			continue
		var copie := fiche.duplicate()
		copie["degats"] = un_coup.call(int(fiche["degats"]), fiche)
		fiches.append(copie)
	var degats := 0
	var intervalle := 0.0
	if Catalogue.systeme_actif(SYSTEME_AUTO):
		intervalle = Catalogue.reglage("auto_attaque_intervalle_s")
		degats = un_coup.call(int(Catalogue.reglage("auto_attaque_degats")), {})
	var compte := {}
	var barre := enchainer(fiches, duree, compte,
			contact * degats / intervalle if degats > 0 else 0.0)
	return Vector2(barre, auto_attaques(degats, intervalle,
			duree - compte.get("incantation_s", 0.0)))


## Le sort [param id] tel que ce calcul le compte (« fiches_de_reference »).
static func fiche_de_reference(id: String) -> Dictionary:
	var fiche := Catalogue.obtenir_capacite(id)
	return fiche.merged(_reglages()["fiches_de_reference"].get(id, {}), true) if ForceDesSorts.actif() else fiche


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
