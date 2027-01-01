extends RefCounted
## =============================================================================
## talents.gd — L'arbre de talents d'un joueur : points, choix, effets
## =============================================================================
## Porté par joueur.gd, sauvegardé avec la partie. Tout ce qui se règle est dans
## data/talents.json ; l'écran est panneau_talents.gd.
##
## Au niveau 1, il ne sait rien : son arme frappe seule. Un point tous les « niveaux_par_point »
## niveaux, communs à toutes les branches, et chacun change la façon de jouer : un sort, une
## transformation d'un sort (« demande »), ou une règle. « demande » : un talent, ou un « choix »
## (une de ses options suffit) ; une liste : l'un d'eux suffit. Des talents de même « choix »
## s'excluent : en prendre un autre remplace le premier. Les branches se mélangent, tous les
## talents appris agissent ensemble. Une rangée s'ouvre selon les points mis dans les
## rangées du dessus de sa branche.
##
## Les effets se lisent à trois endroits : capacite() rend une capacité améliorée,
## valeur() un nombre du héros ("vie_max", "vitesse"...), et permet() dit s'il sait
## une nouvelle façon de se servir d'un sort. « acquis » : les bonus que tout héros gagne
## avec ses niveaux, sans point.
##
## Changer d'avis est gratuit, partout hors combat (empeche_de_changer).
##
## Système "arbre_talents" éteint : aucun effet et rien n'est touché, les points
## déjà mis restent dans la partie.
##
## Système "maitre_d_armes" : le joueur a plusieurs arbres, un seul à la fois. Celui
## qu'il utilise s'enregistre à chaque point mis. Tous survivent à la mort
## (sauvegarde.gd, "compte") ; les points de l'arbre utilisé se remettent alors
## d'eux-mêmes, dans le même ordre, dès qu'un niveau le permet.

## Points ou niveau changés : tout ce qui en dépend est à relire.
signal change
## L'arbre enregistré vient de remettre tout seul ce nombre de points.
signal points_remis(nombre: int)

const ForceDesSorts := preload("res://scripts/force_des_sorts.gd")
const SYSTEME := "arbre_talents"
const SYSTEME_MAITRE := "maitre_d_armes"
const EN_COMBAT := "Pas en plein combat : on change ses talents au calme"

## Pour un test : la règle du jeu seule, sans ce que les niveaux ajoutent (« acquis »).
static var sans_acquis := false

## Les arbres enregistrés : un identifiant de talent par point, dans l'ordre où ils
## ont été mis. Tous les points placés sont dans l'arbre utilisé ; ses autres points
## attendent.
var arbres: Array = []
## Le numéro de l'arbre utilisé, de 0 à combien_d_arbres() - 1.
var utilise := 0
## Vrai en plein combat (posé par sorts_talents.gd) : les points mis y restent.
var en_combat := Callable()

## Les sorts que ce héros savait et qui s'apprennent maintenant ici : sa partie date
## d'avant cet arbre, ou ses points lui ont été rendus. Un sort en sort une fois
## repris, et tous quand il n'y a plus de point. Montrés par annonce_talents.gd.
var perdus: Array = []

## Ce qu'un effet du moment ajoute à une valeur (talents_arc.gd) : nom -> nombre.
var du_moment := {}

var _personnage: Personnage
var _rangs := {}      # id du talent -> 1
var _barres := {}     # arbre (_cle_de_barre) -> barre de sorts
var _places := {}     # sort rendu -> la case où il était, pour l'y remettre
var _anciens := {}    # les arbres d'une autre version, gardés tels quels
var _rendus := false  # des points d'une partie d'avant rendus : leur talent demande un sort qu'elle n'a pas
## La barre de sorts vient d'être remise à l'ouverture (joueur.gd) : l'annonce le dit, une fois.
var barre_remise := false
var _effets := {}     # nom -> Vector2(multiplie, ajoute)
var _avec_l_arme := {}  # nom -> [colonne de l'arme, Vector2] : seulement avec elle en main
var _permis: Array = []  # les « permet » des talents pris
var _remplace := {}   # « capacité.champ » -> la valeur que donne un talent pris
var _charge := false  # chargement en cours : tout s'accorde à la fin


func _init(personnage: Personnage) -> void:
	_personnage = personnage
	relire_les_arbres({})
	_accorder()
	personnage.niveau_change.connect(_sur_niveau_change)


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


