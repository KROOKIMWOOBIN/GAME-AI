extends RefCounted
const Dice = preload("res://game/core/dice.gd")
const Content = preload("res://game/core/content.gd")
const Combat = preload("res://game/core/combat_engine.gd")
const Expedition = preload("res://game/core/expedition.gd")
const Variants = preload("res://game/core/variants.gd")
var content = Content.new()
var variants = Variants.new(content)
var state: Dictionary
var message = "불이 꺼진 세계에도, 약속은 남아 있다."
var events: Array = []

func _init(saved: Dictionary = {}):
	state = saved if not saved.is_empty() else {"version":1, "phase":"town", "meta":{"embers":0,"unlocks":[],"runs":0,"victories":0,"settled":[]}, "run":{}, "serial":0, "mute":false}
	if not state.run.is_empty() and not state.run.has("rules_version"):
		state.run.rules_version = 1
	if not state.run.is_empty():
		if not state.run.has("pacts"): state.run.pacts = []
		if not state.run.has("risk_clears"): state.run.risk_clears = 0
		if not state.run.get("combat",{}).is_empty():
			if not state.run.combat.has("environment"): state.run.combat.environment = {}
			if not state.run.combat.has("omen"): state.run.combat.omen = {}

func pool(group: String) -> Array:
	return content.data[group].filter(func(item): return item.get("introduced",1) <= state.run.get("rules_version",1))

func stream(kind: String):
	var rng = Dice.new()
	rng.state = int(state.run.rng[kind])
	return rng

func finish_stream(kind: String, rng) -> void:
	state.run.rng[kind] = rng.state

func apply(command: Dictionary) -> bool:
	if command.has("serial") and command.serial != state.serial: return false
	var ok = false
	events = []
	match command.get("type", ""):
		"new":
			if state.phase == "town":
				new_run(int(command.get("seed", Time.get_unix_time_from_system())))
				ok = true
		"blessing":
			if state.phase == "blessing" and command.index >= 0 and command.index < 3:
				bless(command.index)
				ok = true
		"style":
			if state.phase == "blessing" and state.run.get("rules_version",1) >= 3 and command.index >= 0 and command.index < state.run.styles.size():
				if state.run.style.id != state.run.styles[command.index].id:
					select_style(command.index)
					ok = true
		"node":
			if state.phase == "map" and command.lane in Expedition.available(state.run):
				enter_node(command.lane)
				ok = true
		"play", "end_turn":
			if state.phase == "combat":
				var rng = stream("combat")
				var engine = Combat.new(state.run.combat, rng)
				var result = engine.apply(command)
				finish_stream("combat", rng)
				ok = result.ok
				events = result.events
				if ok:
					state.run.hp = engine.state.hero.hp
					if engine.state.phase == "won": win_combat()
					elif engine.state.phase == "lost": settle("death")
		"reward":
			if state.phase == "reward" and command.index >= -1 and command.index < state.run.reward.cards.size():
				if command.index >= 0:
					state.run.deck.append(state.run.reward.cards[command.index].duplicate(true))
					state.run.cards_gained += 1
				state.run.reward = {}
				advance()
				ok = true
		"salvage":
			if state.phase == "reward" and state.run.get("rules_version",1) >= 3:
				ok = salvage(command.index)
		"event":
			if state.phase == "event": ok = choose_event(command.index)
		"rest":
			if state.phase == "rest" and command.get("mode","heal") in ["heal","upgrade","prepare"]:
				if command.get("mode", "heal") == "heal":
					state.run.hp = mini(state.run.max_hp, state.run.hp + ceili(state.run.max_hp * 0.32))
					advance()
				elif command.mode == "prepare":
					if state.run.get("rules_version",1) < 3: return false
					queue_preparation(1,5)
					advance()
				else: open_deck_choice("upgrade", "map", true)
				ok = true
		"choose_card":
			if state.phase == "deck_choice": ok = deck_choice(command.index)
		"buy":
			if state.phase == "shop": ok = buy(command.index)
		"leave_shop":
			if state.phase == "shop":
				advance()
				ok = true
		"return":
			if state.phase in ["map", "rest", "event", "shop", "reward", "combat"]:
				settle("return")
				ok = true
		"town":
			if state.phase == "result":
				state.phase = "town"
				state.run = {}
				ok = true
		"unlock":
			if state.phase == "town": ok = unlock(command.id)
		"mute":
			state.mute = not state.mute
			ok = true
	if ok: state.serial += 1
	return ok

