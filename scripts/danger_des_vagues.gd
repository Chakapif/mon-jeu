extends RefCounted
## =============================================================================
## danger_des_vagues.gd — Ce que retire un coup de squelette de vague
## =============================================================================
## Encerclé, immobile et sans armure, un héros tombe en « secondes »
## (bdd/data/assauts.json, clé « danger »). L'armure du chevalier allonge ce temps.
## « force_du_heros » : ce que cartes et bisous ont déjà donné à un héros moyen à cette
## vague ; qui en prend plus tient plus longtemps.
##
## Jamais d'un seul coup : « coup_max » est une part de sa vie maximale à lui. Très loin, elle
## monte aussi, de « coup_max_par_vague » après la vague « coup_max_apres ».

const Assaut := preload("res://scripts/assaut.gd")
const CADENCE := 1.6           # secondes entre deux coups d'un guerrier (pnjs.json)
const DEGATS_DU_GUERRIER := 40.0  # la hache en a 50 : elle garde ses 25 % de plus


static func reglages() -> Dictionary:
	return Assaut.reglages()["danger"]


## Le coup avant l'armure. [param base] : les dégâts de la fiche de l'ennemi.
static func coup(numero: int, niveau: int, base: int) -> float:
	var fiche := reglages()
	var secondes: Array = fiche["secondes"]
	var i := clampi(numero, 1, secondes.size()) - 1
	var part := float(fiche["force_du_heros"][i]) / (float(secondes[i]) * float(fiche["attaquants"]) / CADENCE)
	var suite: Dictionary = Assaut.reglages()["sans_fin"]
	var sauts := Assaut.sauts_calcules(numero)
	var monte := pow(float(suite["degats_par_vague"]), maxi(numero - int(suite["des"]) - sauts, 0)) * pow(float(suite.get("degats_au_saut", 1.0)), sauts)
	return _vie_du_niveau(niveau) * part * monte * base / DEGATS_DU_GUERRIER


static func _vie_du_niveau(niveau: int) -> float:
	var classe := Catalogue.obtenir_classe(Personnage.CLASSE_PAR_DEFAUT)
	return float(classe["points_de_vie"]) + (niveau - 1) * float(classe.get("gain_pv_par_niveau", 0))


## Combien peuvent frapper en même temps.
static func attaquants(numero: int) -> int:
	var fiche := reglages()
	var de_plus := maxi(numero - Assaut.ecrites(), 0) / int(fiche["un_de_plus_toutes_les"])
	return mini(int(fiche["attaquants"]) + de_plus, int(fiche["attaquants_max"]))


## Combien de tireurs peuvent viser ou tirer en même temps, parmi ceux qui frappent.
static func tirs_a_la_fois() -> int:
	return int(Assaut.reglages()["tirs"]["a_la_fois"])


## Les dégâts à annoncer au héros, dont l'armure ([param reduction]) s'applique ensuite :
## il ne perdra jamais plus que « coup_max » de sa vie.
static func coup_recu(brut: float, reduction: float, vie_max: int, special: bool, numero := 0) -> int:
	var fiche := reglages()
	var part_max := float(fiche["coup_max_special" if special else "coup_max"]) \
		+ maxi(numero - int(fiche.get("coup_max_apres", 0)), 0) * float(fiche.get("coup_max_par_vague", 0.0))
	return maxi(roundi(minf(brut, vie_max * part_max / maxf(1.0 - reduction, 0.01))), 1)
