extends Node
## =============================================================================
## joueur.gd — Données du JOUEUR : un Personnage générique + ce qui lui est
## propre (inventaire, progression des quêtes)
## =============================================================================
## personnage.gd décrit ce que N'IMPORTE QUEL personnage a (identité, PV,
## mana, équipement, sorts). Ce script y ajoute ce qui n'a de sens QUE pour
## le joueur :
##   - un inventaire (sac à objets ramassés) ;
##   - l'avancement des quêtes ;
##   - ses cartes (ameliorations.gd, un nœud enfant) et son style (styles.gd).
##
## C'est aussi ICI, et nulle part ailleurs, qu'est garantie la règle
## « un objet équipé sort de l'inventaire, et y revient si on le
## déséquipe » : equipement.gd ne connaît pas l'inventaire (un PNJ n'en a
## pas forcément), donc cette cohérence ne peut vivre que dans le modèle
## qui connaît les deux à la fois : celui-ci.
##
## Enregistré en autoload sous le nom "Joueur" (voir project.godot). Les
## tests en créent aussi des exemplaires séparés avec
## `preload("res://scripts/joueur.gd").new()`.

const Talents := preload("res://scripts/talents.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Larcin := preload("res://scripts/larcin.gd")
const ForceDesSorts := preload("res://scripts/force_des_sorts.gd")
const RangementSorts := preload("res://scripts/rangement_sorts.gd")
const Sacs := preload("res://scripts/sacs.gd")
const MemoireDuMonde := preload("res://scripts/histoire/memoire_du_monde.gd")
const MaitreDuJeu := preload("res://scripts/maitre_du_jeu.gd")

var personnage: Personnage
var talents: Talents
var inventaire: Inventaire
var quetes: GestionnaireQuetes
var marchand: Marchand
var ameliorations: Ameliorations
## Les vagues de Luthien : où en est la partie (système « assauts »).
var assaut: Assaut
## Ce qu'un voleur emporte en ce moment (système « gobelin_voleur »).
var larcin := Larcin.new()
## Ce dont le monde se souvient pour ce héros (système « histoire ») : il la perd avec lui.
var histoire := MemoireDuMonde.new()
## Les rangements de la barre faits par une commande, du plus ancien au dernier : ce qu'il
## faut pour les défaire (rangement_sorts.gd).
var rangements: Array = []
var _remis_a_l_ouverture: Array = []  # sorts remis dans la barre par la partie relue (_reparer_la_barre)

## Son style, ses cartes, son arme ou son niveau ont changé : sa barre est à jour.
## Émis une fois par image au plus.
signal style_change
## Des sorts entrent dans sa barre pour la première fois depuis sa dernière mort.
signal sorts_nouveaux(ids: Array)
## Ceux qui ont déjà été annoncés. null : partie neuve, ou d'avant cette note. Ceux du
## moment y sont alors rangés sans rien annoncer.
var sorts_vus = null
## A déjà eu une tenue de style depuis sa dernière mort (tenues.gd).
var tenue_trouvee := false
## Les bisous de Maëlle : chacun ajoute une part de vie maximale, jusqu'à la mort.
var bisous := 0
## Récompenses de Maëlle pas encore choisies (recompense_quete.gd).
var recompenses_dues := 0
## Outil d'essai : l'attaque automatique vaut ce nombre, et les sorts suivent. 0 : la vraie.
## Jamais sauvegardée.
var attaque_fixee := 0
var _depart_donne := false
# La barre vient des styles, pas de la classe ni du joueur.
var _barre_des_styles := false
var _style_prevu := false
var _equipement_change := false  # depuis la dernière mise à jour du style
## Vague en cours (vagues.gd), 0 : aucune série.
var vague := 0
## Secondes avant la prochaine potion, vie et mana ensemble (attente_potion_s
## dans data/butin.json). Comme les recharges des sorts, pas sauvegardée.
var attente_potion := 0.0
## Les potions qui ont leur propre attente (« attente_s » dans objets.json) : identifiant
## -> secondes avant la prochaine. Gardées dans la partie : la quitter n'en dispense pas.
var attentes := {}
## Ce que le combat attendait quand la partie a été quittée (recharges, jauge du coup
## ultime) : pouvoirs.gd le reprend à l'ouverture de la carte.
var combat_a_reprendre := {}
## Posé par pouvoirs.gd : rend ce que le combat attend en ce moment, sur la carte ouverte.
var lire_le_combat := Callable()
## Secondes avant le prochain objet à lancer (data/objets_a_lancer.json).
var attente_objet := 0.0

## Un coup du héros vient d'arriver sur [param cible] (coup_donne.gd, le seul qui
## l'émet). [param sort] : son nom, "auto_attaque" pour le coup automatique, "?" si
## personne ne l'a annoncé. [param voulu] : la force du coup. [param pris] : la vie
## vraiment perdue. [param evite] : pourquoi rien n'a été perdu, "" sinon.
## [param critique] : le coup a été doublé, « voulu » compris.
## À ne pas confondre avec ennemi.coup_donne : là, c'est l'ennemi qui frappe.
signal coup_donne(cible: Node3D, sort: String, voulu: int, pris: int, evite: String, critique: bool)

## La barre d'objets : une clé d'objet par case, "" si vide. Elle reste en place
## quand le sac n'en a plus. Nombre de cases provisoire.
const CASES_BARRE_OBJETS := 6
const LONGUE_VUE := "longue_vue"  # la divine, au maître du jeu
const LONGUE_VUE_COMMUNE := "longue_vue_commune"  # celle de chaque joueur
const PLACE_LONGUE_VUE := "longue_vue"  # emplacements.json, « a_part »

## Le héros la tient, ou l'a rangée. Jamais enregistré : une partie se reprend l'arme en main.
signal longue_vue_change
var longue_vue_en_main := false
var longue_vue_raison := ""  # pourquoi elle vient d'être rangée sans son geste ; "" : c'est lui
var _longue_vue_retenue := {}  # voir retenir_la_longue_vue()
## La partie relue la tenait à la place de l'arme : butin_joueur.gd le dit une fois.
var longue_vue_deplacee := false
signal barre_change
var barre_objets: Array = _barre_lue([])
## Son loup (loup_de_la_carte.gd) : {"sorte", "vie", "couche", "lieu"}, {} sans lui. Il
## appartient à la partie : la mort qui fait tout perdre l'emporte.
var compagnon := {}
## Son œuf, puis son dragon (oeuf_de_la_carte.gd) : {"etape", "reste_s", "feu"}, {} sans
## lui. Il appartient à la partie : la mort qui fait tout perdre l'emporte.
var dragon := {}

## Les cadeaux de départ déjà donnés dans cette partie ("fournis", butin.json) :
## chacun ne l'est qu'une fois (butin_joueur.gd). null : sauvegarde d'avant cette note.
var cadeaux = []

## Butin sans hasard (gains_fixes.gd) : les sources déjà gagnées par ce héros, et ses
## victoires sur des ennemis ordinaires (une potion toutes les N).
var gains_fixes: Array = []
var victoires_ordinaires := 0


func _init() -> void:
	personnage = Personnage.depuis_classe("Héros", Personnage.CLASSE_PAR_DEFAUT)
	talents = Talents.new(personnage)
	talents.points_remis.connect(_noter_talents_remis)
	inventaire = Inventaire.new()
	Sacs.ranger_plus_tard(self)  # la taille du sac, avec le compte
	quetes = GestionnaireQuetes.new()
	marchand = Marchand.new()
	# Différé : en changeant d'arme, un objet n'est un instant nulle part.
	var oublier := func() -> void: oublier_equipements_perdus.call_deferred()
	inventaire.change.connect(oublier)
	personnage.equipement.change.connect(oublier)
	personnage.pv_change.connect(func(pv: int, _pv_max: int) -> void:
		if pv <= 0:
			personnage.effets.vider())
	assaut = Assaut.new()
	ameliorations = Ameliorations.new(self)
	add_child(ameliorations)
	personnage.equipement.change.connect(func() -> void:
		_equipement_change = true
		prevoir_le_style())
	personnage.niveau_change.connect(prevoir_le_style.unbind(1))
	ameliorations.change.connect(prevoir_le_style)
	# Un point mis dans l'arbre refait la barre : les styles reprennent la leur.
	talents.change.connect(func() -> void:
		if Talents.actif():
			prevoir_le_style())


# --- Styles (système « styles », #239) ----------------------------------------

## Refait la barre et les maximums à la fin de l'image : changer de tenue passe un
## instant par « rien au torse », il ne faut pas y réagir.
func prevoir_le_style() -> void:
	if _style_prevu:
		return
	_style_prevu = true
	actualiser_le_style.call_deferred()


func actualiser_le_style() -> void:
	_style_prevu = false
	if not Styles.actif():
		return
	if Styles.style_de(personnage.equipement) != "":
		tenue_trouvee = true
	personnage.sorts.remplacer(Styles.barre(self))
	_annoncer_les_sorts()
	_barre_des_styles = true
	personnage.definir_maximums_en_plus(roundi(Styles.valeur(self, "vie_max", 0.0)),
		1.0 + float(Styles.reglages()["bisou_part_de_vie"]) * bisous,
		Styles.valeur(self, "mana_max", 1.0), _equipement_change)
	personnage.definir_part_experience(Styles.valeur(self, "experience", 1.0))
	personnage.definir_critique(Styles.valeur(self, "critique", 0.0))
	Styles.retenir_la_vue(self)
	_equipement_change = false
	style_change.emit()


func _annoncer_les_sorts() -> void:
	var appris := Styles.barre(self).filter(func(id: String) -> bool: return id != "")
	if sorts_vus == null:
		sorts_vus = appris
		return
	var nouveaux := appris.filter(func(id: String) -> bool: return not id in sorts_vus)
	sorts_vus.append_array(nouveaux)
	# Le coup de base d'une autre arme n'est pas une nouveauté.
	nouveaux = nouveaux.filter(func(id: String) -> bool: return not Styles.est_un_coup_de_base(id))
	if not nouveaux.is_empty():
		sorts_nouveaux.emit(nouveaux)


## Les sorts seront annoncés de nouveau, sauf ceux qu'il a en ce moment.
func oublier_les_sorts_vus() -> void:
	sorts_vus = null
	actualiser_le_style()


## L'arme d'une partie neuve, une seule fois. Sans effet sans le système.
func donner_le_depart() -> void:
	if not Styles.actif():
		return
	if not _depart_donne:
		_depart_donne = true
		if personnage.equipement.obtenir("arme") == "":
			var arme: String = Styles.reglages()["arme_de_depart"]
			personnage.equipement.equiper_objet("arme", arme)
			JournalObjets.noter({arme: 1}, "arme de départ")
	actualiser_le_style()


## Un baiser de Maëlle.
func recevoir_un_bisou() -> void:
	bisous += 1
	prevoir_le_style()


## Ce que la mort efface en plus de l'équipement : cartes, bisous, style.
func perdre_le_style() -> void:
	if not Styles.actif():
		return
	bisous = 0
	tenue_trouvee = false
	_depart_donne = false
	sorts_vus = null
	ameliorations.reinitialiser()
	donner_le_depart()


## Ce que lance vraiment la case du sort [param id] : l'arme tenue peut changer
## la capacité (un tir), et les talents l'améliorent. {} : rien. Sa force vient de son
## pourcentage (force_des_sorts.gd).
func capacite(id: String) -> Dictionary:
	var fiche := Catalogue.capacite_selon_arme(id, personnage.equipement.obtenir("arme"))
	return talents.capacite(ForceDesSorts.appliquer(fiche, base_automatique(), colonne_de_l_arme()))


## L'attaque automatique du héros : ce que retire un coup entier de l'arme en main, avec
## équipement, niveau, talents et potion, avant le critique. LE seul endroit où elle se
## lit : la force des sorts, leur info-bulle et les outils d'essai partent d'ici.
## Un seul coup partout, tel qu'il s'affiche : boss ou squelette (force_des_sorts.json).
func attaque_automatique() -> int:
	return attaque_fixee if attaque_fixee > 0 else _vraie_attaque()


# Celle de son arme et de son niveau, même quand /degats en fixe une autre.
func _vraie_attaque() -> int:
	var part := 1.0 if tire() else Catalogue.part_de_l_arme(personnage.equipement.obtenir("arme"))
	var bonus := personnage.bonus_de_degats()
	var id := personnage.caracteristique_de({})
	if not ForceDesSorts.actif():
		return personnage.degats_portes(roundi(base_automatique() * part), bonus, id)
	# Sa base n'est pas un nombre entier : comptée sur 1000, elle ne perd rien à l'arrondi.
	return roundi(personnage.degats_portes(1000, bonus, id) / 1000.0 * base_automatique() * part \
		* ForceDesSorts.coup_entier(colonne_de_l_arme()))


## Sa base, avant le niveau et l'arme. [param avec_talents] : Œil d'aigle ou Bras sûr compris.
func base_automatique(avec_talents := true) -> float:
	var qui_tire := tire()
	var base := ForceDesSorts.attaque(colonne_de_l_arme()) if ForceDesSorts.actif() \
		else Catalogue.reglage("auto_attaque_degats_distance" if qui_tire else "auto_attaque_degats")
	return talents.valeur("tir_auto.degats" if qui_tire else "frappe_auto.degats", base) if avec_talents else base


## Sa colonne dans force_des_sorts.json.
func colonne_de_l_arme() -> String:
	return ForceDesSorts.colonne(personnage.equipement.obtenir("arme"), tire())


## Vrai si l'arme en main tire. Le bâton, lui, frappe.
func tire() -> bool:
	return Catalogue.capacite_selon_arme("coup_rapide", personnage.equipement.obtenir("arme")).get("id", "") == "tir_rapide"


## Ce que retire un coup de [param capacite], de base [param base], avant le critique.
## [param bonus] : les dégâts de l'arme. Attaque fixée : la même part de cette attaque-là.
func degats_du_sort(base: int, capacite: Dictionary, bonus: int) -> int:
	if attaque_fixee > 0:
		return roundi(float(base) * attaque_fixee / (base_automatique() * float(capacite.get("part_arme", 1.0))))
	# Un sort est une part de l'attaque : la même caractéristique compte pour les deux.
	return personnage.degats_portes(base, bonus, personnage.caracteristique_de({} if ForceDesSorts.actif() else capacite))


## [param degats] calculés sur la vraie force du héros sans passer par degats_du_sort() (un coup
## ultime, un choc, la morsure du loup) : la même part de l'attaque fixée par /degats. Rien ne
## change tant qu'elle ne l'est pas.
func suivre_l_attaque(degats: float) -> float:
	return degats if attaque_fixee <= 0 else degats * attaque_fixee / maxi(_vraie_attaque(), 1)


func _process(delta: float) -> void:
	attente_potion = maxf(attente_potion - delta, 0.0)
	for id: String in attentes.keys():
		attentes[id] -= delta
		if attentes[id] <= 0.0:
			attentes.erase(id)
	personnage.avancer_effets(delta)
	attente_objet = maxf(attente_objet - delta, 0.0)


## Avant de boire cette potion : (secondes qui restent, attente entière). La sienne si
## elle en a une, sinon celle que toutes partagent.
func attente_de(objet: Dictionary) -> Vector2:
	if objet.get("attente_s", 0.0) > 0.0:
		return Vector2(attentes.get(objet["id"], 0.0), objet["attente_s"])
	return Vector2(attente_potion, float(Catalogue.reglages_butin().get("attente_potion_s", 0.0)))


func commencer_l_attente(objet: Dictionary) -> void:
	if objet.get("attente_s", 0.0) > 0.0:
		attentes[objet["id"]] = objet["attente_s"]
	else:
		attente_potion = attente_de(objet).y


## Une façon de jouer prête sa tenue : elle ne s'enlève pas et ne se range pas, sinon l'objet
## prêté finirait dans le sac, ou le sien serait perdu.
const TENUE_PRETEE := "Tenue prêtée : la tienne revient avec ton héros"


## Équipe [param id_objet] dans [param emplacement] ("anneau_2"), ou dans un
## emplacement de cette sorte ("anneau" : le premier libre, sinon celui du moins
## bon anneau). L'objet doit être présent dans l'inventaire : il en est retiré au
## profit de l'équipement.
## Si l'emplacement contenait déjà un autre objet, celui-ci retourne
## d'abord dans l'inventaire (rien n'est jamais perdu).
func equiper(emplacement: String, id_objet: String) -> bool:
	if est_une_longue_vue(id_objet):
		emplacement = PLACE_LONGUE_VUE  # jamais à la place de l'arme
	emplacement = _emplacement_a_remplir(emplacement)
	if emplacement == "":
		return false

	if personnage.equipement.obtenir(emplacement) == id_objet:
		return true  # déjà équipé : rien à faire

	if not inventaire.possede(id_objet, 1) or refus_d_equiper(id_objet) != "" \
			or personnage.equipement.est_pretee(emplacement):
		return false
	if emplacement == PLACE_LONGUE_VUE:
		tenir_la_longue_vue(false)  # l'autre ne fait peut-être pas voler : on la reprend en main

	# D'un coup : entre les deux, la vie d'un anneau remplacé serait perdue.
	var ancien := personnage.equipement.obtenir(emplacement)
	personnage.equipement.equiper_objet(emplacement, id_objet)
	if ancien != "":
		inventaire.ajouter(ancien, 1)
		_noter("retiré", ancien)
	inventaire.retirer(id_objet, 1)
	_noter("équipé", id_objet)
	if emplacement == "arme" and Catalogue.a_deux_mains(id_objet):
		desequiper("bouclier")
	if is_inside_tree() and Caracteristiques.actif():
		get_node("/root/Debug").noter("stats", ", ".join(Caracteristiques.reglage("liste").map(
			func(fiche: Dictionary) -> String: return "%s %s" % [
				fiche["nom"].to_lower(), Caracteristiques.en_texte(fiche, personnage.caracteristique(fiche["id"]))])))
	return true


## Pourquoi [param cle], qu'il a dans son sac, ne s'équipe pas : "" s'il le peut. Une
## arme à deux mains verrouille l'emplacement du bouclier, qui doit tenir dans le sac.
func refus_d_equiper(cle: String) -> String:
	if cle == LONGUE_VUE and not MaitreDuJeu.oui():
		return MaitreDuJeu.REFUS
	var sorte := str(Catalogue.obtenir_objet(cle).get("emplacement", ""))
	if personnage.equipement.est_pretee(sorte) and sorte != "":
		return TENUE_PRETEE
	if sorte == "bouclier" and bouclier_verrouille():
		return "Arme à deux mains : pas de bouclier"
	var bouclier := personnage.equipement.obtenir("bouclier")
	if sorte != "arme" or bouclier == "" or not Catalogue.a_deux_mains(cle):
		return ""
	# Le sac une fois l'échange fait : l'arme en sort, l'ancienne et le bouclier y vont.
	var sac := inventaire.vers_dictionnaire()
	sac[cle] = int(sac.get(cle, 0)) - 1
	if sac[cle] <= 0:
		sac.erase(cle)
	for rendu: String in [personnage.equipement.obtenir("arme"), bouclier]:
		if rendu != "":
			sac[rendu] = int(sac.get(rendu, 0)) + 1
	return "" if inventaire.places_prises(sac) <= inventaire.nombre_de_cases() \
		else "Sac plein : pas de place pour ranger ton bouclier"


## Vrai quand son arme prend les deux mains. La longue-vue, qui a sa place à elle,
## n'y change rien.
func bouclier_verrouille() -> bool:
	return Catalogue.a_deux_mains(personnage.arme_de_combat())


## Ce qui changerait en équipant [param cle] : {} s'il n'y a rien à comparer, sinon
## "ecarts" (voir Caracteristiques.ecarts()) et "arme", le nom de celle qu'il aurait
## alors en main.
func comparer(cle: String) -> Dictionary:
	var sorte := str(Catalogue.obtenir_objet(cle).get("emplacement", ""))
	if not Caracteristiques.actif() or not Butin.a_un_niveau(cle) or Equipement.emplacements_pour(sorte).is_empty():
		return {}
	var portes := {}
	for place: String in Equipement.emplacements():
		portes[place] = personnage.equipement.obtenir(place)
	portes["arme"] = personnage.arme_de_combat()
	var place := _emplacement_a_remplir(sorte)
	if portes[place] == cle or place == "bouclier" and bouclier_verrouille():
		return {}
	var avant := personnage.bilan()
	portes[place] = cle
	if place == "arme" and Catalogue.a_deux_mains(cle):
		portes["bouclier"] = ""  # ce qu'il perd compte dans la comparaison
	return {
		"ecarts": Caracteristiques.ecarts(avant, personnage.caracteristiques.bilan(personnage, portes.values())),
		"arme": Catalogue.obtenir_objet(portes["arme"]).get("nom", "mains nues"),
	}


# "" si cette carte n'a pas d'emplacement pour ça.
func _emplacement_a_remplir(sorte: String) -> String:
	if Equipement.emplacements().has(sorte) or Equipement.a_part(sorte):
		return sorte
	var places := Equipement.emplacements_pour(sorte)
	if places.is_empty():
		push_warning("joueur.gd : emplacement inconnu '%s'" % sorte)
		return ""
	# Un emplacement vide a une force de 0 : il passe avant les autres.
	var force := func(place: String) -> float: return Butin.cote(self, personnage.equipement.obtenir(place))
	return places.reduce(func(a: String, b: String) -> String:
		return b if force.call(b) < force.call(a) else a)


## Déséquipe [param emplacement] et rend l'objet à l'inventaire.
## Renvoie false si l'emplacement était déjà vide.
func desequiper(emplacement: String) -> bool:
	if personnage.equipement.est_pretee(emplacement):
		return false
	if emplacement == PLACE_LONGUE_VUE:
		tenir_la_longue_vue(false)
	var id_objet := personnage.equipement.retirer_objet(emplacement)
	if id_objet == "":
		return false
	inventaire.ajouter(id_objet, 1)
	_noter("retiré", id_objet)
	return true


## Tout ce qui s'équipe, porté ou dans le sac : clé -> quantité.
func equipements() -> Dictionary:
	var tous := {}
	for id_objet: String in inventaire.vers_dictionnaire():
		if str(Catalogue.obtenir_objet(id_objet).get("emplacement", "")) != "":
			tous[id_objet] = inventaire.compter(id_objet)
	for id_objet: String in personnage.equipement.vers_dictionnaire().values():
		tous[id_objet] = int(tous.get(id_objet, 0)) + 1
	return tous


## Prend la longue-vue en main, l'arme au dos, ou la range. L'arme reste équipée, avec tout
## ce qu'elle donne. Faux si rien ne change : pas de longue-vue à sa place, héros mort.
## [param raison] : ce qui la range à sa place à lui (« Tu attaques ») ; longue_vue.gd le lui dit.
func tenir_la_longue_vue(oui: bool, raison := "") -> bool:
	oui = oui and personnage.est_vivant() and Equipement.a_part(PLACE_LONGUE_VUE) \
		and personnage.equipement.obtenir(PLACE_LONGUE_VUE) != ""
	if oui == longue_vue_en_main:
		return false
	longue_vue_en_main = oui
	longue_vue_raison = raison
	longue_vue_change.emit()
	return true


## La prend en main, où qu'elle soit : à sa place, ou dans le sac, d'où elle va d'abord à sa
## place. [param cle] : laquelle des deux ; "" : celle qui est à sa place, sinon celle du sac, sinon
## la sienne lui revient. Faux s'il ne peut rien tenir.
func prendre_la_longue_vue(cle := "") -> bool:
	if cle == "":
		cle = longue_vue_portee() if longue_vue_portee() != "" else longue_vue_du_sac()
	if cle == "":
		cle = _rappeler_la_longue_vue()
	return cle != "" and personnage.est_vivant() and equiper(PLACE_LONGUE_VUE, cle) and tenir_la_longue_vue(true)


# Ni portée, ni au sac : la sienne revient du coffre, ou une autre si elle n'est plus nulle part. Il
# en a donc toujours une à prendre, sac plein compris : elle va droit à sa place. Celle qu'un maître
# du jeu a jetée au sol y reste ; un joueur ne jette pas la sienne.
func _rappeler_la_longue_vue() -> String:
	if not is_inside_tree() or not personnage.est_vivant() or not Equipement.a_part(PLACE_LONGUE_VUE):
		return ""
	var sienne := sa_longue_vue()
	var sauvegarde := get_node("/root/Sauvegarde")
	if sauvegarde.au_sol.any(func(fiche: Dictionary) -> bool: return fiche["cle"] == sienne):
		return ""
	var du_coffre: bool = sauvegarde.coffre.retirer(sienne)
	inventaire.ajouter(sienne)
	get_node("/root/Debug").noter("longue_vue", "rappelée, %s : %s" % [sienne, "elle était au coffre" if du_coffre else "elle n'était plus nulle part"])
	_noter("reçu", sienne, 1, "rappelée par sa touche")
	return sienne


## Le geste de tout le monde (V, sa case de la barre, un clic sur elle, /longue_vue) : en main,
## elle se range ; sinon, il la prend. Faux si rien ne change.
func basculer_la_longue_vue(cle := "") -> bool:
	if longue_vue_en_main and cle in ["", longue_vue_portee()]:
		return tenir_la_longue_vue(false)
	return prendre_la_longue_vue(cle)


# Le sac et la barre s'en vont : une autre partie se lit, ou la carte se ferme. Ce qui est déjà
# retenu reste : on passe ici plusieurs fois avant de lire la partie suivante (accueil.gd), le sac
# déjà vide ou les objets de la carte déjà oubliés.
func retenir_la_longue_vue() -> void:
	var case := barre_objets.find_custom(func(cle: String) -> bool: return cle != "" and est_une_longue_vue(cle))
	if longue_vue_en_main:
		_longue_vue_retenue["en_main"] = true
	if case >= 0:
		_longue_vue_retenue["case"] = case


## Dans la partie qu'on vient de lire (une autre carte, un essai de combat fini, la partie rouverte),
## la longue-vue retrouve sa case, si elle est libre, et la main si elle y était. Sans longue-vue dans
## cette partie, ou sur une carte qui n'en a pas, ce sera pour la suivante. Vrai si elle est en main.
func reprendre_la_longue_vue() -> bool:
	var avant := _longue_vue_retenue
	var sienne := longue_vue_portee() if longue_vue_portee() != "" else longue_vue_du_sac()
	if avant.is_empty() or sienne == "" or not Equipement.a_part(PLACE_LONGUE_VUE):
		return false
	_longue_vue_retenue = {}
	var case: int = avant.get("case", -1)
	if case >= 0 and barre_objets[case] == "" and not barre_objets.has(sienne):
		poser_dans_barre(case, sienne)
	return avant.get("en_main", false) and prendre_la_longue_vue()


# Elle a sa place depuis le 29/12. Avant, elle prenait celle de l'arme, et l'arme attendait
# dans le sac : chacune retrouve la sienne. [param a_sa_place] : laquelle remettre à sa
# place, "" pour aucune ; voir vers_dictionnaire().
func _placer_la_longue_vue(a_sa_place: String) -> void:
	var portes := personnage.equipement
	longue_vue_deplacee = false
	var tenue := portes.obtenir("arme")
	if est_une_longue_vue(tenue):
		portes.retirer_objet("arme")
		var arme := personnage.arme_rangee
		if arme != "" and inventaire.retirer(arme, 1):
			portes.equiper_objet("arme", arme)
		inventaire.ajouter(tenue, 1)
		a_sa_place = tenue
		longue_vue_deplacee = Equipement.a_part(PLACE_LONGUE_VUE)
	personnage.arme_rangee = ""
	if est_une_longue_vue(a_sa_place) and Equipement.a_part(PLACE_LONGUE_VUE) and inventaire.retirer(a_sa_place, 1):
		portes.equiper_objet(PLACE_LONGUE_VUE, a_sa_place)


## La divine ("longue_vue") ou celle du marchand ("longue_vue_commune") : même place, une à la fois.
static func est_une_longue_vue(cle: String) -> bool:
	return Catalogue.obtenir_objet(cle).get("emplacement", "") == PLACE_LONGUE_VUE


## Celle que le jeu lui donne : la divine au maître du jeu, la simple à tous les autres.
static func sa_longue_vue() -> String:
	return LONGUE_VUE if MaitreDuJeu.oui() else LONGUE_VUE_COMMUNE


## Pourquoi un joueur n'achète pas [param cle] : il a déjà une longue-vue, portée, au sac ou au
## coffre, et elle ne se revendrait pas. "" s'il le peut.
func refus_d_acheter(cle: String) -> String:
	if not est_une_longue_vue(cle) or MaitreDuJeu.oui():
		return ""
	var au_coffre: bool = is_inside_tree() and get_node("/root/Sauvegarde").coffre.possede(cle)
	return "Tu as déjà une longue-vue." if au_coffre or longue_vue_portee() != "" or longue_vue_du_sac() != "" else ""


## Celle qui est à sa place, "" sinon.
func longue_vue_portee() -> String:
	return personnage.equipement.obtenir(PLACE_LONGUE_VUE)


## Celle du sac, la sienne d'abord (sa_longue_vue()) ; "" s'il n'y en a pas qu'il puisse prendre.
func longue_vue_du_sac() -> String:
	if inventaire.possede(sa_longue_vue()):
		return sa_longue_vue()
	for cle: String in inventaire.vers_dictionnaire():
		if est_une_longue_vue(cle) and refus_d_equiper(cle) == "":
			return cle
	return ""


## La cote (Butin.cote) qu'un objet de cette sorte doit dépasser pour lui servir :
## celle du meilleur qu'il a, porté, dans le sac ou au coffre personnel. Avec deux
## emplacements (les anneaux), celle du deuxième. 0 s'il lui en manque un.
func meilleure_force(sorte: String) -> float:
	return meilleures_forces().get(sorte, 0)


## La même chose pour toutes les sortes, {sorte: cote}, en lisant le sac une fois.
func meilleures_forces() -> Dictionary:
	var forces := {}  # sorte -> cote de chaque objet ; 0 pour un emplacement vide
	var places := {}
	for emplacement: Dictionary in Catalogue.lister_emplacements():
		var sorte: String = emplacement["accepte"]
		places[sorte] = places.get(sorte, 0) + 1
		forces.get_or_add(sorte, []).append(Butin.cote(self, personnage.equipement.a_lui(emplacement["id"])))
	var ranges := [inventaire.vers_dictionnaire()]
	if is_inside_tree() and has_node("/root/Sauvegarde"):
		ranges.append(get_node("/root/Sauvegarde").coffre.vers_dictionnaire())
	for contenu: Dictionary in ranges:
		for cle: String in contenu:
			var sorte := str(Catalogue.obtenir_objet(cle).get("emplacement", ""))
			for i in mini(contenu[cle], places.get(sorte, 0)):
				forces[sorte].append(Butin.cote(self, cle))
	for sorte: String in forces:
		forces[sorte].sort()
		forces[sorte] = forces[sorte][-places[sorte]]
	return forces


## Perd tout ce qui s'équipe, porté, dans le sac ou à racheter chez le marchand,
## et repart avec ce qu'a un joueur neuf. Or, consommables, outils et quêtes restent.
func perdre_l_equipement() -> void:
	if not Styles.actif():  # avec les styles, ce qui a été vendu se rachète encore
		var ventes := marchand.rachats
		marchand.oublier_l_equipement()
		for vente: Dictionary in ventes:
			if not marchand.rachats.has(vente):
				_noter("perdu", vente["cle"], vente["quantite"], "n'est plus à racheter")
	if personnage.equipement.obtenir(PLACE_LONGUE_VUE) != "":
		tenir_la_longue_vue(false, "Équipement perdu")
		desequiper(PLACE_LONGUE_VUE)
	for emplacement in personnage.equipement.vers_dictionnaire():
		_noter("perdu", personnage.equipement.retirer_objet(emplacement))
	var sac := inventaire.vers_dictionnaire()
	for id_objet: String in sac:
		if str(Catalogue.obtenir_objet(id_objet).get("emplacement", "")) != "" and not est_une_longue_vue(id_objet):
			inventaire.retirer(id_objet, sac[id_objet])
			_noter("perdu", id_objet, sac[id_objet])
	var neuf: Node = (get_script() as GDScript).new()
	for emplacement: String in neuf.personnage.equipement.vers_dictionnaire():
		personnage.equipement.equiper_objet(emplacement, neuf.personnage.equipement.obtenir(emplacement))
		_noter("reçu", personnage.equipement.obtenir(emplacement), 1, "équipement de départ")
	var depart: Dictionary = neuf.inventaire.vers_dictionnaire()
	for id_objet: String in depart:
		if str(Catalogue.obtenir_objet(id_objet).get("emplacement", "")) != "":
			inventaire.ajouter(id_objet, depart[id_objet])
			_noter("reçu", id_objet, depart[id_objet], "équipement de départ")
	neuf.free()


# Fichier de partie. Les exemplaires des tests, hors de l'arbre, n'y écrivent pas.
func _noter(quoi: String, cle: String, quantite := 1, suite := "") -> void:
	if cle != "" and is_inside_tree():
		get_node("/root/Debug").noter_objet(quoi, cle, quantite, suite)


func _noter_talents_remis(nombre: int) -> void:
	if is_inside_tree():
		get_node("/root/Debug").noter("talents", "arbre %d remis : %d de plus, %d en attente"
			% [talents.utilise + 1, nombre, talents.points_en_attente()])


## Écrit dans le fichier de partie tout ce qu'il a, juste avant qu'il le perde.
func noter_tout_perdu() -> void:
	for cle: String in personnage.equipement.vers_dictionnaire().values():
		_noter("perdu", cle)
	var sac := inventaire.vers_dictionnaire()
	for cle: String in sac:
		_noter("perdu", cle, sac[cle])
	if larcin.corps == 0:  # sur le corps d'un voleur tué, il n'est pas perdu
		_noter("perdu", larcin.cle, 1, "emporté par le voleur")
	if inventaire.pieces > 0:
		get_node("/root/Debug").noter("butin", "perdu : " + Butin.texte_monnaie(inventaire.pieces))


## Met [param cle] dans la case (""  la vide). Un objet n'y est qu'une fois : s'il
## était ailleurs, les deux cases s'échangent.
func poser_dans_barre(case: int, cle: String) -> void:
	var ailleurs := barre_objets.find(cle) if cle != "" else -1
	if ailleurs >= 0:
		barre_objets[ailleurs] = barre_objets[case]
	barre_objets[case] = cle
	barre_change.emit()


func echanger_cases_barre(une: int, autre: int) -> void:
	var cle: String = barre_objets[une]
	barre_objets[une] = barre_objets[autre]
	barre_objets[autre] = cle
	barre_change.emit()


## Un équipement perdu (mort, vente) libère sa case : ni dans le sac ni porté.
## Une potion épuisée garde la sienne.
func oublier_equipements_perdus() -> void:
	for i in CASES_BARRE_OBJETS:
		var cle: String = barre_objets[i]
		if cle == "" or inventaire.possede(cle):
			continue
		var emplacement := str(Catalogue.obtenir_objet(cle).get("emplacement", ""))
		if emplacement != "" and not personnage.equipement.vers_dictionnaire().values().has(cle):
			barre_objets[i] = ""
			barre_change.emit()


# Une sauvegarde ancienne n'a pas de barre ; une abîmée ne casse rien.
static func _barre_lue(donnees) -> Array:
	var barre: Array = []
	for i in CASES_BARRE_OBJETS:
		var cle = donnees[i] if typeof(donnees) == TYPE_ARRAY and i < donnees.size() else ""
		barre.append(cle if typeof(cle) == TYPE_STRING else "")
	return barre


# La partie quittée pendant la fuite du voleur : il n'existe plus, l'objet revient. Après
# le sac et le marchand : il va dans l'un ou dans l'autre.
func _reprendre_le_larcin(donnees) -> void:
	larcin.charger_dictionnaire(donnees if donnees is Dictionary else {})
	if larcin.est_vide():
		return
	var rendu := larcin.rendre(self)
	_noter("rendu", rendu["cle"], 1, "partie quittée pendant la fuite du voleur, au " + rendu["ou"])


## Redevient un joueur neuf, sans changer d'objets (leurs abonnés restent).
func reinitialiser() -> void:
	var neuf: Node = (get_script() as GDScript).new()
	charger_dictionnaire(neuf.vers_dictionnaire())
	neuf.free()


## Relit ses capacités après un changement de réglages du Catalogue.
func relire_donnees() -> void:
	charger_dictionnaire(vers_dictionnaire())


# Abîmé dans le fichier, il redevient un loup debout et en pleine forme.
static func _compagnon_lu(lu) -> Dictionary:
	if not lu is Dictionary or lu.get("sorte") != "loup":
		return {}
	var vie = lu.get("vie")
	var propre := {"sorte": "loup", "vie": clampf(vie, 0.0, 1.0) if vie is float or vie is int else 1.0,
		"couche": lu.get("couche") is bool and lu["couche"]}
	var lieu = lu.get("lieu")
	if lieu is Array and lieu.size() == 3 and lieu.all(func(v) -> bool: return (v is float or v is int) and absf(v) < 10000.0):
		propre["lieu"] = lieu.duplicate()
	for temps: String in ["nourri_s", "faim_dans_s"]:  # le loup nourri (loup.gd)
		var lu_temps = lu.get(temps)
		if (lu_temps is float or lu_temps is int) and lu_temps >= 0.0 and lu_temps < 86400.0:
			propre[temps] = float(lu_temps)
	return propre


# Une étape inconnue : pas de dragon. Un temps abîmé : l'étape reprend du début.
static func _dragon_lu(lu) -> Dictionary:
	if not lu is Dictionary or not lu.get("etape") in ["porte", "couve", "petit", "grand"]:
		return {}
	var propre := {"etape": lu["etape"]}
	for champ: String in ["reste_s", "feu"]:
		var valeur = lu.get(champ)
		if (valeur is float or valeur is int) and is_finite(valeur) and valeur >= 0.0:
			propre[champ] = float(valeur)
	return propre


## Tout ce qui décrit le joueur, prêt à être sérialisé par sauvegarde.gd.
func vers_dictionnaire() -> Dictionary:
	var donnees := {
		"personnage": personnage.vers_dictionnaire(),
		"inventaire": inventaire.vers_dictionnaire(),
		"pieces": inventaire.pieces,
		"quetes": quetes.vers_dictionnaire(),
		"marchand": marchand.vers_dictionnaire(),
		"vague": vague,
		"barre_objets": barre_objets.duplicate(),
		"talents": talents.vers_dictionnaire(),
		"ameliorations": ameliorations.vers_dictionnaire(),
		"style": {"depart_donne": _depart_donne, "tenue_trouvee": tenue_trouvee, "bisous": bisous,
			"recompenses_dues": recompenses_dues, "barre": _barre_des_styles},
	}
	# Écrite dans le sac, avec un mot pour la remettre à sa place : une version du jeu qui
	# ne connaît pas cet emplacement l'aurait perdue.
	var longue_vue: String = donnees["personnage"]["equipement"].get(PLACE_LONGUE_VUE, "")
	if longue_vue != "":
		donnees["personnage"]["equipement"].erase(PLACE_LONGUE_VUE)
		donnees["inventaire"][longue_vue] = int(donnees["inventaire"].get(longue_vue, 0)) + 1
		donnees["longue_vue_a_sa_place"] = longue_vue
	if Assaut.actif():
		donnees["assaut"] = assaut.vers_dictionnaire()
	if not rangements.is_empty():
		donnees["rangements"] = rangements.duplicate(true)
	if not larcin.est_vide():
		donnees["larcin"] = larcin.vers_dictionnaire()
	if cadeaux != null:
		donnees["cadeaux"] = cadeaux.duplicate()
	GainsFixes.ecrire(self, donnees)
	if not compagnon.is_empty():
		donnees["compagnon"] = compagnon.duplicate(true)
	if not dragon.is_empty():
		donnees["dragon"] = dragon.duplicate(true)
	if sorts_vus != null:
		donnees["style"]["sorts_vus"] = sorts_vus.duplicate()
	if not inventaire.proteges.is_empty():
		donnees["proteges"] = inventaire.proteges.duplicate()
	if not attentes.is_empty():
		donnees["attentes"] = attentes.duplicate()
	var combat: Dictionary = lire_le_combat.call() if lire_le_combat.is_valid() else combat_a_reprendre
	if not combat.is_empty():
		donnees["combat"] = combat.duplicate(true)
	if not histoire.faits.is_empty() or not histoire.compteurs.is_empty():
		donnees["histoire"] = histoire.vers_dictionnaire()
	return donnees


func charger_dictionnaire(donnees: Dictionary) -> void:
	retenir_la_longue_vue()
	tenir_la_longue_vue(false)  # avant sa vie : une partie moins en forme passerait pour un coup reçu
	personnage.immortel = false  # jamais d'un personnage à l'autre
	compagnon = _compagnon_lu(donnees.get("compagnon"))
	dragon = _dragon_lu(donnees.get("dragon"))
	var donnees_personnage = donnees.get("personnage", {})
	talents.commencer_le_chargement()
	if typeof(donnees_personnage) == TYPE_DICTIONARY:
		if is_inside_tree():
			get_node("/root/Debug").annoncer_soin(personnage, "partie chargée")
		# De quoi réparer une barre abîmée, même ordre, mêmes cases (carnet_sorts.gd, reparer()).
		var lus: Array = RangementSorts.lire(donnees.get("rangements"))
		personnage.sorts.modele = lus[0]["barre"] if not lus.is_empty() else []
		personnage.sorts.remis = []
		personnage.charger_dictionnaire(donnees_personnage)
		_remis_a_l_ouverture = personnage.sorts.remis
	else:
		donnees_personnage = {}
	var donnees_talents = donnees.get("talents", {})
	var donnees_sorts = donnees_personnage.get("sorts")
	var sus = donnees_sorts.get("connus") if donnees_sorts is Dictionary else null
	talents.charger_dictionnaire(donnees_talents if typeof(donnees_talents) == TYPE_DICTIONARY else {},
		sus if sus is Array else [])
	# Relues avant les talents qui relèvent les maximums : elles ont pu être rognées.
	personnage.definir_pv(maxi(personnage.obtenir_pv(), int(donnees_personnage.get("points_de_vie", 0))))
	personnage.definir_mana(maxi(personnage.obtenir_mana(), int(donnees_personnage.get("mana", 0))))

	# Deux clés ont pu devenir la même (niveau ramené au maximum, sauvegarde.gd).
	inventaire.proteges = []
	var proteges = donnees.get("proteges")
	for cle in proteges if proteges is Array else []:
		if cle is String and cle != "" and not cle in inventaire.proteges:
			inventaire.proteges.append(cle)

	var donnees_inventaire = donnees.get("inventaire", {})
	if typeof(donnees_inventaire) == TYPE_DICTIONARY:
		inventaire.charger_dictionnaire(donnees_inventaire)
	var a_sa_place = donnees.get("longue_vue_a_sa_place", "")  # « true » : écrit quand il n'y avait que la divine
	_placer_la_longue_vue(a_sa_place if a_sa_place is String else (LONGUE_VUE if a_sa_place is bool and a_sa_place else ""))
	inventaire.pieces = maxi(int(donnees.get("pieces", 0)), 0)
	vague = maxi(int(donnees.get("vague", 0)), 0)
	attente_potion = 0.0
	attentes = {}
	var relues = donnees.get("attentes")
	for id: String in relues if relues is Dictionary else {}:
		var reste := minf(float(relues[id]), Catalogue.obtenir_objet(id).get("attente_s", 0.0))
		if reste > 0.0:
			attentes[id] = reste
	var combat = donnees.get("combat")
	combat_a_reprendre = combat.duplicate(true) if combat is Dictionary else {}
	personnage.effets.vider()
	attente_objet = 0.0
	barre_objets = _barre_lue(donnees.get("barre_objets"))
	oublier_equipements_perdus()
	barre_change.emit()

	var recus = donnees.get("cadeaux")
	cadeaux = recus.duplicate() if recus is Array else null
	GainsFixes.lire(self, donnees)

	var donnees_quetes = donnees.get("quetes", {})
	if typeof(donnees_quetes) == TYPE_DICTIONARY:
		quetes.charger_dictionnaire(donnees_quetes)
	histoire.charger_dictionnaire(donnees.get("histoire"))  # absente : un héros neuf

	var donnees_marchand = donnees.get("marchand", {})
	marchand.charger_dictionnaire(donnees_marchand if typeof(donnees_marchand) == TYPE_DICTIONARY else {})
	_reprendre_le_larcin(donnees.get("larcin"))
	rangements = RangementSorts.lire(donnees.get("rangements"))

	var donnees_assaut = donnees.get("assaut", {})
	assaut.charger_dictionnaire(donnees_assaut if typeof(donnees_assaut) == TYPE_DICTIONARY else {})

	var donnees_style = donnees.get("style", {})
	if typeof(donnees_style) != TYPE_DICTIONARY:
		donnees_style = {}
	_depart_donne = bool(donnees_style.get("depart_donne", false))
	tenue_trouvee = bool(donnees_style.get("tenue_trouvee", false))
	bisous = maxi(int(donnees_style.get("bisous", 0)), 0)
	recompenses_dues = maxi(int(donnees_style.get("recompenses_dues", 0)), 0)
	var vus = donnees_style.get("sorts_vus")
	sorts_vus = vus.duplicate() if vus is Array else null
	_barre_des_styles = false
	if bool(donnees_style.get("barre", false)) and not Styles.actif():
		# Les styles ont été coupés depuis : leurs coups ne feraient plus rien.
		personnage.reprendre_les_capacites_de_classe()
		# Sur une carte à arbre de talents, c'est lui qui dit lesquelles il connaît.
		talents.charger_dictionnaire(donnees_talents if typeof(donnees_talents) == TYPE_DICTIONARY else {})
	var donnees_ameliorations = donnees.get("ameliorations", {})
	ameliorations.charger_dictionnaire(donnees_ameliorations if typeof(donnees_ameliorations) == TYPE_DICTIONARY else {})
	# Tout de suite : la vie et la mana relues dépendent de la tenue, des cartes et
	# des bisous, connus seulement maintenant.
	actualiser_le_style()
	reprendre_la_longue_vue()
	_reparer_la_barre()


# Une barre vide ou trouée alors que des sorts sont appris (une barre prêtée a pu l'abîmer) :
# elle est remise, depuis sa dernière bonne copie ou le plus ancien rangement (/barre).
func _reparer_la_barre() -> void:
	var remis: Array = _remis_a_l_ouverture
	_remis_a_l_ouverture = []
	if remis.is_empty():
		return
	personnage.sorts.combler()
	talents.barre_remise = true
	talents.change.emit()  # l'annonce le dit
	if is_inside_tree():
		get_node("/root/Debug").noter("sorts", "barre remise à l'ouverture (%s) : %s" % [", ".join(remis),
			", ".join(personnage.sorts.barre_a_lui().map(func(id: String) -> String: return id if id != "" else "—"))])