func new_run(seed_value: int) -> void:
	var rng = Dice.new(seed_value)
	var streams = {"map":rng.next(), "reward":rng.next(), "combat":rng.next()}
	var map_rng = Dice.new(streams.map)
	var run_map = Expedition.generate(map_rng)
	streams.map = map_rng.state
	state.meta.runs += 1
	state.run = {"id":"%s:%s" % [seed_value,state.meta.runs], "seed":seed_value,"rng":streams,"map":run_map,"act":0,"depth":0,"lane":0,"hp":82,"max_hp":82,"gold":65,"deck":[],"equipment":{"weapon":{},"armor":{}},"relics":[],"kills":0,"cards_gained":0,"bosses":0,"visited":0,"reward":{},"combat":{},"settled":false,"elapsed":0.0,"blessing_bonus":{},"quest":rng.pick([{"id":"hunt","name":"어둠의 사냥꾼","text":"적 3마리 처치","goal":3,"reward":5},{"id":"collect","name":"잃어버린 기술","text":"보상 카드 2장 획득","goal":2,"reward":5},{"id":"warden","name":"숲 너머로","text":"숲의 수문장 처치","goal":1,"reward":6}]).duplicate()}
	state.run.rules_version = 3
	state.run.pacts = []
	state.run.risk_clears = 0
	state.run.weather = variants.decorate(run_map,map_rng)
	state.run.rng.map = map_rng.state
	var reward_rng = stream("reward")
	for i in range(5): state.run.deck.append(content.card("strike", reward_rng))
	for i in range(5): state.run.deck.append(content.card("guard", reward_rng))
	state.run.deck.append(content.card("spark", reward_rng))
	state.run.deck.append(content.card("heavy", reward_rng))
	var blessings = [{"id":"heart","name":"남은 온기","text":"최대 체력 +12"},{"id":"purse","name":"여행자의 주머니","text":"시작 골드 +50"},{"id":"coal","name":"첫 번째 불씨","text":"전투 시작 시 힘 +1"},{"id":"ward","name":"오래된 수호","text":"전투 시작 시 방어 +10"}]
	if "blessings" in state.meta.unlocks:
		blessings.append({"id":"relic","name":"옛 왕의 선물","text":"무작위 유물 1개"})
	reward_rng.shuffle(blessings)
	state.run.blessings = blessings.slice(0, 3)
	var styles = content.data.styles.duplicate(true)
	reward_rng.shuffle(styles)
	state.run.styles = styles.slice(0,3)
	select_style(0)
	state.run.metrics = {"events":0,"elites":0,"upgrades":0,"equips":0,"gold":0,"salvages":0}
	state.run.next_bonuses = {}
	state.run.quest = reward_rng.pick(content.data.quests.filter(func(q): return Expedition.quest_feasible(run_map,q.id))).duplicate(true)
	finish_stream("reward", reward_rng)
	state.phase = "blessing"
	message = "출발하기 전, 잔불 하나를 고르세요."

func select_style(index: int) -> void:
	var run = state.run
	run.style = run.styles[index].duplicate(true)
	run.max_hp = 82+run.style.hp
	run.hp = run.max_hp
	run.gold = 65+run.style.gold
	run.deck = []
	var rng = stream("reward")
	for id in run.style.deck: run.deck.append(content.card(id,rng))

func record(key: String, amount: int = 1) -> void:
	if state.run.get("rules_version",1) >= 3:
		state.run.metrics[key] = state.run.metrics.get(key,0)+amount

func earn_gold(amount: int) -> void:
	state.run.gold += amount
	record("gold",amount)

func queue_preparation(draw: int, block: int) -> void:
	var queued = state.run.next_bonuses
	queued.draw = mini(2,queued.get("draw",0)+draw)
	queued.start_block = mini(12,queued.get("start_block",0)+block)

