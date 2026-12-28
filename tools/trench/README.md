# How the trench walls were made (L5)
Only needed to change how the trench looks – not to play or change the game.

    pip install numpy opencv-python embreex
    python3 tools/trench/make_earth.py           # the earth picture + relief -> assets/textures/trench_earth*.png
    godot --headless --import
    python3 tools/trench/make_mesh.py            # shapes + light -> raw numbers in /tmp/trench_l5 (about 15 seconds)
    godot --headless --path . --script tools/run.gd -- tools/build_trench.gd    # -> assets/models/trench/trench_01…12.res
    godot --headless --path . --script tools/run.gd -- tools/test_l5.gd

Where log walls, half finished walls and bare earth stand: `LOGS`, `HALF`, `REAR_HALF` in `make_mesh.py` AND in
`scripts/world/trench_walls.gd` (the test checks that they are the same). `wall_lines.json` = the walls seen from above.
Logs, posts and planks use the bunker's wood (`tools/bunker/woodlib.py`, `bunker_wood.png`).
Details: `notes/graphics-and-web.md` "The trench dug in a hurry (L5)".
