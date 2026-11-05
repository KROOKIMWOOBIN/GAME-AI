extends RefCounted
const Content = preload("res://game/core/content.gd")
const Session = preload("res://game/core/session.gd")
const Dice = preload("res://game/core/dice.gd")
const Save = preload("res://game/core/save_store.gd")
const Expedition = preload("res://game/core/expedition.gd")
var passed = 0
var failures: Array = []
var content = Content.new()

func check(value: bool, description: String):
	if value: passed += 1
	else:
		failures.append(description)
		printerr("FAIL: "+description)

func fresh(seed_value: int = 42):
	var s = Session.new()
	s.apply({"type":"new","seed":seed_value})
	return s

func reward_with(id: String):
	var s = fresh()
	s.apply({"type":"blessing","index":0})
	var offer = content.get_item("salvages",id)
	offer.value = offer.max
	if "%d" in offer.description: offer.description = offer.description % offer.value
	s.state.run.reward = {"cards":s.reward_cards(Dice.new(3)),"gold":20,"extras":[],"alternatives":[offer]}
	s.state.phase = "reward"
	return s

func styles_and_quests():
	var styles = {}
	var quests = {}
	for seed_value in range(1,501):
		var s = fresh(seed_value)
		var run = s.state.run
		var copy = fresh(seed_value)
		check(JSON.stringify(s.state) == JSON.stringify(copy.state),"v3 entire run seed replay")
		check(run.styles.size() == 3 and run.styles.map(func(x): return x.id).size() == 3,"three offered styles")
		check(run.styles[0].id != run.styles[1].id and run.styles[1].id != run.styles[2].id and run.styles[0].id != run.styles[2].id,"offered styles unique")
		var original_rng = run.rng.duplicate()
		for i in [1,2,0]:
			check(s.apply({"type":"style","index":i}),"style can switch before blessing")
			styles[run.style.id] = true
			check(run.deck.size() == 12 and run.deck.map(func(c): return c.id) == run.style.deck and run.deck.all(func(c): return not c.upgraded and c.affix == ""),"style installs fixed legal twelve-card deck")
			check(run.hp == 82+run.style.hp and run.hp == run.max_hp and run.gold == 65+run.style.gold and run.rng == original_rng,"style switches reset resources and consume no RNG")
		var snapshot = JSON.stringify(s.state)
		check(not s.apply({"type":"style","index":0}) and JSON.stringify(s.state) == snapshot,"selected style is idempotent")
		quests[run.quest.id] = true
		check(Expedition.quest_feasible(run.map,run.quest.id),"assigned quest has a reachable route")
		# Independently enumerate every route to verify the backwards DP.
		for kind in ["event","rest","elite","combat"]:
			var actual = brute_max(run.map[0],0,0,[kind],[])
			actual = maxi(actual,brute_max(run.map[0],0,1,[kind],[]))
			actual += maxi(brute_max(run.map[1],0,0,[kind],[]),brute_max(run.map[1],0,1,[kind],[]))
			check(actual == Expedition.max_opportunities(run.map,[kind]),"opportunity DP equals complete route enumeration")
		var risks = ["ambush","cursed","swarm","forged"]
		var risk_max = maxi(brute_max(run.map[0],0,0,[],risks),brute_max(run.map[0],0,1,[],risks))+maxi(brute_max(run.map[1],0,0,[],risks),brute_max(run.map[1],0,1,[],risks))
		check(risk_max == Expedition.max_opportunities(run.map,[],risks),"risk opportunities follow connected paths")
		s.apply({"type":"blessing","index":0})
		snapshot = JSON.stringify(s.state)
		check(not s.apply({"type":"style","index":1}) and snapshot == JSON.stringify(s.state),"style locks after blessing")
		check(run.metrics.gold == 0,"starting gold and blessing are excluded from quest earnings")
	check(styles.size() == 6 and quests.size() == 9,"sample covers every style and quest")

func brute_max(act: Array, depth: int, lane: int, kinds: Array, omens: Array) -> int:
	var node = act[depth][lane]
	var value = 1 if node.kind in kinds or node.get("omen","") in omens else 0
	if depth == 5: return value
	var onward = 0
	for linked in node.links: onward = maxi(onward,brute_max(act,depth+1,linked,kinds,omens))
	return value+onward

