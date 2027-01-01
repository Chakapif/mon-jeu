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
##   - la trappe ouverte, la sœur d'Isaure sort la dernière. Le navire ne repart plus avant
##     la fin de la scène : elle à terre, le héros mort, ou le héros qui l'a laissée à bord
##     (alors il l'emporte, on la retrouve à l'église). Captifs emportés ou sœur pas encore
##     levée : rien n'est fini, le navire repassera ;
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
const RETIENT := "la sœur d'Isaure"

var reglages: Dictionary
var phare: Node3D
var soeur: CharacterBody3D
var epave: Node3D
var trappe: GesteTenu

var _appel_dans := -1.0     # secondes avant d'appeler le navire ; négatif : rien à faire
var _sortie_dans := -1.0    # secondes avant que la sœur sorte de la cale
var _etape := ""        # celle de la quête 5 en cours ; "" sinon, ou sa ligne déjà dite
var _ouverte := false       # la trappe de ce passage-ci
var _avant := {}            # id d'étape → son « ou » et son « repere » d'avant le navire
var _mat_dit := false       # la phrase du mât, une fois par passage
var _rate := false          # reparti sans qu'on ait ouvert la cale : il repassera
var _signes := false        # l'horloge l'annonce (brume) : la cloche a sonné au large
var _pont_vu: Node3D        # le pont de ce passage-ci : un nouveau, c'est qu'il est revenu
var _retient := false       # la scène de la cale est en cours : le navire attend
var _soeur_levee := false   # dans ce passage-ci
var _soeur_a_terre := false
var _a_terre_s := 0.0       # depuis quand le héros n'est plus à bord, pendant la scène


func _init(les_reglages: Dictionary, le_phare: Node3D) -> void:
	name = "Cale"
	reglages = les_reglages
	phare = le_phare


func navire() -> Node:
	return get_tree().get_first_node_in_group(&"navire_fantome")


## Appelé par acte1b.gd deux fois par seconde : l'étape en cours de la quête 5 ("" :
## elle n'est pas en cours), le héros, et le temps passé.
func suivre(etape: String, heros: Node3D, delta: float) -> void:
	_etape = etape
	if etape == "":
		_appel_dans = -1.0
		_soeur_levee = false
		_soeur_a_terre = false
		return
	if navire() == null:
		_sans_le_navire(etape, heros)
		return
	var le_navire := navire()
	_montrer_le_chemin(etape, le_navire)
	_sonner_au_large(etape, heros)
	_laisser_partir(le_navire, heros, delta)
	if etape in ["cloche", "cale", "soeur"] and le_navire.pont == null and _appel_dans < 0.0:
		_appel_dans = float(reglages["navire"]["appel_apres_s"])
	if _appel_dans >= 0.0:
		_appel_dans -= delta
		if _appel_dans < 0.0:
			_appeler()
	if _sortie_dans >= 0.0:
		_sortie_dans -= delta
		if _sortie_dans < 0.0:
			_faire_sortir_la_soeur()
	# Les faits, pas seulement leurs lignes : ils ont pu arriver avant l'étape qui les attend.
	if etape == "cloche" and le_navire.a_bord:
		_passage("cloche", "navire")
	elif etape == "cale" and _soeur_levee:
		_passage("cale", "cale ouverte")
	elif etape == "soeur" and _soeur_a_terre:
		_passage("soeur", "sœur abattue")
	elif etape == "soeur" and soeur == null and _sortie_dans < 0.0 and le_navire.pont != null:
		_faire_sortir_la_soeur()  # la partie relue, ou il repasse : elle est encore à bord


# La scène finie, le navire peut repartir : elle à terre, ou le héros mort, ou le héros
# descendu depuis 3 s en la laissant à bord ; et la cale vide.
func _laisser_partir(le_navire: Node, heros: Node3D, delta: float) -> void:
	if not _retient:
		return
	_a_terre_s = 0.0 if le_navire.a_bord else _a_terre_s + delta
	var mort: bool = heros == null or not heros.get_node("CombatJoueur").est_vivant()
	var finie := _soeur_levee and (_soeur_a_terre or _a_terre_s >= 3.0) and int(le_navire.dessous) == 0
	if le_navire.pont == null or mort or finie:
		_retient = false
		le_navire.retenir(RETIENT, false)
		_noter("cale : la scène finie (%s), le navire peut repartir" % ("le héros mort" if mort else "elle à terre" if _soeur_a_terre else "laissée à bord" if finie else "plus de navire"))


func _appeler() -> void:
	var horloge := Horloge.de(self)
	if horloge == null:
		_noter("cale : pas d'horloge du monde, le navire ne viendra pas")
		return
	var signes_s := float(reglages["navire"]["signes_s"])
	if horloge.etat(ID_NAVIRE) != Horloge.ATTENTE:  # il vient déjà : qu'il se hâte
		if horloge.etat(ID_NAVIRE) == Horloge.SIGNES and horloge.dans(ID_NAVIRE) > signes_s:
			horloge.hater(ID_NAVIRE, signes_s)
			navire().brume.monter(signes_s)
		return
	var refus: String = horloge.appeler(ID_NAVIRE, signes_s)
	if refus != "":
		_appel_dans = float(reglages["navire"]["reessai_s"])
		_noter("cale : le navire ne vient pas encore (%s), nouvel appel dans %d s" % [refus, roundi(_appel_dans)])
	else:
		_noter("cale : le feu du phare appelle le navire")


