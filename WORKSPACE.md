# Blender → Aseprite workspace

Blender is the source of truth for 3D assets. Import FBX and make scene, material,
camera, and animation changes in Blender. Aseprite is used after rendering for
pixel cleanup, palette edits, and sprite animation assembly.

## Render an FBX to a sprite

1. In Blender, import the model with **File → Import → FBX**.
2. Select the mesh object(s) to render.
3. Install and enable `blender_to_aseprite.py` in **Edit → Preferences → Add-ons → Install from Disk**.
4. In the 3D View press **N**, open the **Aseprite** tab, then click **Render Selected Sprite**.
5. Set the output path in **Output Properties → Output** before rendering. The add-on saves a square PNG there; if no `.png` suffix is present it adds `_aseprite_sprite.png`.
6. Open the PNG in Aseprite and continue pixel editing.

The add-on renders the selected mesh bounds using an orthographic camera and temporary area light. It restores the scene's render settings after rendering. It does not replace the selected model or save changes to the `.blend` file.

For animation, render each Blender frame to PNGs and import the image sequence into Aseprite. The add-on currently renders one still per click.

