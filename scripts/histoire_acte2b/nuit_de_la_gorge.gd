extends "res://scripts/histoire_acte2b/commun.gd"
## =============================================================================
## nuit_de_la_gorge.gd — Quête 11 : ce que l'histoire ajoute à la nuit du grand siège
## =============================================================================
## Étape « nuit » de 11_la_nuit_du_grand_siege.json. La nuit elle-même est celle de l'agent
## « siege » (scripts/grand_siege/nuit.gd) : on n'y change rien, on la regarde et on y ajoute.
##   - Ceux qui sont là ou pas : phrases « presents » (selon la mémoire : mercenaires payés,
##     Thibault vivant, l'enfant sauvé), dites au début, l'une après l'autre.
##   - Les mercenaires payés relèvent les défenseurs tombés (« releves_mercenaires » fois),
##     puis s'en vont quand le mur tombe : ils ne restent que pour l'or. Thibault vivant en
##     relève aussi (« releves_thibault »), et reste.
##   - Gaspard : le bélier à la porte, « gaspard_apres_s » plus tard, la poterne s'ouvre de
##     l'intérieur. Dehors, devant l'armée, son fils, mort depuis longtemps. Gaspard le prend
##     dans ses bras et ne se relève pas.
##   - Roland : le mur tombé, quand la vie du héros passe sous « seuil_roland », il prend le
##     coup à sa place (le héros retrouve « vie_rendue » de sa vie). Jamais pris avant la dernière
##     charge : il tombe là, et le roi appelle son cheval (grand_siege/derniere_charge.gd).
##   - Le jeu fermé pendant la nuit : la partie se rouvre sur sa carte, pas dans la gorge. Il y
##     repart de lui-même « retour_s » plus tard, comme au début de la quête (partir.gd).
## La fiche finit l'étape sur « [siege] … la nuit est tenue ».

const Nuit := preload("res://scripts/grand_siege/nuit.gd")

var nuit: Node3D
var _debut_dit := false
var _releves := 0
var _mercenaires_partis := false
var _gaspard_dans := -1.0
var _gaspard_fait := false
var _gaspard_tombe_dans := -1.0
var _gaspard: Node3D
var _roland_fait := false
var _branches: Array[Node3D] = []
var _retour_dans := -1.0
## Ramène le héros dans la gorge ; vrai si c'est parti (un test met le sien).
var repartir := func() -> bool: return get_node("/root/Sauvegarde").partir_en_visite("grand_siege")


func _commencer() -> void:
	get_node("/root/Joueur").personnage.pv_change.connect(_sur_pv)
	get_node("/root/Debug").ligne_notee.connect(_sur_ligne)


func _arreter() -> void:
	var personnage = get_node("/root/Joueur").personnage
	if personnage.pv_change.is_connected(_sur_pv):
		personnage.pv_change.disconnect(_sur_pv)
	if get_node("/root/Debug").ligne_notee.is_connected(_sur_ligne):
		get_node("/root/Debug").ligne_notee.disconnect(_sur_ligne)


func _physics_process(delta: float) -> void:
	if not _trouver_la_nuit():
		_revenir_dans_la_gorge(delta)
		return
	_retour_dans = -1.0
	if not _debut_dit:
		_debut_dit = true
		_dire_qui_est_la()
	_brancher_les_defenseurs()
	_surveiller_le_mur()
	_mener_gaspard(delta)


# La partie rouverte ailleurs que dans la gorge : sans ça, rien n'y ramenait, et l'étape restait là.
func _revenir_dans_la_gorge(delta: float) -> void:
	if heros() == null or get_node("/root/Sauvegarde").en_visite() or not en_cours(str(etape.get("id", ""))):
		return
	if _retour_dans < 0.0:
		_retour_dans = float(reglages.get("retour_s", 6.0))
		noter("la nuit de la gorge n'est pas finie : il y repart dans %.0f s" % _retour_dans)
		dire([{"qui": "", "texte": str(reglages.get("retour_texte", "")), "voix": ""}])
		return
	_retour_dans -= delta
	if _retour_dans <= 0.0:
		_retour_dans = 2.0  # refusé (en pleine mort, retour au départ) : il réessaie
		if repartir.call():
			noter("retour dans la gorge")


