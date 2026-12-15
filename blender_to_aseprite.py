"""Blender-to-Aseprite sprite renderer.

Install as a Blender add-on, import an FBX with Blender, select its mesh object(s),
then use View3D > Sidebar > Aseprite > Render Selected Sprite.
"""

bl_info = {
    "name": "Blender to Aseprite Sprite Renderer",
    "author": "OpenAI",
    "version": (1, 0, 0),
    "blender": (3, 6, 0),
    "location": "View3D > Sidebar > Aseprite",
    "description": "Render selected 3D mesh to a transparent pixel-art-ready PNG",
    "category": "Render",
}

import bpy
from mathutils import Vector
from bpy.props import IntProperty, BoolProperty


def render_selected(context, size, transparent):
    scene = context.scene
    objects = [o for o in context.selected_objects if o.type == 'MESH']
    if not objects:
        raise RuntimeError("Select at least one mesh object (you can import FBX first).")

    points = [o.matrix_world @ Vector(corner) for o in objects for corner in o.bound_box]
    lo = Vector((min(p[i] for p in points) for i in range(3)))
    hi = Vector((max(p[i] for p in points) for i in range(3)))
    center = (lo + hi) * 0.5
    dimensions = hi - lo
    span = max(dimensions.x, dimensions.y, dimensions.z, 0.001)

    old_camera = scene.camera
    old_engine = scene.render.engine
    old_res = (scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage)
    old_film = scene.render.film_transparent
    old_filepath = scene.render.filepath
    old_format = scene.render.image_settings.file_format
    old_color_mode = scene.render.image_settings.color_mode
    temp = bpy.data.collections.new("_AsepriteRender_Temporary")
    scene.collection.children.link(temp)
    camera_data = bpy.data.cameras.new("_AsepriteRender_Camera")
    camera = bpy.data.objects.new("_AsepriteRender_Camera", camera_data)
    temp.objects.link(camera)
    camera.location = center + Vector((span * 2.1, -span * 2.1, span * 1.7))
    camera.rotation_euler = (center - camera.location).to_track_quat('-Z', 'Y').to_euler()
    camera.data.type = 'ORTHO'
    camera.data.ortho_scale = span * 1.45
    scene.camera = camera

    light_data = bpy.data.lights.new("_AsepriteRender_Key", type='AREA')
    light = bpy.data.objects.new("_AsepriteRender_Key", light_data)
    temp.objects.link(light)
    light.location = center + Vector((span * 1.5, -span * 2.0, span * 3.0))
    light.rotation_euler = (center - light.location).to_track_quat('-Z', 'Y').to_euler()
    light.data.energy = 900
    light.data.shape = 'DISK'
    light.data.size = span * 2

    output = bpy.path.abspath(scene.render.filepath)
    if not output or output.endswith("/") or output.endswith("\\"):
        base = bpy.path.abspath("//") if bpy.data.filepath else bpy.path.abspath("//")
        output = base + "aseprite_sprite.png"
    elif not output.lower().endswith(".png"):
        output += "_aseprite_sprite.png"

    try:
        # Keep the scene's current renderer; configure only the output for this render.
        scene.render.resolution_x = size
        scene.render.resolution_y = size
        scene.render.resolution_percentage = 100
        scene.render.film_transparent = transparent
        scene.render.image_settings.file_format = 'PNG'
        scene.render.image_settings.color_mode = 'RGBA' if transparent else 'RGB'
        scene.render.filepath = output
        bpy.ops.render.render(write_still=True)
    finally:
        scene.camera = old_camera
        scene.render.engine = old_engine
        scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage = old_res
        scene.render.film_transparent = old_film
        scene.render.filepath = old_filepath
        scene.render.image_settings.file_format = old_format
        scene.render.image_settings.color_mode = old_color_mode
        bpy.data.objects.remove(camera, do_unlink=True)
        bpy.data.objects.remove(light, do_unlink=True)
        bpy.data.cameras.remove(camera_data)
        bpy.data.lights.remove(light_data)
        bpy.data.collections.remove(temp)
    return output


class ASEPRITE_OT_render_selected(bpy.types.Operator):
    bl_idname = "aseprite.render_selected_sprite"
    bl_label = "Render Selected Sprite"
    bl_options = {'REGISTER'}
    size: IntProperty(name="Sprite Size", default=128, min=16, max=2048)
    transparent: BoolProperty(name="Transparent Background", default=True)

    def execute(self, context):
        try:
            path = render_selected(context, self.size, self.transparent)
        except Exception as exc:
            self.report({'ERROR'}, str(exc))
            return {'CANCELLED'}
        self.report({'INFO'}, "Rendered sprite: " + path)
        return {'FINISHED'}


class VIEW3D_PT_aseprite_renderer(bpy.types.Panel):
    bl_label = "Aseprite Sprite"
    bl_idname = "VIEW3D_PT_aseprite_renderer"
    bl_space_type = 'VIEW_3D'
    bl_region_type = 'UI'
    bl_category = "Aseprite"

    def draw(self, context):
        col = self.layout.column(align=True)
        col.label(text="Blender is the 3D source")
        col.label(text="Import FBX, select mesh, render PNG")
        col.operator(ASEPRITE_OT_render_selected.bl_idname, icon='RENDER_STILL')


classes = (ASEPRITE_OT_render_selected, VIEW3D_PT_aseprite_renderer)


def register():
    for cls in classes:
        bpy.utils.register_class(cls)


def unregister():
    for cls in reversed(classes):
        bpy.utils.unregister_class(cls)


if __name__ == "__main__":
    register()

