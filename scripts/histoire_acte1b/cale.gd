extends Node3D
## =============================================================================
## cale.gd — Quête 5, « Trois coups de cloche » : le navire, la cale, la sœur d'Isaure
## =============================================================================
## Histoire de la carte d'essai (scripts/histoire_acte1b/). Réglages : « navire »,
## « echouee » et « soeur » de data/essai/histoire/acte1b/lieux.json.
## Le navire lui-même (le pont, l'équipage, la trappe, les captifs) est celui du système
## « navire_fantome » (scripts/navire/) : ici, seulement ce que la quête y ajoute.
##   - le feu du phare l'appelle (horloge du monde) ; reparti sans qu'on ait ouvert la
##     cale, il revient un peu plus tard ;
##   - la trappe ouverte, la sœur d'Isaure sort la dernière, et il faut l'abattre avant
##     que le navire reparte au large. Sinon il l'emporte (on la retrouve à l'église) ;
##   - les captifs sauvés et emportés sont comptés dans la mémoire du monde ;
##   - le chemin à bord : à terre, l'objectif et le repère vont au pied du mât brisé, qui
##     traîne dans l'eau ; à bord, à la trappe. Ils suivent le navire ;
##   - le navire raté : une phrase le dit, l'objectif annonce son retour, et il repasse
##     (rappel_s, puis les signes de l'horloge) ; une cloche au large, au début des signes.
## Sans le système du navire : une épave échouée sur la grève, sa trappe, la sœur.
## Au journal, « [histoire] » : passage : navire, cale ouverte, sœur abattue, sœur
## emportée ; cale : … (appel du navire, le chemin à bord, la sœur, les captifs).

const Phare := preload("res://scripts/histoire_acte1b/phare.gd")
const GesteTenu := preload("res://scripts/histoire_acte1b/geste_tenu.gd")
const Apparition := preload("res://scripts/apparition.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")

const QUETE := "05_trois_coups_de_cloche"
const ID_NAVIRE := "navire"

var reglages: Dictionary
var phare: Node3D
var soeur: CharacterBody3D
var epave: Node3D
var trappe: GesteTenu

var _appel_dans := -1.0     # secondes avant d'appeler le navire ; négatif : rien à faire
var _sortie_dans := -1.0    # secondes avant que la sœur sorte de la cale
var _passages := {}
var _ouverte := false       # la trappe de ce passage-ci
var _avant := {}            # id d'étape → son « ou » et son « repere » d'avant le navire
var _mat_dit := false       # la phrase du mât, une fois par passage
var _rate := false          # reparti sans qu'on ait ouvert la cale : il repassera
var _signes := false        # l'horloge l'annonce (brume) : la cloche a sonné au large
var _pont_vu: Node3D        # le pont de ce passage-ci : un nouveau, c'est qu'il est revenu


func _init(les_reglages: Dictionary, le_phare: Node3D) -> void:
	name = "Cale"
	reglages = les_reglages
	phare = le_phare


func navire() -> Node:
	return get_tree().get_first_node_in_group(&"navire_fantome")


## Appelé par acte1b.gd deux fois par seconde : l'étape en cours de la quête 5 ("" :
## elle n'est pas en cours), le héros, et le temps passé.
func suivre(etape: String, heros: Node3D, delta: float) -> void:
	if etape == "":
		_appel_dans = -1.0
		return
	if navire() == null:
		_sans_le_navire(etape, heros)
		return
	var le_navire := navire()
	_montrer_le_chemin(etape, le_navire)
	_sonner_au_large(etape, heros)
	if etape in ["cloche", "cale"] and le_navire.pont == null and _appel_dans < 0.0:
		_appel_dans = float(reglages["navire"]["appel_apres_s"])
	if _appel_dans >= 0.0:
		_appel_dans -= delta
		if _appel_dans < 0.0:
			_appeler()
	if _sortie_dans >= 0.0:
		_sortie_dans -= delta
		if _sortie_dans < 0.0:
			_faire_sortir_la_soeur()
	if etape == "soeur" and soeur == null and _sortie_dans < 0.0:
		if le_navire.pont != null:
			_faire_sortir_la_soeur()  # la partie relue : elle est encore à bord
		else:
			_passage("emportee", "sœur emportée")


