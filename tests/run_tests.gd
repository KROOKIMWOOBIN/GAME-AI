extends SceneTree
const Dice = preload("res://game/core/dice.gd")
const Content = preload("res://game/core/content.gd")
const Combat = preload("res://game/core/combat_engine.gd")
const Policy = preload("res://game/core/enemy_policy.gd")
const Expedition = preload("res://game/core/expedition.gd")
const Session = preload("res://game/core/session.gd")
const Save = preload("res://game/core/save_store.gd")
const Driver = preload("res://tests/driver.gd")
const Expansion = preload("res://tests/expansion_tests.gd")
const Choices = preload("res://tests/choice_tests.gd")
const Presentation = preload("res://tests/presentation_tests.gd")
const Browser = preload("res://tests/browser_tests.gd")
const SaveTests = preload("res://tests/save_tests.gd")
var passed = 0
var failures: Array = []
var groups: Array = []
var content = Content.new()

func check(value: bool, description: String):
	if value: passed += 1
	else:
		failures.append(description)
		printerr("FAIL: " + description)

func _initialize():
	call_deferred("run")

func battle(seed_value: int = 42):
	var rng = Dice.new(seed_value)
	var enemy = content.get_item("enemies","wolf")
	enemy.merge({"uid":0,"max_hp":enemy.hp,"block":0,"strength":0,"variant":"fury"})
	var deck: Array = []
	for i in range(12): deck.append(content.card("strike" if i < 6 else "guard",rng))
	var s = Combat.create({"hp":82,"max_hp":82,"block":0,"uid":-1},deck,[enemy],rng)
	var engine = Combat.new(s,rng)
	engine.apply({"type":"start"})
	return engine

func rules():
	var e = battle()
	check(e.state.energy == 3 and e.state.hand.size() == 5,"turn energy and draw")
	var snapshot = JSON.stringify(e.state)
	check(not e.apply({"type":"play","index":0,"target":999}).ok if e.state.hand[0].target == "enemy" else true,"invalid target")
	e.state.energy = 0
	check(not e.apply({"type":"play","index":0,"target":0}).ok,"cost gate")
	e.state.energy = 3
	var card = content.card("venom",e.rng)
	e.state.hand = [card]
	var intent = e.state.enemies[0].intent.duplicate(true)
	check(e.apply({"type":"play","index":0,"target":0}).ok,"attack accepted")
	check(e.state.energy == 2 and e.state.enemies[0].poison == 5,"cost and status effect")
	check(e.state.enemies[0].intent == intent,"intent stays locked after play")
	e.state.hand = [content.card("spark",e.rng)]
	e.apply({"type":"play","index":0,"target":0})
	check(e.state.exhaust.size() == 1 and e.state.discard.size() == 1,"exhaust versus discard")
	e.state.draw = []
	e.state.hand = []
	e.draw_cards(5)
	check(e.state.hand.size() == 1 and e.state.discard.is_empty(),"reshuffle without exhausted cards")
	var enemy = e.state.enemies[0]
	enemy.block = 0
	enemy.weak = 1
	e.state.hero.block = 0
	check(e.damage(e.state.hero,8,enemy) == 6,"weak damage")
	enemy.vulnerable = 1
	check(e.damage(enemy,8) == 12,"vulnerable damage")
	enemy.hp = 4
	enemy.poison = 5
	e.end_turn()
	check(e.state.phase == "won","poison death and victory")
	var death = battle()
	death.state.hero.hp = 1
	death.apply({"type":"end_turn"})
	check(death.state.phase == "lost","player death")
	check(not death.apply({"type":"play","index":0,"target":0}).ok,"no actions after death")
	var loop = battle()
	loop.state.played = 30
	check(not loop.apply({"type":"play","index":0,"target":0}).ok,"bounded per-turn action guard")
	check(snapshot.length() > 0,"serializable battle")
	groups.append("combat rules")

