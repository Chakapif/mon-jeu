extends Node
## =============================================================================
## porte.gd — Quête 2 : la nuit tombe, la cloche, « Ferme les portes », la vague, l'aube
## =============================================================================
## Enfant de acte1a.gd. L'histoire provoque ce qu'elle attend, toujours avec un signe :
##   portes   le héros à la forteresse : la cloche sonne, la nuit tombe (nuit.gd), la vague
##            de l'horloge du monde s'annonce. Une porte refermée, ou une minute sans rien,
##            et l'étape est faite (« la nuit est là ») ;
##            Dès qu'elle s'annonce, ce qu'elle vise (la porte fermée la plus proche de son
##            côté, sinon un mur ou les étals : vague_seule.gd) est écrit à l'objectif de
##            « vague », son repère posé dessus, et Roland le dit. Si elle change de but
##            (une autre porte fermée), les trois changent ensemble ;
##   vague    elle arrive tout de suite. L'horloge refuse, ou n'est pas là : une vague
##            simple (vagues.gd) part au bout de quelques secondes. Tenue, la série qu'on a
##            lancée s'arrête ;
##   mur      le jour se lève ; Roland vient vers le héros. Son nom gravé, il retourne à sa
##            place.
## Réglages : data/essai/histoire/acte1a.json, clé « vague ». Tout au journal.

