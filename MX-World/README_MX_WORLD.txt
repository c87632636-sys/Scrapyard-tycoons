MX WORLD  (your Project Stampede 0.1.5b, renamed, dirt bikes only)
=================================================================
Open with Godot 4.4.x (4.4.1 matches the original build) on Windows -> Import -> project.godot -> F5.

- Starts in your ORIGINAL main menu/garage (GarageScene_BACKUP), so every original screen, map,
  game mode, progression and customisation screen is still reachable the way you built it.
- Name: all on-screen text "Project Stampede"/"Stampede" shows as "MX World" (autoload
  MX_WORLD/mx_branding.gd renames text at runtime). Image logos/banners baked into textures are unchanged.
  Credits still say Melvin James / Directrix Games.
- Vehicles: only the dirt bike (KMX500) can be picked or spawned, player and AI
  (VehicleClassLibrary.gd, vehicle_element.gd, RacerGridSpawnpoint.gd, vehicleRegistry.gd).
- F9 anywhere: jump into MX World = original Mesa Circuit 3 map + original HUD + race manager,
  dirt bike forced, original festival props scattered (MX_WORLD/mx_world.tscn).
- MX_WORLD/mx_world_fallback.tscn = a generated desert, only if the original map misbehaves.
- Scripts were recovered by decompiling the shipped bytecode (comments lost). Add-on DLLs from
  your build are in addons/. Source png/glb files were not in the build; assets exist as imported data.

NOT tested (can't run Windows DLLs here): everything at runtime.