func alternatives():
	for id in ["heal","gold","scout","upgrade","remove"]:
		var s = reward_with(id)
		s.state.run.hp = 30
		var snapshot = JSON.stringify(s.state)
		check(not s.apply({"type":"salvage","index":-1}) and not s.apply({"type":"salvage","index":1}) and JSON.stringify(s.state) == snapshot,"invalid alternative cannot mutate reward")
		var store = Save.new("user://choice-roundtrip.json")
		check(store.save_game(s.state),"alternative reward save")
		var restored = Session.new(store.load_game())
		check(JSON.stringify(restored.state) == snapshot,"rolled alternative values persist without reroll")
		var old_size = s.state.run.deck.size()
		var old_gold = s.state.run.gold
		check(s.apply({"type":"salvage","index":0}),"alternative can be selected "+id)
		if id in ["upgrade","remove"]:
			check(s.state.phase == "deck_choice" and s.state.run.hp == 30,"pending deck choice pays no HP")
			check(store.save_game(s.state),"pending reward choice save")
			restored = Session.new(store.load_game())
			check(restored.apply({"type":"choose_card","index":-1}) and restored.state.phase == "reward" and restored.state.run.hp == 30 and restored.state.run.metrics.salvages == 0,"cancel restores reward without payment")
			restored.apply({"type":"salvage","index":0})
			snapshot = JSON.stringify(restored.state)
			check(not restored.apply({"type":"choose_card","index":99}) and JSON.stringify(restored.state) == snapshot,"invalid deck index is atomic")
			check(s.apply({"type":"choose_card","index":0}) and restored.apply({"type":"choose_card","index":0}),"pending reward confirms")
			check(JSON.stringify(s.state.run) == JSON.stringify(restored.state.run) and s.state.phase == restored.state.phase,"save restore and cancel do not change confirmed result")
		check(s.state.phase == "map" and s.state.run.depth == 1 and s.state.run.metrics.salvages == 1 and s.state.run.reward.is_empty(),"one alternative advances exactly once")
		check(s.state.run.cards_gained == 0,"alternative excludes card acquisition")
		if id == "heal": check(s.state.run.hp == 40,"salvage healing uses displayed value")
		if id == "gold": check(s.state.run.gold == old_gold+24 and s.state.run.metrics.gold == 24,"salvage gold credits quest once")
		if id == "scout": check(s.state.run.next_bonuses == {"draw":1,"start_block":7},"scout stores displayed next-combat benefit")
		if id == "remove": check(s.state.run.deck.size() == old_size-1 and s.state.run.hp == 25,"remove pays HP only on confirm")
		if id == "upgrade": check(s.state.run.deck[0].upgraded and s.state.run.metrics.upgrades == 1,"salvage upgrade counts quest")
		snapshot = JSON.stringify(s.state)
		check(not s.apply({"type":"salvage","index":0}) and JSON.stringify(s.state) == snapshot,"alternative cannot be claimed again")
	var low = reward_with("remove")
	low.state.run.hp = 5
	var before = JSON.stringify(low.state)
	check(not low.apply({"type":"salvage","index":0}) and JSON.stringify(low.state) == before,"HP cost cannot kill hero")
	for seed_value in range(1,201):
		var s = fresh(seed_value)
		var rng = Dice.new(seed_value)
		var offers = s.salvage_offers(rng)
		check(offers.size() == 2 and offers[0].id != offers[1].id and offers.all(func(o): return o.value >= o.min and o.value <= o.max),"two unique bounded alternative offers")
		s.state.run.hp = 5
		for card in s.state.run.deck: card.upgraded = true
		offers = s.salvage_offers(rng)
		check(offers.all(func(o): return not o.id in ["upgrade","remove"]),"impossible alternatives omitted")

