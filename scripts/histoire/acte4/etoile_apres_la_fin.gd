extends Node
## =============================================================================
## etoile_apres_la_fin.gd — Le Nord endormi : une étoile tombe, une fois
## =============================================================================
## Histoire, quête 18 : un « decor » de la fiche, posé à chaque ouverture de carte tant que
## « fait:fin_eteinte » est su et « vu:etoile_apres_la_fin » ne l'est pas. L'image revenue, le
## héros libre depuis « etoile_apres_s » secondes (pas de combat, pas de vague, sur le sol : ce
## que demande pluie_d_etoiles.gd), une étoile tombe loin de lui, avec son gardien. La mémoire
## le note : elle ne retombe plus d'ici, l'horloge du monde fait les suivantes.
## Rien n'attend le héros : il y va, ou non. Réglages : « reglages » de la fiche 18.

const Outils := preload("res://scripts/histoire/acte4/outils_acte4.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const VU := "vu:etoile_apres_la_fin"
const REGARD_S := 1.0

var _deroulement
var _attendre_s := 30.0
var _libre_s := 0.0
var _regard := 0.0
var _raison := ""


## Appelé par l'histoire quand le décor est posé.
func poser(deroulement, _decor: Dictionary) -> void:
	_deroulement = deroulement
	var fiche := Recit.par_numero(18, deroulement.dossier)
	_attendre_s = float(fiche.get("reglages", {}).get("etoile_apres_s", _attendre_s))
	Outils.noter(self, "après la fin : une étoile tombera, le héros libre depuis %.0f s" % _attendre_s)


func _process(delta: float) -> void:
	_regard -= delta
	if _regard > 0.0 or _deroulement == null:
		return
	_regard = REGARD_S
	if _deroulement.memoire().sait(VU):
		return
	var pluie := get_tree().get_first_node_in_group("pluie_d_etoiles")
	var heros := Outils.heros(self)
	var raison := "la pluie d'étoiles est éteinte" if pluie == null else ""
	if raison == "" and pluie.en_cours():
		raison = "une étoile est déjà là"
	if raison == "":
		raison = pluie.pourquoi_pas(heros)
	if raison != "":
		_libre_s = 0.0
		_attente(raison)
		return
	_libre_s += REGARD_S
	if _libre_s < _attendre_s:
		return
	var ou: Variant = pluie.chercher(heros.global_position)
	if ou == null:
		_attente("aucun endroit dégagé autour du héros")
		return
	_deroulement.memoire().noter(VU)
	pluie.tomber(ou)
	Outils.noter(self, "après la fin : une étoile tombe en %s" % (ou as Vector3).snappedf(0.1))
	_deroulement.dire([{"qui": "", "texte": "Quelque chose tombe encore du ciel.", "voix": ""}])
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _attente(raison: String) -> void:
	if raison != _raison:
		_raison = raison
		Outils.noter(self, "après la fin : l'étoile attend (%s)" % raison)
