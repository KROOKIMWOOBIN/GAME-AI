extends RefCounted
## Input is a constructed public observation; deck, hand, draw and reward RNG never enter here.
static func choose(observation: Dictionary, rng, random_policy: bool = false) -> Dictionary:
	var me = observation.self
	var hero = observation.hero
	var allies = observation.allies.filter(func(a): return a.hp > 0)
	var recent_block = 0
	var recent_attack = 0
	for turn in observation.recent:
		recent_block += turn.get("block", 0)
		recent_attack += turn.get("attack", 0)
	var actions: Array = []
	var power = me.power + me.get("strength", 0)
	actions.append({"kind":"attack", "value":power, "target":-1, "score":5.0 + (3 if me.role == "attack" else 0)})
	actions.append({"kind":"crush", "value":maxi(1, power - 2), "target":-1, "score":2.0 + (7 if hero.block > 4 or recent_block > 14 else 0)})
	actions.append({"kind":"guard", "value":power + 3, "target":me.uid, "score":2.0 + (5 if me.hp < me.max_hp * 0.45 else 0) + (2 if recent_attack > 25 else 0)})
	if me.role == "survival" and me.hp < me.max_hp:
		actions.append({"kind":"heal", "value":8, "target":me.uid, "score":3.0 + 12.0 * (1.0 - float(me.hp) / me.max_hp)})
	if me.role == "support":
		for ally in allies:
			if ally.uid != me.uid:
				actions.append({"kind":"rally", "value":3, "target":ally.uid, "score":9.0 + (2 if ally.hp > me.hp else 0)})
	if me.get("boss", false):
		actions.append({"kind":"hex", "value":2, "target":-1, "score":7.0 if hero.get("weak", 0) == 0 else 0.0})
		if me.variant == "fury":
			actions[0].score += 5
		elif me.variant == "bulwark":
			actions[2].score += 4
		elif me.variant == "plague" and hero.get("poison", 0) < 4:
			actions.append({"kind":"plague", "value":3, "target":-1, "score":11.0})
	if random_policy:
		return rng.pick(actions).duplicate()
	var best = actions[0]
	var best_score = -100.0
	for action in actions:
		var score = action.score + rng.between(0, 10) / 10.0
		if score > best_score:
			best_score = score
			best = action
	return best.duplicate()

static func label(intent: Dictionary) -> String:
	return {"attack":"공격 %d", "crush":"방어 파괴 · 피해 %d", "guard":"방어 %d", "heal":"회복 %d", "rally":"아군 힘 +%d", "hex":"약화 %d턴", "plague":"중독 %d"}.get(intent.kind, "%d") % intent.value
