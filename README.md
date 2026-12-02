# Scrapyard Tycoons

A post-apocalyptic junkyard sandbox, made in Godot 4.7 (Compatibility renderer, runs on modest PCs).
Scavenge car parts, build up armoured vehicles, raid the rival gangs' garages and fight over the weekly supply train. There is no ending: the days keep turning, the gangs come back and the train returns every week.

## Run it
1. Install Godot 4.7 (standard build) from godotengine.org.
2. Unzip every part into the SAME folder (the parts merge).
3. Open Godot, Import, pick `project.godot`, press Play. The first open takes a minute while Godot imports the models.

## How to play
Main menu: New game makes your character first (face, build, outfit, colours, gear). Saves are automatic (3 slots).

| Key | Does |
|---|---|
| W A S D / arrows / left stick | Walk and drive |
| Mouse / right stick | Look and aim |
| Shift | Run |
| F | Get in / out of a vehicle |
| E | Talk. At Sparks' bench: the workshop. In the wasteland, HOLD E: strip a scrap heap, empty a storeroom, head home |
| Left mouse / Ctrl / right trigger | Fire the guns |
| Space | Handbrake |
| Esc | Pause menu |

The loop:
1. In the yard, get in a vehicle you own and drive out of the south gate (the WASTELAND sign).
2. Strip scrap heaps (hold E) and wrecks' crates. Cargo space is limited; drive home (hold E at the gate) to bank it.
3. Spend scrap and parts with Sparks: engine, armour, gun, tyres and cargo upgrades (level 10), and buy the Iron Hauler and the War Rig.
4. Rust Vipers (red), Dust Kings (yellow) and Chrome Jackals (purple) patrol and fight back; the stronger you get, the tougher they get.
5. Raid a garage: knock out its gun towers, then hold E at the storeroom. The garage is yours for days and sends scrap, until the gang takes it back.
6. The supply train arrives every 7 days (60 s per day) and stops at the water tower. Shoot open the wagons before the gangs do.
If you are wrecked you wake up at home with half of what you carried.

## Changing the menu picture
Replace `assets/menu/background.png` (and `assets/menu/title.png` for the title lettering).

## Checks
`godot --headless --path . -s res://tests/sim.gd` (rules) and `-s res://tests/flow2.gd` (menu to wasteland to home and save/load).
Licences and sources: see ASSETS.md.