func _appeler() -> void:
	var horloge := Horloge.de(self)
	if horloge == null:
		_noter("cale : pas d'horloge du monde, le navire ne viendra pas")
		return
	if horloge.etat(ID_NAVIRE) != Horloge.ATTENTE:
		return  # il vient déjà
	var refus: String = horloge.appeler(ID_NAVIRE)
	if refus != "":
		_appel_dans = float(reglages["navire"]["reessai_s"])
		_noter("cale : le navire ne vient pas encore (%s), nouvel appel dans %d s" % [refus, roundi(_appel_dans)])
	else:
		_noter("cale : le feu du phare appelle le navire")


## Une ligne du journal de partie, pendant la quête 5.
func sur_trace(texte: String, etape: String) -> void:
	if not texte.begins_with("[navire] "):
		return
	var memoire = get_node("/root/Joueur").histoire
	if texte.begins_with("[navire] la trappe est ouverte"):
		_ouverte = true
		_sortie_dans = float(reglages["soeur"]["apres_s"])
	elif texte.begins_with("[navire] un captif est sauvé"):
		memoire.noter("sauve:captifs", int(memoire.valeur("sauve:captifs", 0)) + 1)
		_noter("cale : captifs sauvés : %d" % int(memoire.valeur("sauve:captifs", 0)))
	elif texte.begins_with("[navire] reparti au large"):
		var emportes := texte.get_slice(", ", 2).to_int()
		if emportes > 0:
			memoire.noter("perdu:captifs", int(memoire.valeur("perdu:captifs", 0)) + emportes)
		_noter("cale : le navire est reparti, étape %s, %d captifs emportés" % [etape, emportes])
		_ouverte = false
		_mat_dit = false
		_sortie_dans = -1.0
		soeur = null
		if etape in ["cloche", "cale"]:
			_appel_dans = float(reglages["navire"]["rappel_s"])
			_noter("cale : il reviendra, nouvel appel dans %d s" % roundi(_appel_dans))
			_rate = true
			var d: Variant = _deroulement()
			if d != null:
				d.dire(str(reglages["navire"]["phrase_rate"]))


# --- Le chemin à bord -------------------------------------------------------------------

# On ne monte que par le mât brisé, qui pend dans l'eau du côté de la grève ; puis, sur le
# pont, par l'escalier d'un flanc jusqu'à la trappe. L'objectif le dit, le repère y va et
# suit le navire. Le navire parti, l'étape reprend son endroit d'avant.
func _montrer_le_chemin(etape: String, le_navire: Node) -> void:
	if not etape in ["cloche", "cale"]:
		return
	var d: Variant = _deroulement()
	if d == null:
		return
	var fiche: Dictionary = d.etape_en_cours()
	if str(fiche.get("id", "")) != etape:
		return
	if not _avant.has(etape):
		_avant[etape] = {"ou": fiche.get("ou"), "repere": fiche.get("repere")}
	var regle: Dictionary = reglages["navire"]
	var pont: Node3D = le_navire.pont
	if pont == null or not is_instance_valid(le_navire.trappe):
		# Pas de navire : l'étape reprend son endroit (la grève) ; raté, l'objectif dit qu'il repassera.
		var ou_sans: Variant = regle["ou_rate"] if _rate else _avant[etape]["ou"]
		if fiche.get("ou") != ou_sans:
			for champ: String in ["ou", "repere"]:
				if _avant[etape][champ] == null:
					fiche.erase(champ)
				else:
					fiche[champ] = _avant[etape][champ]
			if _rate:
				fiche["ou"] = ou_sans
			d.change.emit()
			_noter("cale : pas de navire, l'objectif : %s" % fiche.get("ou", ""))
		return
	if pont != _pont_vu:
		_pont_vu = pont
		_rate = false
	# À terre, au pied du mât ; à bord, à la trappe (la cale : il a pu redescendre).
	var a_bord: bool = etape == "cale" and le_navire.a_bord
	var pied: Array = regle["pied_du_mat"]
	var point: Vector3 = (le_navire.trappe as Node3D).global_position if a_bord \
		else pont.to_global(Vector3(pied[0], pied[1], pied[2]))
	fiche["repere"] = [snappedf(point.x, 0.1), snappedf(point.y, 0.1), snappedf(point.z, 0.1)]
	var ou: String = regle["ou_trappe"] if a_bord else regle["ou_mat"]
	if fiche.get("ou") != ou:
		fiche["ou"] = ou
		d.change.emit()  # l'écran relit l'objectif ; le repère, il le relit tout seul
		_noter("cale : l'objectif, %s ; le repère suit le navire, en (%.0f, %.0f)" % [ou, point.x, point.z])
	if etape == "cloche" and not _mat_dit:
		_mat_dit = true
		d.dire(str(regle["phrase_mat"]))