## Une ligne du journal de partie, pendant la quête 5.
func sur_trace(texte: String, etape: String) -> void:
	if not texte.begins_with("[navire] "):
		return
	_etape = etape
	var memoire = get_node("/root/Joueur").histoire
	if texte.begins_with("[navire] la trappe est ouverte"):
		_ouverte = true
		_sortie_dans = float(reglages["soeur"]["apres_s"])
		_retient = true
		_a_terre_s = 0.0
		navire().retenir(RETIENT, true)
	elif texte.begins_with("[navire] un captif est sauvé"):
		memoire.noter("sauve:captifs", int(memoire.valeur("sauve:captifs", 0)) + 1)
		_noter("cale : captifs sauvés : %d" % int(memoire.valeur("sauve:captifs", 0)))
	elif texte.begins_with("[navire] reparti au large"):
		var emportes := texte.get_slice(", ", 2).to_int()
		# Laissée à bord, le héros vivant et à terre, la cale vide : il l'emporte. Sinon, rien de fini.
		if etape == "soeur" and soeur != null and not _soeur_a_terre and emportes == 0 and texte.get_slice(", ", 1) == "sans le héros":
			_passage("soeur", "sœur emportée")
		elif etape == "soeur":
			_noter("cale : la scène n'est pas finie (%s), il repassera" % ("%d captifs emportés" % emportes if emportes > 0 else texte.get_slice(", ", 1)))
		if emportes > 0:
			memoire.noter("perdu:captifs", int(memoire.valeur("perdu:captifs", 0)) + emportes)
		_noter("cale : le navire est reparti, étape %s, %d captifs emportés" % [etape, emportes])
		_ouverte = false
		_mat_dit = false
		_soeur_levee = false
		_soeur_a_terre = false
		_sortie_dans = -1.0
		soeur = null
		if etape in ["cloche", "cale", "soeur"]:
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
	if not etape in ["cloche", "cale", "soeur"]:
		return
	var d: Variant = _deroulement()
	if d == null:
		return
	var fiche: Dictionary = d.etape_en_cours()
	if str(fiche.get("id", "")) != etape:
		return
	if not _avant.has(etape):
		_avant[etape] = {"fiche": fiche, "ou": fiche.get("ou"), "repere": fiche.get("repere"), "journal": fiche.get("journal")}
	var regle: Dictionary = reglages["navire"]
	var pont: Node3D = le_navire.pont
	if pont == null or not is_instance_valid(le_navire.trappe):
		# Pas de navire : l'étape reprend son endroit (la grève) ; raté, l'objectif dit qu'il repassera.
		var ou_sans: Variant = regle["ou_rate"] if _rate else _avant[etape]["ou"]
		if fiche.get("ou") != ou_sans:
			_rendre_la_fiche(etape)
			if _rate:
				fiche["ou"] = ou_sans
			d.change.emit()
			_noter("cale : pas de navire, l'objectif : %s" % fiche.get("ou", ""))
		return
	if pont != _pont_vu:
		_pont_vu = pont
		_rate = false
	# À terre, au pied du mât ; à bord, à la trappe, ou à elle (il a pu redescendre).
	var a_bord: bool = etape != "cloche" and le_navire.a_bord
	var pied: Array = regle["pied_du_mat"]
	var point: Vector3 = pont.to_global(Vector3(pied[0], pied[1], pied[2]))
	if a_bord:
		point = soeur.global_position if etape == "soeur" and is_instance_valid(soeur) else (le_navire.trappe as Node3D).global_position
	fiche["repere"] = [snappedf(point.x, 0.1), snappedf(point.y, 0.1), snappedf(point.z, 0.1)]
	var ou: String = regle["ou_mat"]
	if a_bord:
		ou = regle["ou_trappe"] if etape == "cale" else str(_avant[etape]["ou"])
	if etape == "cloche":
		fiche["journal"] = regle["journal_la"]  # « Attends-le » devient « Monte à bord. »
	if fiche.get("ou") != ou:
		fiche["ou"] = ou
		d.change.emit()  # l'écran relit l'objectif ; le repère, il le relit tout seul
		_noter("cale : l'objectif, %s ; le repère suit le navire, en (%.0f, %.0f)" % [ou, point.x, point.z])
	if etape == "cloche" and not _mat_dit:
		_mat_dit = true
		d.dire(str(regle["phrase_mat"]))


func _rendre_la_fiche(etape: String) -> void:
	var fiche: Dictionary = _avant[etape]["fiche"]
	for champ: String in ["ou", "repere", "journal"]:
		if _avant[etape][champ] == null:
			fiche.erase(champ)
		else:
			fiche[champ] = _avant[etape][champ]


