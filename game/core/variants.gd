extends RefCounted
## Run variants are rolled once and saved. Legacy runs opt out of the new rules.
var content

func _init(definitions): content = definitions

func decorate(map: Array, rng) -> Array:
	var climates = content.data.weather.duplicate(true)
	rng.shuffle(climates)
	for act in range(2):
		for layer in map[act]:
			for node in layer:
				if not node.kind in ["combat","elite","boss"]: continue
				var pool = ["none","none","cache","ambush","sanctuary","cursed","swarm","forged"]
				if node.kind == "boss": pool = ["none","sanctuary","ambush"]
				node.omen = rng.pick(pool)
	return climates.slice(0,2)

func weather(run: Dictionary) -> Dictionary:
	if run.get("rules_version",1) < 2 or run.get("weather",[]).size() != 2: return {}
	return run.weather[run.act]

func omen(node: Dictionary) -> Dictionary:
	return content.get_item("omens",node.get("omen","none"))

func active_sets(run: Dictionary) -> Array:
	if run.get("rules_version",1) < 2: return []
	var owned = run.relics.map(func(r): return r.id)
	return content.data.synergies.filter(func(s): return s.requires.all(func(id): return id in owned))

func combat_bonuses(run: Dictionary) -> Dictionary:
	var result = {}
	if run.get("rules_version",1) >= 3:
		for key in run.style.bonus: result[key] = run.style.bonus[key]
	for synergy in active_sets(run):
		for key in synergy.bonus: result[key] = result.get(key,0)+synergy.bonus[key]
	for pact in run.get("pacts",[]):
		for key in pact.bonus: result[key] = result.get(key,0)+pact.bonus[key]
	var current = omen(run.map[run.act][run.depth][run.lane])
	for key in current.bonus: result[key] = result.get(key,0)+current.bonus[key]
	return result

func add_trait(enemy: Dictionary, rng) -> void:
	var feature = rng.pick(content.data.traits).duplicate(true)
	enemy.trait = feature
	enemy.block += feature.get("start_block",0)
	enemy.evade = feature.get("evade",0)

func shop_percent(run: Dictionary) -> int:
	var value = 100
	for pact in run.get("pacts",[]): value += pact.get("shop_percent",0)
	return value