func bless(index: int) -> void:
	var run = state.run
	match run.blessings[index].id:
		"heart":
			run.max_hp += 12
			run.hp += 12
		"purse": run.gold += 50
		"coal": run.blessing_bonus.strength = 1
		"ward": run.blessing_bonus.start_block = 10
		"relic":
			var rng = stream("reward")
			grant_relic(rng)
			finish_stream("reward", rng)
	state.phase = "map"
	message = "첫 번째 발걸음 · 숲의 끝에서 성문을 찾으세요."

func enter_node(lane: int) -> void:
	var run = state.run
	run.lane = lane
	var node = run.map[run.act][run.depth][lane]
	node.visited = true
	run.visited += 1
	run.node_kind = node.kind
	var rng = stream("reward")
	match node.kind:
		"combat", "elite", "boss": start_combat(node)
		"event":
			record("events")
			run.event = rng.pick(pool("events")).duplicate(true)
			state.phase = "event"
		"rest": state.phase = "rest"
		"shop":
			make_shop(rng)
			state.phase = "shop"
	finish_stream("reward", rng)

func bonuses() -> Dictionary:
	var result = state.run.blessing_bonus.duplicate()
	if state.run.get("rules_version",1) >= 2:
		var extra = variants.combat_bonuses(state.run)
		for key in extra: result[key] = result.get(key,0)+extra[key]
	for relic in state.run.relics:
		for key in relic.bonus:
			result[key] = result.get(key, 0) + relic.bonus[key]
	for slot in state.run.equipment:
		var gear = state.run.equipment[slot]
		if gear.is_empty(): continue
		var key = "attack" if slot == "weapon" else "block"
		result[key] = result.get(key, 0) + gear.value
		for intrinsic in gear.get("implicit",{}): result[intrinsic] = result.get(intrinsic,0)+gear.implicit[intrinsic]
		for affix in gear.affixes:
			var definition = content.get_item("gear_affixes",affix)
			for stat in definition.bonus: result[stat] = result.get(stat,0)+definition.bonus[stat]
	return result

func start_combat(node: Dictionary) -> void:
	var run = state.run
	var rng = stream("combat")
	var encounter_rng = Dice.new(node.seed)
	var expanded = run.get("rules_version",1) >= 2
	var omen = variants.omen(node)
	var ids: Array
	if node.kind == "boss": ids = ["warden"] if run.act == 0 else ["king"]
	elif node.kind == "elite": ids = [encounter_rng.pick(["warden", "inquisitor"])]
	else:
		ids = [encounter_rng.pick(["wolf", "husk", "wisp"] if run.act == 0 else ["knight", "husk", "wisp"])]
		if run.depth > 0 or run.act > 0: ids.append(encounter_rng.pick(["wolf", "wisp"]))
	if expanded and omen.id == "swarm" and node.kind != "boss" and ids.size() < 3:
		ids.append(encounter_rng.pick(["wolf","wisp","husk"]))
	var enemies: Array = []
	for i in range(ids.size()):
		var enemy = content.get_item("enemies", ids[i])
		enemy.uid = i
		enemy.max_hp = enemy.hp + run.act * 8
		enemy.hp = enemy.max_hp
		enemy.block = 0
		enemy.strength = 0
		enemy.variant = encounter_rng.pick(["fury", "bulwark", "plague"])
		if node.kind == "elite":
			enemy.max_hp += encounter_rng.between(-8, 12)
			enemy.hp = enemy.max_hp
			enemy.power += encounter_rng.between(-1, 2)
		if expanded:
			if omen.id == "swarm":
				enemy.max_hp = maxi(12,roundi(enemy.max_hp*0.72))
				enemy.hp = enemy.max_hp
				enemy.power = maxi(3,roundi(enemy.power*0.72))
			for key in omen.enemy: enemy[key] = enemy.get(key,0)+omen.enemy[key]
			if node.kind != "boss" and (node.kind == "elite" or encounter_rng.between(0,99) < 35):
				variants.add_trait(enemy,encounter_rng)
			if enemy.get("boss",false): enemy.phase_rules = true
		enemies.append(enemy)
	var hero = {"uid":-1,"hp":run.hp,"max_hp":run.max_hp,"block":0,"strength":0}
	var fight_bonuses = bonuses()
	for key in run.get("next_bonuses",{}): fight_bonuses[key] = fight_bonuses.get(key,0)+run.next_bonuses[key]
	run.combat = Combat.create(hero, run.deck, enemies, rng, fight_bonuses)
	if expanded:
		run.combat.environment = variants.weather(run).duplicate(true)
		run.combat.omen = omen.duplicate(true)
	var engine = Combat.new(run.combat, rng)
	events = engine.apply({"type":"start"}).events
	if run.get("rules_version",1) >= 3: run.next_bonuses = {}
	run.hp = run.combat.hero.hp
	finish_stream("combat", rng)
	state.phase = "combat"
	message = "카드를 고른 뒤 적을 클릭하세요. 적의 의도는 이번 턴 동안 유지됩니다."

