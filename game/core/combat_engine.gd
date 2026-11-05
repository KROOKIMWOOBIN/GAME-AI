extends RefCounted
const Policy = preload("res://game/core/enemy_policy.gd")
const Dice = preload("res://game/core/dice.gd")
var state: Dictionary
var rng
var random_policy = false
var events: Array = []

func _init(combat_state: Dictionary, dice):
	state = combat_state
	rng = dice
	if not state.has("environment"): state.environment = {}
	if not state.has("omen"): state.omen = {}

static func create(hero: Dictionary, deck: Array, enemies: Array, dice, bonuses: Dictionary = {}) -> Dictionary:
	var pile = deck.duplicate(true)
	dice.shuffle(pile)
	return {"hero":hero.duplicate(true), "draw":pile, "hand":[], "discard":[], "exhaust":[], "enemies":enemies, "energy":3, "turn":0, "phase":"starting", "recent":[], "played":0, "turn_stats":{"attack":0,"block":0}, "bonuses":bonuses, "policy_rng":dice.next(),"environment":{},"omen":{}}

func apply(command: Dictionary) -> Dictionary:
	events = []
	var ok = false
	match command.get("type", ""):
		"start":
			if state.phase == "starting":
				start_turn()
				ok = true
		"play": ok = play(command.get("index", -1), command.get("target", -1))
		"end_turn":
			if state.phase == "player":
				end_turn()
				ok = true
	return {"ok":ok, "state":state, "events":events.duplicate(true)}

func draw_cards(count: int) -> void:
	for i in range(count):
		if state.hand.size() >= 10:
			return
		if state.draw.is_empty():
			state.draw = state.discard.duplicate(true)
			state.discard.clear()
			rng.shuffle(state.draw)
		if state.draw.is_empty():
			return
		state.hand.append(state.draw.pop_back())

func observation(enemy: Dictionary) -> Dictionary:
	var hero = state.hero
	return {"self":enemy.duplicate(true), "hero":{"hp":hero.hp,"max_hp":hero.max_hp,"block":hero.block,"poison":hero.get("poison",0),"weak":hero.get("weak",0),"bleed":hero.get("bleed",0),"thorns":hero.get("thorns",0),"evade":hero.get("evade",0)}, "allies":state.enemies.duplicate(true), "recent":state.recent.duplicate(true),"environment":state.environment.duplicate(true)}

func environment_effect(key: String, fallback: int = 0) -> int:
	return int(state.environment.get("effects",{}).get(key,fallback))

func heal(actor: Dictionary, amount: int) -> int:
	var before = actor.hp
	var value = floori(amount*environment_effect("healing_percent",100)/100.0)
	actor.hp = mini(actor.max_hp,actor.hp+maxi(0,value))
	if actor.hp > before: events.append({"type":"heal","target":actor.get("uid",-1),"value":actor.hp-before})
	return actor.hp-before

func cleanse(actor: Dictionary) -> void:
	for key in ["poison","bleed","weak","vulnerable"]: actor[key] = 0
	events.append({"type":"cleanse","target":actor.get("uid",-1),"text":"해로운 상태 제거"})

func start_turn() -> void:
	state.turn += 1
	state.hero.block = state.bonuses.get("barrier", 0)
	state.energy = 3 + (state.bonuses.get("first_energy", 0) if state.turn == 1 else 0)
	state.played = 0
	state.turn_stats = {"attack":0,"block":0}
	if state.turn == 1:
		state.hero.strength = state.hero.get("strength", 0) + state.bonuses.get("strength", 0)
		state.hero.block += state.bonuses.get("start_block", 0)
		heal(state.hero,state.bonuses.get("heal",0))
		state.hero.thorns = state.hero.get("thorns",0)+state.bonuses.get("thorns",0)
		state.hero.evade = mini(3,state.hero.get("evade",0)+state.bonuses.get("start_evade",0)+environment_effect("start_evade"))
		state.hero.weak = state.hero.get("weak",0)+state.bonuses.get("start_weak",0)
		for enemy in state.enemies:
			enemy.evade = mini(3,enemy.get("evade",0)+environment_effect("start_evade"))
	for enemy in state.enemies:
		if enemy.hp <= 0: continue
		heal(enemy,enemy.get("trait",{}).get("regen",0)+environment_effect("regen"))
		if enemy.get("phase_rules",false) and not enemy.get("awakened",false) and enemy.hp*2 <= enemy.max_hp:
			enemy.awakened = true
			enemy.strength += 3 if enemy.variant == "fury" else 2
			if enemy.variant == "bulwark": enemy.block += 8
			if enemy.variant == "plague": state.hero.poison = state.hero.get("poison",0)+2
			events.append({"type":"boss_phase","text":enemy.name+" 각성 · 힘이 증가했습니다."})
	heal(state.hero,environment_effect("regen"))
	# Intent is locked before dealing the new hand.
	var policy_rng = Dice.new()
	policy_rng.state = state.policy_rng
	for enemy in state.enemies:
		if enemy.hp > 0:
			enemy.intent = Policy.choose(observation(enemy), policy_rng, random_policy)
	state.policy_rng = policy_rng.state
	draw_cards(5 + (state.bonuses.get("draw", 0) if state.turn == 1 else 0))
	state.phase = "player"
	events.append({"type":"turn", "text":"%d번째 턴 · 적의 행동이 예고되었습니다." % state.turn})