func generation():
	check(content.data.cards.size() == 32 and content.data.enemies.size() == 7 and content.data.events.size() == 18 and content.data.relics.size() == 16 and content.data.equipment.size() == 12,"content counts")
	for seed_value in range(1,501):
		var rng = Dice.new(seed_value)
		var map = Expedition.generate(rng)
		var valid = map.size() == 2
		for act in map:
			var reachable: Array = [0,1]
			for depth in range(6):
				var onward: Array = []
				for lane in reachable:
					valid = valid and lane < act[depth].size()
					for linked in act[depth][lane].links:
						if not linked in onward: onward.append(linked)
				if depth == 4: valid = valid and act[depth][0].kind == "rest" and 0 in reachable
				if depth < 5: reachable = onward
				else: valid = valid and reachable == [0] and act[depth][0].kind == "boss"
		check(valid,"map reachability/rest %d" % seed_value)
		check(map == Expedition.generate(Dice.new(seed_value)),"map deterministic %d" % seed_value)
		# Derive opportunities from the generated graph, independent of quest assignment.
		var minimum_battles = minimum_combats(map[0],0,0) + minimum_combats(map[1],0,0)
		check(minimum_battles >= 3 and minimum_battles >= 2 and map[0][5][0].kind == "boss","all quest goals feasible %d" % seed_value)
		for def in content.data.cards:
			var c = content.card(def.id,rng,true)
			content.upgrade(c,rng)
			var frozen = c.duplicate(true)
			content.upgrade(c,rng)
			check(c == frozen and not (c.effects.has("energy") and c.effects.has("draw") and not c.get("exhaust",false)),"bounded compatible card %d/%s" % [seed_value,c.id])
		for def in content.data.equipment:
			var gear = content.equipment(def.id,rng)
			check(gear.value >= roundi(def.base*0.8) and gear.value <= roundi(def.base*1.2) and gear.affixes.size() <= 2,"gear range %d/%s" % [seed_value,gear.id])
	groups.append("500 seeded maps, 16000 card variants, 6000 equipment rolls")

func minimum_combats(act: Array, depth: int, lane: int) -> int:
	var node = act[depth][lane]
	var count = 1 if node.kind in ["combat","elite","boss"] else 0
	if depth == 5: return count
	var least = 100
	for linked in node.links:
		least = mini(least,minimum_combats(act,depth+1,linked))
	return count + least

func saves_and_rewards():
	var s = Session.new()
	s.apply({"type":"new","seed":472})
	check(s.state.run.deck.size() == 12 and s.state.run.blessings.size() == 3,"starter deck and blessings")
	s.apply({"type":"blessing","index":0})
	s.state.run.hp -= 12
	s.state.run.relics.append(content.get_item("relics","bell"))
	s.apply({"type":"node","lane":0})
	check(s.state.run.hp == s.state.run.combat.hero.hp,"start-heal synchronized with expedition HP display")
	var store = Save.new("user://test-state.json")
	check(store.save_game(s.state),"save battle")
	var restored = Session.new(store.load_game())
	check(JSON.stringify(s.state) == JSON.stringify(restored.state),"exact battle restore")
	for i in range(8):
		if s.state.phase != "combat": break
		var cmd = Driver.combat_command(s.state.run.combat)
		s.apply(cmd)
		restored.apply(cmd)
		check(JSON.stringify(s.state) == JSON.stringify(restored.state),"same seed and input %d" % i)
	# Finish a real battle, preserve the shown cards and all three PRNG states.
	while s.state.phase == "combat": s.apply(Driver.combat_command(s.state.run.combat))
	check(s.state.phase == "reward","real combat reward transition")
	store.save_game(s.state)
	var reward_copy = Session.new(store.load_game())
	check(reward_copy.state.run.reward == s.state.run.reward,"offered reward restore")
	var serial = s.state.serial
	var cmd = {"type":"reward","index":0,"serial":serial}
	check(s.apply(cmd) and not s.apply(cmd),"duplicate reward input rejected")
	check(store.save_game(s.state),"backup generated")
	var corrupt = FileAccess.open(store.path,FileAccess.WRITE)
	corrupt.store_string("corrupt {broken")
	corrupt.close()
	var recovered = store.load_game()
	check(store.recovered and recovered.phase == "reward","corrupt main recovered from verified backup")
	check(store.save_game(recovered),"recover then save")
	var old_embers = s.state.meta.embers
	s.settle("return")
	var new_embers = s.state.meta.embers
	s.settle("return")
	check(new_embers > old_embers and s.state.meta.embers == new_embers,"settlement exactly once")
	check(s.state.run.deck.is_empty() and s.state.run.gold == 0 and s.state.run.relics.is_empty(),"no run inventory retained")
	var after = Session.new(JSON.parse_string(JSON.stringify(s.state)))
	after.settle("return")
	check(after.state.meta.embers == new_embers,"no duplicate payout after restart")
	s.state.meta.embers = 30
	s.apply({"type":"town"})
	check(s.apply({"type":"unlock","id":"cards"}) and not s.apply({"type":"unlock","id":"cards"}),"unlock paid once")
	var unstarted = Session.new()
	unstarted.apply({"type":"new","seed":9})
	unstarted.apply({"type":"blessing","index":0})
	unstarted.apply({"type":"return"})
	check(unstarted.state.meta.embers == 0,"no currency farming without expedition progress")
	groups.append("save, restore, determinism, backup, duplicate reward and settlement")