func reward_cards(rng) -> Array:
	var candidates = pool("cards").filter(func(c): return c.rarity != "기본" and (c.rarity != "전설" or "cards" in state.meta.unlocks))
	rng.shuffle(candidates)
	var rules = state.run.get("rules_version",1)
	return [content.card(candidates[0].id, rng, true,rules),content.card(candidates[1].id, rng, true,rules),content.card(candidates[2].id, rng, true,rules)]

func grant_relic(rng) -> String:
	var owned = state.run.relics.map(func(r): return r.id)
	var candidates = pool("relics").filter(func(r): return not r.id in owned)
	if candidates.is_empty():
		earn_gold(30)
		return "중복 유물 대신 30골드"
	var relic = rng.pick(candidates).duplicate(true)
	state.run.relics.append(relic)
	return relic.name

func win_combat() -> void:
	var run = state.run
	run.kills += run.combat.enemies.size()
	if run.node_kind == "boss": run.bosses += 1
	if run.node_kind == "elite": record("elites")
	var rng = stream("reward")
	var gold = rng.between(20, 32) + int(bonuses().get("gold", 0))
	var omen = variants.omen(run.map[run.act][run.depth][run.lane])
	if run.get("rules_version",1) >= 2:
		gold += omen.gold + variants.weather(run).get("effects",{}).get("gold",0)
		if omen.id in ["ambush","cursed","swarm","forged"]: run.risk_clears += 1
	gold = maxi(5,gold)
	if run.node_kind in ["elite", "boss"]: gold += 20
	earn_gold(gold)
	var extras: Array = []
	if run.node_kind in ["elite", "boss"] or omen.get("relic",false):
		extras.append(grant_relic(rng))
	if run.node_kind in ["elite", "boss"] or omen.get("equipment",false):
		var gear = content.equipment(rng.pick(pool("equipment")).id, rng,run.get("rules_version",1))
		run.pending_gear = gear
		extras.append("장비 발견: " + gear.name + " (보상에서 착용 가능)")
	run.reward = {"cards":reward_cards(rng),"gold":gold,"extras":extras}
	if run.get("rules_version",1) >= 3: run.reward.alternatives = salvage_offers(rng)
	finish_stream("reward", rng)
	state.phase = "reward"
	message = "승리했습니다. 새로운 기술을 기억에 새기세요."

func salvage_offers(rng) -> Array:
	var run = state.run
	var offers = content.data.salvages.filter(func(s):
		return (s.id != "remove" or (run.hp > s.cost_hp and run.deck.size() > 5)) and (s.id != "upgrade" or run.deck.any(func(c): return not c.upgraded)) and (s.id != "scout" or run.act != 1 or run.depth != 5)).duplicate(true)
	rng.shuffle(offers)
	offers = offers.slice(0,2)
	for offer in offers:
		offer.value = rng.between(offer.min,offer.max)
		if "%d" in offer.description: offer.description = offer.description % offer.value
	return offers

