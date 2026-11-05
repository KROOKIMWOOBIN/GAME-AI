extends RefCounted
const Content = preload("res://game/core/content.gd")
const Combat = preload("res://game/core/combat_engine.gd")
const Dice = preload("res://game/core/dice.gd")
const Presenter = preload("res://game/ui/combat_presenter.gd")
const Sound = preload("res://game/ui/sound.gd")
var passed = 0
var failures: Array = []
var content = Content.new()

func check(value: bool, text_value: String):
	if value: passed += 1
	else:
		failures.append(text_value)
		printerr("FAIL: "+text_value)

func run() -> Dictionary:
	for seed_value in range(1,41):
		for id in ["strike","lance","venom","puncture","briarwall","sidestep","purify","ember","lantern","mend"]:
			var rng = Dice.new(seed_value)
			var enemies = []
			for i in range(3):
				var enemy = content.get_item("enemies","wolf")
				enemy.merge({"uid":i,"max_hp":enemy.hp,"block":i*4,"strength":0,"variant":"fury","evade":1 if seed_value%4 == 0 and i == 0 else 0,"vulnerable":seed_value%2,"thorns":2 if i == 0 else 0})
				enemies.append(enemy)
			var c = content.card(id,rng)
			var battle = Combat.create({"uid":-1,"hp":42,"max_hp":82,"block":4,"strength":2,"bleed":seed_value%3,"weak":seed_value%2},[c],enemies,rng,{"attack":1,"block":2,"poison_bonus":1,"bleed_bonus":1,"exhaust_block":2,"exhaust_heal":1})
			var engine = Combat.new(battle,rng)
			engine.apply({"type":"start"})
			battle.energy = 3
			var snapshot = JSON.stringify(battle)
			var rng_state = rng.state
			var projected = Presenter.preview(battle,0,0,rng_state)
			check(projected.ok and JSON.stringify(battle) == snapshot and rng.state == rng_state,"preview never mutates combat or RNG")
			check(not projected.has("hand") and not projected.has("draw") and not projected.has("state"),"preview output contains no hidden draw order")
			engine.apply({"type":"play","index":0,"target":0})
			var actual = [battle.hero]+battle.enemies
			check(range(actual.size()).all(func(i): return projected.actors[i].hp_after == actual[i].hp),"preview matches actual HP with evade, pierce, weakness, thorns and bleed")
			check(projected.fatal == (battle.hero.hp <= 0),"preview warns about fatal recoil")
			var text_value = Presenter.preview_text(projected)
			check(not text_value.contains("null"),"preview text handles support and draw cards")
			if id == "lantern": check(text_value.contains("에너지 +1"),"energy card preview has meaningful output")
	var rng = Dice.new(14)
	var enemy = content.get_item("enemies","wolf")
	enemy.merge({"uid":0,"max_hp":enemy.hp,"block":20,"strength":0,"variant":"fury"})
	var battle = Combat.create({"uid":-1,"hp":10,"max_hp":82,"block":0},[content.card("strike",rng)], [enemy],rng)
	var engine = Combat.new(battle,rng)
	engine.apply({"type":"start"})
	battle.energy = 0
	var snapshot = JSON.stringify(battle)
	check(not Presenter.preview(battle,0,0,rng.state).ok and JSON.stringify(battle) == snapshot,"unaffordable preview is rejected without changes")
	battle.energy = 3
	engine.apply({"type":"play","index":0,"target":0})
	var hit = engine.events.filter(func(e): return e.type == "hit")[0]
	check(hit.value == 0 and hit.blocked == 7 and hit.source == -1,"blocked hit reports actual absorption and source")
	check(Presenter.event_text(hit,battle).contains("방어 흡수 7"),"log distinguishes blocked damage from HP damage")
	battle.hero.bleed = 15
	battle.hand = [content.card("strike",rng)]
	var projected = Presenter.preview(battle,0,0,rng.state)
	check(projected.fatal and Presenter.preview_text(projected).begins_with("사용 시 사망"),"lethal bleed is clearly signaled before commit")
	check(Presenter.status_help({"poison":3,"weak":1,"evade":1}).contains("25%"),"status tooltip explains mechanics")
	for key in ["hit","heal","block","evade","poison","bleed","reflect","explosion","status","boss_phase","weather"]:
		check(Presenter.effect_color(key).a == 1,"effects have a legible semantic color")
	var audio = Sound.new()
	var hashes = {}
	for kind in ["card","hit","click","victory","death","block","heal","magic","poison"]:
		var wave = audio.synthesize(kind)
		hashes[wave.data.hex_encode().sha256_text()] = true
		check(wave.mix_rate == 22050 and wave.data.size() >= 6600 and wave.data.size()%2 == 0,"synthesized cues have valid PCM frames")
	check(hashes.size() == 9,"semantic audio cues are distinct")
	audio.free()
	var cards = [content.card("strike",rng),content.card("strike",rng),content.card("guard",rng)]
	cards[0].affix = "keen"
	cards[0].effects.attack += 2
	var expected = Presenter.pile_cards(cards)
	for seed_value in range(1,21):
		var shuffled = cards.duplicate(true)
		Dice.new(seed_value).shuffle(shuffled)
		var original = JSON.stringify(shuffled)
		check(Presenter.pile_cards(shuffled) == expected,"draw-pile display is independent of underlying order, including affix variants")
		check(JSON.stringify(shuffled) == original,"pile display cannot reorder actual draw pile")
	return {"passed":passed,"failures":failures}
