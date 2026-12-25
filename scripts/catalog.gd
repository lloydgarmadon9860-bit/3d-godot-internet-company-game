class_name Catalog
## All game data. Change prices, add hardware or customers here.

## rj = copper RJ45 ports (1 Gbps, 100 m max). sfp = fibre SFP+ ports (10 Gbps).
## fwd = Mbps a router can forward. cores/ram = server resources.
const DEV := {
	"router": {"name": "Edge Router ER-4", "short": "ER-4", "prefix": "r", "u": 1, "price": 900, "watts": 60, "fwd": 2000, "sfp": 2, "rj": 4, "color": "2b4a5e", "desc": "Joins your network to the internet and gives out IP addresses. Routes 2 Gbps."},
	"router2": {"name": "Core Router CR-8", "short": "CR-8", "prefix": "r", "u": 2, "price": 5200, "watts": 250, "fwd": 40000, "sfp": 8, "rj": 2, "color": "1f5a57", "desc": "Carrier-grade routing. 40 Gbps, eight fibre ports."},
	"switch": {"name": "Access Switch SW-16", "short": "SW-16", "prefix": "sw", "u": 1, "price": 300, "watts": 40, "rj": 16, "sfp": 2, "color": "3a3f47", "desc": "16 copper ports, 2 fibre uplinks. Fan out to servers and homes."},
	"fswitch": {"name": "Fibre Switch FX-12", "short": "FX-12", "prefix": "sw", "u": 1, "price": 1800, "watts": 90, "rj": 0, "sfp": 12, "color": "584326", "desc": "12 fibre ports at 10 Gbps. For long runs and heavy traffic."},
	"server": {"name": "Server S1", "short": "S1", "prefix": "srv", "u": 1, "price": 1200, "watts": 250, "rj": 2, "sfp": 0, "cores": 4, "ram": 16, "color": "23262b", "desc": "4 cores, 16 GB RAM. Copper network only (1 Gbps per cable)."},
	"server2": {"name": "Server S2", "short": "S2", "prefix": "srv", "u": 2, "price": 4800, "watts": 600, "rj": 2, "sfp": 2, "cores": 32, "ram": 128, "color": "23262b", "desc": "32 cores, 128 GB RAM, 10 Gbps fibre. For apps and video."},
	"ups": {"name": "Battery Backup UPS", "short": "UPS", "prefix": "ups", "u": 3, "price": 1500, "watts": 20, "rj": 0, "sfp": 0, "color": "1b1c1f", "desc": "Keeps its whole rack running for 3 minutes in a power cut."},
}

const RAM_DNS := 1
const RAM_WEB := 4
const RAM_DB := 8
const WEB_RPS_PER_CORE := 40.0
const DB_RPS_PER_CORE := 80.0

const CAT6_MAX := 100.0
const CABLE := {
	"rj": {"name": "Cat6 copper", "cost": 1.0, "speed": 1000.0},
	"sfp": {"name": "Fibre", "cost": 3.0, "speed": 10000.0},
	"pwr": {"name": "Power cord", "cost": 1.0, "speed": 0.0},
}

const TRANSIT := [
	{"name": "500 Mbps", "mbps": 500.0, "day": 80},
	{"name": "1 Gbps", "mbps": 1000.0, "day": 150},
	{"name": "5 Gbps", "mbps": 5000.0, "day": 500},
	{"name": "10 Gbps", "mbps": 10000.0, "day": 850},
]

const RACK_PRICE := 600
const COOL_PRICE := 1500
const COOL_STEP := 3000.0

