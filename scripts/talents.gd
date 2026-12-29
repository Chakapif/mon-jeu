extends RefCounted
## =============================================================================
## talents.gd — L'arbre de talents d'un joueur : points, branches, effets
## =============================================================================
## Porté par joueur.gd, sauvegardé avec la partie. Tout ce qui se règle est dans
## data/talents.json ; l'écran est panneau_talents.gd.
##
## Un point par niveau. La branche sans tenue (« Pour tous ») est toujours
## éveillée ; les autres dorment, points gardés, tant que leur tenue n'est pas
## portée au torse. Une rangée s'ouvre selon les points mis dans les rangées du
## dessus de sa branche.
##
## Les effets se lisent à trois endroits : capacite() rend une capacité améliorée,
## valeur() un nombre du héros ("vie_max", "vitesse"...), et permet() dit s'il sait
## une nouvelle façon de se servir d'un sort.
##
## Système "arbre_talents" éteint : aucun effet et rien n'est touché, les points
## déjà mis restent dans la partie.
##
## Une classe choisie (classes_jouables.gd) se comporte comme une tenue qu'on n'enlève
## pas : ses sorts remplacent ceux de départ, les branches à tenue dorment, points
## gardés, et elle a sa propre barre.
##
## Système "maitre_d_armes" : le joueur a plusieurs arbres, un seul à la fois. Celui
## qu'il utilise s'enregistre à chaque point mis. Tous survivent à la mort
## (sauvegarde.gd, "compte") ; les points de l'arbre utilisé se remettent alors
## d'eux-mêmes, dans le même ordre, dès qu'un niveau ou une tenue le permet. Mettre
## un point reste libre partout ; en reprendre un, ou changer d'arbre, se fait chez
## le maître d'armes.

## Points, branche éveillée ou niveau changés : tout ce qui en dépend est à relire.
signal change
## L'arbre enregistré vient de remettre tout seul ce nombre de points.
signal points_remis(nombre: int)

const SYSTEME := "arbre_talents"
const SYSTEME_MAITRE := "maitre_d_armes"
const CHEZ_LE_MAITRE := "Pour changer ses talents, il faut parler au maître d'armes, dans la cour du château"
const EMPLACEMENT_TENUE := "torse"
const ClassesJouables := preload("res://scripts/classes_jouables.gd")

## Les arbres enregistrés : un identifiant de talent par point, dans l'ordre où ils
## ont été mis. Tous les points placés sont dans l'arbre utilisé ; ses autres points
## attendent.
var arbres: Array = []
## Le numéro de l'arbre utilisé, de 0 à combien_d_arbres() - 1.
var utilise := 0
## Vrai tant que le joueur parle au maître d'armes (panneau_talents.gd).
var chez_le_maitre := false

## Les sorts que ce héros savait et qui s'apprennent maintenant ici : sa partie date
## d'avant l'arbre, ou ses points lui ont été rendus. Un sort en sort une fois
## repris, et tous quand il n'y a plus de point. Montrés par annonce_talents.gd.
var perdus: Array = []

var _personnage: Personnage
var _rangs := {}      # id du talent -> points mis
var _barres := {}     # arbre et branche à tenue (_cle_de_barre) -> barre de sorts
var _eveillee := ""   # branche à tenue éveillée
var _effets := {}     # nom -> Vector2(multiplie, ajoute)
var _permis: Array = []  # les « permet » des talents éveillés
var _charge := false  # chargement en cours : tout s'accorde à la fin


func _init(personnage: Personnage) -> void:
	_personnage = personnage
	relire_les_arbres({})
	_eveillee = _branche_de_la_tenue()
	_accorder()
	personnage.niveau_change.connect(_sur_niveau_change)
	personnage.equipement.change.connect(_sur_equipement_change)
	personnage.classe_change.connect(_sur_classe_change)


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func s_enregistre() -> bool:
	return actif() and Catalogue.systeme_actif(SYSTEME_MAITRE)


# --- Lire l'arbre -------------------------------------------------------------

func branches() -> Array:
	return Catalogue.arbre_talents().get("branches", [])


func branche(id: String) -> Dictionary:
	return _chercher(branches(), id)


## Les talents d'une branche, ou tous.
func talents(id_branche := "") -> Array:
	return Catalogue.arbre_talents().get("talents", []).filter(
		func(t: Dictionary) -> bool: return id_branche == "" or t["branche"] == id_branche)


