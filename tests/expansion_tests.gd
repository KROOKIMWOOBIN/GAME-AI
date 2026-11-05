extends RefCounted
const Content = preload("res://game/core/content.gd")
const Dice = preload("res://game/core/dice.gd")
const Combat = preload("res://game/core/combat_engine.gd")
const Policy = preload("res://game/core/enemy_policy.gd")
const Session = preload("res://game/core/session.gd")
const Save = preload("res://game/core/save_store.gd")
var content = Content.new()
var passed = 0
var failures: Array = []

func check(value: bool, description: String):
	if value: passed += 1
	else:
		failures.append("expansion: "+description)
		printerr("FAIL expansion: "+description)

func battle(environment_id: String = "clear", bonuses: Dictionary = {}, enemy_id: String = "wolf"):
	var rng = Dice.new(726)
	var enemy = content.get_item("enemies",enemy_id)
	enemy.max_hp = 265 if enemy_id == "king" else 60
	enemy.hp = enemy.max_hp
	enemy.uid = 0
	enemy.block = 0
	enemy.strength = 0
	enemy.variant = "fury"
	var deck = [content.card("strike",rng),content.card("guard",rng),content.card("strike",rng),content.card("guard",rng),content.card("heavy",rng)]
	var state = Combat.create({"uid":-1,"hp":82,"max_hp":82,"block":0},deck,[enemy],rng,bonuses)
	state.environment = content.get_item("weather",environment_id)
	var engine = Combat.new(state,rng)
	engine.apply({"type":"start"})
	return engine

func hand(engine, ids: Array):
	engine.state.hand = ids.map(func(id): return content.card(id,engine.rng))
	engine.state.energy = 8

func statuses():
	var e = battle()
	hand(e,["puncture"])
	e.apply({"type":"play","index":0,"target":0})
	check(e.state.enemies[0].hp == 54 and e.state.enemies[0].bleed == 4,"puncture damage and bleed")
	e.state.enemies[0].intent = {"kind":"attack","value":8,"target":-1}
	e.apply({"type":"end_turn"})
	check(e.state.enemies[0].hp == 50 and e.state.enemies[0].bleed == 3,"bleed triggers on enemy attack")
	var passive = battle()
	passive.state.hero.bleed = 5
	hand(passive,["guard"])
	passive.apply({"type":"play","index":0,"target":-1})
	check(passive.state.hero.hp == 82 and passive.state.hero.bleed == 5,"defense does not trigger bleed")
	var lethal = battle("clear",{"exhaust_heal":10})
	lethal.state.hero.hp = 4
	lethal.state.hero.bleed = 4
	hand(lethal,["spark"])
	lethal.apply({"type":"play","index":0,"target":0})
	check(lethal.state.phase == "lost" and lethal.state.hero.hp == 0 and lethal.state.enemies[0].hp == 60,"lethal bleed cancels attack and cannot revive through exhaust")
	var reflect = battle()
	reflect.state.hero.thorns = 3
	reflect.state.hero.block = 100
	reflect.state.enemies[0].intent = {"kind":"attack","value":8,"target":-1}
	reflect.apply({"type":"end_turn"})
	check(reflect.state.hero.hp == 82 and reflect.state.enemies[0].hp == 57,"thorns reflects blocked attacks without recursion")
	var evade = battle()
	evade.state.hero.evade = 1
	evade.state.hero.block = 6
	evade.state.hero.thorns = 10
	check(evade.damage(evade.state.hero,9,evade.state.enemies[0]) == 0 and evade.state.hero.evade == 0 and evade.state.hero.block == 6 and evade.state.enemies[0].hp == 60,"evade consumes a charge before block and thorns")
	hand(evade,["sidestep","sidestep","sidestep","sidestep"])
	for i in range(4): evade.apply({"type":"play","index":0,"target":-1})
	check(evade.state.hero.evade == 3,"evade accumulation is capped at three")
	var pierce = battle()
	pierce.state.enemies[0].block = 20
	hand(pierce,["lance"])
	pierce.apply({"type":"play","index":0,"target":0})
	check(pierce.state.enemies[0].hp == 51 and pierce.state.enemies[0].block == 20,"pierce ignores block without stripping it")
	var purge = battle()
	for key in ["poison","bleed","weak","vulnerable"]: purge.state.hero[key] = 3
	purge.state.hero.strength = 2
	purge.state.hero.thorns = 1
	hand(purge,["purify"])
	purge.apply({"type":"play","index":0,"target":-1})
	check(["poison","bleed","weak","vulnerable"].all(func(key): return purge.state.hero[key] == 0) and purge.state.hero.strength == 2 and purge.state.hero.thorns == 1,"cleanse removes only harmful statuses")
