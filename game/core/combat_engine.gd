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

static func create(hero: Dictionary, deck: Array, enemies: Array, dice, bonuses: Dictionary = {}) -> Dictionary:
	var pile = deck.duplicate(true)
	dice.shuffle(pile)
	return {"hero":hero.duplicate(true), "draw":pile, "hand":[], "discard":[], "exhaust":[], "enemies":enemies, "energy":3, "turn":0, "phase":"starting", "recent":[], "played":0, "turn_stats":{"attack":0,"block":0}, "bonuses":bonuses, "policy_rng":dice.next()}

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
	return {"self":enemy.duplicate(true), "hero":{"hp":hero.hp,"max_hp":hero.max_hp,"block":hero.block,"poison":hero.get("poison",0),"weak":hero.get("weak",0)}, "allies":state.enemies.duplicate(true), "recent":state.recent.duplicate(true)}

func start_turn() -> void:
	state.turn += 1
	state.hero.block = state.bonuses.get("barrier", 0)
	state.energy = 3 + (state.bonuses.get("first_energy", 0) if state.turn == 1 else 0)
	state.played = 0
	state.turn_stats = {"attack":0,"block":0}
	if state.turn == 1:
		state.hero.strength = state.hero.get("strength", 0) + state.bonuses.get("strength", 0)
		state.hero.block += state.bonuses.get("start_block", 0)
		state.hero.hp = mini(state.hero.max_hp, state.hero.hp + state.bonuses.get("heal", 0))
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

func damage(target: Dictionary, amount: int, source: Dictionary = {}) -> int:
	var value = amount
	if source.get("weak", 0) > 0:
		value = floori(value * 0.75)
	if target.get("vulnerable", 0) > 0:
		value = floori(value * 1.5)
	var blocked = mini(target.block, value)
	target.block -= blocked
	var dealt = maxi(0, value - blocked)
	target.hp = maxi(0, target.hp - dealt)
	events.append({"type":"hit", "target":target.get("uid", -1), "value":dealt})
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
	for key in card.effects:
		var value = int(card.effects[key])
		match key:
			"attack":
				state.turn_stats.attack += damage(target_enemy, value + hero.get("strength", 0) + state.bonuses.get("attack", 0), hero)
			"all_attack":
				for enemy in state.enemies:
					if enemy.hp > 0:
						state.turn_stats.attack += damage(enemy, value + hero.get("strength", 0) + state.bonuses.get("attack", 0), hero)
			"block":
				hero.block += value + state.bonuses.get("block", 0)
				state.turn_stats.block += value
			"heal": hero.hp = mini(hero.max_hp, hero.hp + value)
			"draw": draw_cards(value)
			"energy": state.energy = mini(8, state.energy + value)
			"strength": hero.strength = hero.get("strength", 0) + value
			_: target_enemy[key] = target_enemy.get(key, 0) + value
	if card.get("exhaust", false):
		state.exhaust.append(card)
	else:
		state.discard.append(card)
	events.append({"type":"card", "text":card.name + " 사용"})
	check_result()
	return true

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
		if enemy.hp <= 0:
			continue
		var action = enemy.intent
		var target = {}
		for ally in state.enemies:
			if ally.uid == action.target and ally.hp > 0:
				target = ally
		if action.kind in ["rally", "heal", "guard"] and target.is_empty():
			action = {"kind":"guard","value":6,"target":enemy.uid}
			target = enemy
		match action.kind:
			"attack": damage(state.hero, action.value, enemy)
			"crush":
				state.hero.block = 0
				damage(state.hero, action.value, enemy)
			"guard": target.block += action.value
			"heal": target.hp = mini(target.max_hp, target.hp + action.value)
			"rally": target.strength = target.get("strength", 0) + action.value
			"hex": state.hero.weak = state.hero.get("weak", 0) + action.value + 1
			"plague": state.hero.poison = state.hero.get("poison", 0) + action.value
		fade(enemy)
		if state.hero.hp <= 0:
			break
	tick_poison(state.hero)
	fade(state.hero)
	check_result()
	if state.phase == "enemy":
		start_turn()

func check_result() -> void:
	if state.hero.hp <= 0:
		state.phase = "lost"
	elif state.enemies.all(func(e): return e.hp <= 0):
		state.phase = "won"
