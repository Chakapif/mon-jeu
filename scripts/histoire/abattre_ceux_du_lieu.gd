extends "res://scripts/histoire/acte2a/etape_jouee.gd"
## =============================================================================
## abattre_ceux_du_lieu.gd — Aller à un lieu de la carte, et abattre ceux qui y sont déjà
## =============================================================================
## Étapes « lances » (quête 8), « epees » et « fosse » (quête 9) : les vieux champs de bataille
## (lieux/champ/champ_des_morts.gd), dont les morts se relèvent à l'approche. Rien n'est posé ici ;
## « reglages » et tout ce qui la finit : ceux_du_lieu.gd.

const CeuxDuLieu := preload("res://scripts/histoire/ceux_du_lieu.gd")

var _ceux: CeuxDuLieu


func _au_debut() -> void:
	_ceux = CeuxDuLieu.new(deroulement.memoire(), "%s/%s" % [id_quete, id_etape], etape["lieu"], etape.get("reglages", {}), noter)


func _vivre(delta: float) -> void:
	if a_son_tour() and _ceux.fini(delta, get_tree(), heros()):
		finir()


## Le repère (ecran_histoire.gd) : eux, une fois le héros venu.
func but_de_l_histoire() -> Variant:
	return _ceux.ou_ils_sont(get_tree()) if _ceux != null else null