## Un nombre de « reglages » du talent [param id].
func reglage(id: String, cle: String) -> float:
	return float(talent(id)["reglages"][cle])


## Points à avoir mis au-dessus pour ouvrir la rangée [param palier] (1 : la première).
func points_du_palier(palier: int, id_branche := "") -> int:
	var paliers: Array = branche(id_branche).get("paliers", Catalogue.arbre_talents().get("paliers", []))
	return int(paliers[palier - 1]) if palier >= 1 and palier <= paliers.size() else 0


## Faux : le sort ou l'effet n'existe pas encore, le talent ne prend pas de point.
static func est_pret(donnees: Dictionary) -> bool:
	return donnees.get("pret", true)


## 1 : le talent est pris.
func rang(id: String) -> int:
	return _rangs.get(id, 0)


## Ce que demande [param donnees] : des talents ou des choix, l'un d'eux suffit ([] : rien).
func demandes(donnees: Dictionary) -> Array:
	var voulu = donnees.get("demande", [])
	return [voulu] if voulu is String else voulu


# Vrai si [param rangs] tient ce que demande [param donnees] : le talent, ou une option du choix.
func _a_ce_qu_il_demande(donnees: Dictionary, rangs: Dictionary) -> bool:
	var voulus := demandes(donnees)
	return voulus.is_empty() or voulus.any(func(voulu: String) -> bool:
		# Un talent d'abord : un groupe peut porter le nom du sort qu'il transforme.
		return (rangs.has(voulu) or _de_depart(voulu)) if not talent(voulu).is_empty() \
			else rangs.keys().any(func(id: String) -> bool: return talent(id).get("choix", "") == voulu))


# Vrai si le sort que donne le talent [param id] est su dès le niveau 1 (« depart »).
func _de_depart(id: String) -> bool:
	return talent(id).get("debloque", "") in Catalogue.arbre_talents().get("depart", [])


# Ôte de [param rangs] les talents dont la demande manque ; rend leurs ids.
func _sans_ce_qui_manque(rangs: Dictionary) -> Array:
	var otes: Array = []
	var encore := true
	while encore:
		encore = false
		for id: String in rangs.keys():
			if not _a_ce_qu_il_demande(talent(id), rangs):
				rangs.erase(id)
				otes.append(id)
				encore = true
	return otes


# Le nom d'un talent ; d'un choix, le titre de talents.json.
func _nom_de_la_demande(voulu: String) -> String:
	return talent(voulu)["nom"] if not talent(voulu).is_empty() else Catalogue.arbre_talents()["choix"].get(voulu, voulu)


# Combien de « demande » il faut remonter jusqu'à un talent qui ne demande rien.
func _profondeur(donnees: Dictionary, deja := 0) -> int:
	var plus := 0
	for voulu: String in demandes(donnees):
		var siens: Array = [talent(voulu)] if not talent(voulu).is_empty() \
			else talents().filter(func(t: Dictionary) -> bool: return t.get("choix", "") == voulu)
		for t: Dictionary in siens:
			plus = maxi(plus, 1 + (_profondeur(t, deja + 1) if deja < 10 else 0))
	return plus


## Celui qui est pris parmi les talents qui excluent [param id] ; "" : aucun.
func pris_a_la_place(id: String) -> String:
	var choix: String = talent(id).get("choix", "")
	for autre: String in _rangs:
		if choix != "" and autre != id and talent(autre).get("choix", "") == choix:
			return autre
	return ""


## Les talents qui rendraient les sorts de [member perdus].
func talents_perdus() -> Array:
	return talents().filter(func(t: Dictionary) -> bool: return est_pret(t) and t.get("debloque", "") in perdus) \
		if actif() else []


## Ce héros n'a jamais joué : les sorts de sa classe, sur une carte sans arbre, ne sont pas
## des sorts perdus. Rien d'annoncé, rien de grisé dans sa barre.
func rien_a_reprendre() -> void:
	perdus = []
	_places = {}
	_rendus = false


## Vrai tant que le joueur n'a pas lu que l'arbre a changé et que ses points sont à replacer
## (annonce_talents.gd). « dit » reste avec les arbres d'avant, dans le compte.
func changement_a_dire() -> bool:
	return actif() and (_rendus or not _anciens.is_empty() and not bool(_anciens.get("dit", false))) \
		and (points_restants() > 0 or points_gagnes() == 0)


