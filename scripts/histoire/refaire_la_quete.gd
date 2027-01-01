extends RefCounted
## =============================================================================
## refaire_la_quete.gd — Le héros meurt : la quête en cours repart de sa première étape
## =============================================================================
## Système « quete_refaite_a_la_mort » (carte d'essai et grand siège). sauvegarde.gd appelle
## refaire() à la mort, sur une copie de la partie : ce qu'elle rend est écrit tout de suite.
## Rien ici ne touche au jeu en marche.
##
## Au début de chaque quête, deroulement.gd retient l'état de départ (memoire_du_monde.gd, depart) :
##   "quete"    son id
##   "faits"    la mémoire du monde d'avant elle : ce que les quêtes d'avant ont noté reste
##   "lieux"    l'état des lieux vivants qu'elle touche (lieux_de), et d'eux seuls
##   "chateau"  les dégâts du château : un mur réparé pour elle est à refaire
##   "dragon", "loup"  l'œuf ou le dragon d'alors ; s'il avait déjà son loup
##   "pris"     ce qu'elle a pris au héros (l'or des mercenaires, les portions) : rendu à la mort
##   "fois"     combien de fois elle a été refaite
##
## Tout le reste est au héros et n'est jamais touché : niveau, or, sac, équipement, talents, métiers,
## coffre, maison, butin des boss (gains_fixes.gd). « recu:<quête>/<étape> » non plus : ce qu'une étape
## a donné une fois ne l'est pas deux.
##
## Une partie commencée avant cette règle n'a pas d'état de départ : deviner() le refait d'après la fiche.

const Recit := preload("res://scripts/histoire/recit.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const HorlogeDuMonde := preload("res://scripts/horloge_du_monde.gd")

const SYSTEME := "quete_refaite_a_la_mort"
const PREFIXE := "histoire_"  # deroulement.gd
const RECU := "recu:"
## Les étapes qui consomment ce qu'a le héros pour lui faire une chose qu'il garde (la rune gravée, l'épée
## retrempée) : une fois faites, la quête refaite ne les redemande pas. Sinon, chaque mort lui coûterait un
## sacrifice de plus, ou lui donnerait une épée de plus.
const FAITES_POUR_DE_BON := ["08_le_chien_de_la_porte/enchanter", "12_le_visiteur/forge"]
## Au grand siège, mourir ne refait que la nuit (grand_siege/relever_au_siege.gd) : l'étape en cours reste. Ce que les
## scripts de la nuit ont noté s'oublie avec elle ; une fois gagnée, plus rien ne se refait.
const QUETE_DU_SIEGE := "11_la_nuit_du_grand_siege"
const ETAPE_DE_LA_NUIT := "nuit"
const APRES_LA_NUIT := ["coffre", "roland"]
const FAITS_DE_LA_NUIT := ["mort:gaspard", "vu:fils_gaspard", "mort:roland"]
## Ce que les scripts d'une quête notent sans que sa fiche le dise (sans_la_quete()).
const FAITS_DES_SCRIPTS := {
	"03_le_village_vide": ["fait:embuscade_village"],
	"04_le_phare": ["fait:phare_ouvert", "choix:gardien"],
	"05_trois_coups_de_cloche": ["sauve:captifs", "perdu:captifs", "perdu:anneau"],
	"07_le_cercle_des_orages": ["mort:elephant_guerre"],
	"10_les_dix_vagues": ["fait:vagues_tenues", "vu:etal_brule", "paye:mercenaires", "perdu:mercenaires"],
	"10b_les_sept_feux": ["vu:feux_eteints", "perdu:feux"],
	"11_la_nuit_du_grand_siege": ["paye:portions", "perdu:portions", "vu:fils_gaspard"],
	"12_le_visiteur": ["fait:vaincu_pont_des_sabres", "fait:vaincu_labyrinthe", "fait:vaincu_clairiere", "fait:maison_batie", "choix:visiteur"],
	"14_vorndrak": ["fait:vaincu_tombe_du_livre"],
	"16_les_cinq_prisonniers": ["fait:esprit_air_vaincu", "fait:esprit_eau_vaincu", "fait:esprit_feu_vaincu",
		"fait:esprit_terre_vaincu", "fait:esprit_foudre_vaincu"],
	"17_morvan": ["choix:morvan", "vu:morvan_x", "vu:morvan_z"],
}


## Le fait « cette étape-là est faite pour de bon » : « recu: », donc gardé à la mort.
static func faite(cle_de_l_etape: String) -> String:
	return RECU + "fait_" + cle_de_l_etape


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME) and Catalogue.systeme_actif("histoire")


