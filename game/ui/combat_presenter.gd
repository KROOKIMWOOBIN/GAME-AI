extends RefCounted
## Read-only views: preview executes a copy through the production rules.
const Combat = preload("res://game/core/combat_engine.gd")
const Dice = preload("res://game/core/dice.gd")
const NAMES = {"poison":"중독","bleed":"출혈","weak":"약화","vulnerable":"취약","strength":"힘","evade":"회피","thorns":"가시"}
const HELP = {"poison":"행동 전(플레이어는 적 행동 후) 방어 무시 피해, 중첩 1 감소", "bleed":"공격 직전 중첩만큼 체력 피해, 중첩 1 감소", "weak":"공격 피해 25% 감소", "vulnerable":"공격으로 받는 피해 50% 증가", "strength":"공격 피해 증가", "evade":"다음 공격을 막고 1 감소, 최대 3", "thorns":"회피하지 않은 공격의 공격자에게 반사 피해"}

static func preview(battle: Dictionary, index: int, uid: int, rng_state: int) -> Dictionary:
	var copy = battle.duplicate(true)
	var rng = Dice.new()
	rng.state = rng_state
	var result = Combat.new(copy,rng).apply({"type":"play","index":index,"target":uid})
	if not result.ok: return {"ok":false,"actors":[],"fatal":false}
	var actors = []
	var before = [battle.hero]+battle.enemies
	var after = [copy.hero]+copy.enemies
	for i in range(before.size()):
		var a = before[i]
		var b = after[i]
		var changes = []
		for key in NAMES:
			var delta = b.get(key,0)-a.get(key,0)
			if delta != 0: changes.append("%s %+d" % [NAMES[key],delta])
		var hits = result.events.filter(func(e): return e.get("target",-99) == a.uid and e.type == "hit")
		var damage = 0
		var blocked = 0
		for hit in hits:
			damage += hit.value
			blocked += hit.get("blocked",0)
		actors.append({"uid":a.uid,"name":"나" if a.uid == -1 else a.name,"hp_before":a.hp,"hp_after":b.hp,"max_hp":a.max_hp,"evaded":result.events.any(func(e): return e.type == "evade" and e.target == a.uid),"block_delta":b.block-a.block,"damage":damage,"blocked":blocked,"changes":changes})
	return {"ok":true,"actors":actors,"fatal":copy.hero.hp <= 0,"draw_count":maxi(0,copy.hand.size()-battle.hand.size()+1),"energy_gain":maxi(0,copy.energy-battle.energy+battle.hand[index].cost)}

static func preview_text(projected: Dictionary) -> String:
	if not projected.ok: return "현재 사용할 수 없는 카드입니다."
	var parts = []
	for a in projected.actors:
		var effects = []
		if a.damage > 0: effects.append("피해 %d" % a.damage)
		if a.get("evaded",false): effects.append("회피로 공격 피해 0")
		if a.blocked > 0: effects.append("방어 흡수 %d" % a.blocked)
		if a.hp_after > a.hp_before: effects.append("회복 %d" % (a.hp_after-a.hp_before))
		elif a.uid == -1 and a.hp_after < a.hp_before: effects.append("체력 -%d" % (a.hp_before-a.hp_after))
		if a.block_delta > 0: effects.append("방어 +%d" % a.block_delta)
		if a.uid >= 0 and a.hp_after != a.hp_before: effects.append("예상 체력 %d/%d" % [a.hp_after,a.max_hp])
		effects.append_array(a.changes)
		if a.hp_after <= 0 and a.hp_before > 0: effects.append("쓰러짐")
		if not effects.is_empty(): parts.append(a.name+" · "+", ".join(effects))
	if projected.get("draw_count",0) > 0: parts.append("카드 %d장 뽑기" % projected.draw_count)
	if projected.get("energy_gain",0) > 0: parts.append("에너지 +%d" % projected.energy_gain)
	return ("사용 시 사망!  " if projected.fatal else "")+" / ".join(parts)

static func status_help(actor: Dictionary) -> String:
	var lines = []
	for key in NAMES:
		if actor.get(key,0) > 0: lines.append("%s %d · %s" % [NAMES[key],actor[key],HELP[key]])
	return "\n".join(lines)

static func actor_name(battle: Dictionary, uid: int) -> String:
	if uid == -1: return "나"
	for enemy in battle.get("enemies",[]):
		if enemy.uid == uid: return enemy.name
	return "대상"

static func card_key(c: Dictionary) -> String:
	return c.name+"|"+str(c.cost)+"|"+str(c.get("upgraded",false))+"|"+c.get("affix","")+"|"+JSON.stringify(c.effects)

static func pile_cards(cards: Array) -> Array:
	var result = cards.duplicate(true)
	result.sort_custom(func(a,b): return card_key(a) < card_key(b))
	return result

static func event_text(e: Dictionary, battle: Dictionary) -> String:
	var who = actor_name(battle,e.get("target",-1))
	match e.type:
		"hit": return "%s · 피해 %d%s" % [who,e.value," / 방어 흡수 %d" % e.blocked if e.get("blocked",0) > 0 else ""]
		"heal": return "%s · 체력 +%d" % [who,e.value]
		"block": return "%s · 방어 +%d" % [who,e.value]
		"evade": return who+" · 회피"
		"poison", "bleed", "reflect", "explosion": return "%s · %s 피해 %d" % [who,{"poison":"중독","bleed":"출혈","reflect":"가시","explosion":"폭발"}[e.type],e.value]
		"status": return "%s · %s +%d" % [who,NAMES.get(e.key,e.key),e.value]
		"intent": return actor_name(battle,e.source)+" · "+e.text
		"cleanse": return who+" · 해로운 상태 제거"
		_: return e.get("text","")

static func effect_color(kind: String) -> Color:
	return Color({"hit":"f2ab7d","heal":"9ddeac","block":"91cfe0","evade":"c6c3f2","poison":"aacd75","bleed":"ea8596","reflect":"e3c595","explosion":"f5b77b","status":"c0abed","weather":"bbacf0","boss_phase":"e8a0ca"}.get(kind,"dfb373"))
