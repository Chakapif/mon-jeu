extends "res://scripts/boss_final/foudre/passages/passage.gd"
## =============================================================================
## mur.gd — Gestion du boss (thème du Ver) : le faire casser le mur à notre place
## =============================================================================
## Des murs de foudre barrent le pont. L'Élémentaire plonge sur le joueur : un cercle
## rouge le suit, puis se fige, puis il s'y écrase. Si le cercle touche un mur, le mur
## casse ; mais s'il touche quelqu'un, le choc est pour lui et le mur tient. Il faut donc
## l'attendre au pied du mur, et partir au dernier moment.
## Réglages : « mur » dans foudre.json.

## Rang dans la liste -> mur encore debout ({"devant", "corps"}).
var murs: Array[Dictionary] = []
## Le cercle, dans le monde, et les secondes avant l'impact ; -1 : il remonte.
var cercle := Vector3.ZERO
var reste := -1.0

var _r: Dictionary = Formes.reglages()["mur"]
var _demi := float(_r["demi_largeur_m"])
var _rayon := float(_r["rayon_m"])
var _fige := float(_r["fige_s"])
var _attente := 0.0
var _proie: CharacterBody3D
var _ombre: Node3D
var _disque: MeshInstance3D


func commencer() -> void:
	_poser_un_sol(_demi)
	for devant: float in _r["murs_m"]:
		murs.append({"devant": debut + devant, "corps": _poser_un_mur(debut + devant)})
	p.elementaire.bondir(en(0.0, (debut + fin) / 2.0, float(_r["hauteur_m"])))
	prete.emit()


## Vrai quand le cercle ne suit plus personne.
func fige() -> bool:
	return reste >= 0.0 and reste <= _fige


func rayon() -> float:
	return _rayon


func _jouer(delta: float) -> void:
	if reste < 0.0:
		_attente -= delta
		if _attente <= 0.0:
			_viser()
		return
	if not is_instance_valid(_proie) or not Conduite.vivant(_proie):
		_remonter()
		return
	reste -= delta
	if reste > _fige:
		cercle = _proie.global_position
		cercle.y = global_position.y
		p.elementaire.regarder(cercle)
	_ombre.global_position = cercle + Vector3.UP * 0.1
	var part := 1.0 - reste / float(_r["annonce_s"])
	_disque.scale = Vector3(maxf(part, 0.05), 1.0, maxf(part, 0.05))
	p.elementaire.global_position = cercle + Vector3.UP * float(_r["hauteur_m"]) * clampf(reste / _fige, 0.0, 1.0)
	if reste <= 0.0:
		_s_ecraser()


# Il choisit quelqu'un sur le pont ; personne, il attend.
func _viser() -> void:
	_proie = p.le_plus_proche(p.elementaire.global_position)
	if _proie == null or p.a_l_abri(_proie):
		return
	reste = float(_r["annonce_s"])
	Formes.son(self, "plongeon", _proie.global_position)
	_ombre = Node3D.new()
	_ombre.top_level = true
	add_child(_ombre)
	_ombre.add_child(Formes.anneau(_rayon, 0.2, Formes.lumineuse(Formes.couleur("rouge"))))
	_disque = Formes.cylindre(_rayon, _rayon, 0.03, Formes.lumineuse(Formes.couleur("rouge", 0.4)))
	_ombre.add_child(_disque)


func _s_ecraser() -> void:
	Formes.eclair(self, cercle + Vector3.UP * 20.0, cercle)
	Formes.EffetsSorts.explosion(p, cercle + Vector3.UP, _rayon)
	Formes.son(self, "choc", cercle)
	var amorti := false
	for joueur: CharacterBody3D in p.joueurs_debout():
		if Formes.a_plat(joueur.global_position, cercle) <= _rayon and absf(to_local(joueur.global_position).y) < 3.0:
			p.punir(joueur, "terre", "plongeon")
			amorti = true
	var la := ou(cercle).y
	for mur in murs.duplicate():
		if not amorti and absf(mur["devant"] - la) <= _rayon:
			murs.erase(mur)
			_casser(mur)
	_remonter()


func _remonter() -> void:
	reste = -1.0
	_attente = float(_r["encore_s"])
	_ombre.queue_free()
	p.elementaire.bondir(cercle + Vector3.UP * float(_r["hauteur_m"]))


func _casser(mur: Dictionary) -> void:
	p.noter("mur cassé, il en reste %d" % murs.size())
	Formes.son(self, "ouverture", mur["corps"].global_position)
	for i in 5:
		Formes.EffetsSorts.etincelle(self, mur["corps"].global_position + Vector3((i - 2) * _demi * 0.45, randf_range(-1.0, 1.0), 0.0))
	mur["corps"].queue_free()


func _poser_un_mur(devant: float) -> StaticBody3D:
	var haut := float(_r["mur_m"])
	var mur := Formes.corps_en_boite(Vector3(_demi * 2.0 + 1.0, haut, 0.5), Formes.Calques.ARBRES)
	mur.position = Vector3(0.0, haut / 2.0, -devant)
	for i in 2:  # deux voiles : il a l'air épais
		var voile := Formes.rideau(Vector2(_demi * 2.0 + 0.6, haut), Formes.couleur("case"), 0.45)
		voile.position.z = 0.22 * (1.0 if i == 0 else -1.0)
		mur.add_child(voile)
	for cote: float in [-1.0, 1.0]:
		var borne := Formes.modele("Pylone", Formes.pierre(Formes.couleur("case"), 3.0))
		borne.scale = Vector3.ONE * (haut + 0.4) / 2.93
		borne.position = Vector3((_demi + 0.35) * cote, -haut / 2.0, 0.0)
		mur.add_child(borne)
	add_child(mur)
	return mur
