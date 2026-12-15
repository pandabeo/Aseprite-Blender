-- Aseprite 3D Renderer (software, Lua)
-- Imports triangular Wavefront OBJ meshes and rasterizes them directly into
-- a new Aseprite sprite. No external renderer or executable is required.
-- OBJ subset: v, vn, f; faces may use v, v/vt, v//vn, or v/vt/vn indices.

local function parse_obj(path)
  local vertices, faces = {}, {}
  local file, err = io.open(path, "r")
  if not file then error("Cannot open OBJ: " .. tostring(err)) end
  for line in file:lines() do
    local x, y, z = line:match("^%s*v%s+([%+%-%.%deE]+)%s+([%+%-%.%deE]+)%s+([%+%-%.%deE]+)")
    if x then
      vertices[#vertices + 1] = {tonumber(x), tonumber(y), tonumber(z)}
    elseif line:match("^%s*f%s") then
      local face = {}
      for token in line:gmatch("%S+", 2) do
        local idx = tonumber(token:match("^[^/]+"))
        if idx then
          if idx < 0 then idx = #vertices + idx + 1 end
          face[#face + 1] = idx
        end
      end
      -- Triangulate polygon fans so common quad-based OBJ exports work too.
      for i = 2, #face - 1 do faces[#faces + 1] = {face[1], face[i], face[i + 1]} end
    end
  end
  file:close()
  if #vertices < 3 or #faces == 0 then error("OBJ has no usable vertices/faces") end
  return vertices, faces
end

local function rotate(p, ax, ay, az)
  local x, y, z = p[1], p[2], p[3]
  local c, s = math.cos(ax), math.sin(ax); y, z = y*c-z*s, y*s+z*c
  c, s = math.cos(ay), math.sin(ay); x, z = x*c+z*s, -x*s+z*c
  c, s = math.cos(az), math.sin(az); x, y = x*c-y*s, x*s+y*c
  return x, y, z
end

local function edge(ax, ay, bx, by, px, py)
  return (px-ax)*(by-ay) - (py-ay)*(bx-ax)
end

local function render_obj(path, width, height, scale, ax, ay, az, perspective)
  local vertices, faces = parse_obj(path)
  local transformed, minx, maxx, miny, maxy = {}, math.huge, -math.huge, math.huge, -math.huge
  local cx, cy, cz = 0, 0, 0
  for _, v in ipairs(vertices) do cx, cy, cz = cx+v[1], cy+v[2], cz+v[3] end
  cx, cy, cz = cx/#vertices, cy/#vertices, cz/#vertices
  for i, v in ipairs(vertices) do
    local x, y, z = rotate({v[1]-cx, v[2]-cy, v[3]-cz}, ax, ay, az)
    transformed[i] = {x, y, z}
    minx, maxx, miny, maxy = math.min(minx,x), math.max(maxx,x), math.min(miny,y), math.max(maxy,y)
  end
  local span = math.max(maxx-minx, maxy-miny, 0.0001)
  local fit = math.min(width, height) * 0.78 / span * scale
  local screen, depth = {}, {}
  for i, p in ipairs(transformed) do
    local factor = perspective and (3.5 / math.max(0.25, 3.5 + p[3])) or 1
    screen[i] = {width/2 + p[1]*fit*factor, height/2 - p[2]*fit*factor, p[3]}
  end
  local zbuf, pixels = {}, {}
  for i = 1, width*height do zbuf[i] = -math.huge end
  -- A fixed 16-color ramp, from dark outline to warm highlight.
  local ramp = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15}
  for _, f in ipairs(faces) do
    local a, b, c = screen[f[1]], screen[f[2]], screen[f[3]]
    if a and b and c then
      local area = edge(a[1],a[2],b[1],b[2],c[1],c[2])
      if math.abs(area) > 0.00001 then
        local nx = (b[2]-a[2])*(c[3]-a[3]) - (b[3]-a[3])*(c[2]-a[2])
        local ny = (b[3]-a[3])*(c[1]-a[1]) - (b[1]-a[1])*(c[3]-a[3])
        local nz = (b[1]-a[1])*(c[2]-a[2]) - (b[2]-a[2])*(c[1]-a[1])
        local nl = math.sqrt(nx*nx+ny*ny+nz*nz)
        local light = nl > 0 and math.max(0, (nx*0.35 + ny*0.55 + nz*0.75)/nl) or 0
        local color = ramp[math.floor(light*11)+1] or 0
        local x0, x1 = math.max(0,math.floor(math.min(a[1],b[1],c[1]))), math.min(width-1,math.ceil(math.max(a[1],b[1],c[1])))
        local y0, y1 = math.max(0,math.floor(math.min(a[2],b[2],c[2]))), math.min(height-1,math.ceil(math.max(a[2],b[2],c[2])))
        for py = y0, y1 do for px = x0, x1 do
          local w0 = edge(b[1],b[2],c[1],c[2],px+0.5,py+0.5)/area
          local w1 = edge(c[1],c[2],a[1],a[2],px+0.5,py+0.5)/area
          local w2 = 1-w0-w1
          if w0 >= 0 and w1 >= 0 and w2 >= 0 then
            local z = w0*a[3]+w1*b[3]+w2*c[3]
            local k = py*width+px+1
            if z > zbuf[k] then zbuf[k], pixels[k] = z, color end
          end
        end end
      end
    end
  end
  return pixels
end

local dlg = Dialog("Aseprite 3D Renderer")
dlg:file{ id="obj", label="OBJ mesh", title="Choose Wavefront OBJ", open=true, filetypes={"obj"} }
dlg:number{ id="width", label="Sprite width", text="128", decimals=0 }
dlg:number{ id="height", label="Sprite height", text="128", decimals=0 }
dlg:number{ id="scale", label="Scale", text="1.0", decimals=2 }
dlg:number{ id="rx", label="Rotate X (deg)", text="25", decimals=0 }
dlg:number{ id="ry", label="Rotate Y (deg)", text="-35", decimals=0 }
dlg:number{ id="rz", label="Rotate Z (deg)", text="0", decimals=0 }
dlg:check{ id="perspective", label="Perspective projection", selected=false }
dlg:button{ id="render", text="Render 3D" }
dlg:button{ id="cancel", text="Cancel" }
dlg:show()
local data = dlg.data
if not data.render then return end

local ok, pixels = pcall(render_obj, data.obj, math.max(8, math.floor(data.width)), math.max(8, math.floor(data.height)),
  data.scale, math.rad(data.rx), math.rad(data.ry), math.rad(data.rz), data.perspective)
if not ok then app.alert("Render failed: " .. tostring(pixels)); return end

local w, h = math.max(8,math.floor(data.width)), math.max(8,math.floor(data.height))
local sprite = Sprite(w, h, ColorMode.INDEXED)
local pal = sprite.palettes[1]
local colors = {
  {0,0,0,0}, {24,20,37,255}, {45,35,58,255}, {67,48,75,255},
  {90,59,83,255}, {113,70,87,255}, {137,84,90,255}, {160,99,94,255},
  {181,117,100,255}, {199,137,108,255}, {214,158,119,255}, {226,180,132,255},
  {235,199,149,255}, {242,216,170,255}, {248,232,194,255}, {255,248,226,255}
}
for i, rgba in ipairs(colors) do pal:setColor(i-1, Color{r=rgba[1],g=rgba[2],b=rgba[3],a=rgba[4]}) end
local image = Image(w, h, ColorMode.INDEXED)
for y = 0, h-1 do for x = 0, w-1 do
  local index = pixels[y*w+x+1]
  if index ~= nil then image:drawPixel(x, y, index) end
end end
sprite.cels[1].image = image
sprite.filename = "Aseprite3D_Render.aseprite"
app.activeSprite = sprite
app.refresh()