func changement_dit() -> void:
	_rendus = false
	barre_remise = false
	if not _anciens.is_empty():
		_anciens["dit"] = true


# --- Points -------------------------------------------------------------------

func points_gagnes() -> int:
	return floori(_personnage.obtenir_niveau() / float(Catalogue.arbre_talents().get("niveaux_par_point", 1)))


## Points mis dans une branche, ou dans tout l'arbre.
func points_mis(id_branche := "") -> int:
	return _points_avant(_rangs, id_branche, 0)


func points_restants() -> int:
	return maxi(points_gagnes() - points_mis(), 0) if actif() else 0


## Le niveau où vient le prochain point ; 0 : il les a tous.
func niveau_du_prochain_point() -> int:
	var tous_les := int(Catalogue.arbre_talents().get("niveaux_par_point", 1))
	var niveau := (points_gagnes() + 1) * tous_les
	return niveau if niveau <= Catalogue.niveau_max() else 0


## Vrai tant qu'il a un point et n'en a encore mis aucun : l'écran lui dit où apprendre.
func premier_point_a_mettre() -> bool:
	return points_restants() > 0 and points_mis() == 0


## Ce que dit une case vide de la barre : où un sort s'apprend, et quand. [param touche] : celle de l'arbre.
func ou_apprendre(touche: String) -> String:
	if points_restants() > 0:
		return "Rien ici. Un sort s'apprend dans tes talents, touche %s : %d point%s à placer" % [
			touche, points_restants(), "s" if points_restants() > 1 else ""]
	var niveau := niveau_du_prochain_point()
	if points_gagnes() == 0:
		return "Rien ici : ton arme frappe seule. Premier sort au niveau %d, dans tes talents" % niveau
	return "Rien ici. Prochain point de talent au niveau %d" % niveau if niveau > 0 else "Rien ici : tous tes points sont placés"


## Vrai si, parmi les sorts qu'il sait, l'un arrête un coup doré (bouclier, Détourner, Dispersion).
func sait_parer() -> bool:
	return _personnage.sorts.obtenir_sorts_connus().any(func(sort: Sort) -> bool:
		return Catalogue.obtenir_capacite(sort.id).get("effet", "") in ["blocage", "dispersion"])


## Pourquoi [param id] ne peut pas être pris ; "" s'il peut. Une autre option du même choix
## est prise : il la remplace, sans demander de point.
func refus(id: String) -> String:
	var donnees := talent(id)
	if donnees.is_empty() or not actif():
		return "Talent inconnu"
	if not est_pret(donnees):
		return "Bientôt : ce talent n'est pas encore dans le jeu"
	if rang(id) > 0:
		return "Tu l'as déjà"
	if _de_depart(id):
		return "Tu le sais déjà, depuis le début"
	if not _a_ce_qu_il_demande(donnees, _rangs):
		return "Il faut d'abord : %s" % " ou ".join(demandes(donnees).map(_nom_de_la_demande))
	if pris_a_la_place(id) != "":
		return refus_de_changer()
	var manque := points_du_palier(int(donnees["palier"]), donnees["branche"]) \
		- _points_avant(_rangs, donnees["branche"], int(donnees["palier"]))
	if manque > 0:
		return "Encore %d point%s dans cette branche (%s)" % [
			manque, "s" if manque > 1 else "", branche(donnees["branche"])["nom"]]
	var plafond := int(Catalogue.arbre_talents().get("au_plus_par_branche", 0))
	if plafond > 0 and points_mis(donnees["branche"]) >= plafond:
		return "%d points au plus dans une branche" % plafond
	if points_restants() <= 0:
		return "Plus de point : il en vient un tous les %d niveaux" % int(Catalogue.arbre_talents()["niveaux_par_point"])
	return ""


## Un raccourci d'essai (/facon) : un point dans le premier talent possible de chaque sort de
## [param id_branche] qu'il ne sait pas. Rien n'est prêté : ses sorts vont dans les cases
## libres de sa barre. Renvoie les sorts donnés.
func donner_les_sorts_de(id_branche: String) -> Array:
	var donnes: Array = []
	for t: Dictionary in talents(id_branche):
		var sort: String = t.get("debloque", "")
		if sort != "" and not _personnage.sorts.a_appris(sort) and refus(t["id"]) == "" and mettre(t["id"]):
			donnes.append(sort)
	return donnes