func preparation_and_metrics():
	var s = fresh(71)
	s.apply({"type":"blessing","index":0})
	s.state.phase = "rest"
	check(s.apply({"type":"rest","mode":"prepare"}),"rest can prepare next fight")
	check(s.state.run.next_bonuses == {"draw":1,"start_block":5},"rest queues advertised bonuses")
	for i in range(5): s.queue_preparation(1,7)
	check(s.state.run.next_bonuses == {"draw":2,"start_block":12},"preparation has finite stacking caps")
	var base = s.bonuses()
	s.state.run.depth = 0
	s.state.run.lane = 0
	s.state.run.weather[0] = content.get_item("weather","clear")
	s.state.run.map[0][0][0].omen = "none"
	base = s.bonuses()
	s.start_combat(s.state.run.map[0][0][0])
	check(s.state.run.next_bonuses.is_empty() and s.state.run.combat.bonuses.draw == base.get("draw",0)+2 and s.state.run.combat.bonuses.start_block == base.get("start_block",0)+12,"preparation consumed into one fight")
	s.start_combat(s.state.run.map[0][0][0])
	check(s.state.run.combat.bonuses.get("draw",0) == base.get("draw",0) and s.state.run.combat.bonuses.get("start_block",0) == base.get("start_block",0),"preparation cannot repeat next fight")
	s.state.phase = "map"
	s.earn_gold(70)
	s.earn_gold(35)
	s.state.run.gold -= 100
	s.state.run.quest = content.get_item("quests","gold")
	check(Expedition.quest_progress(s.state.run) == 100,"earned-gold quest survives spending and caps at goal")
	s.state.run.pending_gear = content.equipment("thornmail",Dice.new(1))
	check(s.equip_pending() and not s.equip_pending() and s.state.run.metrics.equips == 1,"equipment quest counts actual equip once")
	s.state.run.depth = 1
	s.enter_node(0)
	check(s.state.run.metrics.events == 1,"event quest counts visit")

func equipment_and_legacy():
	var upgrades = Content.normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v2-upgrades.json")))
	for expected in upgrades:
		var rng = Dice.new(expected.seed)
		var card = content.card(expected.id,rng,false,2)
		content.upgrade(card,rng,2)
		check(card == expected.card and rng.state == expected.rng,"v2 card upgrades and RNG unchanged")
	for definition in content.data.equipment:
		for seed_value in range(1,101):
			var gear = content.equipment(definition.id,Dice.new(seed_value))
			var seen = {}
			var valid = gear.affixes.size() <= 2
			for id in gear.affixes:
				valid = valid and not seen.has(id) and gear.slot in content.get_item("gear_affixes",id).slots
				seen[id] = true
			check(valid and not content.gear_description(gear).is_empty(),"equipment options unique, compatible and described")
	var s = fresh()
	s.apply({"type":"blessing","index":0})
	var base = s.bonuses()
	var gear = content.equipment("serpentblade",Dice.new(3))
	gear.affixes = ["venom_tip","ritual"]
	s.state.run.equipment.weapon = gear
	var bonus = s.bonuses()
	check(bonus.poison_bonus == base.get("poison_bonus",0)+2 and bonus.exhaust_block == base.get("exhaust_block",0)+2 and bonus.attack == base.get("attack",0)+gear.value,"implicit and rolled gear bonuses combine exactly once")
	var equipment = Content.normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v2-equipment.json")))
	for expected in equipment:
		var rng = Dice.new(expected.seed)
		check(content.equipment(expected.id,rng,2) == expected.gear and rng.state == expected.rng,"v2 gear stats, options and RNG unchanged")
	for phase in ["combat","reward"]:
		var legacy = Save.new("res://tests/fixtures/v2-"+phase+".json").load_game()
		var original = JSON.stringify(legacy)
		var old = Session.new(legacy)
		check(JSON.stringify(old.state) == original and old.state.run.rules_version == 2 and not old.state.run.has("style"),"genuine v2 save retains exact state")
		check(old.pool("equipment").size() == 6 and old.pool("cards").size() == 32,"v2 run retains original equipment pool")
		check(not old.apply({"type":"style","index":0}) and not old.apply({"type":"salvage","index":0}),"v2 cannot opt into new rules mid-run")
		if phase == "combat": check(old.apply({"type":"end_turn"}),"v2 battle continues")
		else:
			var expected = Content.normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v2-shop.json")))
			var rng = old.stream("reward")
			old.make_shop(rng)
			check(old.state.run.shop == expected.shop and rng.state == expected.rng,"v2 shop stock, options, prices and RNG unchanged")
			check(old.apply({"type":"reward","index":0}),"v2 reward continues")

func run() -> Dictionary:
	styles_and_quests()
	alternatives()
	preparation_and_metrics()
	equipment_and_legacy()
	return {"passed":passed,"failures":failures}
