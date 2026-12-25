class_name Puffs
extends RefCounted
## Endort une fumée (ou des étincelles) qui n'a encore jamais servi. Sans cette précaution, le moteur dessine toutes ses
## bouffées avec ce qui traîne dans la mémoire de la carte graphique : taches de couleur, et même la moitié de l'image en noir.
## À appeler après chaque changement de « amount » ; elle se réveille toute seule dès qu'elle émet.


static func asleep(p: CPUParticles3D) -> void:
	if not p.emitting:
		RenderingServer.multimesh_set_visible_instances(p.get_base(), 0)
