extends RefCounted

const MAX_LEVEL := 20
const NAMES := {"batting":"타격 훈련장", "pitching":"투수 훈련장", "scout":"스카우트 센터", "workshop":"장비 공방", "office":"구단 사무실", "stadium":"홈구장"}
const RATES := {"batting":2, "pitching":2, "scout":-1, "workshop":-1, "office":3, "stadium":2}

static func defaults() -> Dictionary:
	var result := {}
	for key in NAMES:
		result[key] = 1
	return result

static func valid(data: Variant) -> bool:
	if data is not Dictionary or data.size() != NAMES.size():
		return false
	for key in NAMES:
		var value: Variant = data.get(key)
		if not (value is int or value is float) or not is_finite(float(value)) or value != floor(value) or value < 1 or value > MAX_LEVEL:
			return false
	return true

static func percent(data: Dictionary, key: String) -> int:
	return (clampi(int(data.get(key, 1)), 1, MAX_LEVEL) - 1) * int(RATES.get(key, 0))

static func adjusted(base: int, data: Dictionary, key: String) -> int:
	return maxi(0, roundi(float(base) * (100 + percent(data, key)) / 100.0))

static func cost(level: int) -> int:
	if level < 1 or level >= MAX_LEVEL:
		return 0
	return roundi(30.0 * pow(1.25, level - 1)) * 10
