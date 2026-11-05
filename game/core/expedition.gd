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
		_: return mini(run.bosses, run.quest.goal)
