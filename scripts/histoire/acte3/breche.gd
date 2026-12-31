extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## breche.gd — Quête 12 : le mur que Morvan a fendu en partant
## =============================================================================
## Étape « breche » de 12_le_visiteur.json. Les murs et leur réparation sont ceux du château
## (chateau_cassable.gd, a_reparer.gd). Un pan déjà cassé par le siège : c'est celui-là. Aucun :
## celui de la fiche (« mur », « moitie », « coups ») se fend, une seule fois. Laissée, la brèche
## reste, et l'histoire continue (en_chemin.gd).

const FENDU := "vu:mur_fendu"


func _vivre(delta: float) -> void:
	if not deroulement.memoire().sait(FENDU):
		_fendre()
	super(delta)


func _fendre() -> void:
	var chateau := get_tree().get_first_node_in_group("chateau_cassable")
	if chateau == null:
		return
	deroulement.memoire().noter(FENDU)
	for nom: String in chateau.murs:
		if chateau.murs[nom].etat().any(func(coups: int) -> bool: return coups > 0):
			noter("le mur : le siège a déjà ouvert %s" % nom)
			return
	var mur: Node = chateau.murs.get(str(etape["mur"]))
	if mur == null:
		return
	var ici: Vector3 = mur.milieu(int(etape.get("moitie", 1)))
	mur.encaisser(int(etape.get("coups", 2)), ici, Vector3.BACK)
	noter("le mur : %s se fend tout seul" % etape["mur"])
