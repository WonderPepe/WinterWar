# How the SMK model was made (T7)
Python + Blender as a module (`pip install bpy numpy opencv-python shapely`). Not needed to play or change the game –
only to make the light model again from the original (`assets_source/tank_smk_ww2.zip`, 2.36 million triangles).

    export SMK_WORK=/tmp/smk GAME_DIR=<the game's folder>     # unzip the original into $SMK_WORK/raw
    python3 load.py        # reads the original
    python3 measure.py     # wheel places, the belt's path (belt.npy)
    python3 bake.py        # builds the light parts (lowpoly.py), unwraps them, copies rivets etc. into pictures (~10 min)
    python3 compose.py     # paint, shade, dirt, snow -> smk_albedo / smk_normal
    python3 track.py && python3 tracktex.py   # one track link as a picture
    python3 assemble.py    # wheels, belts, broken track; writes assets/models/vehicles/smk/ (keep the .import files!)