func talent(id: String) -> Dictionary:
	return _chercher(Catalogue.arbre_talents().get("talents", []), id)


## Points à avoir mis au-dessus pour ouvrir la rangée [param palier] (1 : la première).
func points_du_palier(palier: int) -> int:
	var paliers: Array = Catalogue.arbre_talents().get("paliers", [])
	return int(paliers[palier - 1]) if palier >= 1 and palier <= paliers.size() else 0


## Faux : le sort ou l'effet n'existe pas encore, le talent ne prend pas de point.
static func est_pret(donnees: Dictionary) -> bool:
	return donnees.get("pret", true)


static func rang_max(donnees: Dictionary) -> int:
	return int(donnees.get("rangs", 1))


func rang(id: String) -> int:
	return _rangs.get(id, 0)


## Vrai si les talents de la branche agissent : pas de tenue à porter, ou portée.
func est_eveillee(id_branche: String) -> bool:
	return id_branche == _eveillee or not branche(id_branche).has("tenue")


## Les talents qui rendraient les sorts de [member perdus].
func talents_perdus() -> Array:
	return talents().filter(func(t: Dictionary) -> bool: return est_pret(t) and t.get("debloque", "") in perdus) \
		if actif() else []


## L'effet du talent au rang donné, en français.
static func texte_effet(donnees: Dictionary, au_rang: int) -> String:
	var total := 0.0
	if donnees.has("multiplie"):
		total = (float(donnees["multiplie"]) - 1.0) * 100.0 * au_rang
	else:
		total = float(donnees.get("ajoute", 0.0)) * au_rang
	var nombre := String.num(snappedf(total, 0.01)).trim_suffix(".0").replace(".", ",").replace("-", "−")
	return String(donnees["effet"]).replace("{n}", nombre)


# --- Points -------------------------------------------------------------------

func points_gagnes() -> int:
	var regles := Catalogue.arbre_talents()
	return int(regles.get("points_au_niveau_1", 0)) \
		+ int(regles.get("points_par_niveau", 0)) * (_personnage.obtenir_niveau() - 1)


## Points mis dans une branche, ou dans tout l'arbre, branches endormies comprises.
func points_mis(id_branche := "") -> int:
	return _points_avant(_rangs, id_branche, 0)


func points_restants() -> int:
	return maxi(points_gagnes() - points_mis(), 0) if actif() else 0


## Pourquoi [param id] ne peut pas recevoir un point ; "" s'il peut.
func refus(id: String) -> String:
	var donnees := talent(id)
	if donnees.is_empty() or not actif():
		return "Talent inconnu"
	if not est_pret(donnees):
		return "Bientôt : ce talent n'est pas encore dans le jeu"
	if not est_eveillee(donnees["branche"]):
		var classe := ClassesJouables.fiche(_personnage.classe_jouee)
		if not classe.is_empty():
			return "Cette branche dort tant que tu joues %s" % classe["nom"]
		return "Il faut porter : %s" % nom_de_la_tenue(donnees["branche"])
	if rang(id) >= rang_max(donnees):
		return "Déjà au maximum"
	var manque := points_du_palier(int(donnees["palier"])) \
		- _points_avant(_rangs, donnees["branche"], int(donnees["palier"]))
	if manque > 0:
		return "Encore %d point%s dans les rangées du dessus (%s)" % [
			manque, "s" if manque > 1 else "", branche(donnees["branche"])["nom"]]
	if points_restants() <= 0:
		return "Plus de point : il en vient à chaque niveau"
	return ""


## Met un point dans [param id]. Renvoie false si c'est refusé.
func mettre(id: String) -> bool:
	if refus(id) != "":
		return false
	_rangs[id] = rang(id) + 1
	_completer_l_arbre()
	_accorder()
	return true


## Pourquoi un point de [param id] ne peut pas être repris ; "" s'il peut.
func refus_de_reprise(id: String) -> String:
	if rang(id) == 0:
		return "Aucun point à reprendre ici"
	var ferme := refus_de_vider()
	if ferme != "":
		return ferme
	var apres := _rangs.duplicate()
	apres[id] -= 1
	if not _tient(apres):
		return "Une rangée du dessous a besoin de ce point"
	return ""