## Buildings on the street. side: 1 = across the road, -1 = same side as HQ.
## need = reputation required before they call you.
const SITES := [
	{"name": "Nguyen Home", "type": "home", "x": -6, "side": 1, "mbps": 60, "pay": 150, "bonus": 400, "need": 0},
	{"name": "Garcia Home", "type": "home", "x": 10, "side": 1, "mbps": 80, "pay": 160, "bonus": 350, "need": 2},
	{"name": "Bean There Cafe", "type": "shop", "x": 23, "side": -1, "mbps": 150, "pay": 320, "bonus": 600, "need": 4},
	{"name": "Okafor Home", "type": "home", "x": 27, "side": 1, "mbps": 90, "pay": 170, "bonus": 350, "need": 6},
	{"name": "Patel Home", "type": "home", "x": -23, "side": -1, "mbps": 70, "pay": 160, "bonus": 350, "need": 6},
	{"name": "Corner Dental", "type": "shop", "x": -23, "side": 1, "mbps": 200, "pay": 380, "bonus": 700, "need": 10},
	{"name": "Park Wi-Fi Mast", "type": "mast", "x": 43, "side": -1, "mbps": 350, "pay": 520, "bonus": 900, "need": 14},
	{"name": "Riverside School", "type": "office", "x": -42, "side": 1, "mbps": 700, "pay": 900, "bonus": 1400, "need": 20},
	{"name": "Kowalski Home", "type": "home", "x": 45, "side": 1, "mbps": 90, "pay": 180, "bonus": 400, "need": 22},
	{"name": "Silva Home", "type": "home", "x": -42, "side": -1, "mbps": 110, "pay": 190, "bonus": 400, "need": 26},
	{"name": "Brightside Offices", "type": "office", "x": 68, "side": 1, "mbps": 1600, "pay": 2000, "bonus": 2500, "need": 34},
	{"name": "Haddad Home", "type": "home", "x": -66, "side": 1, "mbps": 120, "pay": 200, "bonus": 450, "need": 38},
	{"name": "Grand Hotel", "type": "office", "x": -64, "side": -1, "mbps": 2400, "pay": 2800, "bonus": 3500, "need": 46},
	{"name": "Larsen Home", "type": "home", "x": 66, "side": -1, "mbps": 140, "pay": 210, "bonus": 450, "need": 46},
]

## Websites and apps you can host. rps = requests per second, kb = size of one reply.
## "{co}" is replaced with your company's own domain.
const HOSTING := [
	{"name": "Our company website", "domain": "{co}", "db": false, "rps": 12, "kb": 400, "pay": 60, "bonus": 300, "need": 0, "color": "ff9f43", "tag": "Fast, honest internet for this street.", "body": "Plans from $5 a day. Free install. Real people on the phone."},
	{"name": "Crumb & Co Bakery", "domain": "crumbandco.shop", "db": false, "rps": 20, "kb": 500, "pay": 220, "bonus": 400, "need": 5, "color": "c0704a", "tag": "Sourdough, every morning at six.", "body": "Order before 9 pm and we will have it warm for you."},
	{"name": "StreetNews", "domain": "streetnews.press", "db": true, "rps": 60, "kb": 350, "pay": 480, "bonus": 700, "need": 12, "color": "35506b", "tag": "What happened on your road today.", "body": "Local fibre crew spotted up a pole again. Residents pleased."},
	{"name": "Chirp chat app", "domain": "chirp.chat", "db": true, "rps": 160, "kb": 60, "pay": 950, "bonus": 1200, "need": 18, "color": "3d8bfd", "tag": "Say it short.", "body": "4,812 people online now. Your messages load from the database server."},
	{"name": "Cartful online store", "domain": "cartful.store", "db": true, "rps": 240, "kb": 250, "pay": 1500, "bonus": 1800, "need": 28, "color": "2a9d6f", "tag": "Everything, delivered tomorrow.", "body": "Baskets and payments are stored in the database server."},
	{"name": "Blockyard game server", "domain": "blockyard.gg", "db": true, "rps": 500, "kb": 40, "pay": 2200, "bonus": 2200, "need": 38, "color": "7a5cc4", "tag": "Build it. Break it. Again.", "body": "Players hate lag. Keep the CPU and the links below 80 percent."},
	{"name": "Reelbox video", "domain": "reelbox.tv", "db": true, "rps": 300, "kb": 1500, "pay": 4200, "bonus": 5000, "need": 50, "color": "d1344b", "tag": "Watch something good.", "body": "Video is heavy: over 3 Gbps at peak. Only fibre can carry this."},
]