## Prend [param id], à la place de l'autre option du même choix s'il y en a une. Renvoie
## false si c'est refusé.
func mettre(id: String) -> bool:
	if refus(id) != "":
		return false
	var autre := pris_a_la_place(id)
	if autre != "":
		_rangs.erase(autre)
		if s_enregistre():
			arbres[utilise].erase(autre)
	if talent(id).has("debloque"):
		_personnage.sorts.admettre_dans_la_barre(talent(id)["debloque"])
	_rangs[id] = 1
	_completer_l_arbre()
	_accorder()
	_remettre_a_sa_place(talent(id).get("debloque", ""))
	return true


## Pourquoi [param id] ne peut pas être repris ; "" s'il peut.
func refus_de_reprise(id: String) -> String:
	if rang(id) == 0:
		return "Aucun point à reprendre ici"
	var ferme := refus_de_changer()
	if ferme != "":
		return ferme
	var apres := _rangs.duplicate()
	apres.erase(id)
	for autre: String in apres:
		if not _a_ce_qu_il_demande(talent(autre), apres):
			return "Reprends d'abord : %s" % talent(autre)["nom"]
	if not _tient(apres):
		return "Une rangée du dessous a besoin de ce point"
	return ""


func reprendre(id: String) -> bool:
	if refus_de_reprise(id) != "":
		return false
	_noter_les_places([talent(id).get("debloque", "")])
	_rangs.erase(id)
	if s_enregistre():
		arbres[utilise].erase(id)
	_accorder()
	return true


## Pourquoi on ne peut rien changer en ce moment ; "" si on peut.
func refus_de_changer() -> String:
	return EN_COMBAT if en_combat.is_valid() and en_combat.call() else ""


## Vide l'arbre utilisé : tous les points sont rendus, points en attente compris.
## Renvoie false si c'est refusé.
func vider() -> bool:
	if refus_de_changer() != "":
		return false
	_noter_les_places(_rangs.keys().map(func(id: String) -> String: return talent(id).get("debloque", "")))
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


## Points de l'arbre utilisé qui attendent un niveau.
func points_en_attente() -> int:
	return maxi(points_enregistres(utilise) - points_mis(), 0) if s_enregistre() else 0


## Pourquoi on ne peut pas passer à l'arbre [param numero] ; "" si on peut.
func refus_d_arbre(numero: int) -> String:
	if not s_enregistre() or numero < 0 or numero >= arbres.size():
		return "Arbre inconnu"
	if numero == utilise:
		return "C'est déjà l'arbre utilisé"
	return refus_de_changer()


## Passe à l'arbre [param numero] : ses points remplacent ceux de l'arbre utilisé,
## qui reste enregistré, et sa barre de sorts revient. Renvoie false si c'est refusé.
func utiliser(numero: int) -> bool:
	if refus_d_arbre(numero) != "":
		return false
	_barres[_cle_de_barre()] = _personnage.sorts.barre_a_lui()
	_completer_l_arbre()  # rien de ce qui est placé ne se perd en changeant d'arbre
	_rangs.clear()
	utilise = numero
	_accorder_et_remettre(_barres.get(_cle_de_barre(), []))
	return true


## Ce que sauvegarde.gd garde dans "compte" ; {} si aucun arbre n'a de point.
func arbres_a_ecrire() -> Dictionary:
	if _anciens.is_empty() and arbres.all(func(arbre: Array) -> bool: return arbre.is_empty()):
		return {}
	var tout := {"version": _version(), "utilise": utilise, "arbres": arbres.duplicate(true)}
	if not _anciens.is_empty():
		tout["anciens"] = _anciens.duplicate(true)
	return tout