func damage(target: Dictionary, amount: int, source: Dictionary = {}, ignore_block: bool = false) -> int:
	var value = amount
	if target.get("evade",0) > 0:
		target.evade -= 1
		events.append({"type":"evade","target":target.get("uid",-1),"source":source.get("uid",-1),"value":0})
		return 0
	if source.get("weak", 0) > 0:
		value = floori(value * 0.75)
	if target.get("vulnerable", 0) > 0:
		value = floori(value * 1.5)
	var blocked = mini(target.block, value) if not ignore_block else 0
	target.block -= blocked
	var dealt = maxi(0, value - blocked)
	target.hp = maxi(0, target.hp - dealt)
	events.append({"type":"hit", "target":target.get("uid", -1), "source":source.get("uid",-1), "value":dealt,"blocked":blocked,"pierce":ignore_block})
	if value > 0 and target.get("thorns",0) > 0 and source.has("hp") and source.get("uid",-2) != target.get("uid",-1):
		source.hp = maxi(0,source.hp-target.thorns)
		events.append({"type":"reflect","target":source.get("uid",-1),"value":target.thorns})
	return dealt

func play(index: int, target: int) -> bool:
	if state.phase != "player" or index < 0 or index >= state.hand.size() or state.played >= 30:
		return false
	var card = state.hand[index]
	if state.energy < card.cost:
		return false
	var target_enemy = {}
	if card.target == "enemy":
		for enemy in state.enemies:
			if enemy.uid == target and enemy.hp > 0:
				target_enemy = enemy
		if target_enemy.is_empty():
			return false
	state.energy -= card.cost
	state.played += 1
	state.hand.remove_at(index)
	var hero = state.hero
	var offensive = card.effects.has("attack") or card.effects.has("all_attack") or card.effects.has("pierce")
	if offensive: tick_bleed(hero)
	for key in card.effects:
		if hero.hp <= 0: break
		var value = int(card.effects[key])
		var status_before = hero.get(key,0) if key in ["strength","thorns","evade"] else target_enemy.get(key,0)
		match key:
			"attack", "pierce":
				state.turn_stats.attack += damage(target_enemy, value + hero.get("strength", 0) + state.bonuses.get("attack", 0)+environment_effect("attack"), hero,key == "pierce")
			"all_attack":
				for enemy in state.enemies:
					if hero.hp <= 0: break
					if enemy.hp > 0:
						state.turn_stats.attack += damage(enemy, value + hero.get("strength", 0) + state.bonuses.get("attack", 0)+environment_effect("attack"), hero)
			"block":
				hero.block += value + state.bonuses.get("block", 0)
				state.turn_stats.block += value
				events.append({"type":"block","target":-1,"value":value+state.bonuses.get("block",0)})
			"heal": heal(hero,value)
			"draw": draw_cards(value)
			"energy": state.energy = mini(8, state.energy + value)
			"strength": hero.strength = hero.get("strength", 0) + value
			"thorns": hero.thorns = hero.get("thorns",0)+value
			"evade": hero.evade = mini(3,hero.get("evade",0)+value)
			"cleanse": cleanse(hero)
			"bleed", "poison": target_enemy[key] = target_enemy.get(key,0)+value+state.bonuses.get(key+"_bonus",0)
			_: target_enemy[key] = target_enemy.get(key, 0) + value
		if key in ["strength","thorns","evade","bleed","poison","weak","vulnerable"]:
			var recipient = hero if key in ["strength","thorns","evade"] else target_enemy
			if recipient[key] > status_before: events.append({"type":"status","key":key,"target":recipient.uid,"value":recipient[key]-status_before})
	if card.get("exhaust", false):
		state.exhaust.append(card)
		if hero.hp > 0:
			heal(hero,state.bonuses.get("exhaust_heal",0))
			hero.block += state.bonuses.get("exhaust_block",0)
			if state.bonuses.get("exhaust_block",0) > 0: events.append({"type":"block","target":-1,"value":state.bonuses.exhaust_block})
	else:
		state.discard.append(card)
	if hero.hp > 0 and state.played%3 == 0:
		var gained = state.bonuses.get("combo_block",0)
		hero.block += gained
		state.turn_stats.block += gained
		if gained > 0: events.append({"type":"block","target":-1,"value":gained})
	events.append({"type":"card", "text":card.name + " 사용"})
	check_result()
	return true

