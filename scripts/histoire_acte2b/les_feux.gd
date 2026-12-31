extends "res://scripts/histoire_acte2b/commun.gd"
## =============================================================================
## les_feux.gd — Quête 10 bis : les feux d'alarme, de la fourche à la porte de guerre
## =============================================================================
## Étapes « torche », « colline » et « carrefour » de 10b_les_sept_feux.json ; chacune attend
## un bûcher (« feu » : son rang). Rien n'est refait ici : la torche, les bûchers et leurs gardes
## sont ceux du lieu (scripts/lieux/feux/feux.gd). C'est le bûcher lui-même qu'on regarde, pas
## une ligne du journal : pris d'avance, ou la carte rouverte après, il compte quand même.
##
## Des feux allumés avant la quête, par jeu : la pluie les a éteints, une seule fois
## (« vu:feux_eteints » dans la mémoire du monde).
## Un feu qu'on ne prend pas ne retient pas l'histoire : la chaîne est coupée (« perdu:feux »), les
## étapes des feux passent, il reste le repli.
## Avec le siège en deux temps : le départ vers la gorge attend le dernier feu.

const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const LIEU := "feux"
const GROUPE_SIEGE := &"siege_deux_temps"
const RETENUE := "quete_10b"
const DEJA_VU := "vu:feux_eteints"
const LAISSE := "perdu:feux"
const REGARDE_S := 0.5

var _dans := 0.0
var _pres_s := 0.0  # au pied du bûcher de l'étape


func _physics_process(delta: float) -> void:
	_dans -= delta
	if _dans > 0.0:
		return
	if not encore_la():
		_liberer_le_siege()
		return
	_dans = REGARDE_S
	var lieu := LieuVivant.trouver(get_tree(), LIEU)
	if lieu == null or lieu.etape == "":
		return  # pas encore posé sur la carte
	if not memoire().sait(DEJA_VU):
		_eteindre_ceux_d_avant(lieu)
		return
	var rang := int(reglages.get("feu", 1))
	if lieu.buchers[rang - 1].allume:
		passage("feu %d pris" % rang)
		deroulement.finir_etape(str(etape.get("id", "")))
	elif memoire().sait(LAISSE):  # la chaîne est déjà coupée : ce feu-là ne sert plus
		_laisser(rang, "")
	elif reglages.has("laisse_a"):
		_voir_s_il_laisse(rang, lieu.buchers[rang - 1].global_position)


# Il est déjà à la porte de guerre, ou il est resté longtemps au pied du bûcher sans le prendre.
func _voir_s_il_laisse(rang: int, bucher: Vector3) -> void:
	var lui := heros()
	if lui == null:
		return
	var ici := Vector2(lui.global_position.x, lui.global_position.z)
	var porte: Array = reglages["laisse_a"]
	if ici.distance_to(Vector2(bucher.x, bucher.z)) <= float(reglages["pres_m"]):
		_pres_s += REGARDE_S
	if ici.distance_to(Vector2(porte[0], porte[1])) <= float(porte[2]):
		_laisser(rang, "il est à la porte de guerre")
	elif _pres_s >= float(reglages["laisse_apres_s"]):
		_laisser(rang, "%d s au pied du bûcher" % roundi(_pres_s))


func _laisser(rang: int, pourquoi: String) -> void:
	if pourquoi != "":
		dire(reglages.get("dit_laisse", []))
	memoire().noter(LAISSE)
	passage("feu %d laissé%s" % [rang, " : " + pourquoi if pourquoi != "" else ""])
	deroulement.finir_etape(str(etape.get("id", "")))


func _commencer() -> void:
	_retenir_le_siege(true)


func _exit_tree() -> void:
	_liberer_le_siege()


# Les feux sont pris, il ne reste que le repli : on peut partir. Sinon, l'étape suivante retient.
func _liberer_le_siege() -> void:
	var quete_en_cours: bool = deroulement != null and str(deroulement.quete_en_cours().get("id", "")) == quete
	if not quete_en_cours or not deroulement.etape_en_cours().has("script"):
		_retenir_le_siege(false)


func _arreter() -> void:
	_liberer_le_siege()


## Un script par feu : le sien pris, il s'en va ; celui du feu suivant est déjà là.
func encore_la() -> bool:
	return en_cours(str(etape.get("id", "")))


func _eteindre_ceux_d_avant(lieu: Node) -> void:
	memoire().noter(DEJA_VU)
	var brulaient: int = lieu.allumes()
	if brulaient == 0:
		return
	noter("les feux d'alarme : %d brûlaient déjà, la pluie les a éteints" % brulaient)
	dire(reglages.get("eteints", []))
	lieu.passer_a("veille")


func _retenir_le_siege(retenir: bool) -> void:
	var siege := get_tree().get_first_node_in_group(GROUPE_SIEGE) if is_inside_tree() else null
	if siege == null or not siege.has_method("retenir_le_depart"):
		return
	if retenir:
		siege.retenir_le_depart(RETENUE, "tant que les feux d'alarme ne sont pas pris")
	else:
		siege.liberer_le_depart(RETENUE)