func _trouver_la_nuit() -> bool:
	if is_instance_valid(nuit) and nuit.is_inside_tree():
		return true
	var scene := get_tree().current_scene
	var trouvee: Variant = scene.get("nuit") if scene != null else null
	if not trouvee is Node3D or not (trouvee as Node3D).is_inside_tree():
		return false
	nuit = trouvee
	_branches.clear()
	nuit.acte_change.connect(_sur_acte)
	var derniere: Node = nuit.get_node_or_null("DerniereCharge")
	if derniere != null:
		derniere.appel.connect(_sur_appel.bind(derniere))
	noter("la nuit de la gorge : l'histoire la suit (%s)" % ("vraie" if nuit.vraie_mort() else "essai"))
	return true


func _dire_qui_est_la() -> void:
	var payes: Variant = memoire().valeur("paye:mercenaires", false)
	noter("dans la gorge : mercenaires %s, Thibault %s, Isaure %s, l'enfant %s, Gaspard et Roland là" % [
		"payés (%s pièces)" % payes if _payes() else "absents",
		"mort" if memoire().est_mort("thibault") else "là",
		"morte" if memoire().est_mort("isaure") else "là",
		"là" if memoire().sait("sauve:enfant") else "absent"])
	dire_peu_a_peu(reglages.get("presents", []))


func _payes() -> bool:
	return memoire().sait("paye:mercenaires")


# --- Ceux qui relèvent les tombés -----------------------------------------------------------

func _releves_permis() -> int:
	var n := 0
	if _payes() and not _mercenaires_partis:
		n += int(reglages.get("releves_mercenaires", 6))
	if not memoire().est_mort("thibault"):
		n += int(reglages.get("releves_thibault", 2))
	return n


func _brancher_les_defenseurs() -> void:
	for homme: Node3D in nuit.defenseurs:
		if is_instance_valid(homme) and not homme in _branches:
			_branches.append(homme)
			homme.tombe.connect(_sur_tombe.bind(homme))


func _sur_tombe(homme: Node3D) -> void:
	if _releves >= _releves_permis():
		return
	_releves += 1
	var qui := "un mercenaire" if _payes() and not _mercenaires_partis else "Thibault"
	noter("%s relève un défenseur (%d sur %d)" % [qui, _releves, _releves_permis()])
	get_tree().create_timer(float(reglages.get("relever_s", 4.0))).timeout.connect(func() -> void:
		if is_instance_valid(homme):
			homme.relever())


func _surveiller_le_mur() -> void:
	if nuit.suite != null and nuit.suite.mur_tombe and not _gaspard_fait and _gaspard_dans < 0.0:
		_gaspard_dans = float(reglages.get("gaspard_sans_belier_s", 5.0))  # le bélier n'est jamais venu
		noter("le mur est tombé sans bélier : Gaspard dans %d s" % roundi(_gaspard_dans))
	if _mercenaires_partis or not _payes() or nuit.suite == null or not nuit.suite.mur_tombe:
		return
	_mercenaires_partis = true
	noter("le mur tombe : les mercenaires s'en vont, après %d relevés" % _releves)
	dire_peu_a_peu(reglages.get("mercenaires_partent", []))


# --- Gaspard ---------------------------------------------------------------------------------

func _sur_acte(acte: int) -> void:
	noter("la nuit passe à l'acte %d" % acte)
	if acte == Nuit.Acte.BELIER and _gaspard_dans < 0.0 and not _gaspard_fait:
		_gaspard_dans = float(reglages.get("gaspard_apres_s", 30.0))


