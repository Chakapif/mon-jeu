extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## en_chemin_du_retour.gd — Quête 15 : ce qu'on prend sur le chemin du retour vers Maëlle
## =============================================================================
## La pièce commune en_chemin.gd (prise sur le chemin, jamais retenue), avec deux choses de plus,
## sous « en_chemin » dans 15_celle_qui_attendait.json :
##   "deja": "oeuf"     rien à couver : le héros ne porte pas d'œuf (jamais pris, déjà posé
##                      devant un feu, ou déjà éclos) ; l'étape passe ;
##   "deja": "sorcier"  pas de retour du sorcier sur cette carte, ou son portail est déjà
##                      ouvert : on le voit en passant, l'étape passe ;
##   "reveille": id     un lieu vivant (lieu_vivant.gd) qui dort encore : le héros à moins de
##                      « reveille_m » de la place de l'étape, il commence (passer_a(« signe »)).
##                      Une seule fois par carte ouverte ; son déroulement ne change pas.
## Tout au journal, catégorie « histoire ».

const DORT := ["bientot", "absent", "ferme"]

var _reveille := false


func deja(quoi: String) -> bool:
	match quoi:
		"oeuf":
			return str(get_node("/root/Joueur").dragon.get("etape", "")) != "porte"
		"sorcier":
			var lieu := lieu_vivant(str(_regle.get("reveille", "sorcier")))
			return lieu == null or str(lieu.etape) == "ouvert"
	return super.deja(quoi)


func _vivre(delta: float) -> void:
	_reveiller()
	super._vivre(delta)


func _reveiller() -> void:
	var nom := str(_regle.get("reveille", ""))
	if nom == "" or _reveille or _fini:
		return
	var lieu: Array = etape.get("lieu", [])
	if lieu.size() != 3 or distance_a(Vector3(lieu[0], 0.0, lieu[2])) > float(_regle.get("reveille_m", 80.0)):
		return
	var vivant := lieu_vivant(nom)
	if vivant == null:
		return
	_reveille = true
	if str(vivant.etape) in DORT:
		noter("étape %s : le héros approche, %s s'éveille (il était « %s »)" % [id_etape, nom, vivant.etape])
		vivant.passer_a("signe")
	else:
		noter("étape %s : %s est déjà en route (« %s »)" % [id_etape, nom, vivant.etape])
