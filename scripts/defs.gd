extends RefCounted
## Static game data: map size, buildings, names, events, goals.

const T := 32          # tile size in world pixels
const W := 56          # map width in tiles
const H := 42          # map height in tiles
const DAY := 230.0     # seconds per in-game day at 1x
const REG1 := 55.0     # stump -> sapling
const REG2 := 65.0     # sapling -> grown tree
const SAVE_PATH := "user://thornholt_save.json"

# Tiles: 0 grass, 1 water, 2 sand, 3 rocky hills, 4 bridge
const B := {
	"hall": {"name": "Manor", "w": 3, "h": 3, "cost": {}, "time": 1.0, "store": true, "cap": 6,
		"desc": "Your lord's manor. Storage and shelter; gatherers bring goods here."},
	"house": {"name": "Cottage", "w": 2, "h": 2, "cost": {"wood": 8, "stone": 4}, "time": 10.0, "cap": 3,
		"desc": "A thatched cottage. Room for 3 more villagers."},
	"farm": {"name": "Wheat field", "w": 3, "h": 3, "cost": {"wood": 8}, "time": 6.0, "walk": true, "farm": true, "max": 2,
		"desc": "Sow and reap wheat. Grind it at a stone mill, then bake it into bread. 2 farmers."},
	"store": {"name": "Storehouse", "w": 2, "h": 2, "cost": {"wood": 12}, "time": 8.0, "store": true,
		"desc": "A closer drop-off for gatherers working far afield."},
	"mill": {"name": "Sawmill", "w": 3, "h": 2, "cost": {"wood": 12, "stone": 6}, "time": 12.0,
		"craft": ["wood", "plank", 2, 1], "max": 2, "desc": "Saws 2 wood into 1 plank. 2 workers."},
	"mason": {"name": "Mason's yard", "w": 3, "h": 2, "cost": {"wood": 10, "stone": 12}, "time": 12.0,
		"craft": ["stone", "brick", 2, 1], "max": 2, "desc": "Dresses 2 stone into 1 cut block. 2 workers."},
	"gristmill": {"name": "Stone mill", "w": 2, "h": 2, "cost": {"wood": 8, "stone": 16}, "time": 12.0,
		"craft": ["wheat", "flour", 2, 2], "max": 1, "desc": "Millstones grind 2 wheat into 2 flour. 1 miller."},
	"bakery": {"name": "Bakery", "w": 2, "h": 2, "cost": {"wood": 10, "stone": 10}, "time": 12.0,
		"craft": ["flour", "food", 1, 2], "max": 2, "desc": "Bakes 1 flour into 2 loaves of bread. 2 bakers."},
	"smokehouse": {"name": "Smokehouse", "w": 2, "h": 2, "cost": {"wood": 10, "stone": 6}, "time": 10.0,
		"craft": ["meat", "food", 1, 2], "max": 1, "desc": "Smokes 1 venison into 2 jerky. Drag a villager onto a deer to hunt. 1 worker."},
	"well": {"name": "Well", "w": 1, "h": 1, "cost": {"stone": 10, "wood": 2}, "time": 6.0,
		"desc": "Fresh water lifts spirits a little every day."},
	"tower": {"name": "Watchtower", "w": 2, "h": 2, "cost": {"wood": 14, "stone": 10}, "time": 14.0, "max": 2, "guard": true,
		"desc": "Post up to 2 knights. They fend off wolves, bandits and raiders."},
	"graveyard": {"name": "Graveyard", "w": 2, "h": 2, "cost": {"wood": 6, "stone": 4}, "time": 6.0,
		"desc": "Consecrated ground. The dead rest easier here, and so do the living."},
	"dock": {"name": "Dock", "w": 2, "h": 2, "cost": {"wood": 16}, "time": 10.0, "dock": true,
		"desc": "A jetty on the shore. Trader ships moor here to buy and sell goods for gold. Must touch water."},
	"castle": {"name": "Castle", "w": 4, "h": 4, "cost": {"wood": 10, "stone": 20, "plank": 25, "brick": 25, "gold": 20}, "time": 40.0,
		"cap": 4, "req": ["mill", "mason"], "desc": "Raise the keep to claim this land for the Crown."},
}
const BUILDABLE := ["house", "farm", "gristmill", "bakery", "smokehouse", "store", "dock", "mill", "mason", "well", "graveyard", "tower", "castle"]
const SEASON_DAYS := 3
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const RES := ["wood", "stone", "plank", "brick", "food", "wheat", "flour", "meat", "gold"]
const RESNAME := {"wood": "wood", "stone": "stone", "plank": "planks", "brick": "blocks", "gold": "gold", "food": "food", "wheat": "wheat", "flour": "flour", "meat": "venison"}
const RESCOL := {"wood": "9a6435", "stone": "9a9ea6", "plank": "d6a565", "brick": "c4573a", "food": "d94a3d", "gold": "d8b040", "wheat": "d9b85a", "flour": "e8e0cc", "meat": "a8483a"}

