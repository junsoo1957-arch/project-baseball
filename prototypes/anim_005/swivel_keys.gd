extends RefCounted
## PB-ANIM-005-POC: gives a motion continuous elbow swivel channels (swivel_r / swivel_l, -1..1). Keys that name
## an elbow side (elbow_r / elbow_l, +-1) but no swivel carry that side as their swivel; the first key always has
## one, so the driver interpolates the channel through 0 between keys of opposite sides.


static func add(motion: Dictionary) -> Dictionary:
	motion = motion.duplicate(true)
	var last := {"swivel_r": -1.0, "swivel_l": -1.0}
	for key: Dictionary in motion["keys"]:
		for side in ["r", "l"]:
			var field: String = "swivel_" + side
			if key.has(field):
				last[field] = float(key[field])
			elif key.has("elbow_" + side):
				last[field] = float(key["elbow_" + side])
				key[field] = last[field]
	var first: Dictionary = motion["keys"][0]
	for field in last:
		if not first.has(field):
			first[field] = -1.0
	return motion
