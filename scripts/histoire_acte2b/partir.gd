extends "res://scripts/histoire_acte2b/commun.gd"
## =============================================================================
## partir.gd — Quête 11, début : la route de la gorge, jusqu'au grand siège
## =============================================================================
## Étape « route » de 11_la_nuit_du_grand_siege.json. Le vrai siège, avec le héros du
## joueur : par le siège en deux temps s'il est sur la carte (siege.partir(), qui emporte
## l'état du château), sinon Sauvegarde.partir_en_visite("grand_siege"). Il réessaie tant qu'il ne peut
## pas partir (en pleine mort, retour au départ en cours) ; la ligne « [carte] il part
## de … pour grand_siege » finit l'étape. Déjà au siège : rien à faire, l'étape est faite.
## « retour » [x, z] : là où la nuit finie le ramène, au village, d'où qu'il soit parti.

const VERS := "grand_siege"
const EmmeneMoi := preload("res://scripts/emmene_moi.gd")

var _dans := 0.0
var _essais := 0


func _commencer() -> void:
	_dans = float(reglages.get("attente_s", 3.0))


func _physics_process(delta: float) -> void:
	if not en_cours(str(etape.get("id", ""))):
		return
	_dans -= delta
	if _dans > 0.0:
		return
	_dans = 2.0
	var sauvegarde := get_node("/root/Sauvegarde")
	if str(sauvegarde.carte) == VERS:
		noter("déjà au grand siège")
		deroulement.finir_etape(str(etape.get("id", "")))
		return
	_essais += 1
	# Le siège en deux temps (s'il est là) emmène lui-même ce qui reste vers la gorge.
	var siege := get_tree().get_first_node_in_group(&"siege_deux_temps")
	var retour := _retour()
	if siege != null and siege.has_method("partir") and str(siege.etape()) == "repli":
		if siege.partir():
			_revenir_la(sauvegarde, retour)
		elif _essais == 1 or _essais % 15 == 0:
			noter("la route de la gorge attend : le siège ne part pas encore (essai %d)" % _essais)
		return
	if sauvegarde.partir_en_visite(VERS):
		_revenir_la(sauvegarde, retour)
	else:
		if _essais == 1 or _essais % 15 == 0:
			noter("la route de la gorge attend : départ impossible pour l'instant (essai %d)" % _essais)


# INF : pas de réglage, ou le pays n'est pas là pour donner la hauteur de son sol.
func _retour() -> Vector3:
	var la: Array = reglages.get("retour", [])
	var pays := get_tree().get_first_node_in_group(&"pays_voisins")
	if la.size() != 2 or pays == null or not pays.est_la():
		return Vector3.INF
	var point := Vector3(float(la[0]), 0.0, float(la[1]))
	return Vector3(point.x, EmmeneMoi.hauteur_au_pays(get_tree(), point) + 0.1, point.z)


func _revenir_la(sauvegarde: Node, retour: Vector3) -> void:
	if retour == Vector3.INF or str(sauvegarde.visite.get("vers", "")) != VERS:
		return
	sauvegarde.visite["position"] = retour
	noter("la nuit finie, il reviendra en %s" % retour.snappedf(0.1))
