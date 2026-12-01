extends RefCounted
## Deterministic runner movement for the prototype.

const HIT_BASES := {"single": 1, "double": 2, "triple": 3, "home_run": 4}


static func resolve(bases: PackedStringArray, batter: String, outcome: String) -> Dictionary:
	var next_bases := PackedStringArray(["", "", ""])
	var scoring := PackedStringArray()
	if outcome == "walk":
		next_bases = bases.duplicate()
		var forced := batter
		for index in 3:
			var runner := next_bases[index]
			next_bases[index] = forced
			forced = runner
			if forced.is_empty():
				break
		if not forced.is_empty():
			scoring.append(forced)
	elif HIT_BASES.has(outcome):
		var distance: int = HIT_BASES[outcome]
		for index in range(2, -1, -1):
			var runner := bases[index]
			if runner.is_empty():
				continue
			if index + distance >= 3:
				scoring.append(runner)
			else:
				next_bases[index + distance] = runner
		if distance == 4:
			scoring.append(batter)
		else:
			next_bases[distance - 1] = batter
	else:
		next_bases = bases.duplicate()

	return {"bases": next_bases, "scoring": scoring}
