# How the log bunker was made (L4)
Only needed to change the bunker's shape, light or wood – not to play or change the game.

    pip install numpy opencv-python embreex
    python3 tools/bunker/make_textures.py        # reads assets_source/SA_Kuva_65411.jpg -> assets/textures/bunker_wood*.png
    godot --headless --import
    python3 tools/bunker/make_mesh.py            # shapes + light -> raw numbers in /tmp/bunker (about 5 seconds)
    godot --headless --path . --script tools/run.gd -- tools/build_bunker.gd    # -> assets/models/bunker/*.res
    godot --headless --path . --script tools/run.gd -- tools/test_l4.gd

The shapes of logs, planks and boxes are in `woodlib.py`, which the trench (`tools/trench/`) uses too.

Details: `notes/graphics-and-web.md` "The log bunker (L4)".
