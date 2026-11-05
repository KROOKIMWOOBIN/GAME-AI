extends RefCounted
const Content = preload("res://game/core/content.gd")
const Dice = preload("res://game/core/dice.gd")
const Model = preload("res://game/ui/card_browser_model.gd")
var passed = 0
var failures: Array = []

func check(value: bool, description: String):
	if value: passed += 1
	else:
		failures.append(description)
		printerr("FAIL: "+description)

func run() -> Dictionary:
	var content = Content.new()
	for seed_value in range(1,101):
		var rng = Dice.new(seed_value)
		var cards = []
		for definition in content.data.cards:
			var card = content.card(definition.id,rng,true)
			if rng.between(0,3) == 0: content.upgrade(card,rng)
			cards.append(card)
		rng.shuffle(cards)
		var original = JSON.stringify(cards)
		for sort_mode in range(4):
			var entries = Model.query(cards,content,"","all",sort_mode)
			check(entries.size() == cards.size() and entries.all(func(e): return e.card == cards[e.index]),"sorted cards retain their exact source index and options")
			if sort_mode in [1,2]:
				check(range(1,entries.size()).all(func(i): return entries[i-1].card.cost <= entries[i].card.cost if sort_mode == 1 else entries[i-1].card.cost >= entries[i].card.cost),"cost order is numeric and monotonic")
			for group in Model.FILTERS:
				var filtered = Model.query(cards,content,"",group.id,sort_mode)
				check(filtered.all(func(e): return e.card == cards[e.index] and Model.matches(e.card,group.id)),"filter and sort preserve the selected original card")
		var found = Model.query(cards,content,"중독", "status")
		check(not found.is_empty() and found.all(func(e): return e.card.effects.has("poison")),"Korean effect search works across card names")
		var upgraded = Model.query(cards,content,"강화")
		check(upgraded.all(func(e): return e.card.upgraded),"upgraded cards are searchable")
		check(Model.query(cards,content,"없는단어").is_empty(),"empty search result is explicit")
		var stats = Model.stats(cards)
		check(stats.curve.reduce(func(total,n): return total+n,0) == cards.size() and stats.count == cards.size(),"cost curve accounts for each card once")
		check(stats.attack >= 0 and stats.upgraded == cards.filter(func(c): return c.upgraded).size(),"deck summary includes exact upgrade count")
		check(JSON.stringify(cards) == original,"search, sorting and stats never mutate the deck")
		for c in cards:
			var card_before = JSON.stringify(c)
			var rng_before = rng.state
			var guaranteed = content.upgrade_preview(c)
			check(JSON.stringify(c) == card_before and rng.state == rng_before,"upgrade inspection cannot mutate cards or reroll")
			var actual = c.duplicate(true)
			content.upgrade(actual,rng)
			check(guaranteed.effects.keys().all(func(key): return actual.effects[key] >= guaranteed.effects[key]),"actual upgrade includes every guaranteed improvement")
			if c.affix != "" or c.upgraded: check(actual == guaranteed,"upgrade preview is exact when no new affix can roll")
	check(Model.stats([]).average == 0 and Model.query([],content).is_empty(),"empty pile has safe statistics")
	var exact = content.card("strike",Dice.new(1))
	exact.affix = "keen"
	exact.effects.attack += 2
	check(Model.query([exact],content,"피해 예리").size() == 1 and Model.query([exact],content,"피해 중독").is_empty(),"multiword search combines effect and affix requirements")
	return {"passed":passed,"failures":failures}
