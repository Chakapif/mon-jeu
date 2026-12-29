extends "res://scripts/boss_final/foudre/passages/passage.gd"
## Le premier passage, après la leçon : un simple pont. Réglages : « pont ».


func commencer() -> void:
	_poser_un_sol(float(Formes.reglages()["pont"]["demi_largeur_m"]))
	prete.emit()
