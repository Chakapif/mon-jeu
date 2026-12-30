extends Node3D
## =============================================================================
## osric.gd — Osric, le vieux roi, sur son trône au fond de la grande salle
## =============================================================================
## Posé dans scenes/chateau_nord/grande_salle.tscn (la Forteresse du Nord, carte d'essai).
## Réglages : data/essai/osric.json (modèle, places, gestes). Il ne parle pas : ses phrases
## sont celles de l'histoire (personnages.json, « osric »).
##   assis   sur son trône, immobile, il regarde la porte : jusqu'à la quête 11 ;
##   debout  devant son trône, mains sur l'épée : dès que l'histoire sait « fait:osric_debout ».
## Journal : « [osric] posé : … » à son arrivée, « [osric] se lève » / « se rassoit » quand
## l'histoire change, « [osric] modèle absent : … ».

const CHEMIN := "res://scripts/bdd/data/essai/osric.json"
const DEBOUT := "fait:osric_debout"

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
var modele: Node3D
var lecteur: AnimationPlayer
## « assis » ou « debout ».
var geste := ""


func _ready() -> void:
	name = "Osric"
	add_to_group(&"osric")
	var chemin := str(reglages["modele"])
	if not ResourceLoader.exists(chemin):
		_noter("modèle absent : %s" % chemin)
		return
	modele = (load(chemin) as PackedScene).instantiate()
	add_child(modele)
	lecteur = modele.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var memoire := _memoire()
	if memoire != null:
		memoire.change.connect(func(cle: String, _v: Variant) -> void:
			if cle == DEBOUT:
				_prendre(_voulu(), true))
	_prendre(_voulu(), false)


func _memoire() -> Node:
	var joueur := get_node_or_null("/root/Joueur")
	return joueur.histoire if joueur != null and "histoire" in joueur else null


func _voulu() -> String:
	var memoire := _memoire()
	return "debout" if memoire != null and memoire.sait(DEBOUT) else "assis"


# Sa place et son geste : « assis » sur l'assise du trône, « debout » devant.
func _prendre(voulu: String, change: bool) -> void:
	if voulu == geste:
		return
	geste = voulu
	var fiche: Dictionary = reglages[voulu]
	var place: Array = fiche["place"]
	position = Vector3(place[0], place[1], place[2])
	rotation_degrees.y = float(fiche.get("cap_deg", 0.0))
	var joue := lecteur != null and lecteur.has_animation(voulu)
	if joue:
		lecteur.get_animation(voulu).loop_mode = Animation.LOOP_LINEAR  # une pose tenue
		lecteur.play(voulu)
		lecteur.advance(0.0)
	if change:
		_noter("%s : geste « %s », à %s dans la grande salle" % ["se lève" if voulu == "debout" else "se rassoit", voulu, position])
	else:
		_noter("posé : %s, geste « %s », à %s dans la grande salle" % [str(reglages["modele"]).get_file(), voulu if joue else "aucun", position])


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("osric", quoi)
