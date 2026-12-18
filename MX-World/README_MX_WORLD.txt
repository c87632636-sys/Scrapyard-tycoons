MX WORLD  (your Project Stampede 0.1.5b, renamed, dirt bikes only)
=================================================================
Open with Godot 4.4.x (4.4.1 matches the original build) on Windows -> Import -> project.godot -> F5.
(Tested on Godot 4.7.2 / Linux with Terrain3D 1.0.0 + GodotIK 1.3.1 rebuilt from source: title screen,
main menu, zone explorer, machine select, loading screen, a gate chaser event with the original HUD,
all ran. Your Windows DLLs are in addons/ for your machine.)

- Starts in your ORIGINAL main menu (GarageScene_BACKUP): every original screen, map, event,
  game mode, progression and customisation screen is reachable the way you built it.
- Name: all on-screen TEXT "Project Stampede"/"Stampede" shows as "MX World" (autoload
  MX_WORLD/mx_branding.gd). The big logo / banners are IMAGES and still say Stampede
  (replace the logo textures to change those). Credits still say Directrix Games.
- Vehicles: only the dirt bike (KMX500) is selectable and spawns, player and AI.
- F9 anywhere: jump into MX WORLD, a free-roam open world (MX_WORLD/mx_world.tscn): generated
  desert/mesa/mountain terrain, ramps, rocks, the original KMX500 + rider, R respawns. Tested: rides at 220+ km/h.
- MX_WORLD/mx_world_origmap.tscn: experiment that loads the original Mesa Circuit 3 map directly.
  It does NOT work standalone (the map needs event data from the menu); use the menu's Zone Explorer
  to play the original maps.
- Scripts were recovered by decompiling the shipped bytecode (comments lost); a lambda bug and a few
  RID/return type slips found while testing were fixed. Source png/glb/wav files were not in the build;
  assets exist as imported data.
- IMPORTANT: no project.binary in this folder (an earlier zip had one and it overrides project.godot).