# Les fiches restent en mémoire d'une carte à l'autre : elles sont rendues telles quelles.
func _exit_tree() -> void:
	for etape: String in _avant:
		_rendre_la_fiche(etape)


# Au début des signes (la brume monte), une cloche au large, une fois.
func _sonner_au_large(etape: String, heros: Node3D) -> void:
	var horloge := Horloge.de(self)
	var annonce: bool = horloge != null and horloge.etat(ID_NAVIRE) == Horloge.SIGNES and etape in ["cloche", "cale", "soeur"]
	if annonce and not _signes and heros != null:
		var couloir: Dictionary = navire().reglages["couloir"]
		var au_large := Vector3(float(couloir["x"]), float(couloir["y_eau"]) + 6.0,
			clampf(heros.global_position.z, float(couloir["de_z"]), float(couloir["a_z"])))
		get_node("/root/Sons").jouer(str(reglages["navire"]["cloche_au_large"]), au_large)
		_noter("cale : une cloche au large, il sera là dans %d s" % roundi(horloge.dans(ID_NAVIRE)))
	_signes = annonce


# --- « À tester » : la scène de la cale -------------------------------------------------

## /cale : la quête 5 reprise, le navire à quai tout de suite, le héros sur son pont, à
## côté de la trappe clouée. La scène se joue comme en vrai, mais le navire n'avance pas
## et ne repart qu'après elle.
func scene_a_quai(heros: Node3D) -> void:
	var le_navire := navire()
	var horloge := Horloge.de(self)
	if le_navire == null or horloge == null or heros == null:
		_noter("cale : /cale, pas de navire ou pas d'horloge sur cette carte")
		return
	if le_navire.pont == null:
		if horloge.etat(ID_NAVIRE) == Horloge.ATTENTE:
			var refus: String = horloge.appeler(ID_NAVIRE)
			if refus != "":
				_noter("cale : /cale, le navire ne peut pas venir (%s)" % refus)
				return
		horloge.avancer(maxf(float(horloge.dans(ID_NAVIRE)), 0.0) + 0.1)  # les signes passés d'un coup
		for i in 180:
			if le_navire.pont != null:
				break
			await get_tree().physics_frame
	if le_navire.pont == null:
		_noter("cale : /cale, le navire n'est pas venu")
		return
	le_navire.retenir(RETIENT, true, true)
	_soeur_levee = false  # la scène rejouée : elle est de nouveau dans la cale
	_soeur_a_terre = false
	for i in 3:
		await get_tree().physics_frame  # ses formes entrent dans le monde physique : le pont se touche
	_retient = true
	_a_terre_s = 0.0
	var a_cote: Vector3 = le_navire.pont.au_sol(Vector3(1.2, 0.0, -6.0))
	heros.global_position = le_navire.pont.to_global(a_cote) + Vector3.UP * 0.1
	if heros is CharacterBody3D:
		(heros as CharacterBody3D).velocity = Vector3.ZERO
	heros.reset_physics_interpolation()
	_noter("cale : /cale, le navire à quai, le héros sur le pont à côté de la trappe, en %s" % get_node("/root/Debug").lieu(heros.global_position))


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
	_soeur_levee = true
	_preparer_la_soeur(fiche)
	_passage("cale", "cale ouverte")  # « Arrache la trappe » n'est fini qu'ici : elle est debout


func _preparer_la_soeur(fiche: Dictionary) -> void:
	soeur.set_meta("origine", "la cale")
	if soeur.get("personnage") != null:
		soeur.personnage.definir_nom(str(fiche["nom"]))
	soeur.mort.connect(_sur_mort_de_la_soeur)
	soeur.tree_exiting.connect(func() -> void: soeur = null)
	_noter("cale : la sœur d'Isaure se relève, %s, en %s" % [get_node("/root/Debug").id_de(soeur),
		get_node("/root/Debug").lieu(soeur.global_position)])


func _sur_mort_de_la_soeur() -> void:
	_soeur_a_terre = true
	_noter("cale : la sœur d'Isaure est à terre, l'anneau à son doigt")
	_passage("soeur", "sœur abattue")


# --- Sans le navire : une épave échouée -------------------------------------------------

func _sans_le_navire(etape: String, heros: Node3D) -> void:
	if epave == null:
		_echouer()
	if heros != null and etape == "cloche" and heros.global_position.distance_to(epave.global_position) < 16.0:
		_soeur_a_terre = false
		_passage("cloche", "navire")
	trappe.permis = etape == "cale"
	if etape == "cale" and trappe.fini:
		_passage("cale", "cale ouverte")
	if etape == "soeur" and _soeur_a_terre:
		_passage("soeur", "sœur abattue")
	elif etape == "soeur" and soeur == null:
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


# Seulement à l'étape qui l'attend : dite trop tôt, sa ligne serait perdue. Tant qu'elle dure, suivre() la redit.
func _passage(etape: String, texte: String) -> void:
	if _etape != etape:
		return
	_etape = ""
	_noter("passage : %s" % texte)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("histoire", message)