## Relit ce que arbres_a_ecrire() a donné ; {} : que des arbres vides. Les arbres d'une
## autre version sont mis de côté sans être effacés : ses points sont à replacer. Un talent
## disparu ou un arbre en trop est oublié. Les points se remettent ensuite, avec
## remettre_l_arbre().
func relire_les_arbres(lu: Dictionary) -> void:
	var de_cote = lu.get("anciens", {})
	_anciens = de_cote.duplicate(true) if de_cote is Dictionary else {}
	if _anciens.has("version"):
		_anciens["version"] = int(_anciens["version"])  # relu d'un fichier, un nombre a une virgule
	if not lu.is_empty() and int(lu.get("version", 1)) != _version():
		var avant_eux := _anciens
		_anciens = {"version": int(lu.get("version", 1)), "arbres": lu.get("arbres", [])}
		if not avant_eux.is_empty():
			_anciens["anciens"] = avant_eux
		lu = {}
	var lus = lu.get("arbres")
	arbres = []
	for i in combien_d_arbres():
		var arbre: Array = []
		if lus is Array and i < lus.size() and lus[i] is Array:
			for id in lus[i]:
				var connu := talent(str(id))
				if not connu.is_empty() and est_pret(connu) and not str(id) in arbre:
					arbre.append(str(id))
		arbres.append(arbre)
	var numero = lu.get("utilise")
	utilise = clampi(int(numero), 0, arbres.size() - 1) if numero is float or numero is int else 0


## Remet de l'arbre utilisé tout ce que les points permettent.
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


# Dans l'ordre enregistré. Un point que sa rangée bloque est laissé de côté, sans retenir
# la suite. Renvoie combien ont été remis.
func _replacer() -> int:
	var remis := 0
	var encore := _peut_remettre()
	while encore:
		encore = false
		for id: String in arbres[utilise]:
			if rang(id) == 0 and pris_a_la_place(id) == "" and refus(id) == "":
				_rangs[id] = 1
				remis += 1
				encore = true  # il a pu ouvrir une rangée à un point déjà passé
	return remis


# Une barre de sorts par arbre.
func _cle_de_barre() -> String:
	return "arbre %d" % (utilise + 1)


# Tout point placé est enregistré, même mis sans ce système. Rangées du haut et sorts
# d'abord : dans cet ordre, ils se remettent tous.
func _completer_l_arbre() -> void:
	if not s_enregistre():
		return
	var ids: Array = _rangs.keys()
	var ordre := func(id: String) -> int: return int(talent(id)["palier"]) * 100 + _profondeur(talent(id))
	ids.sort_custom(func(a: String, b: String) -> bool: return ordre.call(a) < ordre.call(b))
	for id: String in ids:
		if not id in arbres[utilise]:
			arbres[utilise].append(id)


# --- La place de chaque sort --------------------------------------------------

# Avant de rendre des sorts : où ils étaient dans la barre.
func _noter_les_places(ids: Array) -> void:
	var barre := _personnage.sorts.barre_a_lui()
	for i in barre.size():
		if barre[i] != "" and barre[i] in ids:
			_places[barre[i]] = i


## Les cases que gardent les sorts rendus, tant qu'elles sont vides : {case: sort}. La barre
## les montre grisés, « À reprendre » ; le sort y revient quand son talent est repris.
func places_gardees() -> Dictionary:
	var gardees := {}
	if not actif():
		return gardees
	var barre := _personnage.sorts.barre_a_lui()
	for id_sort: String in _places:
		var case := int(_places[id_sort])
		if not _personnage.sorts.a_appris(id_sort) and case >= 0 and case < barre.size() and barre[case] == "":
			gardees[case] = id_sort
	return gardees


## La barre telle qu'elle se montre : chaque case gardée a son sort à reprendre.
func barre_montree() -> Array:
	var barre := _personnage.sorts.obtenir_barre()
	if _personnage.sorts.est_pretee():
		return barre
	var gardees := places_gardees()
	for case: int in gardees:
		barre[case] = gardees[case]
	return barre


## Le talent qui rend [param id_sort] ; {} s'il n'y en a pas.
func talent_du_sort(id_sort: String) -> Dictionary:
	for t: Dictionary in talents():
		if est_pret(t) and t.get("debloque", "") == id_sort:
			return t
	return {}


# Un sort repris revient dans sa case si elle est libre ; un sort jamais appris n'y prend pas
# la case d'un autre qui peut encore revenir, s'il en reste une.
func _remettre_a_sa_place(id_sort: String) -> void:
	if not _personnage.sorts.a_appris(id_sort):
		return
	if not _places.has(id_sort):
		var cases := _personnage.sorts.barre_a_lui()
		var attendues := _places.values()
		var ici := cases.find(id_sort)
		for i in cases.size():
			if ici in attendues and cases[i] == "" and not i in attendues:
				_personnage.sorts.deplacer_dans_barre(i, id_sort)
				return
		return
	var case := int(_places[id_sort])
	_places.erase(id_sort)
	var barre := _personnage.sorts.barre_a_lui()
	if case >= 0 and case < barre.size() and barre[case] == "":
		_personnage.sorts.deplacer_dans_barre(case, id_sort)


