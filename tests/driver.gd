extends RefCounted
const Session = preload("res://game/core/session.gd")
const Expedition = preload("res://game/core/expedition.gd")

static func combat_command(battle: Dictionary) -> Dictionary:
	var target = -1
	var least_hp = 100000
	for enemy in battle.enemies:
		if enemy.hp > 0 and enemy.hp < least_hp:
			target = enemy.uid
			least_hp = enemy.hp
	var best = -1
	var best_score = -100.0
	var incoming = 0
	for enemy in battle.enemies:
		if enemy.hp > 0 and enemy.intent.kind in ["attack", "crush","venom","rend"]: incoming += enemy.intent.value
	for i in range(battle.hand.size()):
		var card = battle.hand[i]
		if card.cost > battle.energy: continue
		var e = card.effects
		var score = float(e.get("attack",0)) + float(e.get("pierce",0))*1.2 + float(e.get("all_attack",0))*battle.enemies.filter(func(x): return x.hp > 0).size()
		score += e.get("bleed",0)*2.5 + e.get("thorns",0)*5.0
		score += e.get("evade",0)*maxi(3,incoming-battle.hero.block)
		if e.has("cleanse"): score += battle.hero.get("poison",0)*2+battle.hero.get("bleed",0)*2+battle.hero.get("weak",0)*3
		score += e.get("poison",0)*3.0 + e.get("strength",0)*6.0 + e.get("draw",0)*4.0 + e.get("energy",0)*8.0
		score += mini(e.get("heal",0),battle.hero.max_hp-battle.hero.hp)*1.7
		score += mini(e.get("block",0),maxi(0,incoming-battle.hero.block))*1.2
		score += e.get("vulnerable",0)*4.0 + e.get("weak",0)*3.0
		if e.get("attack",0) >= least_hp: score += 20
		score /= maxf(0.6,float(card.cost))
		if score > best_score:
			best_score = score
			best = i
	if best < 0 or battle.played >= 30: return {"type":"end_turn"}
	return {"type":"play","index":best,"target":target}

static func next_command(session) -> Dictionary:
	var state = session.state
	var run = state.run
	match state.phase:
		"blessing":
			for i in range(3):
				if run.blessings[i].id == "coal": return {"type":"blessing","index":i}
			return {"type":"blessing","index":0}
		"map":
			var available = Expedition.available(run)
			var best = available[0]
			for lane in available:
				var kind = run.map[run.act][run.depth][lane].kind
				if kind == "rest" or (kind == "event" and run.depth == 1): best = lane
			return {"type":"node","lane":best}
		"combat": return combat_command(run.combat)
		"reward":
			var scores = {"oath":100,"venom":90,"cinder":90,"heavy":70,"reckoning":95,"plague":85,"mend":80,"phoenix":95,"sweep":80,"ember":80,"meteor":90,"expose":60,"lantern":65,"focus":50,"bastion":60,"wall":45,"strike":10}
			var best = 0
			for i in range(3):
				if scores.get(run.reward.cards[i].id,40) > scores.get(run.reward.cards[best].id,40): best = i
			return {"type":"reward","index":best}
		"rest": return {"type":"rest","mode":"heal" if run.hp < run.max_hp-20 else "upgrade"}
		"deck_choice":
			var idx = -1
			for i in range(run.deck.size()):
				if run.choice.mode == "remove" and run.deck[i].id == "guard": return {"type":"choose_card","index":i}
				if not run.deck[i].upgraded and (idx < 0 or run.deck[i].effects.get("attack",0) > run.deck[idx].effects.get("attack",0)): idx = i
			return {"type":"choose_card","index":idx}
		"event":
			var best = -1
			for i in range(run.event.choices.size()):
				var choice = run.event.choices[i]
				if choice.get("cost",0) > run.gold: continue
				if choice.kind == "pact" and run.get("pacts",[]).any(func(p): return p.id == choice.id): continue
				if best < 0: best = i
				if choice.kind == "heal" and run.hp < run.max_hp-10: best = i
				elif run.event.choices[best].get("cost",0) > run.gold: best = i
			return {"type":"event","index":best}
		"shop":
			for i in range(run.shop.size()):
				if run.shop[i].kind == "relic" and run.relics.any(func(r): return r.id == run.shop[i].item.id): continue
				if not run.shop[i].sold and run.shop[i].price <= run.gold: return {"type":"buy","index":i}
			return {"type":"leave_shop"}
	return {}

static func simulate(seed_value: int, unlocks: Array = []) -> Dictionary:
	var s = Session.new()
	s.state.meta.unlocks = unlocks
	s.apply({"type":"new","seed":seed_value})
	var actions = 0
	var turns = 0
	var combats = 0
	var previous_phase = ""
	while s.state.phase != "result" and actions < 1600:
		var cmd = next_command(s)
		if cmd.is_empty(): break
		if s.state.phase == "combat":
			if previous_phase != "combat": combats += 1
			if cmd.type == "end_turn": turns += 1
		previous_phase = s.state.phase
		if not s.apply(cmd): break
		if not s.state.run.get("pending_gear",{}).is_empty() and s.state.phase != "combat": s.equip_pending()
		actions += 1
	return {"seed":seed_value,"phase":s.state.phase,"outcome":s.state.run.get("result",{}).get("outcome","stalled"),"actions":actions,"turns":turns,"combats":combats,"visited":s.state.run.visited,"hp":s.state.run.hp,"weather":s.state.run.get("weather",[]).map(func(w): return w.id),"risk_clears":s.state.run.get("risk_clears",0),"style":s.state.run.get("style",{}).get("id","legacy"),"quest":s.state.run.quest.id,"metrics":s.state.run.get("metrics",{})}
