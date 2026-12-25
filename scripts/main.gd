extends Node3D
## Starts the game: builds the world, the player and the interface.

var world: World
var player: Player
var hud: Hud

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	build(G.company)
	hud = Hud.new()
	add_child(hud)
	hud.main_menu()
	# menu camera angle
	player.position = Vector3(-15, 1.2, 14.5)
	player.rotation.y = -2.32 + PI / 2
	player.cam.rotation.x = 0.09

func build(co: String) -> void:
	if world:
		remove_child(world)
		world.free()
	if player:
		remove_child(player)
		player.free()
	G.playing = false
	G.reset(co)
	world = World.new()
	add_child(world)
	player = Player.new()
	add_child(player)
	for n in [world, player]: n.process_mode = Node.PROCESS_MODE_PAUSABLE
	G.process_mode = Node.PROCESS_MODE_PAUSABLE

func start(load_it: bool, co: String) -> void:
	if load_it:
		var o = JSON.parse_string(FileAccess.get_file_as_string(G.SAVE))
		co = o.company if typeof(o) == TYPE_DICTIONARY else "Packetline"
	build(co)
	hud.guide.settle = 0.0
	hud.guide.old_save = false
	hud.guide.pin = ""
	hud.guide.now = {}
	hud.guide.fresh = true
	if load_it:
		G.load_game()
		hud.guide.settle = 5.0
		hud.guide.old_save = G.step_id == ""
		G.step = 0 if G.step_id == "" else hud.guide.lessons.size()
		for i in hud.guide.lessons.size(): if hud.guide.lessons[i].id == G.step_id: G.step = i
	player.position = Vector3(-1.5, 0.1, 1.2)
	player.rotation.y = 0.75
	G.playing = true
	hud.resume()
