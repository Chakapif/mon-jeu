extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## un_toit.gd — Quête 12 : bâtir sa maison, et y poser un lit
## =============================================================================
## Étape « maison » de 12_le_visiteur.json. On bâtit où l'on veut, avec le mode du jeu (H,
## construction.gd) : le lit posé sur son plancher finit l'étape. Une maison d'un héros d'avant,
## déjà avec son lit : elle passe. La nuit n'attend pas : au bout de « nuit_dans_s », elle vient,
## toit ou pas. Parler à celle de la suite (« parle ») la fait venir aussi. On bâtit encore après,
## sans quête ; ce qui est commencé reste (Sauvegarde.compte).

const MAISON := "maison"  # Sauvegarde.compte (construction.gd)

var _reste := 0.0
var _regarde := 0.0
var _deja := false


func _au_debut() -> void:
	super()
	_reste = float(etape.get("nuit_dans_s", 900.0))
	_deja = a_un_lit()


static func pieces(compte: Dictionary) -> Array:
	var lues: Variant = compte.get(MAISON, [])
	return lues.filter(func(p: Variant) -> bool: return p is Dictionary and p.has("piece")) if lues is Array else []


func a_un_lit() -> bool:
	return a_un_lit_dans(get_node("/root/Sauvegarde").compte)


static func a_un_lit_dans(compte: Dictionary) -> bool:
	return pieces(compte).any(func(p: Dictionary) -> bool: return p["piece"] == "lit")


func _vivre(delta: float) -> void:
	if _deja:
		deroulement.memoire().noter("fait:maison_batie")
		_passer("déjà")
		return
	if not deroulement.memoire().sait("vu:toit_commence") and not pieces(get_node("/root/Sauvegarde").compte).is_empty():
		deroulement.memoire().noter("vu:toit_commence")
	super(delta)
	_reste -= delta
	_regarde -= delta
	if _regarde > 0.0 or not a_son_tour():
		return
	_regarde = 0.5
	if a_un_lit():
		deroulement.memoire().noter("fait:maison_batie")
		finir("un lit sous son toit, %d pièces" % pieces(get_node("/root/Sauvegarde").compte).size())
	elif _reste <= 0.0:
		_passer("laissé")
