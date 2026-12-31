## =============================================================================
## personnage.gd — Modèle de données GÉNÉRIQUE : identité + stats + équipement
## + sorts d'UN personnage, joueur ou PNJ
## =============================================================================
## Ce script ne sait pas s'il représente le joueur ou un PNJ, et c'est fait
## exprès : il ne contient QUE ce que tout personnage a en commun.
##   - identité : nom, niveau, classe (voir scripts/bdd/data/classes.json)
##   - expérience : montée de niveau d'après scripts/bdd/data/niveaux.json
##   - statistiques vitales : points de vie, mana (avec signaux de
##     changement, pour qu'une interface puisse s'abonner sans interroger
##     le modèle à chaque frame)
##   - équipement (voir equipement.gd)
##   - sorts connus + barre de sorts (voir carnet_sorts.gd)
##
## UNE SEULE RESSOURCE en plus des points de vie : la mana. Tout le monde y
## pioche, le guerrier aussi. Il n'y a volontairement pas d'« énergie » :
## ne pas en ajouter.
##
## Ce qui N'EST PAS ici, volontairement : l'inventaire (sac à objets) et la
## progression des quêtes. Ça n'a de sens QUE pour le joueur, et ça se
## trouve dans joueur.gd, qui COMPOSE un Personnage plutôt que d'en hériter
## (pas d'héritage ici : un PNJ aura son propre petit script qui composera
## lui aussi un Personnage, cf. scripts/README_donnees.md).
##
## Plusieurs Personnage peuvent exister en même temps (le joueur, chaque
## PNJ, chaque ennemi) : ce n'est PAS un singleton/autoload.
class_name Personnage
extends RefCounted

## Émis à chaque changement de nom.
signal nom_change(nom: String)
## Émis à chaque changement de niveau.
signal niveau_change(niveau: int)
## Émis quand l'expérience ou le niveau change. [param requise] est ce qu'il
## faut pour passer au niveau suivant (0 au niveau maximum).
signal experience_change(experience: int, requise: int)
## Émis pour chaque gain d'expérience réellement pris en compte.
signal experience_gagnee(montant: int)
## Émis une fois par niveau gagné grâce à l'expérience (pas au chargement).
signal niveau_monte(niveau: int)
## Émis à chaque changement des points de vie (valeur courante ET maximum).
signal pv_change(pv: int, pv_max: int)
## Émis à chaque changement de mana (valeur courante ET maximum).
signal mana_change(mana: int, mana_max: int)
## « immortel » vient d'arrêter un coup qui aurait tué. [param pv_avant] : la vie
## avant ce coup.
signal mort_evitee(pv_avant: int)
## Un coup vient d'être arrêté parce qu'il est [member protege].
signal coup_arrete

