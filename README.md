# Plunge Bros

A co-op plumbing game for up to 4 friends (Godot 4.7). Drive the van around town, answer calls from your phone, knock on doors,
find the fault (leaks, blocked drains, burst pipes, boilers), fix it with timing and puzzle mini-games, get paid, then spend
the money at the hardware store on better tools, van upgrades and bigger vans. Reputation unlocks harder, better-paid jobs.
The loop never ends: jobs, money, gear, harder jobs.

Controls: WASD move, Shift run, E use, H horn, Tab pick a job, Esc menu. Mouse looks.

## Multiplayer
Host from the menu (UDP port 24680, forward it on your router or use a VPN such as Tailscale/ZeroTier), friends type your address and Join.
The host owns the jobs and money; each player owns their own plumber; the van is driven by whoever sits in the driver seat.
**Not yet tested with real players over a network.**

## Steam
Not wired in. A Steam friends list/invite needs your own Steamworks app id and the GodotSteam plugin.

## Look
People are photo-textured Rocketbox characters (MIT). Town surfaces use generated textures (`tools/make_textures.py`).
Vans, props and room fixtures are still simple low-poly shapes.

## Tests
`godot --headless --path . -s res://tests/rules.gd` checks the job/pay/upgrade/save rules.

Credits: Rocketbox Avatar Library (Microsoft, MIT); fonts under the SIL OFL.

## Credits
- Characters: Microsoft Rocketbox avatars (MIT).
- Houses, trees, fences: Kenney City Kit (Suburban) - CC0.
- Buildings, cars, street furniture, furniture and kitchen props: KayKit City Builder Bits, Furniture Bits, Restaurant Bits - CC0.
- Fonts: SIL Open Font License.

- Robot character model: supplied by the project owner (licence not stated; confirm before releasing).

## Character model
`assets/wolf/wolf.fbx` is the playable character. It was supplied by the project owner (an AI-generated mesh, Tripo); its licence is unknown, so check it before any public release. `assets/robot/robot.fbx` is also user-supplied, licence unknown, and no longer used.

## Textures
`assets/tex/*.ktx2` are CC0 PBR scans from ambientCG (Asphalt009, Bricks012, Carpet012, Concrete012, Grass005, Marble001, PavingStones014, Plaster003, RoofingTiles011A, WoodFloor010), fetched from the Papyszoo/CC0-Public-Domain-Textures mirror on GitHub.
