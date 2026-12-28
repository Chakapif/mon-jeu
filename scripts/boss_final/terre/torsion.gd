extends RefCounted
## =============================================================================
## torsion.gd — Il se tord : son dos penche d'un côté, puis de l'autre
## =============================================================================
## Le dos roule autour de son axe et emporte ce qu'il porte vers le bas. Passé une
## part de son angle, on glisse, sauf du côté le plus haut : c'est là qu'il faut
## courir. phase_dos.gd le fait avancer. Réglages : terre.json, « dos », « torsion ».

## De -1 à 1. Positif : le côté +X (repère de la course) est le plus haut.
var penche := 0.0

var _reglages: Dictionary
var _temps := 0.0
var _cote := 1.0


func _init(reglages: Dictionary) -> void:
	_reglages = reglages


func arreter() -> void:
	penche = 0.0
	_temps = 0.0


## [param active] : quelqu'un court sur les anneaux qui se tordent, et personne ne
## paie. Sinon le dos se redresse, et tout recommence du début.
func avancer(delta: float, active: bool) -> void:
	if not active:
		_temps = 0.0
		penche = move_toward(penche, 0.0, delta / float(_reglages["revient_s"]))
		return
	_temps += delta
	var penche_a := float(_reglages["droit_s"])
	var tient_a := penche_a + float(_reglages["penche_s"])
	var revient_a := tient_a + float(_reglages["tient_s"])
	var fin := revient_a + float(_reglages["revient_s"])
	penche = _cote * (smoothstep(penche_a, tient_a, _temps) - smoothstep(revient_a, fin, _temps))
	if _temps >= fin:
		_temps = 0.0
		_cote = -_cote


## En radians, autour de l'axe du corps.
func angle() -> float:
	return deg_to_rad(float(_reglages["angle"])) * penche


## Le côté le plus haut : 1, -1, ou 0 quand il est droit.
func cote_haut() -> float:
	return signf(penche) if absf(penche) > 0.05 else 0.0


## Mètres par seconde dont un héros glisse, à [param ecart] mètres du milieu (dans
## le repère de la course).
func glissade(ecart: float) -> float:
	var des := float(_reglages["glisse_des"])
	var force := clampf((absf(penche) - des) / (1.0 - des), 0.0, 1.0)
	var abri := 1.0 - smoothstep(0.2, float(_reglages["a_l_abri_m"]), ecart * cote_haut())
	return -cote_haut() * force * abri * float(_reglages["glisse_allure"])
