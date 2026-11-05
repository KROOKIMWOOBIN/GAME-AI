extends Control
const Policy = preload("res://game/core/enemy_policy.gd")
var session
var target = -1
var timer = 0.0
var impact = false
var enemy_turn = false
var hit_targets: Array = []
var worlds = preload("res://game/assets/worlds.png")
var sprites = preload("res://game/assets/actors-v2.png")
var frames = JSON.parse_string(FileAccess.get_file_as_string("res://game/assets/actor-frames.json")).frames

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
	var phase = session.state.phase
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
	draw_rect(Rect2(0,0,size.x,55),Color(0.02,0.03,0.05,0.48))
	for i in range(18):
		var px = fposmod(i*71.3 + sin(timer*0.4+i)*12,size.x)
		var py = size.y - fposmod(timer*12 + i*23,size.y)
		draw_rect(Rect2(px,py,2,2),Color(0.96,0.57,0.25,0.2+0.35*abs(sin(timer+i))))
	if phase == "combat":
		var battle = run.combat
		var hero_pose = 0
		if impact and timer < 0.24: hero_pose = 2 if enemy_turn else 1
		actor(0,hero_pose,Vector2(size.x*0.2,size.y-12),1.5)
		for i in range(battle.enemies.size()):
			var enemy = battle.enemies[i]
			var pose = 3 if enemy.hp <= 0 else 0
			if enemy.hp > 0 and impact and timer < 0.28:
				pose = 1 if enemy_turn else (2 if enemy.uid in hit_targets else 0)
			var x = size.x * enemy_x(i,battle.enemies.size())
			if enemy.uid == target and enemy.hp > 0:
				draw_line(Vector2(x-45,size.y-8),Vector2(x+45,size.y-8),Color("edb666"),3)
			actor(enemy.sprite,pose,Vector2(x,size.y-12),1.6 if enemy.get("boss",false) or enemy.get("elite",false) else 1.4)
	elif phase in ["map", "event", "rest", "reward", "shop"]:
		actor(0,0,Vector2(size.x*0.2,size.y-6),1.1)
	elif phase == "result":
		actor(0,3 if run.result.outcome == "death" else 0,Vector2(size.x*0.2,size.y-6),1.2)

func actor(column: int, row: int, foot: Vector2, magnification: float):
	# Read-only alpha measurements supply per-pose regions and a shared foot anchor.
	var frame = frames[row*8+column].bounds
	var extent = Vector2(frame[2],frame[3])*magnification
	var bob = sin(timer*2.5+column)*2 if row == 0 else 0.0
	var destination = Rect2(foot-Vector2(extent.x/2,extent.y-bob),extent)
	draw_texture_rect_region(sprites,destination,Rect2(frame[0],frame[1],frame[2],frame[3]))