func reprendre(id: String) -> bool:
	if refus_de_reprise(id) != "":
		return false
	_rangs[id] -= 1
	if s_enregistre():
		var arbre: Array = arbres[utilise]
		while arbre.count(id) > _rangs[id]:
			arbre.remove_at(arbre.rfind(id))
	if _rangs[id] == 0:
		_rangs.erase(id)
	_accorder()
	return true


## Pourquoi on ne peut rien reprendre ici ; "" si on peut.
func refus_de_vider() -> String:
	if not Catalogue.arbre_talents().get("reprise", false):
		return "Les points ne se reprennent pas"
	return CHEZ_LE_MAITRE if s_enregistre() and not chez_le_maitre else ""


## Vide l'arbre utilisé : tous les points sont rendus, branches endormies et points
## en attente compris. Renvoie false si c'est refusé.
func vider() -> bool:
	if refus_de_vider() != "":
		return false
	_rangs.clear()
	if s_enregistre():
		arbres[utilise].clear()
	_accorder()
	return true


## La mort reprend les points mis. L'arbre enregistré, lui, reste.
func perdre_les_points() -> void:
	_rangs.clear()
	_accorder_et_remettre()


# --- Les arbres enregistrés ---------------------------------------------------

static func combien_d_arbres() -> int:
	return int(Catalogue.arbre_talents().get("arbres_enregistres", 1))


## Points de l'arbre [param numero], placés ou en attente.
func points_enregistres(numero: int) -> int:
	return arbres[numero].size()


## Points de l'arbre utilisé qui attendent un niveau, ou leur tenue.
func points_en_attente() -> int:
	return maxi(points_enregistres(utilise) - points_mis(), 0) if s_enregistre() else 0


## Pourquoi on ne peut pas passer à l'arbre [param numero] ; "" si on peut.
func refus_d_arbre(numero: int) -> String:
	if not s_enregistre() or numero < 0 or numero >= arbres.size():
		return "Arbre inconnu"
	if numero == utilise:
		return "C'est déjà l'arbre utilisé"
	return "" if chez_le_maitre else CHEZ_LE_MAITRE


## Passe à l'arbre [param numero] : ses points remplacent ceux de l'arbre utilisé,
## qui reste enregistré, et sa barre de sorts revient. Renvoie false si c'est refusé.
func utiliser(numero: int) -> bool:
	if refus_d_arbre(numero) != "":
		return false
	_barres[_cle_de_barre(_eveillee)] = _personnage.sorts.obtenir_barre()
	_rangs.clear()
	utilise = numero
	_accorder_et_remettre(_barres.get(_cle_de_barre(_eveillee), []))
	return true


## Ce que sauvegarde.gd garde dans "compte" ; {} si aucun arbre n'a de point.
func arbres_a_ecrire() -> Dictionary:
	if arbres.all(func(arbre: Array) -> bool: return arbre.is_empty()):
		return {}
	return {"utilise": utilise, "arbres": arbres.duplicate(true)}


## Relit ce que arbres_a_ecrire() a donné ; {} : que des arbres vides. Un talent
## disparu ou un arbre en trop est oublié. Les points se remettent ensuite, avec
## remettre_l_arbre().
func relire_les_arbres(lu: Dictionary) -> void:
	var lus = lu.get("arbres")
	arbres = []
	for i in combien_d_arbres():
		var arbre: Array = []
		if lus is Array and i < lus.size() and lus[i] is Array:
			for id in lus[i]:
				var connu := talent(str(id))
				if not connu.is_empty() and est_pret(connu) and arbre.count(str(id)) < rang_max(connu):
					arbre.append(str(id))
		arbres.append(arbre)
	var numero = lu.get("utilise")
	utilise = clampi(int(numero), 0, arbres.size() - 1) if numero is float or numero is int else 0


## Remet de l'arbre utilisé tout ce que les points et la tenue permettent.
func remettre_l_arbre() -> void:
	if _peut_remettre():
		_accorder_et_remettre()


func _peut_remettre() -> bool:
	return s_enregistre() and points_en_attente() > 0 and points_restants() > 0


# Accorde tout avec les points, après avoir remis ceux qui attendaient.
func _accorder_et_remettre(barre: Array = []) -> void:
	var remis := _replacer()
	_accorder(barre)
	if remis > 0:
		points_remis.emit(remis)