const Horloge := preload("res://scripts/horloge_du_monde.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const VagueSeule := preload("res://scripts/vague_seule.gd")
const ChateauFrappe := preload("res://scripts/chateau_frappe.gd")
const VEILLE_S := 0.5
const ROLAND := "pnj_maitre_d_armes"

var acte: Node  # acte1a.gd
var reglages: Dictionary
var _veille := 0.0
var _etape := ""
var _depuis := 0.0       # secondes dans l'étape, le héros à la forteresse
var _annoncee := false   # la cloche, l'appel : une fois par étape « portes »
var _avancee := false    # la vague de l'horloge, amenée tout de suite
var _reessai := 0.0
var _refus := ""
var _serie := false      # une vague simple lancée par nous
var _roland_vient := false
var _place_de_roland := Transform3D()
var _roland_loin := false
var _marche: Tween        # son aller, ou son retour
var _j_appelle := false  # pendant notre appel : la vague qui se compose est la nôtre
var _cote_dit := false
var _visee := ""         # ce que vise la vague, tel que l'objectif le dit
var _visee_ou := ""      # et où c'est
var _visee_point := Vector3.INF  # le point visé : deux murs se nomment pareil
var _fiche_vague := {}   # « journal », « ou », « repere » de l'étape « vague » avant nous


func _ready() -> void:
	add_to_group(&"combats_de_quete")  # histoire.gd : arrêté pour un essai, il attend
	await get_tree().physics_frame
	var vagues := get_tree().get_first_node_in_group("vagues")
	if vagues != null:
		vagues.vague_preparee.connect(_ajuster)


## La vague de la porte a « ennemis » ennemis, quelle que soit sa force ailleurs.
func _ajuster(numero: int, composition: Array) -> void:
	if not (_j_appelle or _serie and _etape == "vague") or composition.is_empty():
		return
	var voulus := int(reglages["ennemis"])
	var avant := composition.size()
	var base := composition.duplicate()
	composition.resize(mini(avant, voulus))
	var i := 0
	while composition.size() < voulus:
		composition.append(base[i % base.size()])
		i += 1
	acte.noter("la porte : vague %d, %d ennemis au lieu de %d" % [numero, composition.size(), avant])


func _process(delta: float) -> void:
	_veille -= delta
	if _veille > 0.0:
		return
	_veille = VEILLE_S
	var d = acte.deroulement()
	var cle := ""
	if d != null and str(d.quete_en_cours().get("id", "")) == str(reglages["quete"]):
		cle = str(d.etape_en_cours().get("id", ""))
	if cle != _etape:
		_quitter(_etape)
		if cle != "vague":
			_rendre_la_fiche()  # hors de la nuit : la fiche redevient la sienne
		_etape = cle
		_cote_dit = false
		_depuis = 0.0
		_annoncee = false
		_avancee = false
		_reessai = 0.0
		_refus = ""
	if cle in ["portes", "vague"]:
		_suivre_la_visee(d, cle)
	if cle in ["portes", "vague"] and _en_pause():
		return  # arrêté pour un essai : rien ne revient, ni cloche ni vague
	match cle:
		"portes":
			_veiller_les_portes()
		"vague":
			_veiller_la_vague()
		"mur":
			_faire_venir_roland()
	if _roland_loin and cle != "mur":
		_ramener_roland()


## Pour histoire.gd : la cloche a sonné, la vague vient ou est là.
func combat_en_cours() -> bool:
	return _etape == "vague" or _etape == "portes" and _annoncee


## Le combat arrêté pour un essai reprend : la vague est rappelée tout de suite.
func reprendre() -> void:
	_reessai = 0.0
	_avancee = false
	_serie = false  # la série qu'on avait lancée est arrêtée : une autre peut partir


func _en_pause() -> bool:
	var histoire := get_node_or_null("/root/Histoire")
	return histoire != null and histoire.combat_en_pause


func _quitter(etape: String) -> void:
	if etape != "vague":
		return
	var vagues := get_tree().get_first_node_in_group("vagues")
	if _serie and vagues != null and vagues.en_cours():
		vagues.arreter()
		acte.noter("la porte : tenue, la série de vagues s'arrête")
	_serie = false


func _a_la_forteresse() -> bool:
	var lui: Node3D = acte.heros()
	var centre := Vector3(float(reglages["centre"][0]), 0.0, float(reglages["centre"][1]))
	return lui != null and acte.a_plat(lui.global_position, centre) <= float(reglages["pres_m"])


# --- Les portes -------------------------------------------------------------------------

func _veiller_les_portes() -> void:
	if not _a_la_forteresse():
		return
	if not _annoncee:
		_annoncee = true
		var chateau := get_tree().get_first_node_in_group("chateau_cassable")
		if chateau != null and chateau.get("cloche") != null:
			chateau.cloche.sonner()
		acte.noter("la porte : la nuit tombe, la cloche sonne")
		_appeler()
	_depuis += VEILLE_S
	if _depuis >= float(reglages["minute_s"]):
		_depuis = -INF  # une seule fois
		acte.noter("la porte : la nuit est là, aucune porte refermée en %d s" % roundi(float(reglages["minute_s"])))


# L'horloge du monde : ses signes commencent. "" si c'est fait.
func _appeler() -> String:
	var horloge := Horloge.de(self)
	if horloge == null:
		_refuser("pas d'horloge du monde sur cette carte")
		return _refus
	if horloge.en_cours() == "vagues":
		return ""
	_j_appelle = true
	var raison: String = horloge.appeler("vagues")
	if raison == "":
		_refus = ""
		# Elle vient pour la porte, jamais seulement l'éprouver.
		var garde: Dictionary = horloge.garde("vagues")
		var vagues := get_tree().get_first_node_in_group("vagues")
		if str(garde.get("intention", "")) != "porte" and vagues != null:
			acte.noter("la porte : intention « %s » remplacée par « porte »" % garde.get("intention", ""))
			garde["intention"] = "porte"
			var manque: int = int(reglages["ennemis"]) - garde["fiches"].size()
			if manque > 0:
				garde["fiches"].append_array(vagues.composer(int(garde["numero"])).slice(0, manque))
		acte.noter("la porte : la vague est appelée, elle s'annonce, %d ennemis, par %s" % [garde.get("fiches", []).size(), _cote()])
	else:
		_refuser(raison)
	_j_appelle = false
	return raison


## Le côté d'où vient la vague de l'horloge (« l'est »…), "" sans elle.
func _cote() -> String:
	var horloge := Horloge.de(self)
	if horloge == null or horloge.en_cours() != "vagues":
		return ""
	var cotes: Array = Catalogue.reglages_horloge()["vague"]["cotes"]
	var i := int(horloge.garde("vagues").get("cote", -1))
	return str(cotes[i]["nom"]) if i >= 0 and i < cotes.size() else ""


# --- La vague ---------------------------------------------------------------------------

func _veiller_la_vague() -> void:
	var horloge := Horloge.de(self)
	var vagues := get_tree().get_first_node_in_group("vagues")
	if horloge != null and horloge.en_cours() == "vagues" and horloge.etat("vagues") == Horloge.SIGNES:
		if not _avancee:
			# Elle s'annonçait : elle est là maintenant. L'horloge la fait venir elle-même.
			_avancee = true
			horloge.memoire["evenements"]["vagues"]["quand_s"] = horloge.memoire["temps_s"]
			acte.noter("la porte : la vague arrive maintenant, par %s" % _cote())
			_dire_le_cote()
		return
	if horloge != null and horloge.en_cours() == "vagues" and not _cote_dit:
		_dire_le_cote()
	if horloge != null and horloge.en_cours() == "vagues" or vagues != null and vagues.en_cours():
		return  # elle est là
	if not _a_la_forteresse():
		return
	_depuis += VEILLE_S
	_reessai -= VEILLE_S
	if _reessai <= 0.0:
		_reessai = float(reglages["reessai_s"])
		_avancee = false
		if _appeler() == "":
			return
	if _depuis < float(reglages["secours_s"]) or _serie:
		return
	if vagues == null:
		_refuser("pas de vagues sur cette carte")
		return
	vagues.lancer(1)
	_serie = true
	acte.noter("la porte : une vague simple est lancée après %d s (%s)" % [roundi(_depuis), _refus])


func _dire_le_cote() -> void:
	var cote := _cote()
	if cote == "" or _cote_dit:
		return
	_cote_dit = true
	# Aucun côté écrit : il ne serait vrai que d'ici. L'écran dit le côté depuis le héros.
	var texte := "Ils viennent sur %s." % _visee if _visee != "" else "Ils viennent."
	acte.dire([{"qui": "roland", "texte": texte, "voix": ""}])


# --- Ce que vise la vague ---------------------------------------------------------------

## Ce que vise la vague de l'horloge, maintenant : {"nom" (« la porte de gauche »), "ou"
## (la même, ou « le mur », ou « l'étal de…, dans la cour » : aucun côté), "point", "piece"} ; {} sans elle.
func visee() -> Dictionary:
	var horloge := Horloge.de(self)
	var seule := _vague_seule()
	if horloge == null or horloge.en_cours() != "vagues" or seule == null or not seule.prete():
		return {}
	# Le vrai choix de la vague : les étals si un passage est ouvert, sinon une porte, un mur.
	var cible: Dictionary = seule._cible() if seule.has_method("_cible") else ChateauFrappe.cible(get_tree(), seule.origine())
	if cible.is_empty():
		return {}
	var point: Vector3 = cible["point"]
	var chateau := get_tree().get_first_node_in_group("chateau_cassable")
	var nom := str(cible["nom"])  # une porte (« la grande porte ») ou un étal (« l'étal de… »)
	var la := nom
	if chateau != null and cible["piece"] in chateau.murs.values():
		nom = "le mur"
		la = "le mur"
	elif chateau == null or not cible["piece"] in chateau.portes.values():
		la = "%s, dans la cour" % nom
	return {"nom": nom, "ou": la, "point": point, "piece": cible["piece"]}


func _vague_seule() -> Node:
	var vagues := get_tree().get_first_node_in_group("vagues")
	if vagues == null:
		return null
	for enfant: Node in vagues.get_children():
		if enfant.get_script() == VagueSeule:
			return enfant
	return null


# L'objectif de « vague », son repère et Roland disent ce que la vague vise vraiment.
func _suivre_la_visee(d: Variant, cle: String) -> void:
	var v := visee()
	if v.is_empty() or str(v["ou"]) == _visee_ou and (v["point"] as Vector3).distance_to(_visee_point) < 1.0:
		return
	var etape := _etape_vague(d)
	if etape.is_empty():
		return
	if _fiche_vague.is_empty():
		for champ: String in ["journal", "ou", "repere"]:
			_fiche_vague[champ] = etape.get(champ)
	var avant := _visee
	_visee = str(v["nom"])
	_visee_ou = str(v["ou"])
	var point: Vector3 = v["point"]
	_visee_point = point
	etape["journal"] = "Tiens %s jusqu'au matin." % _visee
	etape["ou"] = _visee_ou
	etape["repere"] = [snappedf(point.x, 0.1), snappedf(point.y, 0.1), snappedf(point.z, 0.1)]
	acte.noter("la porte : la vague vise %s (x %.0f z %.0f) : l'objectif et le repère y vont" % [_visee_ou, point.x, point.z])
	if cle == "vague":
		d.change.emit()  # l'écran relit l'objectif
		if avant != "" and _cote_dit:
			acte.dire([{"qui": "roland", "texte": "Ils changent de but. %s." % (_visee.substr(0, 1).to_upper() + _visee.substr(1)), "voix": ""}])


func _etape_vague(d: Variant) -> Dictionary:
	for etape: Dictionary in d.quete_en_cours().get("etapes", []):
		if str(etape.get("id", "")) == "vague":
			return etape
	return {}


# La fiche redevient ce qu'elle était : une autre nuit, une autre vague.
func _rendre_la_fiche() -> void:
	_visee = ""
	_visee_ou = ""
	_visee_point = Vector3.INF
	if _fiche_vague.is_empty():
		return
	var d = acte.deroulement()
	var fiche: Dictionary = Recit.quete(str(reglages["quete"]), d.dossier) if d != null else Recit.quete(str(reglages["quete"]))
	for etape: Dictionary in fiche.get("etapes", []):
		if str(etape.get("id", "")) == "vague":
			for champ: String in _fiche_vague:
				if _fiche_vague[champ] == null:
					etape.erase(champ)
				else:
					etape[champ] = _fiche_vague[champ]
	_fiche_vague = {}


func _refuser(raison: String) -> void:
	if raison != _refus:
		_refus = raison
		acte.noter("la porte : la vague attend : %s" % raison)


# --- L'aube : Roland vient --------------------------------------------------------------

func roland() -> Node3D:
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		if str(pnj.get("id_pnj")) == ROLAND and pnj is Node3D:
			return pnj as Node3D
	return null


func _faire_venir_roland() -> void:
	if _roland_vient:
		return
	var lui: Node3D = acte.heros()
	var r := roland()
	if lui == null or r == null or not _a_la_forteresse():
		return  # loin de la cour, il l'attend à sa place
	_roland_vient = true
	if not _roland_loin:
		_place_de_roland = r.global_transform
	var vers := Vector3(lui.global_position.x - r.global_position.x, 0.0, lui.global_position.z - r.global_position.z)
	var loin := vers.length()
	if loin < 3.0:
		return
	var but := r.global_position + vers.normalized() * (loin - 2.2)
	but.y = _sol(but, r.global_position.y)
	_roland_loin = true
	_marcher(r, but, lui.global_position)
	acte.noter("la porte : l'aube, Roland vient vers le héros, %d m" % roundi(loin))


# Retiré de la carte qui reste (relever_sur_place.gd) : il est à sa place tout de suite.
func _exit_tree() -> void:
	_rendre_la_fiche()  # elle reste en mémoire : sinon la quête refaite s'annonce avec l'ancienne porte
	if _marche != null:
		_marche.kill()
	var r := roland() if _place_de_roland != Transform3D() else null
	if r != null:
		r.global_transform = _place_de_roland
		if r.has_method("courir"):
			r.courir(false)


func _ramener_roland() -> void:
	var r := roland()
	_roland_loin = false
	_roland_vient = false
	if r == null:
		return
	_marcher(r, _place_de_roland.origin, _place_de_roland.origin - _place_de_roland.basis.z, _place_de_roland)
	acte.noter("la porte : Roland retourne à sa place")


func _marcher(r: Node3D, but: Vector3, regard: Vector3, fin := Transform3D()) -> void:
	var vitesse := float(reglages["roland_vitesse"])
	var duree := maxf(r.global_position.distance_to(but) / vitesse, 0.2)
	if r.global_position.distance_to(Vector3(but.x, r.global_position.y, but.z)) > 0.1:
		r.look_at(Vector3(but.x, r.global_position.y, but.z), Vector3.UP, true)
	if r.has_method("courir"):
		r.courir(true, vitesse)
	if _marche != null:
		_marche.kill()  # l'aller pas fini : il ramènerait Roland après son retour, même bien plus tard
	var tween := r.create_tween()
	_marche = tween
	tween.tween_property(r, "global_position", but, duree)
	tween.tween_callback(func() -> void:
		if r.has_method("courir"):
			r.courir(false)
		if fin != Transform3D():
			r.global_transform = fin
		elif r.global_position.distance_to(Vector3(regard.x, r.global_position.y, regard.z)) > 0.1:
			r.look_at(Vector3(regard.x, r.global_position.y, regard.z), Vector3.UP, true))


func _sol(point: Vector3, depuis_y: float) -> float:
	var y: Variant = PlaceDeCombat.terrain(acte, Vector3(point.x, depuis_y + 2.0, point.z))
	return y if y != null else depuis_y