## La fiche de la quête en cours dans [param quetes] (GestionnaireQuetes, vers_dictionnaire()), {} sinon.
static func en_cours(quetes: Variant) -> Dictionary:
	for fiche: Dictionary in Recit.quetes():
		var etat: Variant = quetes.get(PREFIXE + str(fiche["id"])) if quetes is Dictionary else null
		if etat is Dictionary and int(etat.get("statut", 0)) == EtatQuete.Statut.EN_COURS:
			return fiche
	return {}


## Les lieux vivants que [param fiche] touche : ses « lieu_vivant », « reveille », « lieu_gagne:x »
## et le lieu que son bouton d'essai remet à neuf (« a_tester.remettre »).
static func lieux_de(fiche: Dictionary) -> Array[String]:
	var noms: Array[String] = []
	_chercher_les_lieux(fiche, "", noms)
	return noms


static func _chercher_les_lieux(quoi: Variant, cle: String, noms: Array[String]) -> void:
	if quoi is Dictionary:
		for sous: Variant in quoi:
			_chercher_les_lieux(quoi[sous], str(sous), noms)
	elif quoi is Array:
		for un: Variant in quoi:
			_chercher_les_lieux(un, cle, noms)
	elif quoi is String:
		var nom := ""
		match cle:
			"lieu_vivant", "reveille":
				nom = quoi
			"quand":
				nom = quoi.trim_prefix("lieu_gagne:") if quoi.begins_with("lieu_gagne:") else ""
			"remettre":
				nom = quoi.get_slice(" ", 1) if quoi.begins_with("/lieu ") else ""
		if nom != "" and not nom in noms and FileAccess.file_exists(LieuVivant.DOSSIER % nom):
			noms.append(nom)


## L'état de départ de [param fiche]. [param monde] : {"lieux", "chateau", "dragon", "loup"}, tels
## qu'ils sont maintenant.
static func depart(fiche: Dictionary, faits: Dictionary, monde: Dictionary) -> Dictionary:
	var siens := {}
	var lieux: Dictionary = monde.get("lieux", {})
	for nom in lieux_de(fiche):
		if lieux.has(nom):
			siens[nom] = lieux[nom].duplicate(true)
	return {"quete": str(fiche["id"]), "faits": faits.duplicate(true), "lieux": siens,
		"chateau": monde.get("chateau", {}).duplicate(true), "dragon": monde.get("dragon", {}).duplicate(true),
		"loup": bool(monde.get("loup", false)), "pris": {}, "fois": 0}


## Celui d'une partie ouverte au milieu de [param fiche], commencée avant cette règle : la mémoire
## sans ce que cette quête y a mis, ses lieux à neuf. Le château et le dragon restent comme ils sont.
static func deviner(fiche: Dictionary, faits: Dictionary, monde: Dictionary) -> Dictionary:
	return depart(fiche, sans_la_quete(fiche, faits), {"chateau": monde.get("chateau", {}), "dragon": monde.get("dragon", {}), "loup": monde.get("loup", false)})


## [param faits] sans rien de [param fiche] : ce que sa fiche et ses scripts notent, et tout fait d'une de ses
## étapes (« avance:17_morvan/pere », noté pendant la 16 : ce combat est à refaire aussi). S'il en restait
## un, l'étape se finirait toute seule la deuxième fois. « recu: » reste.
static func sans_la_quete(fiche: Dictionary, faits: Dictionary) -> Dictionary:
	var id := str(fiche["id"])
	var siens: Array = FAITS_DES_SCRIPTS.get(id, []).duplicate()
	siens.append_array(fiche.get("memoire", {}).keys())
	for etape: Dictionary in fiche["etapes"]:
		siens.append_array(etape.get("memoire", {}).keys())
		if etape["type"] == "choisir":
			siens.append("choix:" + str(etape.get("choix", etape.get("id", ""))))
			for option: Dictionary in etape.get("options", []):
				siens.append_array(option.get("memoire", {}).keys())
	var restent := {}
	for cle: String in faits:
		if cle.begins_with(RECU) or not cle in siens and not cle.contains(":%s/" % id):
			restent[cle] = faits[cle]
	return restent