func salvage(index: int) -> bool:
	var run = state.run
	var offers = run.reward.get("alternatives",[])
	if index < 0 or index >= offers.size(): return false
	var offer = offers[index]
	if offer.id == "remove" and (run.hp <= offer.cost_hp or run.deck.size() <= 5): return false
	if offer.id == "upgrade" and run.deck.all(func(c): return c.upgraded): return false
	if offer.id in ["upgrade","remove"]:
		open_deck_choice(offer.id,"reward",false)
		run.choice.reward_selection = true
		run.choice.cost_hp = offer.get("cost_hp",0)
		return true
	match offer.id:
		"heal": run.hp = mini(run.max_hp,run.hp+offer.value)
		"gold": earn_gold(offer.value)
		"scout": queue_preparation(1,offer.value)
		_: return false
	record("salvages")
	run.reward = {}
	advance()
	return true

func advance() -> void:
	var run = state.run
	run.depth += 1
	if run.depth >= 6:
		if run.act == 1:
			settle("victory")
			return
		run.act = 1
		run.depth = 0
		run.hp = mini(run.max_hp, run.hp + 18)
		message = "수문장이 쓰러졌다. 성문 너머에서, 오래된 왕이 당신의 이름을 부른다. 체력 +18"
	else: message = "다음 길을 고르세요. 불씨는 아직 남아 있습니다."
	state.phase = "map"

func choose_event(index: int) -> bool:
	var choices = state.run.event.choices
	if index < 0 or index >= choices.size(): return false
	var choice = choices[index]
	if choice.kind == "pact" and state.run.get("pacts",[]).any(func(p): return p.id == choice.id):
		message = "이 계약은 이미 맺었습니다."
		return false
	if state.run.gold < choice.get("cost", 0):
		message = "골드가 부족합니다."
		return false
	state.run.gold -= choice.get("cost", 0)
	state.run.hp = clampi(state.run.hp + int(choice.get("hp", 0)), 0, state.run.max_hp)
	if state.run.hp <= 0:
		settle("death")
		return true
	var rng = stream("reward")
	var feedback = ""
	match choice.kind:
		"heal":
			var before = state.run.hp
			state.run.hp = mini(state.run.max_hp, state.run.hp + choice.value)
			feedback = "체력 +%d" % (state.run.hp-before)
		"gold":
			earn_gold(choice.value)
			feedback = "골드 +%d" % choice.value
		"card":
			var gained = reward_cards(rng)[0]
			state.run.deck.append(gained)
			state.run.cards_gained += 1
			feedback = "카드 획득: " + gained.name
		"named_card":
			var gained = content.card(choice.id,rng,true,state.run.get("rules_version",1))
			state.run.deck.append(gained)
			state.run.cards_gained += 1
			feedback = "카드 획득: " + gained.name
		"named_relic":
			if state.run.relics.any(func(r): return r.id == choice.id):
				earn_gold(30)
				feedback = "보유한 유물 대신 30골드"
			else:
				var relic = content.get_item("relics",choice.id)
				state.run.relics.append(relic)
				feedback = "유물 획득: " + relic.name
		"pact":
			var pact = content.get_item("pacts",choice.id)
			state.run.pacts.append(pact)
			state.run.max_hp = maxi(10,state.run.max_hp+pact.max_hp)
			state.run.hp = mini(state.run.hp,state.run.max_hp)
			feedback = pact.name + " · " + pact.description
		"relic": feedback = "획득: " + grant_relic(rng)
		"equipment":
			var gear = content.equipment(rng.pick(pool("equipment")).id, rng,state.run.get("rules_version",1))
			state.run.pending_gear = gear
			feedback = gear.name + " 획득 · 덱 / 장비에서 착용하세요."
		"upgrade", "remove":
			open_deck_choice(choice.kind, "map", true)
			finish_stream("reward", rng)
			return true
	finish_stream("reward", rng)
	advance()
	if feedback != "": message = feedback + " · " + message
	return true

func open_deck_choice(mode: String, back: String, advance_after: bool) -> void:
	state.run.choice = {"mode":mode,"back":back,"advance":advance_after}
	state.phase = "deck_choice"

