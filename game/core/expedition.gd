extends RefCounted

static func generate(rng) -> Array:
	var map: Array = []
	for act in range(2):
		var layers: Array = []
		for depth in range(6):
			var kinds: Array
			match depth:
				0: kinds = ["combat", "combat"]
				1: kinds = ["event", rng.pick(["combat", "event"]) ]
				2: kinds = ["shop", "rest"]
				3: kinds = ["elite", "combat"]
				4: kinds = ["rest", "event"]
				_: kinds = ["boss"]
			var nodes: Array = []
			for lane in range(kinds.size()):
				# At least one onward edge from every node; all nodes are reachable.
				var links = [0] if depth >= 4 else ([0, 1] if rng.between(0, 2) > 0 else [lane])
				if depth == 4:
					links = [0]
				if depth == 3:
					links = [0, 1]
				nodes.append({"kind":kinds[lane], "links":links, "seed":rng.next(), "visited":false})
			# When two lanes narrow their paths, retain coverage of the next layer.
			if depth < 4 and nodes.size() == 2:
				if not (0 in nodes[0].links or 0 in nodes[1].links): nodes[0].links.append(0)
				if not (1 in nodes[0].links or 1 in nodes[1].links): nodes[1].links.append(1)
			layers.append(nodes)
		map.append(layers)
	return map

static func available(run: Dictionary) -> Array:
	if run.depth == 0:
		return [0, 1]
	return run.map[run.act][run.depth - 1][run.lane].links

static func quest_progress(run: Dictionary) -> int:
	match run.quest.id:
		"hunt": return mini(run.kills, run.quest.goal)
		"collect": return mini(run.cards_gained, run.quest.goal)
		"risk": return mini(run.risk_clears,run.quest.goal)
		"events", "elites", "upgrades", "equips", "gold": return mini(run.get("metrics",{}).get(run.quest.id,0),run.quest.goal)
		_: return mini(run.bosses, run.quest.goal)

static func max_opportunities(map: Array, kinds: Array = [], omens: Array = []) -> int:
	var total = 0
	for act in map:
		var counts = []
		for depth in range(act.size()-1,-1,-1):
			var layer = []
			for node in act[depth]:
				var count = 1 if node.kind in kinds or node.get("omen","") in omens else 0
				var onward = 0
				if depth < act.size()-1:
					for lane in node.links: onward = maxi(onward,counts[lane])
				layer.append(count+onward)
			counts = layer
		total += int(counts.max())
	return total

static func quest_feasible(map: Array, id: String) -> bool:
	match id:
		"risk": return max_opportunities(map,[],["ambush","cursed","swarm","forged"]) >= 2
		"events": return max_opportunities(map,["event"]) >= 2
		"elites": return max_opportunities(map,["elite"]) >= 1
		"upgrades": return max_opportunities(map,["rest"]) >= 2
		"gold": return max_opportunities(map,["combat","elite","boss"]) >= 6
		_: return true
