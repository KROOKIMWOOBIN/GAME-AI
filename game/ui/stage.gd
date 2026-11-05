extends Control
const Policy = preload("res://game/core/enemy_policy.gd")
var session
var target = -1
var timer = 0.0
var worlds = preload("res://game/assets/worlds.png")
var sprites = preload("res://game/assets/actors-v2.png")
var frames = JSON.parse_string(FileAccess.get_file_as_string("res://game/assets/actor-frames.json")).frames
var visual_battle: Dictionary = {}
var cues: Dictionary = {}
var reduced_motion = false

func present(before: Dictionary): visual_battle = before.duplicate(true)

func cue(event: Dictionary):
	var uid = event.get("target",-1)
	if event.type == "intent":
		if event.kind in ["attack","crush","venom","rend"]: cues[event.source] = {"pose":1,"at":timer}
		return
	if event.type in ["hit","poison","bleed","reflect","explosion"]:
		cues[uid] = {"pose":2,"at":timer}
		if event.type == "hit" and event.get("source",-1) == -1 and uid != -1: cues[-1] = {"pose":1,"at":timer}
	if not visual_battle.is_empty():
		for actor_state in [visual_battle.hero]+visual_battle.enemies:
			if actor_state.uid != uid: continue
			if event.type in ["hit","poison","bleed","reflect","explosion"]: actor_state.hp = maxi(0,actor_state.hp-event.value)
			if event.type == "heal": actor_state.hp = mini(actor_state.max_hp,actor_state.hp+event.value)

static func enemy_x(index: int, count: int) -> float:
	if count == 1: return 0.65
	if count == 2: return 0.55+index*0.27
	return 0.45+index*0.22

func _ready():
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta):
	timer += delta
	queue_redraw()

func _draw():
	if session == null: return
	var phase = "combat" if not visual_battle.is_empty() else session.state.phase
	var run = session.state.run
	var world_index = 0 if phase == "town" or phase == "blessing" else int(run.get("act",0)) + 1
	var world_size = worlds.get_size()
	var world_cuts = [0,343,674,1024]
	var region = Rect2(0,world_cuts[world_index],world_size.x,world_cuts[world_index+1]-world_cuts[world_index])
	var ratio = size.x/maxf(size.y,1.0)
	if ratio > region.size.x/region.size.y:
		var crop_height = region.size.x/ratio
		region.position.y += region.size.y-crop_height
		region.size.y = crop_height
	else:
		var crop_width = region.size.y*ratio
		region.position.x += (region.size.x-crop_width)/2.0
		region.size.x = crop_width
	draw_texture_rect_region(worlds,Rect2(Vector2.ZERO,size),region)
	if not run.is_empty():
		var climate = session.variants.weather(run)
		if not climate.is_empty() and climate.id != "clear":
			draw_rect(Rect2(Vector2.ZERO,size),Color(Color(climate.color),0.055))
			if not reduced_motion:
				match climate.id:
					"mist":
						for i in range(4): draw_line(Vector2(0,size.y*0.5+i*17+sin(timer+i)*5),Vector2(size.x,size.y*0.5+i*17+cos(timer+i)*5),Color(0.6,0.8,0.82,0.08),12)
					"storm":
						for i in range(26):
							var p = Vector2(fposmod(i*47.3-timer*32,size.x),fposmod(i*29.1+timer*145,size.y))
							draw_line(p,p+Vector2(-4,10),Color(0.65,0.7,0.87,0.18),1)
	draw_rect(Rect2(0,0,size.x,55),Color(0.02,0.03,0.05,0.48))
	for i in range(0 if reduced_motion else 18):
		var px = fposmod(i*71.3 + sin(timer*0.4+i)*12,size.x)
		var py = size.y - fposmod(timer*12 + i*23,size.y)
		draw_rect(Rect2(px,py,2,2),Color(0.96,0.57,0.25,0.2+0.35*abs(sin(timer+i))))
	if phase == "combat":
		var battle = visual_battle if not visual_battle.is_empty() else run.combat
		actor(0,3 if battle.hero.hp <= 0 else pose_for(-1),Vector2(size.x*0.2,size.y-12),1.5,-1)
		for i in range(battle.enemies.size()):
			var enemy = battle.enemies[i]
			var pose = 3 if enemy.hp <= 0 else pose_for(enemy.uid)
			var x = size.x * enemy_x(i,battle.enemies.size())
			if enemy.uid == target and enemy.hp > 0:
				draw_line(Vector2(x-45,size.y-8),Vector2(x+45,size.y-8),Color("edb666"),3)
			actor(enemy.sprite,pose,Vector2(x,size.y-12),1.6 if enemy.get("boss",false) or enemy.get("elite",false) else 1.4,enemy.uid)
	elif phase in ["map", "event", "rest", "reward", "shop"]:
		actor(0,0,Vector2(size.x*0.2,size.y-6),1.1)
	elif phase == "result":
		actor(0,3 if run.result.outcome == "death" else 0,Vector2(size.x*0.2,size.y-6),1.2)

func pose_for(uid: int) -> int:
	return cues[uid].pose if cues.has(uid) and timer-cues[uid].at < 0.23 else 0

func actor_scale(column: int, desired: float) -> float:
	var tallest = 1.0
	for pose in range(4): tallest = maxf(tallest,float(frames[pose*8+column].bounds[3]))
	return minf(desired,maxf(1.0,size.y-20)/tallest)

func actor(column: int, row: int, foot: Vector2, magnification: float, uid: int = -99):
	# Read-only alpha measurements supply per-pose regions and a shared foot anchor.
	var frame = frames[row*8+column].bounds
	magnification = actor_scale(column,magnification)
	var extent = Vector2(frame[2],frame[3])*magnification
	var bob = sin(timer*2.5+column)*2 if row == 0 and not reduced_motion else 0.0
	var tint = Color.WHITE
	if cues.has(uid) and timer-cues[uid].at < 0.23:
		var age = (timer-cues[uid].at)/0.23
		if row == 1 and not reduced_motion: foot.x += sin(age*PI)*(10 if uid == -1 else -10)
		if row == 2 and not reduced_motion:
			foot.x += sin(age*TAU*3)*3*(1-age)
			tint = Color(1.4,0.7,0.65)
	var destination = Rect2(foot-Vector2(extent.x/2,extent.y-bob),extent)
	draw_texture_rect_region(sprites,destination,Rect2(frame[0],frame[1],frame[2],frame[3]),tint)