# Dans l'ordre enregistré. Un point que sa rangée ou sa tenue bloque est laissé de
# côté, sans retenir la suite. Renvoie combien ont été remis.
func _replacer() -> int:
	var remis := 0
	var encore := _peut_remettre()
	while encore:
		encore = false
		var vus := {}
		for id: String in arbres[utilise]:
			vus[id] = vus.get(id, 0) + 1
			if vus[id] > rang(id) and refus(id) == "":
				_rangs[id] = rang(id) + 1
				remis += 1
				encore = true  # il a pu ouvrir une rangée à un point déjà passé
	return remis


# Une barre de sorts par arbre et par tenue. Le premier arbre garde les noms des
# parties d'avant le maître d'armes. Une classe a les siennes.
func _cle_de_barre(id_branche: String, classe := _personnage.classe_jouee) -> String:
	if not ClassesJouables.fiche(classe).is_empty():
		id_branche = "classe " + classe
	return id_branche if utilise == 0 else "%d %s" % [utilise + 1, id_branche]


# Tout point placé est enregistré, même mis sans ce système. Rangées du haut
# d'abord : dans cet ordre, ils se remettent tous.
func _completer_l_arbre() -> void:
	if not s_enregistre():
		return
	var ids: Array = _rangs.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return talent(a)["palier"] < talent(b)["palier"])
	for id: String in ids:
		for i in _rangs[id] - arbres[utilise].count(id):
			arbres[utilise].append(id)


func nom_de_la_tenue(id_branche: String) -> String:
	return Catalogue.obtenir_objet(branche(id_branche).get("tenue", "")).get("nom", "?")


# --- Effets -------------------------------------------------------------------

## [param base] modifiée par les talents éveillés qui agissent sur [param nom].
func valeur(nom: String, base: float) -> float:
	var effet: Vector2 = _effets.get(nom, Vector2(1.0, 0.0))
	return base * effet.x + effet.y


## Vrai si un talent éveillé le permet (« permet » dans talents.json).
func permet(quoi: String) -> bool:
	return quoi in _permis


## La capacité [param fiche] améliorée ; la fiche du catalogue reste intacte.
## [param nom] : celui sous lequel les talents la désignent.
func capacite(fiche: Dictionary, nom := "") -> Dictionary:
	if _effets.is_empty() or fiche.is_empty():
		return fiche
	if nom == "":
		nom = fiche["id"]
	var amelioree := fiche.duplicate()
	for champ: String in fiche:
		if typeof(fiche[champ]) not in [TYPE_INT, TYPE_FLOAT]:
			continue
		var resultat := valeur("*." + champ, valeur("%s.%s" % [nom, champ], fiche[champ]))
		amelioree[champ] = roundi(resultat) if typeof(fiche[champ]) == TYPE_INT else resultat
	return amelioree


# --- Sauvegarde ---------------------------------------------------------------

func vers_dictionnaire() -> Dictionary:
	var donnees := {"rangs": _rangs.duplicate(), "barres": _barres.duplicate(true)}
	if not perdus.is_empty():
		donnees["perdus"] = perdus.duplicate()
	return donnees


## À encadrer : joueur.gd relit d'abord le personnage, dont chaque signal ferait
## sinon travailler l'ancien arbre sur la nouvelle partie.
func commencer_le_chargement() -> void:
	_charge = true


## Un talent disparu ou une rangée qui ne tient plus (données changées) : les
## points sont rendus. [param sus] : les sorts que la partie dit connus ; ceux que
## l'arbre ne rend pas sont perdus (voir [member perdus]).
func charger_dictionnaire(donnees: Dictionary, sus: Array = []) -> void:
	_charge = false
	_rangs = {}
	var lus = donnees.get("rangs")
	for id in lus if typeof(lus) == TYPE_DICTIONARY else {}:
		var connu := talent(String(id))
		var points := mini(int(lus[id]), rang_max(connu))
		if not connu.is_empty() and est_pret(connu) and points > 0:
			_rangs[String(id)] = points
	_barres = {}
	var barres = donnees.get("barres")
	for id in barres if typeof(barres) == TYPE_DICTIONARY else {}:
		if typeof(barres[id]) == TYPE_ARRAY:
			_barres[String(id)] = barres[id].map(func(sort) -> String: return str(sort))
	if not _tient(_rangs):
		_rangs = {}
	_eveillee = _branche_de_la_tenue()
	var deja = donnees.get("perdus")
	perdus = []
	for id in (deja if deja is Array else []) + sus:
		if not str(id) in perdus:
			perdus.append(str(id))
	_completer_l_arbre()
	_accorder_et_remettre()  # ne laisse dans la liste que les perdus


