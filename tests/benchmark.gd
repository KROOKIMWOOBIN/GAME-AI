extends SceneTree
const Dice = preload("res://game/core/dice.gd")
const Content = preload("res://game/core/content.gd")
const Combat = preload("res://game/core/combat_engine.gd")
const Driver = preload("res://tests/driver.gd")
var content = Content.new()

func _initialize(): call_deferred("run")

func duel(seed_value: int, ids: Array, random_ai: bool) -> Dictionary:
	var rng = Dice.new(seed_value)
	var deck: Array = []
	for id in ["strike","strike","strike","guard","guard","guard","heavy","venom","focus","mend","oath","expose"]: deck.append(content.card(id,rng))
	var enemies: Array = []
	for i in range(ids.size()):
		var e = content.get_item("enemies",ids[i])
		e.merge({"uid":i,"max_hp":e.hp,"block":0,"strength":0,"variant":rng.pick(["fury","plague","bulwark"])})
		enemies.append(e)
	var battle = Combat.create({"uid":-1,"hp":82,"max_hp":82,"block":0},deck,enemies,rng)
	var engine = Combat.new(battle,rng)
	engine.random_policy = random_ai
	engine.apply({"type":"start"})
	var decisions = 0
	var micros = 0
	while battle.phase == "player" and battle.turn < 80 and decisions < 1000:
		var cmd = Driver.combat_command(battle)
		var began = Time.get_ticks_usec()
		engine.apply(cmd)
		micros += Time.get_ticks_usec()-began
		decisions += 1
	return {"seed":seed_value,"encounter":"+".join(ids),"policy":"random" if random_ai else "scored","winner":"enemy" if battle.phase == "lost" else ("hero" if battle.phase == "won" else "timeout"),"hero_hp":battle.hero.hp,"turns":battle.turn,"decisions":decisions,"microseconds":micros}

func run():
	var file = FileAccess.open("res://docs/ai-benchmark.csv",FileAccess.WRITE)
	file.store_line("seed,encounter,policy,winner,hero_hp,turns,decisions,microseconds")
	var totals = {"scored":{"enemy_wins":0,"hero_hp":0,"turns":0},"random":{"enemy_wins":0,"hero_hp":0,"turns":0}}
	for ids in [["wolf","wisp"],["husk","wisp"],["warden"],["king"]]:
		for seed_value in range(1,101):
			for random_ai in [false,true]:
				var r = duel(seed_value,ids,random_ai)
				file.store_line("%d,%s,%s,%s,%d,%d,%d,%d" % [r.seed,r.encounter,r.policy,r.winner,r.hero_hp,r.turns,r.decisions,r.microseconds])
				totals[r.policy].enemy_wins += 1 if r.winner == "enemy" else 0
				totals[r.policy].hero_hp += r.hero_hp
				totals[r.policy].turns += r.turns
	file.close()
	var report = FileAccess.open("res://artifacts/ai-benchmark.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"duels_per_policy":400,"totals":totals,"note":"same encounter seed and deterministic player policy; AI RNG is isolated from card shuffle RNG"},"  "))
	report.close()
	print(JSON.stringify(totals))
	quit()