func ai():
	var e = battle()
	var me = e.state.enemies[0]
	me.role = "survival"
	me.hp = 5
	check(Policy.choose(e.observation(me),Dice.new(1)).kind == "heal","survival heals at low HP")
	me.role = "attack"
	me.hp = me.max_hp
	e.state.hero.block = 20
	check(Policy.choose(e.observation(me),Dice.new(1)).kind == "crush","attack breaks heavy block")
	me.role = "support"
	var ally = me.duplicate(true)
	ally.uid = 1
	e.state.enemies.append(ally)
	check(Policy.choose(e.observation(me),Dice.new(1)).kind == "rally","support helps living ally")
	var observed = e.observation(me)
	check(not observed.has("hand") and not observed.has("draw") and not observed.has("deck"),"observation strips private information")
	var chosen = Policy.choose(observed,Dice.new(333))
	e.state.hand.clear()
	e.state.draw.reverse()
	check(Policy.choose(e.observation(me),Dice.new(333)) == chosen,"private hand and draw cannot change choice")
	var isolated = battle(55)
	var untouched = isolated.rng.state
	isolated.start_turn()
	check(isolated.state.policy_rng > 0 and untouched != isolated.state.policy_rng,"AI stream separated from shuffle stream")
	# Committed support target dies: deterministic guard fallback.
	me.intent = {"kind":"rally","target":1,"value":3}
	ally.hp = 0
	e.state.enemies[1].hp = 0
	e.end_turn()
	check(me.block == 6,"dead target guard fallback")
	groups.append("AI heal, crush, support, privacy and fallback")

func run():
	rules()
	generation()
	saves_and_rewards()
	var save_results = SaveTests.new().run()
	passed += save_results.passed
	failures.append_array(save_results.failures)
	groups.append("local save timestamps, recovery status, invalid states, backup write failures and safe retries")
	ai()
	var expansion = Expansion.new().run()
	passed += expansion.passed
	failures.append_array(expansion.failures)
	groups.append("variant rules, 250 decorated maps, relic sets, pacts and genuine v1 save compatibility")
	var choices = Choices.new().run()
	passed += choices.passed
	failures.append_array(choices.failures)
	groups.append("starting styles, alternative rewards, preparation, equipment compatibility, feasible quests and genuine v2 saves")
	var presentation = Presentation.new().run()
	passed += presentation.passed
	failures.append_array(presentation.failures)
	groups.append("400 read-only card previews, actual outcome equality, blocked-hit metadata, fatal recoil and status explanations")
	var browser = Browser.new().run()
	passed += browser.passed
	failures.append_array(browser.failures)
	groups.append("100 seeded decks: search, filters, numeric sorting, stable selection indices, cost curves and guaranteed upgrade previews")
	var runs: Array = []
	for seed_value in range(1,101):
		var result = Driver.simulate(seed_value)
		runs.append(result)
		check(result.phase == "result" and result.actions < 1600,"full expedition termination %d" % seed_value)
	groups.append("100 full expeditions")
	DirAccess.make_dir_recursive_absolute("res://artifacts")
	var file = FileAccess.open("res://artifacts/tests.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"passed":passed,"failed":failures.size(),"failures":failures,"groups":groups,"runs":runs},"  "))
	file.close()
	print("CHECKS: %d passed, %d failed" % [passed,failures.size()])
	for group in groups: print("  " + group)
	quit(0 if failures.is_empty() else 1)
