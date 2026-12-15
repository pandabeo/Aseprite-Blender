Aseprite Model Maker 3D - Blender-style modeling controls (1.4.5)

Shortcuts (modeling view, Edit Mode):
  Ctrl+B         Bevel selected manifold edges or selected face boundaries.
  Ctrl+Shift+B   Bevel the corners of the selected vertices, edges, or faces.
  I              Inset selected face regions (extension command binding).

Bevel and inset preview while the pointer moves. Bevel uses horizontal
movement, while inset starts with movement in any direction. Hold Shift for
finer control. Confirm with left click or Enter, and cancel with right click
or Esc. For edge bevel, the wheel sets 1–8 segments. While insetting, hold Ctrl
and move vertically to set depth. Press I again to toggle Individual. For a
fully selected closed mesh, use Individual or select a region with a boundary.

The mesh bevel supports edges shared by exactly two faces. It joins the face
cuts at shared vertices and closes junctions along the bevel profile.
Vertex bevel follows connected face corners, preserves their UVs on existing
faces, and inherits object ownership for the new faces. Move in any direction
to adjust the vertex bevel. It limits the cut near narrow faces and keeps the
original mesh when it cannot construct a valid cut.
This remains a low-poly implementation: it does not include Blender's numeric
typing, bevel profile, overlap clamp, or all boundary/edge-rail options.

3D Cursor and pivot (1.4.0)
  Shift+RMB      Place the cursor on the surface under the pointer.
                 Over empty space, placement keeps the current view depth.
  Shift+S        Snap pie. Hold the shortcut, move toward an item and release.
                 A tap keeps the pie open for clicking. Esc or RMB cancels.
  Ctrl+S         Save the sprite and its 3D model.
  Period         Pivot pie. Select 3D Cursor in either mode, or Median Point,
                 Bounding Box Center or Active Element in Edit Mode.
  Shift+C        Move the cursor to the world origin and frame the model.
  Home           Frame All.
  Numpad Period  Frame Selected.
  Ctrl+T         Triangulate selected faces in Edit Mode with a modeling tool.

The Snap pie follows Blender's directions. Snap to Active in Edit Mode uses
the last clicked, still selected vertex, edge, or face. Object Mode uses the
selected objects' origins.

Merge by Distance is under Sprite > 3D Model. It merges selected vertices
within the given distance in each object. Triangulate Faces preserves the
face winding, object, and UV coordinates.

Sprite > 3D Model has a numeric 3D Cursor dialog and Center View to Cursor.
Add Shape places the primitive at the cursor. The cursor position is saved with
the sprite. Cursor rotation and Transform Orientation are not implemented.

Right-click without dragging in the viewport to open the Object menu for a
selected object or the Face menu for a face selection. Right-drag or middle
drag orbits the view. The Object menu includes Set Origin, copy/paste mesh
and UVs, duplicate, rename, mirror, snap, and delete. It dims unavailable
commands such as linked duplication, parenting, and keyframing.

The upper left shows World Origin, Object Origin, Bounds Center, Dimensions,
and 3D Cursor. Existing objects without stored origins use their bounds center
until an origin is assigned or an Object Mode transform preserves it.
Set Origin includes Geometry to Origin, Origin to Geometry (median), and
Origin to 3D Cursor. Origins are saved with the mesh and travel with ordinary
Object Mode transforms. Affect Only Origins is not exposed.

In Object Mode, Ctrl+A opens Apply for the selected objects. Location,
Rotation, Scale, All Transforms, and Rotation & Scale reset the matching
values while leaving the displayed mesh and UVs in place. Apply Location
moves the origin to the world origin. The upper-left panel displays Rotation
and Scale. Saved models from earlier versions start with zero rotation and
unit scale because their geometry was already stored in world coordinates.
A selects all in Object and Edit Mode. Ctrl+A also selects all in Edit Mode.

The 3D and UV windows stay inside the editor area, with an inward clearance
beside the native toolbar for its tool groups. Fit 3D Window to Editor
uses these same limits.

Version 1.4.4 resets the saved 3D window size once and opens a compact viewport.
Tools in the upper left picks the actual Aseprite Pencil, Eraser, Eyedropper,
Paint Bucket, Shape Tools, and other tools supported by the 3D view.
Tools > Native toolbar / 2D Texture closes the floating 3D and UV windows
temporarily so the native editor can receive input. Click Back to 3D view
to resume modeling in the same sprite.

Blender Manual:
https://docs.blender.org/manual/en/5.1/editors/3dview/3d_cursor.html
https://docs.blender.org/manual/en/latest/scene_layout/object/editing/snap.html
https://docs.blender.org/manual/en/4.0/editors/3dview/controls/pivot_point/index.html
https://docs.blender.org/manual/en/5.0/editors/3dview/navigate/align.html
https://docs.blender.org/manual/en/5.1/scene_layout/object/origin.html
https://docs.blender.org/manual/en/latest/scene_layout/object/editing/apply.html