## La quête en cours repart du début, dans [param joueur] (Joueur.vers_dictionnaire(), changé sur place).
## [param lieux] et [param chateau] : ceux de la partie, pas changés. Renvoie {"lieux", "chateau",
## "fiche" ({} sans quête en cours : rien à refaire), "fois"}.
static func refaire(joueur: Dictionary, lieux: Dictionary, chateau: Dictionary) -> Dictionary:
	var apres := {"lieux": lieux.duplicate(true), "chateau": chateau.duplicate(true), "fiche": {}, "fois": 0}
	if apres["lieux"].has(HorlogeDuMonde.SYSTEME):
		HorlogeDuMonde.calmer(apres["lieux"][HorlogeDuMonde.SYSTEME].get("memoire", {}))
	# Une série de vagues se reprend toute seule à l'ouverture de la carte (vagues.gd) : elle viendrait
	# sur lui dans la cour, à chaque réveil.
	joueur["vague"] = 0
	var fiche := en_cours(joueur.get("quetes"))
	if fiche.is_empty():
		return apres
	if etape_gardee(joueur.get("quetes")) != "":
		_refaire_la_nuit(joueur, fiche)
		apres["dit"] = "au grand siège, %s" % ("la nuit est à refaire" if etape_gardee(joueur["quetes"]) == ETAPE_DE_LA_NUIT else "la nuit est gagnée, rien à refaire")
		apres["fiche"] = fiche
		return apres
	var histoire: Dictionary = joueur.get("histoire", {}).duplicate(true)
	var faits: Dictionary = histoire.get("faits", {})
	var avant: Dictionary = histoire.get("depart", {})
	if str(avant.get("quete", "")) != str(fiche["id"]):
		avant = deviner(fiche, faits, {"chateau": chateau, "dragon": joueur.get("dragon", {}), "loup": joueur.has("compagnon")})
	var remis := sans_la_quete(fiche, avant["faits"])
	for cle: String in faits:
		if cle.begins_with(RECU):
			remis[cle] = faits[cle]
	var a_rendre: Dictionary = histoire.get("a_rendre", {})
	for cle: String in avant["pris"]:
		a_rendre[cle] = int(a_rendre.get(cle, 0)) + int(avant["pris"][cle])
	avant["pris"] = {}
	avant["fois"] = int(avant["fois"]) + 1
	joueur["histoire"] = {"faits": remis, "compteurs": {}, "depart": avant, "a_refaire": true}
	if not a_rendre.is_empty():
		joueur["histoire"]["a_rendre"] = a_rendre
	var etat: Dictionary = joueur["quetes"][PREFIXE + str(fiche["id"])]
	etat["etape_actuelle"] = 0
	etat["nombre_etapes"] = fiche["etapes"].size()
	_remettre_les_lieux(fiche, avant["lieux"], apres["lieux"])
	apres["chateau"] = avant["chateau"].duplicate(true)
	if avant["dragon"].is_empty():
		joueur.erase("dragon")
	else:
		joueur["dragon"] = avant["dragon"].duplicate(true)
	if not avant["loup"] and _donne_le_loup(fiche):
		joueur.erase("compagnon")
	apres["fiche"] = fiche
	apres["fois"] = avant["fois"]
	return apres


## L'étape de la quête du siège qui reste en cours après une mort : « nuit », « coffre » ou « roland » ; "" partout ailleurs.
static func etape_gardee(quetes: Variant) -> String:
	var fiche := en_cours(quetes)
	if str(fiche.get("id", "")) != QUETE_DU_SIEGE:
		return ""
	var rang := int(quetes[PREFIXE + QUETE_DU_SIEGE].get("etape_actuelle", 0))
	var id := str(fiche["etapes"][rang].get("id", "")) if rang < fiche["etapes"].size() else ""
	return id if id == ETAPE_DE_LA_NUIT or id in APRES_LA_NUIT else ""


static func _refaire_la_nuit(joueur: Dictionary, fiche: Dictionary) -> void:
	if etape_gardee(joueur["quetes"]) != ETAPE_DE_LA_NUIT:
		return  # elle est gagnée
	var histoire: Dictionary = joueur.get("histoire", {}).duplicate(true)
	var faits: Dictionary = histoire.get("faits", {})
	for cle: String in FAITS_DE_LA_NUIT:
		faits.erase(cle)
	for etape: String in APRES_LA_NUIT:
		faits.erase("avance:%s/%s" % [fiche["id"], etape])  # arrivé d'avance cette nuit-là
	histoire["faits"] = faits
	histoire["compteurs"] = {}
	joueur["histoire"] = histoire


# L'offrande déjà choisie (« choisi ») ne se choisit pas deux fois : elle est au héros.
static func _remettre_les_lieux(fiche: Dictionary, avant: Dictionary, lieux: Dictionary) -> void:
	for nom in lieux_de(fiche):
		var choisi: bool = lieux.get(nom, {}).get("memoire", {}).get("choisi", false)
		lieux.erase(nom)
		if avant.has(nom):
			lieux[nom] = avant[nom].duplicate(true)
		if choisi:
			if not lieux.has(nom):
				lieux[nom] = {"etape": str(LieuVivant.lire(nom)["depart"]), "memoire": {}}
			lieux[nom]["memoire"]["choisi"] = true


static func _donne_le_loup(fiche: Dictionary) -> bool:
	return fiche["etapes"].any(func(e: Dictionary) -> bool:  # « en_chemin » est une liste dans la quête 7
		return e.get("en_chemin") is Dictionary and str(e["en_chemin"].get("deja", "")) == "loup")
