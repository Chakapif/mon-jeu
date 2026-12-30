extends "res://scripts/histoire_acte2b/commun.gd"
## =============================================================================
## partir.gd — Quête 11, début : la route de la gorge, jusqu'au grand siège
## =============================================================================
## Étape « route » de 11_la_nuit_du_grand_siege.json. Le vrai siège, avec le héros du
## joueur : par le siège en deux temps s'il est sur la carte (siege.partir(), qui emporte
## l'état du château), sinon Sauvegarde.partir_en_visite("grand_siege"). Il réessaie tant qu'il ne peut
## pas partir (en pleine mort, retour au départ en cours) ; la ligne « [carte] il part
## de … pour grand_siege » finit l'étape. Déjà au siège : rien à faire, l'étape est faite.

const VERS := "grand_siege"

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
	if siege != null and siege.has_method("partir") and str(siege.etape()) == "repli":
		if not siege.partir() and (_essais == 1 or _essais % 15 == 0):
			noter("la route de la gorge attend : le siège ne part pas encore (essai %d)" % _essais)
		return
	if not sauvegarde.partir_en_visite(VERS):
		if _essais == 1 or _essais % 15 == 0:
			noter("la route de la gorge attend : départ impossible pour l'instant (essai %d)" % _essais)
