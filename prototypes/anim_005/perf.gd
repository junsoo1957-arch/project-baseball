extends SceneTree
## PB-ANIM-005-POC cost per variant (prototype only): driver set-up (A/B/E bake their elbow swivel here), solve
## (pose_at) and rig apply per frame, averaged over the clip at 60 Hz.
##   godot --headless --path . --script res://prototypes/anim_005/perf.gd -- [--rounds=3]

const Variants := preload("res://prototypes/anim_005/variants.gd")
const MeshRig := preload("res://scripts/ui/characters/mesh/mesh_rig.gd")
const RIGID_RIG := "res://prototypes/anim_005/rigid_rig.gd"


func _initialize() -> void:
	var rounds := 3
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rounds="):
			rounds = int(arg.split("=")[1])
	for role in ["batter", "pitcher"]:
		for variant in ["a0", "a", "b", "d", "e"]:
			var started := Time.get_ticks_usec()
			var made := Variants.make(variant, role)
			var setup_ms := (Time.get_ticks_usec() - started) / 1000.0
			var rig: Node2D = (load(RIGID_RIG) if variant == "e" else MeshRig).new()
			rig.skins_dir = made["skins_dir"]
			get_root().add_child(rig)
			rig.setup(made["rig"], made["skin"])
			var driver: RefCounted = made["driver"]
			var times := []
			var t := 0.0
			while t <= float(driver.length):
				times.append(t)
				t += 1.0 / 60.0
			var solve_us := 0.0
			var apply_us := 0.0
			for r in rounds:
				for time in times:
					var a := Time.get_ticks_usec()
					var pose: Dictionary = driver.pose_at(time)
					var b := Time.get_ticks_usec()
					rig.apply(pose)
					var c := Time.get_ticks_usec()
					solve_us += b - a
					apply_us += c - b
			var n := float(rounds * times.size())
			print("PERF role=%s variant=%s setup_ms=%.1f solve_us=%.1f apply_us=%.1f vertices=%d" % [role, variant,
				setup_ms, solve_us / n, apply_us / n, rig.vertex_count])
			rig.queue_free()
	quit()