const NAMES := ["Pip", "Bram", "Tilly", "Moss", "Wren", "Fennel", "Juniper", "Rook", "Nettle", "Clover",
	"Bodkin", "Hazel", "Tansy", "Barley", "Quill", "Dobbin", "Sorrel", "Pim", "Marigold", "Oswin", "Briar",
	"Thimble", "Rowan", "Tuck", "Posy", "Alder", "Gilly", "Hob", "Lark", "Mabel", "Ned", "Odo", "Penny",
	"Rue", "Saffi", "Tam", "Ulla", "Vetch", "Willa", "Yarrow"]
const SKIN := ["f2c9a0", "e0ac7e", "c68a5c", "9c6a43", "f5d5b8", "7a4f32"]
const HAIR := ["3b2414", "6b3e1f", "c98a3a", "e8c56a", "2a2a2a", "a33b1f", "ddd5c8"]
const JOBCOL := {"none": "c9bca0", "wood": "4f6b35", "stone": "6f7178", "berry": "8a3b2e", "fish": "3c5a78",
	"farm": "b89a4a", "build": "7a5532", "craft": "a07a32", "guard": "8e2a1e", "bury": "3a3a3a", "child": "b9a98a", "hunt": "6a4a2a"}
const JOBNAME := {"none": "Resting", "wood": "Woodcutter", "stone": "Miner", "berry": "Berry picker",
	"fish": "Fisher", "farm": "Farmer", "build": "Builder", "craft": "Craftsman", "guard": "Knight", "bury": "Gravedigger", "child": "Child", "hunt": "Hunter"}

# Lands of the campaign. Biome cycles: 0 meadow, 1 autumn, 2 moor, 3 winter.
const LANDS := ["Greenmere", "Ashford Vale", "Highmoor", "Frostmarch", "Ravenholt", "Dunwick Fen", "Thornfield", "Eldermoor",
	"Coldharbour", "Wyrmsend"]
const BIOME_NAMES := ["meadow", "autumn vale", "highland moor", "winter march"]

# Choice events. Outcomes live in game.gd (event_outcome).
const EVENTS := [
	{"id": "merchant", "hue": "f3d9a6", "icon": "cart", "title": "A traveling merchant",
		"text": "A merchant with a creaky cart offers 12 food for 10 wood.",
		"ch": [{"t": "Trade", "s": "Give 10 wood"}, {"t": "Send him off", "s": "Keep your wood"}]},
	{"id": "family", "hue": "f6d2c5", "icon": "family", "title": "Travelers at the gate",
		"text": "A family of two asks to settle in your village.",
		"ch": [{"t": "Welcome them", "s": "+2 villagers, more mouths to feed"}, {"t": "Turn them away", "s": "Save your food"}]},
	{"id": "wolves", "hue": "d8dbe6", "icon": "paw", "title": "Wolves in the woods",
		"text": "Howling echoes from the forest edge at night.",
		"ch": [{"t": "Build a fence", "s": "Spend 8 wood"}, {"t": "Ignore it", "s": "Risky without knights"}]},
	{"id": "storm", "hue": "c9d6e8", "icon": "cloud", "title": "Storm clouds",
		"text": "Dark clouds roll over the hills. Thunder rumbles.",
		"ch": [{"t": "Take shelter", "s": "Everyone rests for a while"}, {"t": "Keep working", "s": "Could go either way"}]},
	{"id": "seeds", "hue": "d6ebc6", "icon": "seed", "title": "Strange seeds",
		"text": "A hooded stranger offers a pouch of glowing seeds.",
		"ch": [{"t": "Plant them", "s": "A gamble"}, {"t": "No thanks", "s": "Play it safe"}]},
	{"id": "festival", "hue": "f7dca0", "icon": "flag", "title": "Harvest festival?",
		"text": "The villagers beg for a feast day with music, ale and pies.",
		"ch": [{"t": "Throw a party", "s": "Spend 10 food"}, {"t": "Not now", "s": "Save the food"}]},
	{"id": "sick", "hue": "e3d6ef", "icon": "cup", "title": "Sniffles", "text": "",
		"ch": [{"t": "Brew berry tea", "s": "Spend 5 food"}, {"t": "Let them rest", "s": "They may not recover"}]},
	{"id": "bandits", "hue": "e6cfc6", "icon": "mask", "title": "Outlaws!",
		"text": "Outlaws from the forest demand 10 stone in tribute.",
		"ch": [{"t": "Pay the tribute", "s": "Lose up to 10 stone"}, {"t": "Stand firm", "s": "Knights help. Could turn bloody"}]},
	{"id": "shoal", "hue": "c8e2f2", "icon": "fish", "title": "Fish are jumping",
		"text": "A huge shoal of fish is splashing near the shore.",
		"ch": [{"t": "Rig a big net", "s": "Spend 6 wood"}, {"t": "Leave them be", "s": ""}]},
	{"id": "ruins", "hue": "e2dccd", "icon": "pillar", "title": "Old ruins",
		"text": "Diggers found the corner of an old buried wall.",
		"ch": [{"t": "Dig it up", "s": "Spend 6 food on hungry diggers"}, {"t": "Leave it buried", "s": ""}]},
	{"id": "carpenter", "hue": "efd8b4", "icon": "hammer", "title": "A journeyman carpenter",
		"text": "A carpenter offers 8 planks for 12 food.",
		"ch": [{"t": "Buy planks", "s": "Spend 12 food"}, {"t": "No deal", "s": ""}]},
	{"id": "raiders", "hue": "d9c2b8", "icon": "sword", "title": "Raiders on the road",
		"text": "Armed raiders have been seen on the road. They will reach the village by nightfall.",
		"ch": [{"t": "Man the defenses", "s": "Knights at watchtowers make this safer"}, {"t": "Pay them off", "s": "Lose a third of your food and wood"}]},
	{"id": "cold", "hue": "d7dde6", "icon": "cloud", "title": "A bitter frost",
		"text": "A killing frost settles over the land. The old and weak are in danger.",
		"ch": [{"t": "Burn wood for warmth", "s": "Spend 12 wood"}, {"t": "Endure it", "s": "Someone may not survive"}]},
	{"id": "fever", "hue": "dfd6c4", "icon": "cup", "title": "Fever in the village", "text": "",
		"ch": [{"t": "Send for an herbalist", "s": "Spend 8 food"}, {"t": "Pray it passes", "s": "It may be fatal"}]},
	{"id": "lostkid", "hue": "f2e0c2", "icon": "family", "title": "Lost in the woods",
		"text": "A child wandered into the forest and hasn't come back.",
		"ch": [{"t": "Search party", "s": "Everyone stops to search"}, {"t": "They'll find the way", "s": "Risky"}]},
]