# Au début des signes (la brume monte, une minute avant), une cloche au large, une fois.
func _sonner_au_large(etape: String, heros: Node3D) -> void:
	var horloge := Horloge.de(self)
	var annonce: bool = horloge != null and horloge.etat(ID_NAVIRE) == Horloge.SIGNES and etape in ["cloche", "cale"]
	if annonce and not _signes and heros != null:
		var couloir: Dictionary = navire().reglages["couloir"]
		var au_large := Vector3(float(couloir["x"]), float(couloir["y_eau"]) + 6.0,
			clampf(heros.global_position.z, float(couloir["de_z"]), float(couloir["a_z"])))
		get_node("/root/Sons").jouer(str(reglages["navire"]["cloche_au_large"]), au_large)
		_noter("cale : une cloche au large, il sera là dans %d s" % roundi(horloge.dans(ID_NAVIRE)))
	_signes = annonce


func _deroulement() -> Variant:
	var acte := get_parent()
	return acte._deroulement() if acte != null and acte.has_method("_deroulement") else null


# La dernière à sortir de la cale. Elle ne sort pas comme les autres.
func _faire_sortir_la_soeur() -> void:
	_sortie_dans = -1.0
	var le_navire := navire()
	if soeur != null or le_navire == null or le_navire.pont == null or le_navire.equipage == null:
		return
	var fiche: Dictionary = reglages["soeur"]
	var place := Vector3(fiche["place"][0], fiche["place"][1], fiche["place"][2])
	soeur = le_navire.equipage.poser(str(fiche["pnj"]), le_navire.pont.au_sol(place))
	_preparer_la_soeur(fiche)


func _preparer_la_soeur(fiche: Dictionary) -> void:
	soeur.set_meta("origine", "la cale")
	if soeur.get("personnage") != null:
		soeur.personnage.definir_nom(str(fiche["nom"]))
	soeur.mort.connect(_sur_mort_de_la_soeur)
	soeur.tree_exiting.connect(func() -> void: soeur = null)
	_noter("cale : la sœur d'Isaure se relève, %s, en %s" % [get_node("/root/Debug").id_de(soeur),
		get_node("/root/Debug").lieu(soeur.global_position)])


func _sur_mort_de_la_soeur() -> void:
	_noter("cale : la sœur d'Isaure est à terre, l'anneau à son doigt")
	_passage("abattue", "sœur abattue")


# --- Sans le navire : une épave échouée -------------------------------------------------

func _sans_le_navire(etape: String, heros: Node3D) -> void:
	if epave == null:
		_echouer()
	if heros != null and etape == "cloche" and heros.global_position.distance_to(epave.global_position) < 16.0:
		_passage("navire", "navire")
	trappe.permis = etape == "cale"
	if etape == "cale" and trappe.fini:
		_passage("cale", "cale ouverte")
	if etape == "soeur" and soeur == null and not _passages.has("abattue"):
		_sortie_dans = -1.0
		var fiche: Dictionary = reglages["soeur"]
		soeur = Apparition.creer(str(fiche["pnj"]))
		soeur.position = trappe.global_position + Vector3(0.0, 0.2, 1.5)
		get_parent().add_child(soeur, true)
		soeur.reapparition = 0.0
		_preparer_la_soeur(fiche)


func _echouer() -> void:
	var fiche: Dictionary = reglages["echouee"]
	var bois: Material = phare._matiere(reglages["phare"]["bois"], reglages["phare"].get("matieres", {}).get("bois", []))
	epave = Phare._poser_une_epave(fiche, bois, phare)
	epave.name = "NavireEchoue"
	var sol: Variant = PlaceDeCombat.terrain(self, epave.global_position + Vector3.UP * 60.0)
	trappe = GesteTenu.new("la trappe de la cale", "arracher la trappe", float(fiche["trappe_tenir_s"]) * 4.0,
		float(fiche["portee_m"]), Vector3(2.0, 1.0, 1.4))
	add_child(trappe)
	trappe.global_position = Vector3(epave.global_position.x + 3.0, (float(sol) if sol != null else epave.global_position.y) + 0.05,
		epave.global_position.z)
	trappe.permis = false
	_noter("cale : pas de navire sur cette carte, une épave échouée le remplace, en %s" % get_node("/root/Debug").lieu(epave.global_position))


func _passage(cle: String, texte: String) -> void:
	if _passages.has(cle):
		return
	_passages[cle] = true
	_noter("passage : %s" % texte)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("histoire", message)
