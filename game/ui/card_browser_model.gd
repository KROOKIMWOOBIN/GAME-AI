extends RefCounted
## Queries return original indices and never reorder or modify the run's cards.
const Presenter = preload("res://game/ui/combat_presenter.gd")
const FILTERS = [{"id":"all","name":"모든 카드"},{"id":"attack","name":"공격"},{"id":"block","name":"방어"},{"id":"status","name":"상태 효과"},{"id":"heal","name":"회복"},{"id":"draw","name":"드로우·에너지"},{"id":"exhaust","name":"소멸"},{"id":"upgraded","name":"강화됨"}]
const SORTS = ["이름순","비용 낮은 순","비용 높은 순","강화 먼저"]

static func matches(c: Dictionary, group: String) -> bool:
	match group:
		"attack": return c.effects.has("attack") or c.effects.has("all_attack") or c.effects.has("pierce")
		"block", "heal": return c.effects.has(group)
		"status": return ["poison","bleed","weak","vulnerable","strength","thorns","evade","cleanse"].any(func(k): return c.effects.has(k))
		"draw": return c.effects.has("draw") or c.effects.has("energy")
		"exhaust": return c.get("exhaust",false)
		"upgraded": return c.get("upgraded",false)
		_: return true

static func query(cards: Array, content, text_value: String = "", group: String = "all", sort_mode: int = 0) -> Array:
	var words = Array(text_value.to_lower().strip_edges().split(" ",false))
	var result = []
	for i in range(cards.size()):
		var c = cards[i]
		var searchable = (c.name+" "+c.rarity+" "+content.describe(c)+(" 강화" if c.get("upgraded",false) else "")).to_lower()
		if matches(c,group) and words.all(func(w): return w in searchable): result.append({"index":i,"card":c.duplicate(true)})
	result.sort_custom(func(a,b):
		if sort_mode == 1 and a.card.cost != b.card.cost: return a.card.cost < b.card.cost
		if sort_mode == 2 and a.card.cost != b.card.cost: return a.card.cost > b.card.cost
		if sort_mode == 3 and a.card.get("upgraded",false) != b.card.get("upgraded",false): return a.card.get("upgraded",false)
		return Presenter.card_key(a.card) < Presenter.card_key(b.card))
	return result

static func stats(cards: Array) -> Dictionary:
	var result = {"count":cards.size(),"average":0.0,"upgraded":0,"exhaust":0,"curve":[0,0,0,0],"attack":0,"block":0,"status":0,"heal":0,"draw":0}
	var cost = 0
	for c in cards:
		cost += c.cost
		result.curve[mini(3,maxi(0,c.cost))] += 1
		for key in ["attack","block","status","heal","draw","upgraded","exhaust"]:
			if matches(c,key): result[key] += 1
	if not cards.is_empty(): result.average = float(cost)/cards.size()
	return result
