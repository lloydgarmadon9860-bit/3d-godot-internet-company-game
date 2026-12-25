# Packetline

A first-person 3D game about running an internet company. Made with Godot 4.5.

## Open it
1. Install Godot 4.5 or newer (the standard version) from godotengine.org.
2. In the Project Manager choose Import and pick `project.godot`.
3. Press F5.

## Controls
| Key | Action |
|---|---|
| WASD, Shift, Space | walk, run, jump |
| Mouse or arrow keys | look around |
| E or left click | use, pick up, plug in, clip a cable |
| Q or right click | undo the last clip, put a box back |
| X | unplug a cable, remove a device from the rack |
| Tab | laptop |
| G | help and tutorial page |
| C / T / F | cable colour / show traffic / torch |

Phones get on-screen controls: walk with the left thumb, look and press buttons with the right.

## How the network works
- **Router**: joins you to the carrier and gives out IP addresses. No router, no IP.
- **Switch**: fans one network out to many ports.
- **Copper (Cat6)**: cheap, 1 Gbps, 100 m limit. **Fibre**: 10 Gbps, any distance.
- **DNS**: must run on a server or names do not resolve.
- **Websites** need a web server; apps also need a database. Several web servers share the load.
- Every flow takes a real path. Each link, router and CPU on it can become the bottleneck.
- Two cables between the same devices add up. A second route takes over when one fails.
- Street cabinets at both ends of the street are small powered racks for a local switch.

## Where to change things
- `scripts/catalog.gd`: prices, hardware, customers, websites
- `scripts/guide.gd`: the tutorial lessons, the marker and the "what is wrong" help
- `scripts/net.gd`: the network simulation
- `scripts/game.gd`: money, reputation, random events, saving
- `scripts/world.gd`: buildings and the server room
- `scripts/player.gd`, `hud.gd`, `noc.gd`: controls, screen, laptop

The world is built by code when the game starts, so the scene looks empty in the editor.

## Test
`godot --headless res://tests/smoke.tscn` plays the first tasks and checks the simulation. It overwrites your save.
`godot --headless --fixed-fps 60 res://tests/walk.tscn` walks over every kind of ground and to every customer.
`godot --headless --fixed-fps 60 res://tests/guide.tscn` is a robot that finishes the tutorial by following only its instructions.

## Export
Install the 4.5.1 export templates, then use Project > Export (Web and Windows are set up). Output goes to `build/`, which is not saved in git.
`web/index.html` is the loader page for hosts with a file size limit: it joins `game.wasm` from two parts.