# Goals. Progress and completion live in game.gd (quest_progress).
const QUESTS := [
	{"t": "Put a villager to work felling trees", "h": "Press and hold a villager, then drag them onto a tree.", "r": {}},
	{"t": "Gather 12 wood", "h": "Woodcutters haul logs back to the manor.", "r": {"food": 5}},
	{"t": "Get food coming in", "h": "Drag someone onto a berry bramble, or onto the water to fish.", "r": {"food": 5}},
	{"t": "Quarry 8 stone", "h": "Drag a villager onto the grey rocks.", "r": {"wood": 4}},
	{"t": "Build a cottage", "h": "Tap Build, place a cottage, then drag villagers onto the blueprint.", "r": {"food": 10}},
	{"t": "Welcome a newborn", "h": "Happy, well-fed couples with room in a cottage will start a family.", "r": {"gold": 10}},
	{"t": "Sow and reap a wheat field", "h": "Crops grow from spring to autumn. Nothing grows in winter.", "r": {"stone": 8}},
	{"t": "Bake 6 loaves of bread", "h": "Build a stone mill and a bakery. Farmers bring wheat, the miller grinds flour, the baker bakes.", "r": {"wood": 10}},
	{"t": "Hunt a deer", "h": "Deer graze in the woods. Drag a villager onto one to make them a hunter.", "r": {"food": 8}},
	{"t": "Saw 6 planks", "h": "Build a sawmill and drag a villager onto it.", "r": {"food": 10}},
	{"t": "Cut 6 stone blocks", "h": "Build a mason's yard and drag a villager onto it.", "r": {"wood": 10}},
	{"t": "Post a knight at a watchtower", "h": "Knights protect the village from wolves and raiders.", "r": {"food": 10}},
	{"t": "Trade with a merchant ship", "h": "Build a dock on the shore. When a ship arrives, tap the dock.", "r": {"gold": 10}},
	{"t": "Grow to 12 villagers", "h": "Families grow when there is room, food and good cheer.", "r": {"plank": 5, "brick": 5}},
	{"t": "Raise the castle", "h": "Finish the keep to claim this land for the Crown.", "r": {}},
	{"t": "This land is yours", "h": "Open the menu to sail for the next land.", "r": {}, "end": true},
]

# Villager requests (Keflings-style asks). Conditions/rewards live in game.gd.
const REQUESTS := {
	"well": "I wish we had a well for fresh water.",
	"house": "We're packed in like herring. Another cottage, please!",
	"graveyard": "The dead deserve consecrated ground. Build a graveyard.",
	"food": "Fill the larder so no one goes hungry this winter.",
	"wood": "Stack up firewood before the cold comes.",
	"planks": "The sawmill should be busier. Saw more planks!",
	"fish": "I'm hungry for fish. Catch some for the village!",
	"knight": "I hear wolves at night. Post a knight at the tower.",
	"bury": "Please, bury our dead.",
	"field": "Let's plant a wheat field.",
	"tower": "We need a watchtower to keep us safe.",
	"bread": "Nothing beats fresh bread. Bake us some loaves!",
	"hunt": "I'd love some venison. Send out a hunter!",
}
