extends Node
## Fabrique des voix de moteur et les écrit en WAV, pour les analyser. -- <dossier> <code>[:pièce=option+…] …   (« - » : pièce retirée)
const Voice := preload("res://scripts/motor/motor_voice.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for job: String in args.slice(1):
		var w := job.split(":")
		var b := Build.fresh(w[0])
		for o: String in (w[1].split("+") if w.size() > 1 else PackedStringArray()):
			var kv := o.split("=")
			if kv[1] == "-":
				b["parts"].erase(kv[0])
			else:
				b["parts"][kv[0]] = Build.new_part(b, kv[0], kv[1])
		var r := Voice.recipe(b)
		var t := Time.get_ticks_msec()
		var v := Voice.bake(r)
		var name_ := job.replace(":", "_").replace("=", "-")
		print("%s : %d ms, %s" % [name_, Time.get_ticks_msec() - t, v["steps"].map(func(s: Array) -> int: return int(s[0]))])
		for k in v["steps"].size():
			(v["steps"][k][1] as AudioStreamWAV).save_to_wav("%s/%s_%d_c.wav" % [args[0], name_, int(v["steps"][k][0])])
			(v["steps"][k][2] as AudioStreamWAV).save_to_wav("%s/%s_%d_d.wav" % [args[0], name_, int(v["steps"][k][0])])
		(v["pops"][0] as AudioStreamWAV).save_to_wav("%s/%s_pop.wav" % [args[0], name_])
	get_tree().quit()
