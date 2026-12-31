extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## un_toit.gd — Quête 12 : bâtir sa maison, et y poser un lit
## =============================================================================
## Étape « maison » de 12_le_visiteur.json. On bâtit où l'on veut, avec le mode du jeu (H,
## construction.gd) : le lit posé sur son plancher finit l'étape. Une maison d'un héros d'avant,
## déjà avec son lit : elle passe. La nuit ne vient qu'après, quel que soit le temps qu'il y met ; ce
## qui est commencé reste (Sauvegarde.compte).

const MAISON := "maison"  # Sauvegarde.compte (construction.gd)

var _commencee_sans := false  # sans lit quand l'étape a commencé : le poser la finit, « déjà » non


func _au_debut() -> void:
	super()
	_commencee_sans = not a_un_lit()


static func pieces(compte: Dictionary) -> Array:
	var lues: Variant = compte.get(MAISON, [])
	return lues.filter(func(p: Variant) -> bool: return p is Dictionary and p.has("piece")) if lues is Array else []


func a_un_lit() -> bool:
	return a_un_lit_dans(get_node("/root/Sauvegarde").compte)


static func a_un_lit_dans(compte: Dictionary) -> bool:
	return pieces(compte).any(func(p: Dictionary) -> bool: return p["piece"] == "lit")


func deja(quoi: String) -> bool:
	if quoi != "maison":
		return super.deja(quoi)
	if _commencee_sans or not a_un_lit():
		return false
	deroulement.memoire().noter("fait:maison_batie")
	return true


func _suivre() -> void:
	if a_un_lit():
		deroulement.memoire().noter("fait:maison_batie")
		finir("un lit sous son toit, %d pièces" % pieces(get_node("/root/Sauvegarde").compte).size())