# --- Effets -------------------------------------------------------------------

## [param base] modifiée par les talents pris qui agissent sur [param nom].
func valeur(nom: String, base: float) -> float:
	var effet: Vector2 = _effets.get(nom, Vector2(1.0, 0.0))
	var de_l_arme: Array = _avec_l_arme.get(nom, [])
	if not de_l_arme.is_empty() and ForceDesSorts.colonne_de(_personnage.equipement.obtenir("arme")) == de_l_arme[0]:
		effet = Vector2(effet.x * de_l_arme[1].x, effet.y + de_l_arme[1].y)
	return base * effet.x + effet.y + float(du_moment.get(nom, 0.0))


## Vrai si un talent pris le permet (« permet » dans talents.json).
func permet(quoi: String) -> bool:
	return quoi in _permis


## La capacité [param fiche] améliorée ; la fiche du catalogue reste intacte.
## [param nom] : celui sous lequel les talents la désignent. Le tir automatique n'est pas
## un sort : ce qui vaut pour tous les sorts ne le touche pas.
func capacite(fiche: Dictionary, nom := "") -> Dictionary:
	if fiche.is_empty() or _effets.is_empty() and _avec_l_arme.is_empty() and du_moment.is_empty() and _remplace.is_empty():
		return fiche
	var est_un_sort := nom == ""
	if est_un_sort:
		nom = fiche["id"]
	var amelioree := fiche.duplicate()
	for champ: String in fiche:
		if typeof(fiche[champ]) not in [TYPE_INT, TYPE_FLOAT]:
			continue
		var resultat := valeur("%s.%s" % [nom, champ], fiche[champ])
		if est_un_sort:
			resultat = valeur("*." + champ, resultat)
		amelioree[champ] = roundi(resultat) if typeof(fiche[champ]) == TYPE_INT else resultat
	for cle: String in _remplace:
		if cle.get_slice(".", 0) == nom:
			amelioree[cle.get_slice(".", 1)] = _remplace[cle]
	return amelioree


# --- Sauvegarde ---------------------------------------------------------------

func vers_dictionnaire() -> Dictionary:
	var donnees := {"version": _version(), "rangs": _rangs.duplicate(), "barres": _barres.duplicate(true)}
	if not perdus.is_empty():
		donnees["perdus"] = perdus.duplicate()
	if not _places.is_empty():
		donnees["places"] = _places.duplicate()
	return donnees


## À encadrer : joueur.gd relit d'abord le personnage, dont chaque signal ferait
## sinon travailler l'ancien arbre sur la nouvelle partie.
func commencer_le_chargement() -> void:
	_charge = true


## Une autre version de l'arbre, un talent disparu ou une rangée qui ne tient plus : les
## points sont rendus, et la barre se souvient de la case de chaque sort. [param sus] : les
## sorts que la partie dit connus ; ceux que l'arbre ne rend pas sont perdus (voir
## [member perdus]).
func charger_dictionnaire(donnees: Dictionary, sus: Array = []) -> void:
	_charge = false
	_rangs = {}
	_barres = {}
	_places = {}
	if int(donnees.get("version", 1)) == _version():
		var lus = donnees.get("rangs")
		for id in lus if lus is Dictionary else {}:
			var connu := talent(String(id))
			if not connu.is_empty() and est_pret(connu) and int(lus[id]) > 0 and pris_a_la_place(String(id)) == "":
				_rangs[String(id)] = 1
		var barres = donnees.get("barres")
		for id in barres if barres is Dictionary else {}:
			if barres[id] is Array:
				_barres[String(id)] = barres[id].map(func(sort) -> String: return str(sort))
		var places = donnees.get("places")
		for id in places if places is Dictionary else {}:
			_places[String(id)] = int(places[id])
	# Une partie d'avant : un talent qui transforme un sort qu'elle n'a pas rend son point.
	_rendus = not _sans_ce_qui_manque(_rangs).is_empty()
	# Écrite avec un autre arbre : même sans un point à replacer, ses sorts d'avant n'y sont plus.
	if int(donnees.get("version", 1)) != _version() and not sus.is_empty():
		_rendus = true
	if not _tient(_rangs):
		_rangs = {}
	var deja = donnees.get("perdus")
	perdus = []
	for id in (deja if deja is Array else []) + sus:
		if not str(id) in perdus:
			perdus.append(str(id))
	if actif():
		_noter_les_places(sus)
	_completer_l_arbre()
	_accorder_et_remettre()  # ne laisse dans la liste que les perdus
	for id: String in _places.keys():
		if _personnage.sorts.a_appris(id) and _personnage.sorts.barre_a_lui().has(id):
			_places.erase(id)