func deck_choice(index: int) -> bool:
	var run = state.run
	var choice = run.choice
	if index < -1: return false
	if index == -1 and choice.get("reward_selection",false):
		state.phase = "reward"
		return true
	if index >= 0:
		if index >= run.deck.size(): return false
		if run.hp <= choice.get("cost_hp",0): return false
		if choice.mode == "remove":
			if run.deck.size() <= 5: return false
			run.deck.remove_at(index)
		else:
			if run.deck[index].upgraded: return false
			var rng = stream("reward")
			content.upgrade(run.deck[index], rng,run.get("rules_version",1))
			finish_stream("reward", rng)
			record("upgrades")
		run.hp -= choice.get("cost_hp",0)
		if choice.get("reward_selection",false):
			record("salvages")
			run.reward = {}
			advance()
			return true
	if choice.advance: advance()
	else: state.phase = choice.back
	return true

func make_shop(rng) -> void:
	var stock: Array = []
	for card in reward_cards(rng): stock.append({"kind":"card","item":card,"price":rng.between(35,50),"sold":false})
	stock.append({"kind":"relic","item":rng.pick(pool("relics")).duplicate(true),"price":75,"sold":false})
	stock.append({"kind":"equipment","item":content.equipment(rng.pick(pool("equipment")).id, rng,state.run.get("rules_version",1)),"price":60,"sold":false})
	stock.append({"kind":"remove","item":{"name":"기억 지우기"},"price":40,"sold":false})
	stock.append({"kind":"upgrade","item":{"name":"기술 연마"},"price":45,"sold":false})
	var discount = rng.between(0, 4)
	stock[discount].price = int(stock[discount].price * 0.65)
	stock[discount].discount = true
	if "market" in state.meta.unlocks:
		for product in stock: product.price = maxi(1, int(product.price * 0.9))
	for product in stock: product.price = maxi(1,ceili(product.price*variants.shop_percent(state.run)/100.0))
	state.run.shop = stock

func buy(index: int) -> bool:
	if index < 0 or index >= state.run.shop.size(): return false
	var product = state.run.shop[index]
	if product.sold or state.run.gold < product.price: return false
	if product.kind == "relic" and state.run.relics.any(func(r): return r.id == product.item.id): return false
	if product.kind == "remove" and state.run.deck.size() <= 5: return false
	if product.kind == "upgrade" and state.run.deck.all(func(c): return c.upgraded): return false
	state.run.gold -= product.price
	product.sold = true
	match product.kind:
		"card":
			state.run.deck.append(product.item.duplicate(true))
			state.run.cards_gained += 1
		"relic": state.run.relics.append(product.item.duplicate(true))
		"equipment": state.run.pending_gear = product.item.duplicate(true)
		_: open_deck_choice(product.kind, "shop", false)
	return true

func equip_pending() -> bool:
	if state.run.get("pending_gear", {}).is_empty() or state.phase == "combat": return false
	var gear = state.run.pending_gear
	state.run.equipment[gear.slot] = gear.duplicate(true)
	state.run.pending_gear = {}
	record("equips")
	state.serial += 1
	return true

func settle(outcome: String) -> void:
	var run = state.run
	if run.get("settled", false) or run.id in state.meta.settled: return
	var quest_done = Expedition.quest_progress(run) >= run.quest.goal
	var payout = run.visited + run.bosses * 5 + run.get("risk_clears",0)*2 + (run.quest.reward if quest_done else 0) + (12 if outcome == "victory" else 0)
	state.meta.embers += payout
	state.meta.settled.append(run.id)
	if outcome == "victory": state.meta.victories += 1
	run.settled = true
	run.result = {"outcome":outcome,"payout":payout,"quest_done":quest_done}
	# Expedition inventory cannot be retained after any settlement.
	run.deck = []
	run.equipment = {"weapon":{},"armor":{}}
	run.relics = []
	run.gold = 0
	run.combat = {}
	run.reward = {}
	run.pending_gear = {}
	state.phase = "result"

func unlock(id: String) -> bool:
	var costs = {"cards":10,"blessings":12,"market":15}
	if not id in costs or id in state.meta.unlocks or state.meta.embers < costs[id]: return false
	state.meta.embers -= costs[id]
	state.meta.unlocks.append(id)
	message = "마을에 새로운 불빛이 켜졌습니다."
	return true
