extends "res://scripts/histoire/acte2a/etape_jouee.gd"
## =============================================================================
## paroles_du_lieu.gd — Ce qu'on entend pendant un combat de lieu (le roi du tumulus qui supplie)
## =============================================================================
## Le combat est celui du lieu, inchangé ; la fiche finit l'étape par « trace » ou « cible ».
## Dans la fiche :
##   "repliques_du_lieu": [{"trace", "qui", "texte", "voix"}] : chaque ligne du journal de partie
##       qui reconnaît « trace » fait dire sa phrase, une seule fois par lancement de l'étape.

var _dites := {}
var _regex := {}


func _sur_ligne(texte: String) -> void:
	if not a_son_tour():
		return
	var lignes: Array = etape.get("repliques_du_lieu", [])
	for i in lignes.size():
		if _dites.has(i):
			continue
		var ligne: Dictionary = lignes[i]
		var motif := str(ligne.get("trace", ""))
		if not _regex.has(motif):
			_regex[motif] = RegEx.create_from_string(motif)
		if _regex[motif].is_valid() and _regex[motif].search(texte) != null:
			_dites[i] = true
			dire.call_deferred([ligne])
