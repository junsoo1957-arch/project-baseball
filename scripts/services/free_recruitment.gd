extends RefCounted
## Free-pack eligibility is per profile. Daily limits follow UTC calendar days.

const Pack = preload("res://scripts/services/recruit_pack.gd")
const Catalog = preload("res://scripts/infrastructure/player_catalog.gd")
const Economy = preload("res://scripts/domain/gold_economy.gd")
const CONFIG := "res://data/config/free_recruit_config.json"
const KINDS := ["starter", "daily"]
const PREFIX := "award-free-"
const DAY_SECONDS := 86400
const MAX_CLAIMS := 100
const MAX_TIMESTAMP := 9007199254740991

var pack := Pack.new()
var offers: Dictionary = {}


func configure(config: Variant, paid_config: Variant, catalog: Catalog) -> bool:
	offers.clear()
	if config is not Dictionary or config.get("schema_version") != 1 or config.get("packs") is not Dictionary \
			or config.get("odds_override") is not Dictionary:
		return false
	for kind in KINDS:
		var offer: Variant = config["packs"].get(kind)
		if offer is not Dictionary or not Economy.whole(offer.get("claims"), 0, MAX_CLAIMS) \
				or not Economy.whole(offer.get("cards"), 1, 10) or int(offer["cards"]) not in [1, 5, 10]:
			return false
	if not pack.configure(paid_config, catalog, config["odds_override"]):
		return false
	offers = config["packs"].duplicate(true)
	return true


static func initial_state(starter_eligible := false) -> Dictionary:
	return {"starter_eligible": starter_eligible, "starter_claims": 0, "daily_claims": 0,
		"last_claim_at": -1, "daily_day": -1}


@warning_ignore("integer_division")
static func utc_day(timestamp: int) -> int:
	return timestamp / DAY_SECONDS


static func valid_state(state: Variant, created_at: int) -> bool:
	if state is not Dictionary or state.get("starter_eligible") is not bool \
			or not Economy.whole(state.get("starter_claims"), 0, MAX_CLAIMS) \
			or not Economy.whole(state.get("daily_claims"), 0, MAX_CLAIMS) \
			or not Economy.whole(state.get("last_claim_at"), -1, MAX_TIMESTAMP) \
			or not Economy.whole(state.get("daily_day"), -1, MAX_TIMESTAMP):
		return false
	var claimed: bool = state["starter_claims"] > 0 or state["daily_claims"] > 0
	return (state["starter_eligible"] or state["starter_claims"] == 0) \
		and ((state["last_claim_at"] >= created_at) if claimed else state["last_claim_at"] == -1) \
		and (state["daily_day"] == -1 if state["daily_claims"] == 0 else
			state["daily_day"] >= utc_day(created_at) and state["daily_day"] <= utc_day(int(state["last_claim_at"])))


static func used(state: Dictionary, kind: String, day: int) -> int:
	if kind == "starter":
		return int(state["starter_claims"])
	return int(state["daily_claims"]) if state["daily_day"] == day else 0


static func operation_id(state: Dictionary, kind: String, timestamp: int) -> String:
	var day := utc_day(timestamp)
	var sequence := used(state, kind, day) + 1
	return "%sstarter-%d" % [PREFIX, sequence] if kind == "starter" else "%sdaily-%d-%d" % [PREFIX, day, sequence]


static func apply_claim(state: Dictionary, packet: Dictionary, created_at: int) -> bool:
	var kind: String = packet["free_kind"]
	var at: int = packet["claimed_at"]
	if at < created_at or at < state["last_claim_at"] or (kind == "starter" and not state["starter_eligible"]) \
			or packet["operation_id"] != operation_id(state, kind, at):
		return false
	var day := utc_day(at)
	if kind == "starter":
		state["starter_claims"] += 1
	else:
		state["daily_claims"] = used(state, kind, day) + 1
		state["daily_day"] = day
	state["last_claim_at"] = at
	return valid_state(state, created_at)
