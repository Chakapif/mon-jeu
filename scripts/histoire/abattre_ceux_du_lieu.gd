extends "res://scripts/histoire/acte2a/etape_jouee.gd"
## =============================================================================
## abattre_ceux_du_lieu.gd — Aller à un lieu de la carte, et abattre ceux qui y sont déjà
## =============================================================================
## Étapes « lances » (quête 8), « epees » et « fosse » (quête 9) : les vieux champs de bataille
## (lieux/champ/champ_des_morts.gd), dont les morts se relèvent à l'approche ; « pierres » (quête
## 12) : les pierres levées, au pays derrière la porte de guerre. Rien n'est posé ici ;
## « reglages » et tout ce qui la finit : ceux_du_lieu.gd. En plus, « de_retour » : phrases dites une
## fois, quand le héros est sur la carte de l'histoire (la quête 12 commence dans la gorge).

const CeuxDuLieu := preload("res://scripts/histoire/ceux_du_lieu.gd")

var _ceux: CeuxDuLieu


func _au_debut() -> void:
	_ceux = CeuxDuLieu.new(deroulement.memoire(), "%s/%s" % [id_quete, id_etape], etape["lieu"], etape.get("reglages", {}), noter)


func _vivre(delta: float) -> void:
	var a_dire: Array = etape.get("reglages", {}).get("de_retour", [])
	var cle := "dit:%s/%s" % [id_quete, id_etape]
	if not a_dire.is_empty() and a_son_tour() and not deroulement.memoire().sait(cle):
		deroulement.memoire().noter(cle)
		dire(a_dire)
	if a_son_tour() and _ceux.fini(delta, get_tree(), heros()):
		finir()