# --- Interne ------------------------------------------------------------------

static func _chercher(liste: Array, id: String) -> Dictionary:
	for entree: Dictionary in liste:
		if entree["id"] == id:
			return entree
	return {}


# Points mis dans une branche ("" : toutes), rangées avant [param palier]
# seulement (0 : toutes).
func _points_avant(rangs: Dictionary, id_branche: String, palier: int) -> int:
	var total := 0
	for id in rangs:
		var donnees := talent(id)
		if id_branche != "" and donnees.get("branche", "") != id_branche:
			continue
		if palier == 0 or int(donnees.get("palier", 0)) < palier:
			total += rangs[id]
	return total


# Vrai si chaque talent pris a encore assez de points au-dessus de lui.
func _tient(rangs: Dictionary) -> bool:
	return rangs.keys().all(func(id: String) -> bool:
		var donnees := talent(id)
		var palier := int(donnees["palier"])
		return rangs[id] == 0 \
			or _points_avant(rangs, donnees["branche"], palier) >= points_du_palier(palier))


func _branche_de_la_tenue() -> String:
	if not ClassesJouables.fiche(_personnage.classe_jouee).is_empty():
		return ""
	var tenue := _personnage.equipement.obtenir(EMPLACEMENT_TENUE).get_slice(":", 0)
	if tenue == "" or not actif():
		return ""
	for b: Dictionary in branches():
		if b.get("tenue", "") == tenue:
			return b["id"]
	return ""


func _sur_niveau_change(_niveau: int) -> void:
	if _charge or not actif():
		return
	if points_mis() > points_gagnes():
		_rangs.clear()
	_accorder_et_remettre()


func _sur_equipement_change() -> void:
	if _charge or not actif():
		return
	var avant := _eveillee
	_eveillee = _branche_de_la_tenue()
	if avant != _eveillee:
		_barres[_cle_de_barre(avant)] = _personnage.sorts.obtenir_barre()
		_accorder_et_remettre(_barres.get(_cle_de_barre(_eveillee), []))


func _sur_classe_change(avant: String) -> void:
	if not actif():
		return
	_barres[_cle_de_barre(_eveillee, avant)] = _personnage.sorts.obtenir_barre()
	_eveillee = _branche_de_la_tenue()
	_accorder_et_remettre(_barres.get(_cle_de_barre(_eveillee), []))


# Remet d'accord les effets, les sorts connus et la barre avec les points.
# [param barre] : celle que le joueur avait rangée pour cette branche.
func _accorder(barre: Array = []) -> void:
	_effets = {}
	_permis = []
	if not actif():
		_personnage.definir_parts_max(1.0, 1.0)
		perdus = []
		change.emit()
		return
	var classe := ClassesJouables.fiche(_personnage.classe_jouee)
	var sorts_voulus: Array = classe.get("sorts", Catalogue.arbre_talents().get("depart", [])).duplicate()
	for id: String in _rangs:
		var donnees := talent(id)
		if not est_eveillee(donnees["branche"]):
			continue
		if donnees.has("debloque"):
			sorts_voulus.append(donnees["debloque"])
		if donnees.has("permet"):
			_permis.append(donnees["permet"])
		var effet := Vector2(1.0 + (float(donnees.get("multiplie", 1.0)) - 1.0) * _rangs[id],
			float(donnees.get("ajoute", 0.0)) * _rangs[id])
		for nom: String in donnees.get("agit_sur", []):
			var deja: Vector2 = _effets.get(nom, Vector2(1.0, 0.0))
			_effets[nom] = Vector2(deja.x * effet.x, deja.y + effet.y)
	_personnage.definir_parts_max(valeur("vie_max", 1.0) * float(classe.get("part_de_vie", 1.0)),
		valeur("mana_max", 1.0))
	_personnage.sorts.connaitre_seulement(sorts_voulus, barre)
	if points_restants() == 0:
		perdus = []
	perdus = perdus.filter(func(id: String) -> bool: return not _personnage.sorts.connait(id) \
		and talents().any(func(t: Dictionary) -> bool: return est_pret(t) and t.get("debloque", "") == id))
	change.emit()