# --- Interne ------------------------------------------------------------------

static func _version() -> int:
	return int(Catalogue.arbre_talents().get("version", 1))


static func _chercher(liste: Array, id: String) -> Dictionary:
	for entree: Dictionary in liste:
		if entree["id"] == id:
			return entree
	return {}


# Points mis dans une branche ("" : toutes), rangées avant [param palier]
# seulement (0 : toutes).
func _points_avant(rangs: Dictionary, id_branche: String, palier: int) -> int:
	return rangs.keys().filter(func(id: String) -> bool:
		var donnees := talent(id)
		return (id_branche == "" or donnees.get("branche", "") == id_branche) \
			and (palier == 0 or int(donnees.get("palier", 0)) < palier)).size()


# Vrai si chaque talent pris a encore ce qu'il demande, et assez de points au-dessus de lui.
func _tient(rangs: Dictionary) -> bool:
	return rangs.keys().all(func(id: String) -> bool:
		var donnees := talent(id)
		var palier := int(donnees["palier"])
		return _a_ce_qu_il_demande(donnees, rangs) \
			and _points_avant(rangs, donnees["branche"], palier) >= points_du_palier(palier, donnees["branche"]))


func _sur_niveau_change(_niveau: int) -> void:
	if _charge or not actif():
		return
	if points_mis() > points_gagnes():
		_rangs.clear()
	_accorder_et_remettre()


func _compter(effet: Dictionary, part := 1.0) -> void:
	var fois := 1.0 + (float(effet.get("multiplie", 1.0)) - 1.0) * part
	for nom: String in effet["agit_sur"]:
		if effet.has("arme"):
			_avec_l_arme[nom] = [effet["arme"], Vector2(fois, float(effet.get("ajoute", 0.0)) * part)]
			continue
		var deja: Vector2 = _effets.get(nom, Vector2(1.0, 0.0))
		_effets[nom] = Vector2(deja.x * fois, deja.y + float(effet.get("ajoute", 0.0)) * part)


# Remet d'accord les effets, les sorts connus et la barre avec les points.
# [param barre] : celle que le joueur avait rangée pour cet arbre.
func _accorder(barre: Array = []) -> void:
	_effets = {}
	_avec_l_arme = {}
	_permis = []
	_remplace = {}
	if not actif():
		_personnage.definir_parts_max(1.0, 1.0)
		perdus = []
		change.emit()
		return
	var arbre := Catalogue.arbre_talents()
	for effet: Dictionary in arbre.get("acquis", []) if not sans_acquis else []:
		var entier := float(effet.get("au_niveau", arbre.get("acquis_au_niveau", 1)))
		# Rien au niveau 1, tout au niveau « entier ».
		_compter(effet, 1.0 if entier <= 1.0 else clampf((_personnage.obtenir_niveau() - 1.0) / (entier - 1.0), 0.0, 1.0))
	var sorts_voulus: Array = arbre.get("depart", []).duplicate()
	for id: String in _rangs:
		var donnees := talent(id)
		if donnees.has("debloque"):
			sorts_voulus.append(donnees["debloque"])
		if donnees.has("permet"):
			_permis.append(donnees["permet"])
		for effet: Dictionary in donnees.get("effets", []):
			_compter(effet)
		_remplace.merge(donnees.get("remplace", {}), true)
	_personnage.definir_parts_max(valeur("vie_max", 1.0), valeur("mana_max", 1.0))
	_personnage.sorts.connaitre_seulement(sorts_voulus, barre)
	if points_restants() == 0 and points_gagnes() > 0:  # avant son premier point, rien n'est encore repris
		perdus = []
	perdus = perdus.filter(func(id: String) -> bool: return not _personnage.sorts.a_appris(id) \
		and talents().any(func(t: Dictionary) -> bool: return est_pret(t) and t.get("debloque", "") == id))
	change.emit()