func climates_and_traits():
	var embers = battle("embers")
	hand(embers,["strike"])
	embers.apply({"type":"play","index":0,"target":0})
	check(embers.state.enemies[0].hp == 52 and embers.state.enemies[0].intent.value == 9,"embers affects card damage and displayed enemy intent once")
	var mist = battle("mist")
	check(mist.state.hero.evade == 1 and mist.state.enemies[0].evade == 1,"mist grants one starting evade to both sides")
	mist.apply({"type":"end_turn"})
	check(mist.state.hero.evade == 0 and mist.state.enemies[0].evade == 1,"mist does not regrant consumed charges next turn")
	var dry = battle("drought")
	dry.state.hero.hp = 50
	check(dry.heal(dry.state.hero,9) == 4 and dry.state.hero.hp == 54,"drought halves healing with floor rounding")
	var survivor = dry.state.enemies[0]
	survivor.role = "survival"
	survivor.hp = 4
	var intent = Policy.choose(dry.observation(survivor),Dice.new(5))
	check(intent.kind == "heal" and Policy.label(intent) == "회복 4","heal intent displays the environment-adjusted value")
	var rain = battle("storm")
	rain.state.hero.block = 100
	rain.state.enemies[0].intent = {"kind":"guard","value":6,"target":0}
	rain.apply({"type":"end_turn"})
	check(rain.state.hero.hp == 80 and rain.state.enemies[0].hp == 58,"storm bypasses both sides block after enemy actions")
	var simultaneous = battle("storm")
	simultaneous.state.hero.hp = 1
	simultaneous.state.enemies[0].hp = 1
	simultaneous.state.enemies[0].intent = {"kind":"guard","value":6,"target":0}
	simultaneous.apply({"type":"end_turn"})
	check(simultaneous.state.phase == "lost","simultaneous weather death resolves as player loss")
	var dew = battle("dew")
	dew.state.hero.hp = 60
	dew.state.enemies[0].hp = 50
	dew.state.enemies[0].intent = {"kind":"guard","value":6,"target":0}
	dew.apply({"type":"end_turn"})
	check(dew.state.hero.hp == 61 and dew.state.enemies[0].hp == 51,"dew heals both living sides at turn start")
	var regenerating = battle("drought")
	regenerating.state.enemies[0].trait = content.get_item("traits","regenerating")
	regenerating.state.enemies[0].hp = 30
	regenerating.state.enemies[0].intent = {"kind":"guard","value":6,"target":0}
	regenerating.apply({"type":"end_turn"})
	check(regenerating.state.enemies[0].hp == 31,"regeneration trait obeys healing reduction")
	for trait_id in ["venomous","bloodthirsty"]:
		var e = battle()
		var enemy = e.state.enemies[0]
		enemy.trait = content.get_item("traits",trait_id)
		enemy.intent = Policy.choose(e.observation(enemy),Dice.new(7))
		check(enemy.intent.kind == ("venom" if trait_id == "venomous" else "rend"),"trait changes the committed attack")
		e.state.hero.block = 100
		e.apply({"type":"end_turn"})
		check(e.state.hero.get("poison",0) == 0 and e.state.hero.get("bleed",0) == 0,"fully blocked trait attack cannot apply its status")
	var volatile_enemy = battle()
	volatile_enemy.state.enemies[0].trait = content.get_item("traits","volatile")
	volatile_enemy.state.enemies[0].hp = 1
	hand(volatile_enemy,["strike"])
	volatile_enemy.apply({"type":"play","index":0,"target":0})
	volatile_enemy.check_result()
	check(volatile_enemy.state.hero.hp == 78 and volatile_enemy.state.phase == "won","death explosion triggers exactly once")
	var cautious = battle()
	cautious.state.hero.thorns = 3
	cautious.state.enemies[0].hp = 2
	check(Policy.choose(cautious.observation(cautious.state.enemies[0]),Dice.new(9)).kind == "guard","AI avoids a nonlethal attack that would die to thorns")
	var king = battle("clear",{},"king")
	king.state.enemies[0].phase_rules = true
	var old_intent = king.state.enemies[0].intent.duplicate(true)
	king.state.enemies[0].hp = 120
	hand(king,["guard"])
	king.apply({"type":"play","index":0,"target":-1})
	check(king.state.enemies[0].intent == old_intent and not king.state.enemies[0].get("awakened",false),"boss crossing half HP never rewrites current intent")
	king.apply({"type":"end_turn"})
	check(king.state.enemies[0].awakened and king.state.enemies[0].strength == 3,"boss awakens at next turn start")
	king.apply({"type":"end_turn"})
	check(king.state.enemies[0].strength == 3,"boss awakening applies once")