func _mener_gaspard(delta: float) -> void:
	if _gaspard_tombe_dans > 0.0:
		_gaspard_tombe_dans -= delta
		if _gaspard_tombe_dans <= 0.0 and is_instance_valid(_gaspard):
			_gaspard.rotation_degrees.x = -90.0
			_gaspard.position.y += 0.25
			noter("Gaspard ne se relève pas")
			dire_peu_a_peu(reglages.get("gaspard_tombe", []))
	if _gaspard_fait or _gaspard_dans < 0.0:
		return
	_gaspard_dans -= delta
	if _gaspard_dans > 0.0:
		return
	var poterne: Node3D = nuit.poterne
	if poterne != null and not poterne.ouverte and not poterne.basculer():
		_gaspard_dans = 1.0  # quelqu'un est sur le seuil : il réessaie
		return
	_gaspard_fait = true
	memoire().noter("mort:gaspard")
	memoire().noter("vu:fils_gaspard")
	var seuil: Vector3 = nuit.to_global(Nuit.POTERNE_OU)
	var fils := Vector3(seuil.x, nuit.hauteur(seuil.x, seuil.z - 9.0), seuil.z - 9.0)
	_gaspard = figurant("pnj_marchand", Vector3(seuil.x, nuit.hauteur(seuil.x, seuil.z - 8.0), seuil.z - 8.0))
	figurant(str(reglages.get("fils", "squelette_guerrier")), fils, true)
	_gaspard_tombe_dans = float(reglages.get("gaspard_tombe_s", 8.0))
	noter("Gaspard ouvre la poterne de l'intérieur, à %s de la nuit : son fils est devant l'armée" % _heure())
	dire_peu_a_peu(reglages.get("gaspard", []))


# --- Roland ----------------------------------------------------------------------------------

func _sur_pv(pv: int, pv_max: int) -> void:
	if _roland_fait or nuit == null or not is_instance_valid(nuit) or pv <= 0 or pv_max <= 0:
		return
	if nuit.suite == null or not nuit.suite.mur_tombe or not nuit.en_cours():
		return
	if float(pv) / pv_max > float(reglages.get("seuil_roland", 0.3)):
		return
	_roland_prend_le_coup("le coup qui tuait presque le héros (%d / %d)" % [pv, pv_max])
	var rendu := roundi(pv_max * float(reglages.get("vie_rendue", 0.6))) - pv
	if rendu > 0:
		get_node("/root/Joueur").personnage.modifier_pv.call_deferred(rendu)


# Le roi va appeler son cheval : Roland est tombé d'abord, et ce qu'on dit de lui est lu avant que le roi
# parle. Le reste a passé son moment.
func _sur_appel(derniere: Node) -> void:
	var de_lui: Array = reglages.get("roland", [])
	var avant := _a_dire.size()
	_a_dire = _a_dire.filter(func(phrase: Dictionary) -> bool: return phrase in de_lui)
	if _a_dire.size() < avant:
		noter("%d phrase(s) laissée(s) : le roi va charger" % (avant - _a_dire.size()))
	if not _roland_fait:
		_roland_prend_le_coup("le dernier coup de la nuit, avant la charge du roi")
	if _a_dire.is_empty():
		return
	_prochaine = 0.0
	derniere.laisser_parler((_a_dire.size() - 1) * float(reglages.get("entre_deux_phrases_s", 5.5)) + 2.5)


func _sur_ligne(ligne: String) -> void:
	if not _roland_fait and ligne.begins_with("[siege] ") and ligne.contains("la nuit est tenue"):
		_roland_prend_le_coup("le dernier coup du seigneur draugr, à l'aube")


func _roland_prend_le_coup(quoi: String) -> void:
	_roland_fait = true
	memoire().noter("mort:roland")
	var lui := heros()
	if lui != null:
		figurant("pnj_maitre_d_armes", lui.global_position + lui.global_transform.basis.x * 1.2, true)
	noter("Roland prend le coup destiné au héros, à %s : %s" % [_heure(), quoi])
	dire_peu_a_peu(reglages.get("roland", []))


func _heure() -> String:
	if nuit == null or not is_instance_valid(nuit):
		return "?"
	return "%d:%02d" % [int(nuit.heure) / 60, int(nuit.heure) % 60]