## Classe donnée au joueur tant qu'on n'en a pas d'autre.
const CLASSE_PAR_DEFAUT := "mj"
const RegleDegats := preload("res://scripts/regle_degats.gd")
const ManaDesSorts := preload("res://scripts/mana_des_sorts.gd")
const ForceDesSorts := preload("res://scripts/force_des_sorts.gd")
const EffetsPotions := preload("res://scripts/effets_potions.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const RIEN_A_RENDRE := Vector2i(-1, -1)
const BARRE_PLEINE := 1 << 30  # plus que tout maximum

var equipement: Equipement
## Force, Agilité… : voir caracteristique(). C'est aussi là que les talents et les
## enchantements ajoutent leur part (caracteristiques.gd).
var caracteristiques := Caracteristiques.new()
var sorts: CarnetSorts
var effets := EffetsPotions.new()  # des potions bues ; ni sauvegardés, ni gardés à la mort
var arme_rangee := ""  # parties d'avant le 29/12 : l'arme que la longue-vue remplaçait (joueur.gd)

var _nom: String
var _niveau: int
var _experience: int = 0  # acquise depuis le début du niveau actuel
var _classe: String = ""  # "" = sans classe (ex. un PNJ simple)
var _points_de_vie: int
var _points_de_vie_max: int
var _mana: int
var _mana_max: int
var _mana_de_classe := 0  # mana de la classe au niveau 1
# Ce que la tenue, les cartes et le bisou ajoutent aux maximums. Jamais enregistré :
# joueur.gd le redonne, il ne peut donc pas être compté deux fois.
var _pv_en_plus := 0
var _part_pv_style := 1.0
var _part_mana_style := 1.0
# Ce que vaut un point d'expérience gagné, et la fraction de point pas encore donnée.
var _part_experience := 1.0
var _critique_du_style := 0.0  # la chance que donne sa coiffe (styles.gd)
var _reste_experience := 0.0
# (points de vie, mana) à rendre dès que les maximums seront complets.
var _a_rendre := RIEN_A_RENDRE

## Vrai le temps qu'un objet mis ou enlevé, ou un talent, change les maximums : la
## vie et la mana qui baissent alors ne sont ni un coup reçu ni un sort payé.
var change_d_equipement := false
# Ce que l'équipement ajoute aux maximums ; ni dans _points_de_vie_max ni dans la
# sauvegarde, où il ferait doublon.
var _pv_d_equipement := 0
var _mana_d_equipement := 0
# Gardés jusqu'au prochain changement, {} : à recompter.
var _valeurs := {}  # les six caractéristiques
var _bilan := {}
var _compensations := {}  # caractéristique -> compensation()
# Par combien les talents multiplient le tout (1 : rien) ; à part, comme l'équipement.
var _part_pv := 1.0
var _part_mana := 1.0


## Les valeurs par défaut suffisent pour un essai rapide ; un PNJ passera
## plutôt ses propres valeurs (ex. Personnage.new("Gobelin", 2, 12, 0)).
func _init(nom: String = "Personnage", niveau: int = 1, pv_max: int = 20, mana_max: int = 10) -> void:
	equipement = Equipement.new()
	equipement.change.connect(_compter_l_equipement)
	caracteristiques.change.connect(_compter_l_equipement)
	niveau_change.connect(_compter_l_equipement.unbind(1))
	sorts = CarnetSorts.new()
	_nom = nom
	_niveau = _borner_niveau(niveau)
	_points_de_vie_max = maxi(pv_max, 1)
	_points_de_vie = _points_de_vie_max
	_mana_max = maxi(mana_max, 0)
	_mana = _mana_max


## Crée un personnage d'après une classe du catalogue : points de vie, mana
## et capacités viennent des données. Ajouter une classe = ajouter une entrée
## dans classes.json, rien à changer ici.
static func depuis_classe(nom: String, id_classe: String, niveau: int = 1) -> Personnage:
	var classe := Catalogue.obtenir_classe(id_classe)
	if classe.is_empty():
		push_warning("personnage.gd : classe inconnue '%s'" % id_classe)
		return Personnage.new(nom, niveau)
	var perso := Personnage.new(nom, niveau, classe["points_de_vie"], classe["mana"])
	perso._classe = id_classe
	perso._mana_de_classe = classe["mana"]
	if perso._gains_de_classe():
		perso._recalculer_maximums(true)
	perso._dimensionner_barre()
	perso.apprendre_capacites_de_classe()
	return perso


# --- Classe --------------------------------------------------------------

func obtenir_classe() -> String:
	return _classe


# Le nombre de cases de la barre vient de la classe.
func _dimensionner_barre() -> void:
	sorts.definir_nombre_emplacements(int(Catalogue.obtenir_classe(_classe).get(
		"emplacements_barre", CarnetSorts.EMPLACEMENTS_PAR_DEFAUT)))


## Apprend les capacités de la classe qui manquent encore et les range dans
## les cases vides de la barre, sans déplacer ce qui y est déjà. La classe peut
## aussi remplacer des capacités ("remplacements") et donner la disposition
## d'une partie neuve ("barre", "" : case laissée vide).
func apprendre_capacites_de_classe() -> void:
	var classe := Catalogue.obtenir_classe(_classe)
	var neuf := sorts.obtenir_sorts_connus().is_empty()
	_remplacer_capacites(classe.get("remplacements", {}))
	if neuf:
		var disposition: Array = classe.get("barre", [])
		for i in disposition.size():
			if disposition[i] != "" and _apprendre(disposition[i]):
				sorts.placer_dans_barre(i, disposition[i])
	for id_capacite in classe.get("capacites", []):
		if sorts.a_appris(id_capacite) or not _apprendre(id_capacite):
			continue
		var case_vide := sorts.barre_a_lui().find("")
		if case_vide >= 0:
			sorts.placer_dans_barre(case_vide, id_capacite)


## Oublie toutes les capacités et reprend celles de la classe, rangées comme dans
## une partie neuve.
func reprendre_les_capacites_de_classe() -> void:
	sorts.charger_dictionnaire({})
	apprendre_capacites_de_classe()


func _apprendre(id_capacite: String) -> bool:
	var donnees := Catalogue.obtenir_capacite(id_capacite)
	if donnees.is_empty():
		push_warning("personnage.gd : capacité inconnue '%s'" % id_capacite)
		return false
	sorts.apprendre_sort(Sort.depuis_dictionnaire(donnees))
	return true


# Une capacité remplacée est oubliée et sa remplaçante prend sa case. Ne fait
# rien la fois suivante : l'ancienne n'est plus connue.
func _remplacer_capacites(remplacements: Dictionary) -> void:
	for ancienne in remplacements:
		var nouvelle: String = remplacements[ancienne]
		if not sorts.a_appris(ancienne) or not _apprendre(nouvelle):
			continue
		var place := sorts.barre_a_lui().find(ancienne)
		sorts.oublier_sort(ancienne)
		# La remplaçante prend la première des deux cases ; sinon elle reste.
		var deja := sorts.barre_a_lui().find(nouvelle)
		if place < 0 or (deja >= 0 and deja < place):
			continue
		sorts.retirer_de_la_barre(deja)
		sorts.placer_dans_barre(place, nouvelle)


# --- Identité ----------------------------------------------------------

func obtenir_nom() -> String:
	return _nom


func definir_nom(nom: String) -> void:
	_nom = nom
	nom_change.emit(_nom)


func obtenir_niveau() -> int:
	return _niveau


## Fixe le niveau directement (chargement, mise au point) : borné à la table,
## sans appliquer les gains de montée de niveau.
func definir_niveau(niveau: int) -> void:
	_niveau = _borner_niveau(niveau)
	niveau_change.emit(_niveau)
	_definir_experience(_experience)


# Table des niveaux illisible : ne jamais faire perdre de niveau.
static func _borner_niveau(niveau: int) -> int:
	var plafond := Catalogue.niveau_max()
	if Catalogue.table_abimee("niveaux"):
		plafond = maxi(plafond, niveau)
	return clampi(niveau, 1, maxi(plafond, 1))


## Retour au niveau 1 : points de vie et mana maximums redeviennent ceux de la
## classe. L'équipement, les capacités et la barre ne bougent pas.
func perdre_les_niveaux() -> void:
	var classe := Catalogue.obtenir_classe(_classe)
	if classe.is_empty():
		push_warning("personnage.gd : classe inconnue '%s', niveaux gardés" % _classe)
		return
	_niveau = 1
	_experience = 0
	definir_pv_max(classe["points_de_vie"])
	definir_mana_max(classe["mana"])
	niveau_change.emit(_niveau)
	experience_change.emit(_experience, obtenir_experience_requise())


# --- Expérience --------------------------------------------------------

func obtenir_experience() -> int:
	return _experience


func obtenir_experience_requise() -> int:
	return Catalogue.experience_requise(_niveau)


## Multiplie toute l'expérience gagnée à partir de maintenant (le livre du magicien).
func definir_part_experience(part: float) -> void:
	_part_experience = part


## Ce que [param montant] points d'expérience donnés rapportent vraiment.
func experience_rapportee(montant: int) -> int:
	return floori(montant * _part_experience + _reste_experience + 0.0001)


## Ajoute de l'expérience. Un gros gain fait monter de plusieurs niveaux et le
## reste est conservé. Au niveau maximum, plus rien n'est compté.
func ajouter_experience(montant: int) -> void:
	if montant <= 0 or _niveau >= Catalogue.niveau_max():
		return
	var rapporte := experience_rapportee(montant)
	# Rien ne se perd à l'arrondi : la fraction compte au gain suivant.
	_reste_experience += montant * _part_experience - rapporte
	montant = rapporte
	_experience += montant
	experience_gagnee.emit(montant)
	while _niveau < Catalogue.niveau_max() and _experience >= obtenir_experience_requise():
		_experience -= obtenir_experience_requise()
		_monter_de_niveau()
	_definir_experience(_experience)


## Fait monter de [param nombre] niveaux (récompense de quête), avec les gains de
## chaque palier. L'expérience déjà acquise est gardée, dans la limite du
## nouveau palier. Sans effet au niveau maximum.
func gagner_niveaux(nombre: int) -> void:
	for i in nombre:
		if _niveau >= Catalogue.niveau_max():
			break
		_monter_de_niveau()
		_definir_experience(_experience)


func _monter_de_niveau() -> void:
	_niveau += 1
	var gain_pv := _gain(_niveau, "pv")
	var gain_mana := _gain(_niveau, "mana")
	if gain_pv != 0:
		definir_pv_max(_points_de_vie_max + roundi(gain_pv * _part_pv_style))
	if gain_mana != 0:
		definir_mana_max(_mana_max + roundi(gain_mana * _part_mana_style))
	niveau_change.emit(_niveau)
	niveau_monte.emit(_niveau)


# Toujours entre 0 et le seuil suivant (exclu), et 0 au niveau maximum.
func _definir_experience(valeur: int) -> void:
	if Catalogue.table_abimee("niveaux") and obtenir_experience_requise() == 0:
		_experience = maxi(valeur, 0)
	else:
		_experience = clampi(valeur, 0, maxi(obtenir_experience_requise() - 1, 0))
	experience_change.emit(_experience, obtenir_experience_requise())


# --- Points de vie -------------------------------------------------------

func obtenir_pv() -> int:
	return _points_de_vie


func obtenir_pv_max() -> int:
	return roundi((_points_de_vie_max + _pv_d_equipement) * _part_pv)


## Sans l'équipement ni les talents. Sert aux coups qui prennent une part de la
## vie : sinon un bijou de vie les ferait grossir d'autant et ne protégerait de rien.
func pv_max_sans_equipement() -> int:
	return _points_de_vie_max


## Talents (talents.gd) : multiplient la vie et la mana maximales. Les valeurs
## courantes ne montent pas, elles sont seulement ramenées au nouveau maximum.
func definir_parts_max(pv: float, mana: float) -> void:
	if pv == _part_pv and mana == _part_mana:
		return
	_part_pv = pv
	_part_mana = mana
	change_d_equipement = true
	if est_vivant():  # un mort n'annonce pas sa mort une seconde fois
		definir_pv(_points_de_vie)
	definir_mana(_mana)
	change_d_equipement = false


func est_vivant() -> bool:
	return _points_de_vie > 0


## Fixe les PV courants à une valeur précise (ex. relecture de sauvegarde).
## Toujours borné entre 0 et le maximum actuel : impossible de sortir de
## cette plage par ce chemin.
func definir_pv(valeur: int) -> void:
	_points_de_vie = clampi(valeur, mini(plancher_pv, obtenir_pv_max()), obtenir_pv_max())
	pv_change.emit(_points_de_vie, obtenir_pv_max())


## Les PV ne descendent pas dessous : à 1, un essai de combat ne tue pas pour de
## vrai. Jamais sauvegardé.
var plancher_pv := 0

## Vrai : ni dégât, ni ennemi qui le vise, juste après un retour ou une carte ouverte
## (retour_sur.gd). Jamais sauvegardé.
var repit := false
## Vrai : aucun dégât (le temps d'une mise en scène). Jamais sauvegardé.
var invulnerable := false
## Vrai : les dégâts comptent, mais la vie s'arrête à 1 (/immortel, immortel.gd).
## Jamais sauvegardé.
var immortel := false

## Pendant un essai sans risque (gestes_boss.gd) : appelé à la place de la mort.
## Les points de vie reviennent au maximum sans être passés par 0 : personne n'est
## prévenu, donc rien n'est perdu. Vide le reste du temps, jamais sauvegardé.
var filet := Callable()

## La bulle du magicien (pouvoirs.gd, sorts_talents.gd) : rien ne retire de points de
## vie, même une attaque imparable. Tous les dégâts passent par modifier_pv, et chaque
## coup arrêté là émet [signal coup_arrete]. Jamais sauvegardé.
var protege := false

## Par combien ses coups sont multipliés en ce moment (le Géant, ultimes_talents.gd).
## Jamais sauvegardé.
var force_du_moment := 1.0


## Appelée au lieu de mourir. Renvoie la vie rendue, 0 pour mourir quand même
## (effets_personnage.gd). Personne ne voit alors passer 0 point de vie.
var derniere_chance := Callable()


## Ajoute ou retire des PV (delta positif = soin, négatif = dégâts).
## C'est la méthode que le futur système de combat utilisera.
func modifier_pv(delta: int) -> void:
	if delta < 0 and repit:
		return
	if delta < 0 and (invulnerable or protege):
		if not invulnerable:
			coup_arrete.emit()
		return
	if delta < 0 and _points_de_vie + delta <= 0 and filet.is_valid():
		restaurer_tout()
		filet.call_deferred()
		return
	if immortel and est_vivant() and _points_de_vie + delta < 1:
		var avant := _points_de_vie
		definir_pv(1)
		mort_evitee.emit(avant)
		return
	if delta < 0 and est_vivant() and _points_de_vie + delta <= 0 and derniere_chance.is_valid():
		var rendus: int = derniere_chance.call()
		if rendus > 0:
			definir_pv(rendus)
			return
	definir_pv(_points_de_vie + delta)


## Change le maximum de PV, sans compter l'équipement ni les talents. Reclampe aussitôt les PV
## courants si le nouveau maximum est plus bas qu'avant.
func definir_pv_max(valeur: int) -> void:
	_points_de_vie_max = maxi(valeur, 1)
	_oublier_les_valeurs()  # l'Endurance en dépend
	definir_pv(_points_de_vie)


## Change le maximum en gardant la part de vie restante. Un seul signal : ce
## n'est ni un coup ni un soin.
func etirer_pv_max(valeur: int) -> void:
	var part := float(_points_de_vie) / obtenir_pv_max()
	_points_de_vie_max = maxi(valeur, 1)
	_oublier_les_valeurs()
	definir_pv(maxi(roundi(obtenir_pv_max() * part), 1) if est_vivant() else 0)


# --- Mana ------------------------------------------------------------------

func obtenir_mana() -> int:
	return _mana


func obtenir_mana_max() -> int:
	return roundi((_mana_max + _mana_d_equipement) * _part_mana)


func mana_max_sans_equipement() -> int:
	return _mana_max


func definir_mana(valeur: int) -> void:
	_mana = clampi(valeur, 0, obtenir_mana_max())
	mana_change.emit(_mana, obtenir_mana_max())


func modifier_mana(delta: int) -> void:
	definir_mana(_mana + delta)


## Paie le coût d'une capacité. Renvoie false, sans rien retirer, s'il n'y a
## pas assez de mana.
func depenser_mana(cout: int) -> bool:
	if cout < 0 or cout > _mana:
		return false
	definir_mana(_mana - cout)
	return true


func definir_mana_max(valeur: int) -> void:
	_mana_max = maxi(valeur, 0)
	_oublier_les_valeurs()
	definir_mana(_mana)


## Remet points de vie et mana au maximum (retour après une mort).
func restaurer_tout() -> void:
	definir_pv(obtenir_pv_max())
	definir_mana(obtenir_mana_max())


# --- Sérialisation -----------------------------------------------------

func vers_dictionnaire() -> Dictionary:
	return {
		"nom": _nom,
		"niveau": _niveau,
		"experience": _experience,
		"classe": _classe,
		"points_de_vie": _points_de_vie,
		"points_de_vie_max": _points_de_vie_max,
		"mana": _mana,
		"mana_max": _mana_max,
		"mana_de_classe": _mana_de_classe,
		"gains_de_classe": _gains_de_classe(),
		"equipement": equipement.vers_dictionnaire(),
		"arme_rangee": arme_rangee,
		"sorts": sorts.vers_dictionnaire(),
	}


# Ce qu'apporte le niveau [param niveau] : la classe peut fixer ses propres gains
# ("gain_pv_par_niveau"), qui remplacent alors ceux des paliers (niveaux.json).
func _gain(niveau: int, sorte: String) -> int:
	var classe := Catalogue.obtenir_classe(_classe)
	var champ := "gain_%s_par_niveau" % sorte
	if classe.has(champ):
		return classe[champ]
	return Catalogue.obtenir_palier(niveau)["gain_" + sorte]


## Dégâts d'une capacité au niveau actuel, à partir de ceux du niveau 1 : la part
## "gain_degats_par_niveau" de la classe s'ajoute à chaque niveau, sans cumul.
func degats_au_niveau(base: int) -> int:
	return roundi(base * facteur_de_degats())


## Dégâts réels d'une attaque de base [param base], [param bonus] étant ceux de
## l'arme (bonus_de_degats()). Avec la règle des dégâts (regle_degats.gd), l'arme
## compte en proportion de la base ; sans elle, elle s'ajoute telle quelle.
## [param id_caracteristique] : celle de l'attaque (caracteristique_de()) ;
## "" : le niveau seul, sans les objets (héros de référence, objets lancés).
func degats_de(base: int, bonus: int, id_caracteristique := "") -> int:
	if RegleDegats.active():
		return roundi(base * RegleDegats.facteur(facteur_de_degats(id_caracteristique), bonus) * compensation(id_caracteristique))
	return degats_au_niveau(base) + bonus


## Points que fait vraiment un coup : degats_de(), potions et Géant compris. Les calculs qui
## règlent les ennemis sur le héros gardent degats_de() : une potion bue ne doit pas
## les rendre plus solides.
func degats_portes(base: int, bonus: int, id_caracteristique := "") -> int:
	return roundi(degats_de(base, bonus, id_caracteristique) * effets.facteur("degats") * force_du_moment)


## Fait passer le temps des potions, et rend la vie qu'elles donnent.
func avancer_effets(delta: float) -> void:
	var part := effets.avancer(delta)
	if part > 0.0 and est_vivant():
		modifier_pv(roundi(obtenir_pv_max() * part))


## Points que retire le coup d'un ennemi, armure non comptée. Avec la règle des
## dégâts, sa fiche vaut pour la vie du niveau 1 : il prend la même part à tout
## niveau. Sans compter les bijoux de vie, qui ne protégeraient de rien.
func degats_subis(degats: int) -> int:
	if not RegleDegats.active():
		return degats
	return roundi(degats * float(pv_max_sans_equipement()) / int(Catalogue.obtenir_classe(_classe)["points_de_vie"]))


## La caractéristique qui compte pour [param attaque] (capacites.json, {} : le coup
## automatique), à donner à degats_de().
func caracteristique_de(attaque: Dictionary) -> String:
	return Caracteristiques.de_l_attaque(attaque, arme_de_combat())


## Force, Agilité, Intelligence ou Endurance en points, Critique ou Hâte en part, tout
## compris. Seulement quand Caracteristiques.actif().
func caracteristique(id: String) -> float:
	if _valeurs.is_empty():
		_valeurs = caracteristiques.valeurs(self, objets_de_combat())
	return _valeurs[id]


## Ce qui multiplie en plus les coups qui suivent [param id] : voir
## Caracteristiques.compensation(). 1 sans caractéristique.
func compensation(id: String) -> float:
	if id == "":
		return 1.0
	if not _compensations.has(id):
		_compensations[id] = Caracteristiques.compensation(self, objets_de_combat(), id)
	return _compensations[id]


## Dégâts d'un objet lancé, de base [param base] : le niveau et l'arme, sa qualité comprise,
## sans ce que les objets donnent. Il peut être critique : la moyenne reste celle d'avant.
func degats_d_un_lancer(base: int) -> int:
	if not Caracteristiques.actif():
		return degats_de(base, bonus_de_degats())
	var rarete := Catalogue.obtenir_rarete(Catalogue.obtenir_objet(arme_de_combat()).get("rarete", ""))
	var arme := roundi(bonus_de_degats() * float(rarete.get("multiplicateur", 1.0)))
	return roundi(degats_de(base, arme) / (1.0 + chance_de_critique() * (float(Caracteristiques.reglage("critique_multiplie")) - 1.0)))


## La Hâte, en part de coups en plus (0.096 : 9,6 %) ; 0 sans les caractéristiques.
func hate() -> float:
	return caracteristique(Caracteristiques.HATE) if Caracteristiques.actif() else 0.0


## [param capacite] (capacites.json) pressée par la Hâte : recharge, incantation, geste
## et délai avant l'effet. Elle-même pour une esquive ou le bouclier.
## Son coût suit le niveau (mana_des_sorts.gd).
func presser(capacite: Dictionary) -> Dictionary:
	capacite = ManaDesSorts.au_prix(capacite, mana_max_sans_equipement(), ForceDesSorts.colonne_de(arme_de_combat()))
	var allure := 1.0 + hate()
	if allure == 1.0 or capacite.is_empty() or capacite.get("effet", "") in Caracteristiques.reglage("sans_hate"):
		return capacite
	var pressee := capacite.duplicate()
	for champ in ["delai_recharge", "incantation_s", "delai_impact", "duree_action"]:
		if capacite.has(champ):
			pressee[champ] = capacite[champ] / allure
	if capacite.has("incantation_s"):
		pressee["incantation_s"] = maxf(pressee["incantation_s"],
			minf(capacite["incantation_s"], Caracteristiques.reglage("incantation_min_s")))
	pressee["allure"] = float(capacite.get("allure", 1.0)) * allure
	return pressee


## La chance de critique que donne ce qu'il porte avec les styles (0.08 : 8 %).
func definir_critique(chance: float) -> void:
	_critique_du_style = chance


## Celle de la caractéristique, si elles sont allumées, et celle des styles.
func chance_de_critique() -> float:
	return _critique_du_style + (caracteristique(Caracteristiques.CRITIQUE) if Caracteristiques.actif() else 0.0)


## Un tirage : ce coup est-il critique ? (coup_donne.gd)
func reussit_un_critique() -> bool:
	return (Caracteristiques.actif() or _critique_du_style > 0.0) and randf() < chance_de_critique()


## Ses dégâts, sa vie, son armure avec ce qu'il porte (Caracteristiques.bilan).
func bilan() -> Dictionary:
	if _bilan.is_empty():
		_bilan = caracteristiques.bilan(self, objets_de_combat())
	return _bilan


func _oublier_les_valeurs() -> void:
	_valeurs = {}
	_bilan = {}
	_compensations = {}


## Par combien le niveau multiplie les dégâts des capacités (1 : pas d'effet), ou la
## caractéristique [param id], niveau et objets compris.
func facteur_de_degats(id := "") -> float:
	if id != "":
		return caracteristique(id) / float(Caracteristiques.reglage("base"))
	var part := float(Catalogue.obtenir_classe(_classe).get("gain_degats_par_niveau", 0.0))
	return 1.0 + part * (_niveau - 1)


## Ce qui s'ajoute aux dégâts : l'arme, et les gains des paliers quand la classe
## n'a pas sa propre part par niveau.
func bonus_de_degats() -> int:
	var bonus := int(Catalogue.obtenir_objet(arme_de_combat()).get("degats", 0))
	if not Catalogue.obtenir_classe(_classe).has("gain_degats_par_niveau"):
		for palier in Catalogue.lister_niveaux().slice(0, _niveau):
			bonus += palier["gain_degats"]
	return bonus


## L'arme qui compte pour la force du joueur. La longue-vue a sa place à elle :
## la tenir n'affaiblit ni ne renforce les ennemis réglés sur l'arme.
func arme_de_combat() -> String:
	return equipement.obtenir("arme")


## Ce qu'il porte, avec l'arme qui compte à la place d'un outil tenu.
func objets_de_combat() -> Array:
	var portes := equipement.objets_actifs()
	portes.erase(equipement.obtenir("arme"))
	return portes + [arme_de_combat()]


## Points d'armure de tout ce qui est porté.
func armure_portee() -> int:
	return _total_porte("armure")


## Part des dégâts de chute (0 à 1) retirée par ce qui est porté : « chute_moins_pct »
## des objets.
func reduction_chute() -> float:
	return minf(_total_porte("chute_moins_pct") / 100.0, 1.0)


func _total_porte(champ: String) -> int:
	var total := 0
	for cle in equipement.objets_actifs():
		total += int(Catalogue.obtenir_objet(cle).get(champ, 0))
	return total


# Un objet mis ou enlevé : la vie et la mana gardent leur part du maximum. Une
# barre pleine reste pleine, et changer d'anneau en plein combat ne soigne pas.
func _compter_l_equipement() -> void:
	_oublier_les_valeurs()
	var pv := _total_porte("pv_max")
	var mana := _total_porte("mana_max")
	if Caracteristiques.actif():
		pv += roundi(caracteristique(Caracteristiques.ENDURANCE)) - _points_de_vie_max
		mana += roundi(caracteristique(Caracteristiques.INTELLIGENCE)
			- Caracteristiques.du_niveau(self, Caracteristiques.INTELLIGENCE))
	change_d_equipement = true
	if pv != _pv_d_equipement:
		var part := float(_points_de_vie) / obtenir_pv_max()
		_pv_d_equipement = pv
		if est_vivant():  # un mort n'annonce pas sa mort une seconde fois
			definir_pv(maxi(roundi(part * obtenir_pv_max()), 1))
	if mana != _mana_d_equipement:
		var part := float(_mana) / maxi(obtenir_mana_max(), 1)
		_mana_d_equipement = mana
		definir_mana(roundi(part * obtenir_mana_max()))
	change_d_equipement = false


## Part des dégâts reçus arrêtée par l'armure (réglages : data/butin.json). Le
## seul calcul : le combat s'en sert et le profil l'affiche.
## Là où les objets ont un niveau, l'armure se juge à celui du joueur : une pièce
## de son niveau protège autant qu'une pièce de niveau 1 au niveau 1.
## Avec les styles, chaque pièce a sa part, selon sa couleur (styles.json).
func reduction_armure() -> float:
	if Styles.actif():
		return Styles.armure(equipement)
	var reglages := Catalogue.reglages_butin()
	var armure := float(armure_portee())
	if Catalogue.systeme_actif("butin_a_niveau"):
		armure /= Catalogue.facteur_de_niveau(_niveau)
	return minf(armure * float(reglages["reduction_par_point_armure"]),
		float(reglages["reduction_armure_max"]))


## Ce que rendrait [param objet], bu maintenant : x points de vie, y de mana.
func effet_de_potion(objet: Dictionary) -> Vector2i:
	var rendu := Vector2i(int(objet.get("rend_pv", 0)), int(objet.get("rend_mana", 0)))
	if float(objet.get("rend_pv_part", 0.0)) > 0.0:
		rendu.x = roundi(obtenir_pv_max() * float(objet["rend_pv_part"]))
	if float(objet.get("rend_mana_part", 0.0)) > 0.0:
		rendu.y = roundi(obtenir_mana_max() * float(objet["rend_mana_part"]))
	return rendu


# Vrai si la classe fixe ses propres gains par niveau (carte d'essai).
func _gains_de_classe() -> bool:
	return Catalogue.obtenir_classe(_classe).has("gain_pv_par_niveau")


## Fixe ce qui s'ajoute aux maximums de la classe : [param pv] points, puis les
## parts. Un maximum qui monte donne la différence ; s'il baisse, le surplus part.
## [param garder_la_part] : les barres restent plutôt remplies de la même part,
## sinon ôter et remettre une tenue rendrait de la vie ou de la mana.
func definir_maximums_en_plus(pv: int, part_pv: float, part_mana: float, garder_la_part := false) -> void:
	_pv_en_plus = pv
	_part_pv_style = part_pv
	_part_mana_style = part_mana
	var classe := _maximums()
	var avant := Vector2i(obtenir_pv_max(), obtenir_mana_max())
	# Comme obtenir_pv_max() et obtenir_mana_max() : les talents multiplient le tout.
	var voulus := Vector2i(roundi((classe.x + _pv_d_equipement) * _part_pv),
		roundi((classe.y + _mana_d_equipement) * _part_mana))
	var valeurs := Vector2i(_points_de_vie, _mana)
	if _a_rendre != RIEN_A_RENDRE:
		valeurs = _a_rendre
		_a_rendre = RIEN_A_RENDRE
	elif voulus == avant:
		return
	elif garder_la_part:
		valeurs = Vector2i(roundi(float(valeurs.x) * voulus.x / avant.x),
			roundi(float(valeurs.y) * voulus.y / maxi(avant.y, 1)))
	else:
		valeurs += (voulus - avant).max(Vector2i.ZERO)
	if est_vivant():
		valeurs.x = maxi(valeurs.x, 1)
	else:
		valeurs.x = 0
	definir_pv_max(classe.x)
	definir_mana_max(classe.y)
	definir_pv(valeurs.x)
	definir_mana(valeurs.y)


# (points de vie, mana) de la classe à ce niveau, avec ce qui s'y ajoute.
func _maximums() -> Vector2i:
	var classe := Catalogue.obtenir_classe(_classe)
	var pv: int = classe["points_de_vie"]
	var mana: int = classe["mana"]
	for niveau in range(2, _niveau + 1):
		pv += _gain(niveau, "pv")
		mana += _gain(niveau, "mana")
	return Vector2i(roundi((pv + _pv_en_plus) * _part_pv_style), roundi(mana * _part_mana_style))


# Les maximums se déduisent alors de la classe et du niveau : ils ne se relisent
# pas, une ancienne partie ne garde ni doublon ni reste. Ce qui monte est rempli.
func _recalculer_maximums(remplir := false) -> void:
	var classe := Catalogue.obtenir_classe(_classe)
	if classe.is_empty():
		return
	_mana_de_classe = classe["mana"]
	var voulus := _maximums()
	var plus_de_pv := voulus.x > _points_de_vie_max
	var plus_de_mana := voulus.y > _mana_max
	definir_pv_max(voulus.x)
	definir_mana_max(voulus.y)
	if plus_de_pv or remplir:
		definir_pv(obtenir_pv_max())
	if plus_de_mana or remplir:
		definir_mana(obtenir_mana_max())


# La classe a changé de mana depuis l'enregistrement (données modifiées) : le
# maximum suit, sans toucher aux gains de niveaux. S'il monte, la barre est
# remplie. Les parties d'avant "mana_de_classe" n'avaient que la mana de la
# classe dans leur maximum.
func _suivre_mana_de_classe(donnees: Dictionary) -> void:
	_mana_de_classe = int(Catalogue.obtenir_classe(_classe).get("mana", 0))
	var ecart := _mana_de_classe - int(donnees.get("mana_de_classe", donnees.get("mana_max", _mana_de_classe)))
	if _mana_de_classe == 0 or ecart == 0:
		return
	definir_mana_max(_mana_max + ecart)
	if ecart > 0:
		definir_mana(obtenir_mana_max())


func charger_dictionnaire(donnees: Dictionary) -> void:
	# Les bonus de la partie d'avant ne passent pas dans celle-ci.
	_pv_en_plus = 0
	_part_pv_style = 1.0
	_part_mana_style = 1.0
	_part_experience = 1.0
	_critique_du_style = 0.0
	_reste_experience = 0.0
	definir_nom(String(donnees.get("nom", _nom)))
	definir_niveau(int(donnees.get("niveau", _niveau)))
	_definir_experience(int(donnees.get("experience", 0)))
	var rangee = donnees.get("arme_rangee")
	arme_rangee = rangee if typeof(rangee) == TYPE_STRING else ""
	# Avant la vie et la mana : l'équipement en relève les maximums.
	var donnees_equipement = donnees.get("equipement", {})
	if typeof(donnees_equipement) == TYPE_DICTIONARY:
		equipement.charger_dictionnaire(donnees_equipement)
	# Avant le maximum, qui annonce les PV : un mort qui redevient neuf ne doit pas
	# mourir une seconde fois.
	_points_de_vie = int(donnees.get("points_de_vie", _points_de_vie))
	definir_pv_max(int(donnees.get("points_de_vie_max", _points_de_vie_max)))
	definir_mana_max(int(donnees.get("mana_max", _mana_max)))
	definir_mana(int(donnees.get("mana", _mana)))
	var maximums_lus := Vector2i(_points_de_vie_max, _mana_max)
	_a_rendre = Vector2i(_points_de_vie, _mana)

	# Avant les sorts : la classe fixe le nombre de cases à remplir.
	_classe = String(donnees.get("classe", _classe))
	_dimensionner_barre()
	if donnees.has("classe"):
		# "gains_de_classe" : la partie vient d'une carte à gains propres, ses
		# maximums ne valent pas ici.
		if _gains_de_classe() or donnees.get("gains_de_classe", false):
			_recalculer_maximums()
		else:
			_suivre_mana_de_classe(donnees)
	# Un maximum de la classe qui a monté a rempli sa barre : elle le restera.
	if _points_de_vie_max > maximums_lus.x:
		_a_rendre.x = BARRE_PLEINE
	if _mana_max > maximums_lus.y:
		_a_rendre.y = BARRE_PLEINE

	var donnees_sorts = donnees.get("sorts", {})
	if typeof(donnees_sorts) == TYPE_DICTIONARY:
		sorts.charger_dictionnaire(donnees_sorts)

	# Une partie enregistrée avant un ajout à la classe (ou avant les classes,
	# auquel cas la classe actuelle est gardée) reçoit ce qui lui manque, dans
	# ses cases vides.
	apprendre_capacites_de_classe()