func tick_bleed(actor: Dictionary) -> void:
	var value = actor.get("bleed",0)
	if value > 0:
		actor.hp = maxi(0,actor.hp-value)
		actor.bleed = value-1
		events.append({"type":"bleed","target":actor.get("uid",-1),"value":value})

func resolve_deaths() -> void:
	for enemy in state.enemies:
		if enemy.hp > 0 or enemy.get("death_resolved",false): continue
		enemy.death_resolved = true
		var explosion = enemy.get("trait",{}).get("death_damage",0)
		if explosion > 0:
			state.hero.hp = maxi(0,state.hero.hp-explosion)
			events.append({"type":"explosion","target":-1,"value":explosion})

func tick_poison(actor: Dictionary) -> void:
	var poison = actor.get("poison", 0)
	if poison > 0:
		actor.hp = maxi(0, actor.hp - poison)
		actor.poison = poison - 1
		events.append({"type":"poison", "value":poison,"target":actor.get("uid",-1)})

func fade(actor: Dictionary) -> void:
	for key in ["weak", "vulnerable"]:
		actor[key] = maxi(0, actor.get(key, 0) - 1)

func end_turn() -> void:
	state.phase = "enemy"
	state.discard.append_array(state.hand)
	state.hand.clear()
	state.recent.append(state.turn_stats.duplicate())
	if state.recent.size() > 3:
		state.recent.pop_front()
	for enemy in state.enemies:
		if enemy.hp <= 0:
			continue
		enemy.block = 0
		tick_poison(enemy)
		resolve_deaths()
		if state.hero.hp <= 0: break
		if enemy.hp <= 0:
			continue
		var action = enemy.intent
		if action.kind in ["attack","crush","venom","rend"]:
			tick_bleed(enemy)
			resolve_deaths()
			if state.hero.hp <= 0: break
			if enemy.hp <= 0: continue
		var target = {}
		for ally in state.enemies:
			if ally.uid == action.target and ally.hp > 0:
				target = ally
		if action.kind in ["rally", "heal", "guard"] and target.is_empty():
			action = {"kind":"guard","value":6,"target":enemy.uid}
			target = enemy
		events.append({"type":"intent","source":enemy.uid,"target":action.target,"kind":action.kind,"text":Policy.label(action)})
		match action.kind:
			"attack": damage(state.hero, action.value, enemy)
			"venom", "rend":
				var dealt = damage(state.hero,action.value,enemy)
				if dealt > 0:
					var key = "poison" if action.kind == "venom" else "bleed"
					state.hero[key] = state.hero.get(key,0)+2
			"crush":
				state.hero.block = 0
				damage(state.hero, action.value, enemy)
			"guard":
				target.block += action.value
				events.append({"type":"block","target":target.uid,"value":action.value})
			"heal": heal(target,action.value)
			"rally": target.strength = target.get("strength", 0) + action.value
			"hex": state.hero.weak = state.hero.get("weak", 0) + action.value + 1
			"plague": state.hero.poison = state.hero.get("poison", 0) + action.value
		fade(enemy)
		resolve_deaths()
		if state.hero.hp <= 0:
			break
	tick_poison(state.hero)
	fade(state.hero)
	if state.hero.hp > 0 and environment_effect("hazard") > 0:
		var hazard = environment_effect("hazard")
		state.hero.hp = maxi(0,state.hero.hp-hazard)
		for enemy in state.enemies:
			if enemy.hp > 0: enemy.hp = maxi(0,enemy.hp-hazard)
		events.append({"type":"weather","text":"검은 뇌우 · 모두 체력 -%d" % hazard})
	check_result()
	if state.phase == "enemy":
		start_turn()

func check_result() -> void:
	resolve_deaths()
	if state.hero.hp <= 0:
		state.phase = "lost"
	elif state.enemies.all(func(e): return e.hp <= 0):
		state.phase = "won"
