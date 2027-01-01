extends "res://outils/pilote_alpha.gd"
## essai_coince.gd — Le héros peut-il sortir d'un endroit où le pilote est resté coincé ? ESSAI CIBLÉ.
##   … -s res://outils/pilote_combats_essai/essai_coince.gd -- traversee=arbalete partie=… reprise=essai pos=-126.3,0.1,-168.6 vers=-121,0,-168
## 1. il y entre à pied, de quatre côtés, tourné vers « vers » (posé à 4 m, déclaré), W tenu 3 s ;
## 2. il est posé à « pos » (déclaré), et marche vers « vers » 2 s ;
## puis, chaque fois, il essaie d'en sortir aux touches : 16 directions, W tenu 1,2 s chacune, puis les
## mêmes en sautant, puis dash et roulade. « SORTI » : à plus de 2,5 m. Les corps touchés sont dits.

var _pos := Vector3.ZERO
var _but := Vector3.ZERO


func _touches() -> String:
	var L: PackedStringArray = []
	for i in _joueur.get_slide_collision_count():
		var c := _joueur.get_slide_collision(i)
		var qui := c.get_collider() as Node
		L.append("%s normale %s" % [str(qui.get_path()).trim_prefix("/root/Main/") if qui != null else "?", c.get_normal().snappedf(0.01)])
	return ", ".join(L) if not L.is_empty() else "rien"


func _sortir(nom: String) -> bool:
	var ici := _joueur.global_position
	print("COINCÉ ? %s | en %s, sol %s, plafond %s | touche : %s" % [nom, ici.snappedf(0.01), _joueur.is_on_floor(), _joueur.is_on_ceiling(), _touches()])
	for mode in ["marche", "saut", "dash"]:
		for k in 16:
			var sens := Vector3(sin(k * TAU / 16.0), 0.0, cos(k * TAU / 16.0))
			for i in 90:
				if _orienter(sens, true):
					break
				await physics_frame
			_lacher_les_pivots()
			_touche(KEY_W, true)
			if mode == "saut":
				await _appuyer(KEY_SPACE)
			elif mode == "dash":
				var t := _touche_d_effet("dash")
				if t != KEY_NONE:
					await _appuyer(t)
			await _attendre(1.2)
			_touche(KEY_W, false)
			if _joueur.global_position.distance_to(ici) > 2.5:
				print("COINCÉ ? %s | SORTI : %s, direction %d sur 16, en %s" % [nom, mode, k, _joueur.global_position.snappedf(0.1)])
				return true
		print("COINCÉ ? %s | %s, 16 directions : toujours en %s | touche : %s" % [nom, mode, _joueur.global_position.snappedf(0.01), _touches()])
	print("COINCÉ ? %s | PAS SORTI" % nom)
	return false


func _jouer_l_histoire() -> void:
	for mot in OS.get_cmdline_user_args():
		for cle in ["pos=", "vers="]:
			if mot.begins_with(cle):
				var v := mot.substr(cle.length()).split_floats(",")
				if cle == "pos=":
					_pos = Vector3(v[0], v[1], v[2])
				else:
					_but = Vector3(v[0], v[1], v[2])
	print("ESSAI CIBLÉ | coincé en %s ? héros posé (déclaré), puis touches seulement | NE PROUVE PAS UNE QUÊTE" % _pos)
	var ratees := 0
	var dehors := (_pos - _but) * Vector3(1.0, 0.0, 1.0)
	for i in 5:
		var de := _pos
		if i > 0:
			de = _pos + dehors.normalized().rotated(Vector3.UP, (i - 2.5) * 0.7) * 4.0
			de = _au_sol(de) + Vector3.UP * 0.1
		_joueur.global_position = de
		_joueur.velocity = Vector3.ZERO
		await _attendre(0.3)
		_touche(KEY_W, true)
		for f in (120 if i == 0 else 180):
			_orienter((_pos if i > 0 and _joueur.global_position.distance_to(_pos) > 1.0 else _but) - _joueur.global_position, true)
			await physics_frame
		_touche(KEY_W, false)
		_lacher_les_pivots()
		if not await _sortir("posé à l'endroit même" if i == 0 else "entré à pied, côté %d" % i):
			ratees += 1
	print("COINCÉ ? | %d fois sur 5 sans pouvoir sortir" % ratees)
	quit(1 if ratees > 0 else 0)