func synergies_and_pacts():
	var s = Session.new()
	s.apply({"type":"new","seed":42})
	s.apply({"type":"blessing","index":0})
	for id in ["coal","fang","briar","shell"]: s.state.run.relics.append(content.get_item("relics",id))
	check(s.variants.active_sets(s.state.run).size() == 2,"two independent relic sets activate")
	var before = s.bonuses()
	s.bonuses()
	check(s.bonuses() == before and before.thorns == 4 and before.strength >= 3,"set bonuses are computed without cumulative mutation")
	var combo = battle("clear",{"combo_block":3})
	hand(combo,["guard","guard","guard","guard","guard","guard"])
	for i in range(6): combo.apply({"type":"play","index":0,"target":-1})
	check(combo.state.hero.block == 42,"drum grants block at card three and six")
	var exhaust = battle("clear",{"exhaust_heal":2,"exhaust_block":3})
	exhaust.state.hero.hp = 40
	hand(exhaust,["mend"])
	exhaust.apply({"type":"play","index":0,"target":-1})
	check(exhaust.state.hero.hp == 50 and exhaust.state.hero.block == 3,"exhaust healing and block combine after card effects")
	var bleeding = battle("clear",{"bleed_bonus":2,"poison_bonus":2})
	hand(bleeding,["strike","puncture","venom"])
	bleeding.apply({"type":"play","index":0,"target":0})
	check(bleeding.state.enemies[0].get("bleed",0) == 0,"needle cannot add bleed to a card without bleed")
	bleeding.apply({"type":"play","index":0,"target":0})
	bleeding.apply({"type":"play","index":0,"target":0})
	check(bleeding.state.enemies[0].bleed == 6 and bleeding.state.enemies[0].poison == 7,"bleed and poison bonuses apply once to compatible cards")
	s.state.phase = "event"
	s.state.run.event = content.get_item("events","blood_pact")
	check(s.apply({"type":"event","index":0}) and s.state.run.max_hp == (94 if s.state.run.blessings[0].id == "heart" else 82)-8,"blood pact trades maximum HP for damage")
	s.state.phase = "event"
	s.state.run.event = content.get_item("events","blood_pact")
	var snapshot = JSON.stringify(s.state)
	check(not s.apply({"type":"event","index":0}) and JSON.stringify(s.state) == snapshot,"duplicate pact is rejected without charging or advancing")
	var normal = Session.new()
	normal.apply({"type":"new","seed":60})
	normal.apply({"type":"blessing","index":0})
	var contracted = Session.new(Content.normalize(JSON.parse_string(JSON.stringify(normal.state))))
	contracted.state.run.pacts.append(content.get_item("pacts","poverty"))
	var rng1 = normal.stream("reward")
	var rng2 = contracted.stream("reward")
	normal.make_shop(rng1)
	contracted.make_shop(rng2)
	check(range(7).all(func(i): return contracted.state.run.shop[i].price == ceili(normal.state.run.shop[i].price*1.15)),"merchant pact scales the same shop stock once")

