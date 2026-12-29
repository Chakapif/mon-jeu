extends "res://scripts/boss_final/foudre/passages/passage.gd"
## =============================================================================
## balayage.gd — Placement (thème du Phénix) : des murs balaient le pont
## =============================================================================
## Chaque mur a un trou, et le trou glisse : on se place dedans. Ni saut, ni dash, ni
## bouclier n'y font rien. Du trou d'un mur au trou du suivant, on a toujours le temps,
## quitte à ne pas avancer. Raté : on paie et on recule.
## Réglages : « balayage » dans foudre.json.

const CONTACT_M := 0.4

## {"devant": mètres, "trou": côté de son milieu, "glisse": m/s, "noeud", "pans", "passes"}
var murs: Array[Dictionary] = []

var _r: Dictionary = Formes.reglages()["balayage"]
var _demi := float(_r["demi_largeur_m"])
var _demi_trou := float(_r["trou_m"]) / 2.0
var _vitesse := float(_r["vitesse_ms"])


func commencer() -> void:
	_poser_un_sol(_demi)
	var devant := debut + float(_r["premier_m"])
	while devant < fin:
		_ajouter(devant)
		devant += float(_r["espacement_m"])
	prete.emit()


func demi_trou() -> float:
	return _demi_trou - RAYON_DU_HEROS


func _jouer(delta: float) -> void:
	for mur in murs.duplicate():
		mur["devant"] -= _vitesse * delta
		mur["trou"] += mur["glisse"] * delta
		var limite := _demi - _demi_trou
		if absf(mur["trou"]) > limite:
			mur["trou"] = clampf(mur["trou"], -limite, limite)
			mur["glisse"] = -mur["glisse"]
		_placer(mur)
		if mur["devant"] < debut + 0.5:
			murs.erase(mur)
			mur["noeud"].queue_free()
			continue
		for joueur: CharacterBody3D in p.joueurs_debout():
			_croiser(mur, joueur)
	if (murs.is_empty() or fin - murs[-1]["devant"] >= float(_r["espacement_m"])) and _loin_de_tous(fin, float(_r["espacement_m"])):
		_ajouter(fin)


func _croiser(mur: Dictionary, joueur: CharacterBody3D) -> void:
	var ici := ou(joueur.global_position)
	if joueur in mur["passes"] or ici.y < debut or absf(mur["devant"] - ici.y) > CONTACT_M:
		return
	if absf(ici.x - mur["trou"]) <= demi_trou():
		if mur["devant"] <= ici.y:  # il est vraiment derrière lui
			mur["passes"].append(joueur)
			franchi(joueur)
		return
	mur["passes"].append(joueur)
	heurter(joueur, "feu", "mur", float(_r["recul_m"]))


func _ajouter(devant: float) -> void:
	var limite := _demi - _demi_trou
	var avant: float = murs[-1]["trou"] if not murs.is_empty() else 0.0
	var decalage: Array = _r["decalage_m"]
	var ecart := randf_range(decalage[0], decalage[1]) * (1.0 if randf() < 0.5 else -1.0)
	if absf(avant + ecart) > limite:
		ecart = -ecart
	var noeud := Node3D.new()
	add_child(noeud)
	var pans: Array[MeshInstance3D] = []
	var barrages: Array[StaticBody3D] = []
	for i in 2:
		barrages.append(_barrer_la_teleportation(noeud, Vector3(_demi * 2.0, float(_r["hauteur_m"]), 0.2)))
		var pan := Formes.rideau(Vector2(1.0, float(_r["hauteur_m"])), Formes.couleur("case"), 0.35)
		pan.position.y = float(_r["hauteur_m"]) / 2.0
		noeud.add_child(pan)
		pans.append(pan)
	# Le trou se voit d'en haut comme de face : deux poteaux et un trait au sol.
	var poteaux: Array[MeshInstance3D] = []
	for i in 2:
		var poteau := Formes.borne(float(_r["hauteur_m"]) + 0.3, Formes.couleur("case"))
		noeud.add_child(poteau)
		poteaux.append(poteau)
	var mur := {"devant": devant, "trou": clampf(avant + ecart, -limite, limite),
		"glisse": float(_r["glisse_ms"]) * (1.0 if randf() < 0.5 else -1.0), "noeud": noeud, "pans": pans, "barrages": barrages,
		"poteaux": poteaux, "passes": []}
	murs.append(mur)
	_placer(mur)


func _placer(mur: Dictionary) -> void:
	mur["noeud"].position.z = -mur["devant"]
	for i in 2:
		var bord: float = -_demi if i == 0 else _demi
		var lisiere: float = mur["trou"] + (-_demi_trou if i == 0 else _demi_trou)
		var large := maxf(absf(lisiere - bord), 0.02)
		var pan: MeshInstance3D = mur["pans"][i]
		pan.scale.x = large
		pan.position.x = (bord + lisiere) / 2.0
		(pan.material_override as ShaderMaterial).set_shader_parameter("taille", Vector2(large, float(_r["hauteur_m"])))
		mur["poteaux"][i].position.x = lisiere
		# Le même trou que dans _croiser() : le héros doit y tenir en entier. Le barrage
		# déborde dans le vide : le déplacer suffit, sans changer sa taille à chaque image.
		mur["barrages"][i].position.x = mur["trou"] + (demi_trou() + _demi) * (-1.0 if i == 0 else 1.0)