func generation_and_rewards():
	var climates = {}
	var omens = {}
	var traits = {}
	for seed_value in range(1,251):
		var s = Session.new()
		s.apply({"type":"new","seed":seed_value})
		var again = Session.new()
		again.apply({"type":"new","seed":seed_value})
		check(s.state.run.map == again.state.run.map and s.state.run.weather == again.state.run.weather,"seeded variant replay %d" % seed_value)
		check(s.state.run.weather[0].id != s.state.run.weather[1].id,"two distinct act climates")
		for w in s.state.run.weather: climates[w.id] = true
		for act in s.state.run.map:
			for layer in act:
				for node in layer:
					if node.has("omen"):
						omens[node.omen] = true
						check(not content.get_item("omens",node.omen).is_empty() and not (node.kind == "boss" and node.omen == "swarm"),"legal bounded node omen")
		s.state.run.depth = 3
		s.state.run.lane = 0
		s.start_combat(s.state.run.map[0][3][0])
		for enemy in s.state.run.combat.enemies:
			check(enemy.has("trait") and enemy.trait is Dictionary,"elite has one saved trait")
			traits[enemy.trait.id] = true
	check(climates.size() == 6 and omens.size() == 7 and traits.size() == 6,"seed sample covers every climate, omen and trait")
	var swarm = Session.new()
	swarm.apply({"type":"new","seed":72})
	swarm.apply({"type":"blessing","index":0})
	swarm.state.run.depth = 3
	swarm.state.run.lane = 1
	swarm.state.run.map[0][3][1].omen = "swarm"
	swarm.start_combat(swarm.state.run.map[0][3][1])
	check(swarm.state.run.combat.enemies.size() == 3 and swarm.state.run.combat.enemies.all(func(e): return e.power >= 3 and e.max_hp <= 40),"swarm caps at three weakened enemies")
	for omen_id in ["cursed","forged"]:
		var s = Session.new()
		s.apply({"type":"new","seed":54})
		s.apply({"type":"blessing","index":0})
		s.state.run.weather[0] = content.get_item("weather","clear")
		s.state.run.map[0][0][0].omen = omen_id
		s.apply({"type":"node","lane":0})
		var enemy = s.state.run.combat.enemies[0]
		enemy.hp = 1
		enemy.block = 0
		enemy.evade = 0
		enemy.erase("trait")
		s.state.run.combat.hand = [content.card("strike",Dice.new(3))]
		s.apply({"type":"play","index":0,"target":0})
		check(s.state.phase == "reward" and s.state.run.risk_clears == 1,"risky path credits a real victory")
		check((s.state.run.relics.size() == 1 if omen_id == "cursed" else not s.state.run.pending_gear.is_empty()),"omen grants its promised additional loot")
		var old_gold = s.state.run.gold
		var serial = s.state.serial
		s.apply({"type":"reward","index":-1,"serial":serial})
		check(not s.apply({"type":"reward","index":-1,"serial":serial}) and s.state.run.gold == old_gold,"omen loot cannot be claimed twice")

func compatibility():
	var upgrades = Content.normalize(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v1-upgrades.json")))
	for expected in upgrades:
		var rng = Dice.new(expected.seed)
		var card = content.card(expected.id,rng,false,1)
		content.upgrade(card,rng,1)
		check(card == expected.card and rng.state == expected.rng,"v1 upgrade stats, affix and RNG remain identical")
	for phase in ["combat","reward"]:
		var legacy = Save.new("res://tests/fixtures/v1-"+phase+".json").load_game()
		check(not legacy.is_empty() and not legacy.run.has("rules_version"),"genuine 1.0.0 fixture loads")
		var deck = legacy.run.deck.duplicate(true)
		var reward = legacy.run.reward.duplicate(true)
		var intent = legacy.run.combat.enemies[0].intent.duplicate(true)
		var s = Session.new(legacy)
		check(s.state.run.rules_version == 1 and s.variants.weather(s.state.run).is_empty() and s.state.run.deck == deck,"old run keeps its deck and neutral environment")
		check(s.state.run.reward == reward and s.state.run.combat.enemies[0].intent == intent,"old offered reward and locked intent remain intact")
		check(s.pool("cards").size() == 24 and s.pool("relics").size() == 10 and s.pool("events").size() == 12,"old run keeps the original content pool")
		if phase == "combat":
			check(s.apply({"type":"end_turn"}),"old battle continues")
		else: check(s.apply({"type":"reward","index":0}),"old reward selection continues")
	var fresh = Session.new()
	fresh.apply({"type":"new","seed":472})
	fresh.apply({"type":"blessing","index":0})
	fresh.apply({"type":"node","lane":0})
	fresh.state.run.combat.hero.bleed = 2
	fresh.state.run.combat.hero.thorns = 2
	var store = Save.new("user://expansion-roundtrip.json")
	check(store.save_game(fresh.state),"new variant save writes")
	var restored = Session.new(store.load_game())
	check(JSON.stringify(fresh.state) == JSON.stringify(restored.state),"climates, omens, traits and statuses round trip exactly")
	fresh.apply({"type":"end_turn"})
	restored.apply({"type":"end_turn"})
	check(JSON.stringify(fresh.state) == JSON.stringify(restored.state),"restored variant turn is deterministic")

func run() -> Dictionary:
	statuses()
	climates_and_traits()
	synergies_and_pacts()
	generation_and_rewards()
	compatibility()
	return {"passed":passed,"failures":failures}
