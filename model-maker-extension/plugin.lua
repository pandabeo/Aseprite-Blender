local core
local modelio
local PLUGIN
local EXT = "polyprite"

local floor, min, max, abs, sqrt, atan, pi = math.floor, math.min, math.max, math.abs, math.sqrt, math.atan, math.pi

local STATUS_H = 16

local docs = {}
local overlay = nil
local ALIVE, TIMER, LISTENERS = false, nil, {}
local ICONS = {}
local pill = nil
local textureMode = {}
local lastWin = nil
local objectClipboard

local function C(r, g, b, a) return Color { r = r, g = g, b = b, a = a or 255 } end

local COL = {
  win = C(0x62, 0x56, 0x60), check1 = C(0x80, 0x80, 0x80), check2 = C(0xc0, 0xc0, 0xc0), stageBorder = C(0, 0, 0),
  grid = C(0x81, 0x81, 0x80), gridMajor = C(0x81, 0x81, 0x80),
  ax = C(200, 40, 40), ay = C(30, 150, 40), az = C(40, 80, 210),
  edge = C(30, 30, 36, 150), edgeHidden = C(30, 30, 36, 60),
  looseEdge = C(40, 40, 46, 255),
  frameDark = C(0, 0, 0), frameLight = C(255, 255, 255), viewName = C(225, 222, 232), xrayEdge = C(12, 12, 18, 220),
  btnFace = C(0xc6, 0xc6, 0xc6), btnPushed = C(0x7c, 0x91, 0x9d), btnBorder = C(0, 0, 0),
  antsA = C(0, 0, 0), antsB = C(255, 255, 255), selShade = C(0, 0, 0, 70),
  handle = C(255, 255, 255), handleBorder = C(0, 0, 0),
  vert = C(20, 20, 26), border = C(0, 0, 0),
  panel = C(0x7d, 0x92, 0x9e), title = C(0x7c, 0x90, 0x9f), titleActive = C(0x5f, 0x75, 0x87),
  titleText = C(255, 255, 255),
  box = C(0, 0, 0, 200), status = C(0xd3, 0xcb, 0xbe), statusText = C(0, 0, 0), statusKey = C(0x2c, 0x4c, 0x91),
  uvEdge = C(30, 30, 40, 140), texBorder = C(0, 0, 0), pixGrid = C(0, 0, 0, 40),
  previewErase = C(255, 255, 255, 150),
  antsDimA = C(0, 0, 0, 90), antsDimB = C(255, 255, 255, 90),
  mirror = C(0, 0, 255),
}

local RA, RB = Rectangle(0, 0, 0, 0), Rectangle(0, 0, 0, 0)
local reuseRects = pcall(function() RA.x, RA.y, RA.width, RA.height = 1, 2, 3, 4 end)
  and RA.x == 1 and RA.y == 2 and RA.width == 3 and RA.height == 4
local function RX(x, y, w, h)
  if not reuseRects then return Rectangle(x, y, w, h) end
  RA.x, RA.y, RA.width, RA.height = x, y, w, h
  return RA
end
local function RY(x, y, w, h)
  if not reuseRects then return Rectangle(x, y, w, h) end
  RB.x, RB.y, RB.width, RB.height = x, y, w, h
  return RB
end

local COL_DEFAULT = {}
for k, c in pairs(COL) do COL_DEFAULT[k] = c end
COL_DEFAULT.btnText, COL_DEFAULT.btnTextOn = C(0, 0, 0), C(255, 255, 255)
local function themeColor(id)
  if POLYPRITE_TEST and POLYPRITE_TEST.theme then return POLYPRITE_TEST.theme[id] end
  local ok, c = pcall(function() return app.theme.color[id] end)
  if ok and c then return c end
end
local THEME_IDS = { "editor_face", "button_normal_text", "button_selected_text", "status_bar_face",
  "status_bar_text", "link_text", "face", "editor_view_face", "editor_sprite_border", "text", "workspace_text" }
local function themeSignature()
  local parts = {}
  for i, id in ipairs(THEME_IDS) do
    local c = themeColor(id)
    parts[i] = c and tostring(c.rgbaPixel) or "-"
  end
  return table.concat(parts, ",")
end
local function luminance(c) return (0.299 * c.red + 0.587 * c.green + 0.114 * c.blue) / 255 end

local function tintIcon(src, color)
  local pc = app.pixelColor
  local img = Image(src.width, src.height, ColorMode.RGB)
  for it in src:pixels() do
    local a = pc.rgbaA(it())
    if a > 0 then img:drawPixel(it.x, it.y, pc.rgba(color.red, color.green, color.blue, a * color.alpha // 255)) end
  end
  return img
end
local themeSig = nil
local function applyTheme()
  local function pick(id, key) COL[key] = themeColor(id) or COL_DEFAULT[key] end
  pick("editor_face", "win")
  pick("button_normal_text", "btnText")
  pick("button_selected_text", "btnTextOn")
  pick("status_bar_face", "status")
  pick("status_bar_text", "statusText")
  pick("link_text", "statusKey")
  pick("editor_view_face", "frameDark")
  pick("face", "frameLight")
  pick("editor_sprite_border", "stageBorder")

  local bg, best, bd = COL.win, COL_DEFAULT.viewName, -1
  for _, id in ipairs({ "workspace_text", "text", "window_titlebar_text", "button_selected_text" }) do
    local c = themeColor(id)
    if c then
      local d = math.abs(luminance(c) - luminance(bg))
      if d > bd then best, bd = c, d end
    end
  end
  COL.viewName = best
  for _, ic in pairs(ICONS) do
    if ic.white then
      ic.normal = tintIcon(ic.white, COL.btnText)
      ic.pushed = tintIcon(ic.white, COL.btnTextOn)
    end
  end
  themeSig = themeSignature()
end

local MODE_BTN_W, MODE_BTN_H = 13, 16

local function spriteAlive(spr)
  if not spr then return false end
  local ok, w = pcall(function() return spr.width end)
  return ok and w ~= nil
end

local function props(spr)
  local ok, p = pcall(function() return spr.properties(EXT) end)
  if ok then return p end
end

local MODEL_PIECE = 60000
local function readModel(p)
  if not p then return nil end
  local s = p.model
  local n = tonumber(p.modelParts)
  if not s or not n or n < 2 then return s end
  local parts = { s }
  for k = 2, n do parts[k] = p["model" .. k] or "" end
  return table.concat(parts)
end
local function writeModel(p, s)
  local parts, i = {}, 1
  while i <= #s do
    local j = i + MODEL_PIECE - 1
    if j < #s then
      local nl = s:sub(i, j):match(".*()\n")
      if nl then j = i + nl - 1 end
    end
    parts[#parts + 1] = s:sub(i, j)
    i = j + 1
  end
  if #parts == 0 then parts[1] = "" end
  local old = tonumber(p.modelParts) or 1
  p.model = parts[1]
  for k = 2, #parts do p["model" .. k] = parts[k] end
  for k = #parts + 1, old do p["model" .. k] = nil end
  p.modelParts = (#parts > 1) and #parts or nil
end

local function is3D(spr)
  if not spriteAlive(spr) then return false end
  local p = props(spr)
  return p ~= nil and p.is3d == true
end

local function axisColor(a)
  local x, y, z = abs(a[1]), abs(a[2]), abs(a[3])
  if x >= y and x >= z then return COL.ax elseif y >= z then return COL.ay end
  return COL.az
end

local function pointInPoly(x, y, pts)
  local inside, n = false, #pts
  local j = n
  for i = 1, n do
    local xi, yi, xj, yj = pts[i][1], pts[i][2], pts[j][1], pts[j][2]
    if ((yi > y) ~= (yj > y)) and (x < (xj - xi) * (y - yi) / (yj - yi) + xi) then inside = not inside end
    j = i
  end
  return inside
end

local function aseToolId()
  local ok, id = pcall(function() return app.tool.id end)
  return ok and id or ""
end

local PAINT_TOOLS = { pencil = true, spray = true, line = true, curve = true, contour = true, polygon = true,
  rectangle = true, filled_rectangle = true, ellipse = true, filled_ellipse = true, blur = true, jumble = true,
  gradient = true }
local function toolAction()
  local id = aseToolId()
  if PAINT_TOOLS[id] then return "paint" end
  if id == "eraser" then return "erase" end
  if id == "eyedropper" then return "pick" end
  if id == "paint_bucket" then return "fill" end
  if id == "hand" then return "pan" end
  if id == "zoom" then return "zoom" end
  return "model"
end

local function readFile(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local s = f:read("a"); f:close(); return s
end

local marginsCache = nil
local function guessMarginsUncached()
  local cfg = app.fs.userConfigPath
  local ini = readFile(app.fs.joinPath(cfg, "aseprite.ini")) or ""
  local layoutId = ini:match("workspace_layout%s*=%s*([^\r\n]+)") or "_default_"
  local okScale, uiScale = pcall(function() return app.preferences.general.ui_scale end)
  uiScale = max(1,tonumber(okScale and uiScale) or tonumber(ini:match("ui_scale%s*=%s*(%d+)")) or 1)
  local showMenu = ini:match("show_menu_bar%s*=%s*(%a+)") ~= "false"
  local showTimeline = ini:match("visible_timeline%s*=%s*(%a+)") ~= "false"
  local okT, vis = pcall(function() return app.preferences.general.visible_timeline end)
  if okT and vis ~= nil then showTimeline = vis end
  local xml = readFile(app.fs.joinPath(cfg, "user.aseprite-layouts")) or ""
  local block = xml:match('<layout id="' .. layoutId:gsub("%p", "%%%0") .. '".-</layout>') or ""
  local cbSide = block:match('<colorbar[^>]-side="(%a+)"') or "left"
  local cbW = tonumber(block:match('<colorbar[^>]-width="(%d+)"')) or 76
  local tbSide = block:match('<toolbar[^>]-side="(%a+)"') or "right"
  local tlSide = block:match('<timeline[^>]-side="(%a+)"') or "bottom"
  local tlH = tonumber(block:match('<timeline[^>]-height="(%d+)"')) or 112
  local tlW = tonumber(block:match('<timeline[^>]-width="(%d+)"')) or 75
  local m = { l = 0, t = 0, r = 0, b = 0 }
  local split = 3
  m.t = (showMenu and 12 or 0) + 18 + 17 + 2
  m.b = 15
  if cbSide == "left" then m.l = m.l + cbW + split else m.r = m.r + cbW + split end
  -- The native tool-group flyouts extend inward from the toolbar.
  local toolbarSide = tbSide == "left" and "l" or "r"
  local clearance = 72 * uiScale
  m[toolbarSide] = m[toolbarSide] + clearance
  m.toolbarSide, m.toolbarClearance = toolbarSide, clearance
  if showTimeline then
    if tlSide == "bottom" then m.b = m.b + tlH + split
    elseif tlSide == "left" then m.l = m.l + tlW + split
    elseif tlSide == "right" then m.r = m.r + tlW + split
    else m.t = m.t + tlH + split end
  end
  return m
end

local function marginAdj()
  local p = PLUGIN and PLUGIN.preferences
  local a = p and p.marginAdj
  if type(a) == "table" and a.l then return a end
  return { l = 0, t = 0, r = 0, b = 0 }
end

local function guessMargins()
  local okT, vis = pcall(function() return app.preferences.general.visible_timeline end)
  local key = tostring(okT and vis)
  local c = marginsCache
  if c and c.key == key and c.age < 10 then
    c.age = c.age + 1
    return c.value
  end
  local m = guessMarginsUncached()
  marginsCache = { key = key, value = m, age = 0 }
  return m
end

local function margins()
  local m, a = guessMargins(), marginAdj()
  local bounds={}
  for _,edge in ipairs({"l","t","r","b"}) do
    bounds[edge]=max(edge==m.toolbarSide and m.toolbarClearance or 0,m[edge]+(tonumber(a[edge]) or 0))
  end
  return bounds
end

local timelineHiddenByUs = false
local function timelineVisible()
  local ok, v = pcall(function() return app.preferences.general.visible_timeline end)
  return ok and v
end
local function hideTimeline()
  if timelineVisible() then
    pcall(function() app.command.Timeline { close = true } end)
    if not timelineVisible() then timelineHiddenByUs = true end
  end
end
local function restoreTimeline()
  if timelineHiddenByUs then
    timelineHiddenByUs = false
    if not timelineVisible() then pcall(function() app.command.Timeline { open = true } end) end
  end
end

local function editorRect()
  local ok, W, H = pcall(function() return app.window.width, app.window.height end)
  if not ok or not W or not H or W <= 0 or H <= 0 then
    local ini = readFile(app.fs.joinPath(app.fs.userConfigPath, "aseprite.ini")) or ""
    local w,h = ini:match("Frame%s*=%s*%-?%d+%s+%-?%d+%s+(%d+)%s+(%d+)")
    local scale = max(1, tonumber(ini:match("screen_scale%s*=%s*(%d+)")) or 1)
    W,H = floor((tonumber(w) or 800*scale)/scale),floor((tonumber(h) or 520*scale)/scale)
  end
  local m = margins()
  if m.l+m.r>=W then
    local scale=max(0,W-1)/(m.l+m.r)
    m.l,m.r=floor(m.l*scale),floor(m.r*scale)
  end
  if m.t+m.b>=H then
    local scale=max(0,H-1)/(m.t+m.b)
    m.t,m.b=floor(m.t*scale),floor(m.b*scale)
  end
  return Rectangle(m.l, m.t, W-m.l-m.r, H-m.t-m.b)
end

local function keepWithinEditor(b, editor)
  local w,h=min(b.width,editor.width),min(b.height,editor.height)
  return Rectangle(max(editor.x,min(b.x,editor.x+editor.width-w)),
                   max(editor.y,min(b.y,editor.y+editor.height-h)),w,h)
end

local VIEW_IDS = { "persp" }
local VIEW_TITLES = { persp = "3D Model", top = "Top", front = "Front", right = "Right", uv = "UV" }

local function viewPrefs()
  local p = PLUGIN.preferences
  if type(p.window3d) ~= "table" then p.window3d = { full = false } end
  return p.window3d
end
local function setViewPref(fields)
  local v = viewPrefs()
  for k, x in pairs(fields) do v[k] = x end
  PLUGIN.preferences.window3d = v
end
local function windowedBounds()
  local v = viewPrefs()
  local r = editorRect()
  local x,y,w,h=tonumber(v.x),tonumber(v.y),tonumber(v.w),tonumber(v.h)
  if x and y and w and h and w >= 80 and h >= 60 then
    return keepWithinEditor(Rectangle(x,y,w,h),r)
  end
  return Rectangle(r.x + floor(r.width * 0.15), r.y + floor(r.height * 0.1), max(1,floor(r.width * 0.7)), max(1,floor(r.height * 0.8)))
end
local function sameRect(a, b)
  return a and b and abs(a.x - b.x) <= 2 and abs(a.y - b.y) <= 2 and abs(a.width - b.width) <= 2 and abs(a.height - b.height) <= 2
end

local function newUid() return string.format("%x%06x", os.time(), math.random(0, 0xffffff)) end

local recoverTried = {}
local function recoverModel(spr)
  local fn = spr.filename
  if not fn or fn == "" or recoverTried[fn] or not fn:lower():match("%.ase[prite]*$") then return false end
  recoverTried[fn] = true
  local f = io.open(fn, "rb")
  if not f then return false end
  local head, fh = f:read(128), f:read(16)
  if not head or #head < 128 or not fh or #fh < 16 or string.unpack("<I2", head, 5) ~= 0xA5E0 then f:close(); return false end
  local fsize, fmagic, oldn = string.unpack("<I4I2I2", fh)
  local newn = string.unpack("<I4", fh, 13)
  if fmagic ~= 0xF1FA or fsize < 16 then f:close(); return false end
  local d = f:read(fsize - 16); f:close()
  if not d or not d:find("polyprite 1\n", 1, true) then return false end
  local FIX = { [1]=1, [2]=1, [3]=1, [4]=2, [5]=2, [6]=4, [7]=4, [8]=8, [9]=8, [10]=4, [11]=4, [12]=8, [14]=8, [15]=8, [16]=16, [19]=16 }
  local parse
  local function skip(p, t, e)
    if FIX[t] then return (p + FIX[t] <= e) and p + FIX[t] or nil end
    if t == 13 then
      if p + 2 > e then return nil end
      local q = p + 2 + string.unpack("<I2", d, p); return q <= e and q or nil
    end
    if t == 17 then
      if p + 6 > e then return nil end
      local n, et = string.unpack("<I4I2", d, p); p = p + 6
      for _ = 1, n do
        if et == 0 then
          if p + 2 > e then return nil end
          p = skip(p + 2, string.unpack("<I2", d, p), e)
        else p = skip(p, et, e) end
        if not p then return nil end
      end
      return p
    end
    if t == 18 then
      if p + 4 > e then return nil end
      return parse(p + 4, string.unpack("<I4", d, p), e, nil, nil)
    end
  end

  parse = function(p, n, e, out, stop)
    if n == 0 then return (stop == nil or p == stop) and p or nil end
    if p + 2 > e then return nil end
    local ln = string.unpack("<I2", d, p)
    local name = d:sub(p + 2, p + 1 + ln)
    if #name ~= ln or name:find("[^\32-\126]") then return nil end
    p = p + 2 + ln
    if p + 2 > e then return nil end
    local t = string.unpack("<I2", d, p); p = p + 2
    if t == 13 then
      if p + 2 > e then return nil end
      local L = string.unpack("<I2", d, p)
      while p + 2 + L <= e do
        if out then out[name] = d:sub(p + 2, p + 1 + L) end
        local q = parse(p + 2 + L, n - 1, e, out, stop)
        if q then return q end
        L = L + 0x10000
      end
      return nil
    end
    local q = skip(p, t, e)
    if not q then return nil end
    if out and t == 1 then out[name] = d:byte(p) ~= 0 end
    return parse(q, n - 1, e, out, stop)
  end
  local pos, found = 1, nil
  for _ = 1, (newn ~= 0 and newn or oldn) do
    if pos + 6 > #d + 1 then break end
    local cs, ct = string.unpack("<I4I2", d, pos)
    if cs < 6 then break end
    local e = pos + cs
    if ct == 0x2020 and e <= #d + 1 then
      local p = pos + 6
      local flags = string.unpack("<I4", d, p); p = p + 4
      if flags & 1 ~= 0 then p = p + 2 + string.unpack("<I2", d, p) end
      if flags & 2 ~= 0 then p = p + 4 end
      if flags & 4 ~= 0 and p + 8 <= e then
        local nmaps = string.unpack("<I4", d, p + 4); p = p + 8
        for m = 1, nmaps do
          if p + 8 > e then break end
          local out = {}
          local q = parse(p + 8, string.unpack("<I4", d, p + 4), e, out, m == nmaps and e or nil)
          if not q then break end
          local text = out.model
          if type(text) == "string" and text:sub(1, 12) == "polyprite 1\n" and #text > 0xFFFF then found = out end
          p = q
        end
      end
    end
    if found then break end
    pos = e
  end
  if not found then return false end
  local mesh = core.deserialize(found.model)
  if not mesh or #mesh.faces == 0 then return false end
  local function put()
    local p = spr.properties(EXT)
    p.is3d = true
    p.uid = type(found.uid) == "string" and found.uid or newUid()
    writeModel(p, found.model)
  end

  local ok = pcall(function() app.transaction("Recover 3D Model", put) end) or pcall(put)
  recoverTried[fn] = nil
  return ok, #mesh.faces
end

local function orthoView(name, R, U, F)
  return { name = name, kind = "ortho", R = R, U = U, F = F, zoom = 56, panX = 0, panY = 0, dirty = true }
end

local function commitModel(doc, label)
  local spr, st = doc.spr, doc.st
  if not spriteAlive(spr) then return end
  local s = core.serialize(st.mesh)
  st.dirtyModel = false
  if s == st.savedModel then return end
  st.savedModel = s

  doc.selfCommit = true
  pcall(function()
    if app.sprite == spr then
      app.transaction(label or "3D Model Edit", function() writeModel(spr.properties(EXT), s) end)
    else
      writeModel(spr.properties(EXT), s)
    end
  end)
  doc.selfCommit = false
end
local function flushModel(doc)
  if doc.st.dirtyModel then commitModel(doc) end
end

local function getDoc(spr)
  local p = props(spr)
  if not p then return nil end
  local uid = p.uid
  if not uid then uid = newUid(); pcall(function() spr.properties(EXT).uid = uid end) end
  local doc = docs[uid]
  if doc and spriteAlive(doc.spr) then doc.spr = spr; return doc end
  doc = { uid = uid, spr = spr }
  local model = readModel(p)
  local mesh = core.deserialize(model) or core.newMesh()
  core.ensureObjects(mesh)
  local function readCursor(properties)
    local x, y, z = tostring(properties.cursor or ""):match("^([^,]+),([^,]+),([^,]+)$")
    return { tonumber(x) or 0, tonumber(y) or 0, tonumber(z) or 0 }
  end
  doc.st = {
    mesh = mesh, mode = "face", xform = "move", layout = "Quad", max = nil,

    objMode = not (POLYPRITE_TEST and POLYPRITE_TEST.startEdit), selObj = {}, activeObj = nil, editObjs = nil,
    editSelMode = "face",
    grid = (PLUGIN and tonumber(PLUGIN.preferences.grid)) or 0.25, pxPerUnit = 16, sides = 8, pixelSize = 2,
    shading = true, orthoTex = true, wire3d = false, pivot = "Median Point",
    cursor = readCursor(p),
    selV = {}, selF = {}, uvSel = {}, undo = {}, redo = {},
    tex = nil, texDirty = true, msg = nil, dirtyModel = false, savedModel = model,
  }
  function doc.setCursor(point)
    local properties = props(doc.spr)
    local encoded = string.format("%.17g,%.17g,%.17g", point[1], point[2], point[3])
    if properties and properties.cursor ~= encoded then
      app.transaction("3D Cursor", function() properties.cursor = encoded end)
    end
    doc.st.cursor = { point[1], point[2], point[3] }
  end
  doc.V = {
    top = orthoView("TOP", { 1, 0, 0 }, { 0, 0, -1 }, { 0, 1, 0 }),
    front = orthoView("FRONT", { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }),
    right = orthoView("RIGHT", { 0, 0, -1 }, { 0, 1, 0 }, { 1, 0, 0 }),
    persp = { name = "3D", kind = "persp", yaw = 0.65, pitch = 0.5, dist = 4.2, target = { 0, 0, 0 }, dirty = true },
    uv = { name = "UV", kind = "uv", zoom = 3, panX = 64, panY = 64, fitted = false },
  }
  doc.st.activeOrtho = doc.V.front
  doc.st.lastView = doc.V.persp
  pcall(function()
    doc.changeId = spr.events:on("change", function(ev)
      if not doc.selfCommit then doc.st.texDirty = true end
      if ev and ev.fromUndo then
        local properties = props(doc.spr)
        if properties then doc.st.cursor = readCursor(properties) end
        local okp, s = pcall(function() return readModel(spr.properties(EXT)) end)
        if okp and s and s ~= doc.st.savedModel then
          local m = core.deserialize(s)
          if m then core.ensureObjects(m) end
          if m then
            doc.st.mesh, doc.st.savedModel, doc.st.dirtyModel = m, s, false
            doc.st.objectInfo = nil
            for _, v in pairs(doc.V) do v.dirty = true end
            for fi in pairs(doc.st.selF) do if fi > #m.faces then doc.st.selF[fi] = nil end end
            for vi in pairs(doc.st.selV) do if vi > #m.verts then doc.st.selV[vi] = nil end end
            doc.st.uvSel = {}
          end
        end
      end
      if overlay and overlay.doc == doc then pcall(function() overlay.actions.repaint() end) end
    end)
    doc.saveId = spr.events:on("beforesave", function() flushModel(doc) end)
  end)
  docs[uid] = doc
  return doc
end

local sync

local function closeOverlay()
  if overlay then
    local o = overlay
    overlay = nil
    o.closing = true
    o.doc.st.pie = nil
    o.doc.st.context = nil
    o.doc.st.showNativeToolsOnUp = nil
    if o.addDlg then local d = o.addDlg; o.addDlg = nil; pcall(function() d:close() end) end
    if o.cursorDlg then local d = o.cursorDlg; o.cursorDlg = nil; pcall(function() d:close() end) end
    if o.antsTimer then pcall(function() o.antsTimer:stop() end) end
    if o.camTimer then pcall(function() o.camTimer:stop() end) end
    flushModel(o.doc)
    for _, w in pairs(o.wins) do
      w.closing = true
      pcall(function() w.dlg:close() end)
    end
  end
end

local function closePill()
  if pill then local p = pill; pill = nil; p.closing = true; pcall(function() p.dlg:close() end) end
end

local function showPill(doc)
  if pill and pill.doc == doc then return end
  closePill()
  local p = { doc = doc }
  local d = Dialog { notitlebar = true, onclose = function()
    if not p.closing then pill = nil end
  end }
  d:button { text = "Back to 3D view", onclick = function()
    textureMode[doc.uid] = nil
    closePill()
    sync()
  end }
  p.dlg = d
  pill = p
  d:show { wait = false }
  pcall(function()
    local r, b = editorRect(), d.bounds
    d.bounds = keepWithinEditor(Rectangle(r.x + 8,r.y + 6,b.width,b.height),r)
  end)
end

local STAGE, CHECK = 2, 0.5
local FLOOR_DARK, FLOOR_LIGHT = 0xff808080, 0xffc0c0c0
local DYN_BUDGET = 0.009
local stageX, stageY = {}, {}
local stageC = { { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } }
local stageP = { 0, 0, 0 }
local SEG = {}
local PX, PY = {}, {}
local antsLIdx, antsLNext, antsLGen, antsRIdx, antsRNext, antsRGen = {}, {}, {}, {}, {}, {}
local antsGen = 0
local OUT_A, OUT_B = {}, {}
local olCnt, olKeys, olN = {}, {}, 0
local olSeen, olSeenKeys, olSeenN = {}, {}, 0
local EK = 1048576
local maskKey, maskCached = nil, nil
local previewSet, previewKeys, previewN = {}, {}, 0
local previewColors = {}
local uvEdgeSeen = {}
local SNAP_BTN_W, GRID_ARROW = 13, 9

local MIR_AXIS, MIR_SIGN = { x = 1, y = 3, z = 2 }, { x = 1, y = -1, z = 1 }
local MIR_BTN_W = 15
local mirP = { 0, 0, 0 }
local mirX, mirY, mirZ = {}, {}, {}
local TOUCH_TEXT = "Touchpad support"

local function showOverlay(doc)
  local st, V = doc.st, doc.V
  local wins = {}
  local openView

  local function modifyView(w, props)
    local ok, b = pcall(function() return w.dlg.bounds end)
    pcall(function() w.dlg:modify(props) end)
    if ok and b then
      pcall(function()
        local nb = w.dlg.bounds
        if nb.x ~= b.x or nb.y ~= b.y or nb.width ~= b.width or nb.height ~= b.height then w.dlg.bounds = b end
      end)
    end
  end
  local o = { doc = doc, actions = {}, wins = wins }

  local function invalidate()
    for _, v in pairs(V) do v.dirty = true end
    st.adj, st.wrapCache = nil, nil
    st.objectInfo = nil
    st.originMarkerMesh = nil
  end

  local function altPicks() return toolAction() ~= "model" or st.objMode end

  local function updateCursor()
    local c = MouseCursor.ARROW
    if st.alt and altPicks() then c = MouseCursor.NONE
    else
      local act = toolAction()
      if act == "paint" or act == "erase" or act == "fill" then c = MouseCursor.CROSSHAIR or MouseCursor.ARROW end
    end
    for _, w in pairs(wins) do
      if w.cursor ~= c then w.cursor = c; modifyView(w, { id = "view", mousecursor = c }) end
    end
  end
  local function repaint() for _, w in pairs(wins) do pcall(function() w.dlg:repaint() end) end end
  local syncObjectSel
  local LC = {}

  local MR = {}

  local BR = { idx = {}, k = {}, f = {}, out = {} }
  function MR.state()
    if not st.mir then
      local all = PLUGIN.preferences.mirror
      local s = (type(all) == "table" and type(all[doc.uid]) == "table") and all[doc.uid] or {}
      local off = type(s.off) == "table" and s.off or {}
      st.mir = { a = (s.a == "x" or s.a == "y") and s.a or nil, z = s.z == true,
        last = (s.last == "x" or s.last == "y" or s.last == "z") and s.last or "x",
        off = { x = tonumber(off.x) or 0, y = tonumber(off.y) or 0, z = tonumber(off.z) or 0 } }
    end
    return st.mir
  end
  function MR.save()
    local m = MR.state()
    local all = PLUGIN.preferences.mirror
    if type(all) ~= "table" then all = {} end
    all[doc.uid] = { a = m.a or false, z = m.z, last = m.last, off = { x = m.off.x, y = m.off.y, z = m.off.z } }
    PLUGIN.preferences.mirror = all
  end
  function MR.on() local m = MR.state(); return m.a ~= nil or m.z end

  function MR.planes()
    local m, out = MR.state(), {}
    if m.a then out[#out + 1] = { MIR_AXIS[m.a], MIR_SIGN[m.a] * m.off[m.a] } end
    if m.z then out[#out + 1] = { MIR_AXIS.z, m.off.z } end
    return out
  end
  function MR.refls() return core.mirrorSets(MR.planes()) end
  local function changed()
    if syncObjectSel then syncObjectSel() end
    if st.dirtyModel and not st.drag then commitModel(doc) end
    invalidate(); repaint()
  end
  local function say(s) st.msg = s; repaint() end

  st.txList, st.txN, st.txSeen, st.texClass, st.txSeq = {}, 0, {}, false, 0
  st.noteTexel = function(idx, old, new)
    if (old or 0) >= 0x80000000 ~= (new >= 0x80000000) then st.texClass = true end
    st.txSeq = st.txSeq + 1
    if not st.txSeen[idx] then
      if st.txN >= 100000 then st.texClass = true; return end
      st.txSeen[idx] = true
      st.txN = st.txN + 1
      st.txList[st.txN] = idx
    end
  end
  local function getTex()
    if st.texDirty or not st.tex then
      st.texDirty = false
      local oldTex = st.tex
      st.tex = nil
      local spr = doc.spr
      if spriteAlive(spr) then
        local ok, res = pcall(function()
          local img = Image(spr.width, spr.height, ColorMode.RGB)
          local fr = 1
          if app.sprite == spr and app.frame then fr = app.frame.frameNumber end
          img:drawSprite(spr, fr)
          return { w = img.width, h = img.height, data = core.imageToData(img), img = img }
        end)
        if ok then st.tex = res end
      end

      local nt = st.tex
      if nt and oldTex and nt.w == oldTex.w and nt.h == oldTex.h then
        local a, b2 = oldTex.data, nt.data
        for i = 1, nt.w * nt.h do
          local c1, c2 = a[i], b2[i]
          if c1 ~= c2 then st.noteTexel(i, c1, c2) end
        end
      elseif oldTex then
        st.texClass = true; st.txSeq = st.txSeq + 1
      end
      if not st.tex then
        local t = core.checkerTexture(64, 64)
        t.img = core.bufferToImage({ w = 64, h = 64, col = t.data }, Image(64, 64, ColorMode.RGB))
        st.tex = t
      end
      core.resetShadeCache()
    end
    return st.tex
  end
  local function texSize() local t = getTex(); return t.w, t.h end

  local function selVerts()
    if st.mode ~= "face" then return st.selV end
    local s = {}
    for fi in pairs(st.selF) do
      local f = st.mesh.faces[fi]
      if f then for _, vi in ipairs(f.v) do s[vi] = true end end
    end
    return s
  end
  local function targetFaces()
    if st.mode == "face" then return st.selF end
    local s = {}
    for fi, f in ipairs(st.mesh.faces) do
      local all = true
      for _, vi in ipairs(f.v) do if not st.selV[vi] then all = false; break end end
      if all then s[fi] = true end
    end
    return s
  end

  local function isEditable(fi)
    if st.objMode or not st.editObjs then return true end
    local f = st.mesh.faces[fi]
    return f ~= nil and st.editObjs[f.obj] == true
  end
  local function editableVerts()
    local s = {}
    for fi, f in ipairs(st.mesh.faces) do
      if isEditable(fi) then for _, vi in ipairs(f.v) do s[vi] = true end end
    end
    return s
  end

  local function facesOfObjects(objs)
    local s = {}
    for fi, f in ipairs(st.mesh.faces) do if f.obj and objs[f.obj] then s[fi] = true end end
    return s
  end
  local function objName(id) return (id and st.mesh.objNames and st.mesh.objNames[id]) or "Object" end

  local function uvVisible(fi)
    if st.objMode then
      if next(st.selObj) == nil then return true end
      local f = st.mesh.faces[fi]
      return f ~= nil and st.selObj[f.obj] == true
    end
    return isEditable(fi)
  end
  syncObjectSel = function()
    if st.objMode then
      local objs = {}
      for fi in pairs(st.selF) do
        local f = st.mesh.faces[fi]
        if f and f.obj then objs[f.obj] = true end
      end
      st.selObj = objs
      if not (st.activeObj and objs[st.activeObj]) then st.activeObj = next(objs) end
      st.selF = facesOfObjects(objs)
      st.selV = {}
    elseif st.editObjs then
      for fi in pairs(st.selF) do if not isEditable(fi) then st.selF[fi] = nil end end
      if next(st.selV) then
        local ev = editableVerts()
        for vi in pairs(st.selV) do if not ev[vi] then st.selV[vi] = nil end end
      end
    end
  end
  local function setList(set) local l = {}; for k in pairs(set) do l[#l + 1] = k end; table.sort(l); return l end
  local function count(set) local n = 0; for _ in pairs(set) do n = n + 1 end; return n end
  local function copySet(t) local c = {}; for k in pairs(t) do c[k] = true end; return c end

  local function sanitizeSel()
    local nv, nf = #st.mesh.verts, #st.mesh.faces
    for vi in pairs(st.selV) do if vi > nv then st.selV[vi] = nil end end
    for fi in pairs(st.selF) do if fi > nf then st.selF[fi] = nil end end
    st.uvSel = {}
  end
  local function clearSel() st.selV, st.selF, st.uvSel = {}, {}, {} end

  local Cursor = { red = C(245,90,85), white = C(245,245,245), inactive = C(165,159,176), panel = C(39,33,48,240) }
  function Cursor.center(vset)
    if not next(vset) then return nil end
    if st.pivot == "Active Element" then
      local active = Cursor.activeCenter()
      if active then return active end
    end
    if st.objMode then
      local points,selected={},{}
      for id in pairs(st.selObj) do
        local point=core.objectOrigin(st.mesh,id)
        if point then points[#points+1]=point; selected[#points]=true end
      end
      if next(selected) then
        return core.selectionCenter({verts=points},selected,st.pivot=="Bounding Box Center")
      end
    end
    return core.selectionCenter(st.mesh, vset, st.pivot == "Bounding Box Center")
  end
  function Cursor.transformOrigins(fn, snapshot, transformFrame)
    if not st.objMode then return end
    snapshot=snapshot or st.mesh
    for id in pairs(st.selObj) do
      local origin=core.objectOrigin(snapshot,id)
      if origin then
        if snapshot~=st.mesh and not (snapshot.objOrigins or {})[id] then core.setObjectOrigin(snapshot,id,origin) end
        core.setObjectOrigin(st.mesh,id,fn(origin))
        if transformFrame then core.transformObjectFrame(st.mesh,snapshot,id,transformFrame) end
      end
    end
  end
  local function pivotOf(vset)
    if st.pivot == "3D Cursor" then return st.cursor end
    return Cursor.center(vset) or { 0, 0, 0 }
  end
  function Cursor.set(point)
    doc.setCursor(point)
    say(string.format("3D Cursor  X %.3f  Y %.3f  Z %.3f", point[1], point[3], point[2]))
  end

  local function pushUndoSnap(_) st.dirtyModel = true end
  local function pushUndo() st.dirtyModel = true end
  local function undo()
    flushModel(doc)
    if app.sprite == doc.spr then pcall(function() app.undo() end) end
    sanitizeSel(); changed()
  end
  local function redo()
    if app.sprite == doc.spr then pcall(function() app.redo() end) end
    sanitizeSel(); changed()
  end

  st.rectOf = {}
  local function statusOwner()
    for _, id in ipairs({ "persp", "front", "top", "right", "uv" }) do if wins[id] then return id end end
  end
  local function rectAt(x, y)
    local r = st.rectOf[st.cur]
    if r and x >= r.x and y >= r.y and x < r.x + r.w and y < r.y + r.h then return r end
  end

  local function maxBoxAt(x, y)
    local r = st.rectOf[st.cur]
    local bx, by = r and (r.x + r.w - 6 - MODE_BTN_W), r and (r.y + 6)
    return r and r.view.kind == "persp" and x >= bx and x < bx + MODE_BTN_W and y >= by and y < by + MODE_BTN_H
  end

  local function setBounds(w, b)
    local safe=keepWithinEditor(b,editorRect())
    local ok=pcall(function() w.dlg.bounds = safe end)
    if ok then
      local read,current=pcall(function() return w.dlg.bounds end)
      w.lastSet=read and current or safe
    end
  end
  local function toggleMax(id)
    local w = wins[id]
    if not w then return end
    if viewPrefs().full then
      setViewPref({ full = false })
      setBounds(w, windowedBounds())
    else
      local ok, b = pcall(function() return w.dlg.bounds end)
      if ok and b then setViewPref({ x = b.x, y = b.y, w = b.width, h = b.height }) end
      setViewPref({ full = true })
      setBounds(w, editorRect())
    end
    V[id].dirty = true
    repaint()
  end

  local function bufferEntry(v, s, rw, rh, base)
    local key = s .. ":" .. rw .. "x" .. rh
    v.bufs = v.bufs or {}
    local e = v.bufs[key]
    if not e then
      local r = v.rect
      for k in pairs(v.bufs) do
        local ks = tonumber(k:match("^(%d+):"))
        local ok = r and ks and ks >= base and ks <= base * 2 and k == ks .. ":" .. max(1, floor(r.w / ks)) .. "x" .. max(1, floor(r.h / ks))
        if not ok then v.bufs[k] = nil end
      end
      e = { buf = core.newBuffer(rw, rh) }
      v.bufs[key] = e
      v.newBuf = true
    end
    return e
  end

  local function prewarmBuffers(v)
    local r, base = v.rect, v.dynBase
    if not r or not base then return end

    for sc = base + 1, max(base + 1, v.dynScale or 0) do
      local rw, rh = max(1, floor(r.w / sc)), max(1, floor(r.h / sc))
      local key = sc .. ":" .. rw .. "x" .. rh
      if not (v.bufs and v.bufs[key]) then
        local e = bufferEntry(v, sc, rw, rh, base)
        core.updateStrips(e.buf)
        return
      end
    end
  end

  local function floorFringe(v, b)
    local x0, y0, x1, y1 = b.bx0, b.by0, b.bx1, b.by1
    if not x0 or x1 < x0 then return end
    local cam = v.rcam
    local lo = core.bounds(st.mesh)
    if not lo or not cam then return end
    local fy = min(0, lo[2])
    local W, H = b.w, b.h
    local cdep, col = b.cdep, b.col
    local NEG = -math.huge
    local ex0, ey0, ex1, ey1 = max(0, x0 - 1), max(0, y0 - 1), min(W - 1, x1 + 1), min(H - 1, y1 + 1)
    local R, U, F, P, k, ccx, ccy = cam.R, cam.U, cam.F, cam.pos, cam.k, cam.cx, cam.cy
    local wrote = false
    for y = ey0, ey1 do
      local row = y * W
      for x = ex0, ex1 do
        local i = row + x + 1
        if cdep[i] == NEG and col[i] == 0 then
          local near = false
          for oy = -1, 1 do
            local yy = y + oy
            if yy >= 0 and yy < H then
              local rr = yy * W
              for ox = -1, 1 do
                local xx = x + ox
                if xx >= 0 and xx < W and cdep[rr + xx + 1] ~= NEG then near = true; break end
              end
            end
            if near then break end
          end
          if near then
            local xc, yc = (x + 0.5 - ccx) / k, -(y + 0.5 - ccy) / k
            local hx, hz
            if cam.persp then
              local dy = R[2] * xc + U[2] * yc - F[2]
              if dy < -1e-9 or dy > 1e-9 then
                local zc = (fy - P[2]) / dy
                if zc > 0.05 then
                  hx = P[1] + (R[1] * xc + U[1] * yc - F[1]) * zc
                  hz = P[3] + (R[3] * xc + U[3] * yc - F[3]) * zc
                end
              end
            elseif F[2] < -1e-6 or F[2] > 1e-6 then
              local u, w = cam.panX + xc, cam.panY + yc
              local d = (fy - R[2] * u - U[2] * w) / F[2]
              hx, hz = R[1] * u + U[1] * w + F[1] * d, R[3] * u + U[3] * w + F[3] * d
            end
            if hx and hx >= -STAGE and hx <= STAGE and hz >= -STAGE and hz <= STAGE then
              local dark = (floor(hx / CHECK) + floor(hz / CHECK)) % 2 == 0
              col[i] = dark and FLOOR_DARK or FLOOR_LIGHT
              wrote = true
            end
          end
        end
      end
    end
    if wrote then
      b.bx0, b.by0, b.bx1, b.by1 = min(b.bx0, ex0), min(b.by0, ey0), max(b.bx1, ex1), max(b.by1, ey1)
      b.ry0, b.ry1 = min(b.ry0 or ey0, ey0), max(b.ry1 or ey1, ey1)
    end
  end

  local function ensureRender(r)
    local v = r.view
    v.ox, v.oy, v.rect = r.x, r.y, r
    if v.kind == "uv" then return end

    local MAX_RENDER_PIXELS = 230000
    local base = max(st.pixelSize, math.ceil(sqrt(r.w * r.h / MAX_RENDER_PIXELS)))

    local camKey = v.kind == "persp" and string.format("%.6g,%.6g,%.6g,%.6g,%.6g,%.6g,%s,%dx%d",
      v.yaw, v.pitch, v.dist, v.target[1], v.target[2], v.target[3], tostring(v.ortho), r.w, r.h) or nil

    local moving = false
    if camKey then
      local beat = o.antsBeat or 0
      if v.camKey and camKey ~= v.camKey then v.moveBeat = beat end
      v.camKey = camKey
      moving = v.moveBeat ~= nil and beat - v.moveBeat < 2
    end

    local s = base
    if moving then
      local want = (v.dynScale and v.dynScale > base) and v.dynScale or base
      local cur = v.motionScale or want
      if want > cur then cur = want end
      local roomy = cur > base and v.tFullAvg and v.tFullAvg * (base / (cur - 1)) ^ 2 < DYN_BUDGET * 0.7
      if roomy then
        v.scaleDown = (v.scaleDown or 0) + 1
        if v.scaleDown >= 20 then cur, v.scaleDown = cur - 1, 0 end
      else v.scaleDown = 0 end
      v.motionScale = cur
      s = cur
    else
      v.motionScale, v.scaleDown = nil, 0
    end
    v.dynBase = base

    local lookKey = toolAction() .. tostring(st.objMode) .. st.mode
    if v.lookKey ~= lookKey then v.lookKey = lookKey; v.dirty = true end

    if st.texDirty then getTex() end
    if v.txSeq ~= st.txSeq then
      v.txSeq = st.txSeq
      if v.kind == "persp" then
        local b = v.buf
        if not v.dirty and not st.texClass and b and b.retexOK and not v.hasMask and not v.edgesDark
          and not st.xray then
          core.retexture(b, getTex(), st.txList, st.txN)
          core.updateStrips(b)
        else
          v.dirty = true
        end
        for i = 1, st.txN do st.txSeen[st.txList[i]] = nil end
        st.txN, st.texClass = 0, false

        for _, e in pairs(v.bufs or {}) do if e.buf ~= b then e.stale = true end end
      elseif st.orthoTex then
        v.dirty = true
      end
    end
    local rw, rh = max(1, floor(r.w / s)), max(1, floor(r.h / s))
    if not v.buf or v.buf.w ~= rw or v.buf.h ~= rh or v.scale ~= s then
      local e = bufferEntry(v, s, rw, rh, base)
      v.buf, v.maskBuf, v.bufEntry = e.buf, e.mask, e
      v.dirty = true
    end
    if v.bufEntry and v.bufEntry.stale then v.bufEntry.stale = nil; v.dirty = true end
    if v.dirty then
      local tRender0 = os.clock()
      v.rcam = core.makeCam(v, rw, rh, s)
      local tex = (v.kind == "persp" or st.orthoTex) and getTex() or nil
      local modeling = toolAction() == "model"
      local showSel = modeling or (toolAction() == "fill" and not st.objMode)
      local selSet = showSel and targetFaces() or nil

      local darken = (modeling and not st.objMode) and selSet or nil

      local sub = { verts = st.mesh.verts, faces = {} }
      local subDark = {}
      if modeling and v.kind == "persp" then
        for fi in pairs(selSet) do
          if st.mesh.faces[fi] then sub.faces[#sub.faces + 1] = st.mesh.faces[fi]; subDark[#sub.faces] = darken ~= nil end
        end
      end
      local haveSel = #sub.faces > 0
      if haveSel then
        if not v.maskBuf or v.maskBuf == v.buf or v.maskBuf.w ~= rw or v.maskBuf.h ~= rh then
          v.maskBuf = v.bufEntry and v.bufEntry.mask
          if not v.maskBuf then
            v.maskBuf = core.newBuffer(rw, rh)
            if v.bufEntry then v.bufEntry.mask = v.maskBuf end
          end
        end
      end
      v.hasMask = haveSel
      if st.xray and v.kind == "persp" then
        core.clearBuffer(v.buf)
        if haveSel then core.render(sub, v.rcam, v.maskBuf, nil, { backfaces = true, shading = false }) end
      else
        local tc0 = st.bench and os.clock()
        core.render(st.mesh, v.rcam, v.buf, tex, { shading = st.shading, backfaces = true, darken = darken })

        local allSel = haveSel and #sub.faces >= #st.mesh.faces
        if allSel then
          v.maskBuf = v.buf
        elseif haveSel then
          core.render(sub, v.rcam, v.maskBuf, tex, { shading = st.shading, backfaces = true, darken = subDark })
        end
        if st.bench then st.bench.core = (st.bench.core or 0) + (os.clock() - tc0) end
        if haveSel and not allSel then
          local b, m = v.buf, v.maskBuf
          local col, fid, mcol, mfid = b.col, b.fid, m.col, m.fid
          local sel = selSet

          for y = max(0, m.by0), min(m.h - 1, m.by1) do
            local row = y * m.w + 1
            for i = row + max(0, m.bx0), row + min(m.w - 1, m.bx1) do
              if mfid[i] > 0 then
                local f = fid[i]
                if f > 0 and not sel[f] then
                  local c1, c2 = col[i], mcol[i]
                  if (c2 >> 24) ~= 0 then
                    if (c1 >> 24) == 0 then
                      col[i] = c2
                    else
                      local r = ((c1 & 255) + (c2 & 255)) // 2
                      local g = (((c1 >> 8) & 255) + ((c2 >> 8) & 255)) // 2
                      local bl = (((c1 >> 16) & 255) + ((c2 >> 16) & 255)) // 2
                      col[i] = r | (g << 8) | (bl << 16) | 0xff000000
                    end
                  end
                end
              end
            end
          end
        end
      end

      v.edgesDark = false
      if v.kind == "persp" and not st.xray and modeling and not st.objMode and st.mode ~= "vertex" then
        core.darkenEdges(v.buf, 150)
        v.edgesDark = true
      end

      if v.kind == "persp" and not st.xray and modeling and not st.objMode then
        if core.drawLooseEdges(st.mesh, v.rcam, v.buf, 150, COL.looseEdge.rgbaPixel) > 0 then v.edgesDark = true end
      end
      if v.kind == "persp" and not st.xray then floorFringe(v, v.buf) end
      local ti0 = st.bench and os.clock()
      core.updateStrips(v.buf)
      if st.bench then st.bench.toImage = (st.bench.toImage or 0) + (os.clock() - ti0) end
      v.stamp = (v.stamp or 0) + 1
      v.dirty = false
      if camKey and not POLYPRITE_TEST then
        local BUDGET = DYN_BUDGET
        local t = os.clock() - tRender0
        local tFull = t * (s / base) ^ 2
        if v.dynBaseSeen ~= base then v.tFullAvg, v.dynBaseSeen = nil, base end

        if v.newBuf then
          tFull = v.tFullAvg or tFull
          v.newBuf = false
        elseif v.tFullAvg and tFull > v.tFullAvg * 2 then
          tFull = v.tFullAvg * 2
        end
        v.tFullAvg = v.tFullAvg and (v.tFullAvg * 0.6 + tFull * 0.4) or tFull
        local want = base * sqrt(v.tFullAvg / BUDGET)
        if want <= base + 0.35 then v.dynScale = nil
        else v.dynScale = min(base * 2, math.ceil(want - 0.35)) end
      end
      v.scale = s
    end
    v.ocam = core.makeCam(v, rw * s, rh * s, 1)
  end

  local function toCanvas(v, p)
    local sx, sy, iz = core.project(v.ocam, p)
    if not sx then return nil end
    return sx + v.ox, sy + v.oy, iz
  end

  local function segment(v, a, b)
    local cam = v.ocam
    if not cam.persp then
      local x1, y1 = toCanvas(v, a); local x2, y2 = toCanvas(v, b)
      return x1, y1, x2, y2
    end
    local R, U, F, P = cam.R, cam.U, cam.F, cam.pos
    local dx, dy, dz = a[1] - P[1], a[2] - P[2], a[3] - P[3]
    local ax, ay, az = dx * R[1] + dy * R[2] + dz * R[3], dx * U[1] + dy * U[2] + dz * U[3], -(dx * F[1] + dy * F[2] + dz * F[3])
    dx, dy, dz = b[1] - P[1], b[2] - P[2], b[3] - P[3]
    local bx, by, bz = dx * R[1] + dy * R[2] + dz * R[3], dx * U[1] + dy * U[2] + dz * U[3], -(dx * F[1] + dy * F[2] + dz * F[3])
    local near = 0.05
    if az < near and bz < near then return nil end
    if az < near or bz < near then
      local t = (near - az) / (bz - az)
      local px, py = ax + (bx - ax) * t, ay + (by - ay) * t
      if az < near then ax, ay, az = px, py, near else bx, by, bz = px, py, near end
    end
    local k = cam.k
    return v.ox + cam.cx + ax / az * k, v.oy + cam.cy - ay / az * k, v.ox + cam.cx + bx / bz * k, v.oy + cam.cy - by / bz * k
  end

  local function vertexVisible(v, p)
    if v.kind ~= "persp" or st.xray then return true end
    local sx, sy, iz = core.project(v.rcam, p)
    if not sx then return false end
    local b = v.buf
    local cx, cy = floor(sx), floor(sy)
    if cx < 0 or cy < 0 or cx >= b.w or cy >= b.h then return false end
    for oy = -1, 1 do
      for ox = -1, 1 do
        local x, y = cx + ox, cy + oy
        if x >= 0 and y >= 0 and x < b.w and y < b.h then
          local tol = v.rcam.persp and iz * 0.03 or 0.03
          if iz >= b.dep[y * b.w + x + 1] - tol then return true end
        end
      end
    end
    return false
  end

  local function checkerRect(gc, x0, y0, x1, y1, cell, ox, oy)
    gc.color = COL.check2
    gc:fillRect(RX(x0, y0, x1 - x0, y1 - y0))
    gc.color = COL.check1
    local i0, j0 = floor((x0 - ox) / cell), floor((y0 - oy) / cell)
    for j = j0, floor((y1 - oy) / cell) do
      for i = i0, floor((x1 - ox) / cell) do
        if (i + j) % 2 == 0 then
          local ax, ay = floor(ox + i * cell + 0.5), floor(oy + j * cell + 0.5)
          local bx, by = floor(ox + (i + 1) * cell + 0.5), floor(oy + (j + 1) * cell + 0.5)
          ax, ay, bx, by = max(ax, x0), max(ay, y0), min(bx, x1), min(by, y1)
          if bx > ax and by > ay then gc:fillRect(RX(ax, ay, bx - ax, by - ay)) end
        end
      end
    end
  end

  local function drawStageOrtho(gc, v, r)
    gc.color = COL.win
    gc:fillRect(RX(r.x, r.y, r.w, r.h))
    local z = v.zoom
    local cx, cy = r.x + v.ocam.cx, r.y + v.ocam.cy
    local x0 = floor(cx + (-STAGE - v.panX) * z + 0.5)
    local x1 = floor(cx + (STAGE - v.panX) * z + 0.5)
    local y0 = floor(cy - (STAGE - v.panY) * z + 0.5)
    local y1 = floor(cy - (-STAGE - v.panY) * z + 0.5)
    local cell = CHECK * z
    local vx0, vy0 = max(x0, r.x), max(y0, r.y)
    local vx1, vy1 = min(x1, r.x + r.w), min(y1, r.y + r.h)
    if vx1 > vx0 and vy1 > vy0 then checkerRect(gc, vx0, vy0, vx1, vy1, cell, x0, y0) end
    gc.color = COL.stageBorder
    gc.strokeWidth = 1
    gc:strokeRect(RX(x0 - 1, y0 - 1, x1 - x0 + 2, y1 - y0 + 2))
  end

  local function drawStage3D(gc, v, r)
    gc.color = COL.win
    gc:fillRect(RX(r.x, r.y, r.w, r.h))
    local lo = core.bounds(st.mesh)
    local fy = lo and min(0, lo[2]) or 0
    local n = floor(STAGE / CHECK)
    local N = 2 * n + 1
    local cam = v.ocam
    for j = 0, N - 1 do
      for i = 0, N - 1 do
        stageP[1], stageP[2], stageP[3] = (i - n) * CHECK, fy, (j - n) * CHECK
        local sx, sy, _, _, zc = core.project(cam, stageP)
        local idx = j * N + i + 1
        if not sx or (cam.persp and zc < 0.05) then stageX[idx] = false
        else stageX[idx], stageY[idx] = sx + v.ox, sy + v.oy end
      end
    end

    for pass = 1, 2 do
      gc.color = pass == 1 and COL.check2 or COL.check1
      gc:beginPath()
      local any = false
      for j = 0, N - 2 do
        for i = 0, N - 2 do
          if (((i - n) + (j - n)) % 2 == 0) == (pass == 2) then
            local a = j * N + i + 1
            local b, c, d = a + 1, a + N + 1, a + N
            if stageX[a] and stageX[b] and stageX[c] and stageX[d] then
              gc:moveTo(stageX[a], stageY[a]); gc:lineTo(stageX[b], stageY[b])
              gc:lineTo(stageX[c], stageY[c]); gc:lineTo(stageX[d], stageY[d])
              gc:closePath()
              any = true
            end
          end
        end
      end
      if any then gc:fill() end
    end
    gc.color = COL.stageBorder
    gc.strokeWidth = 1
    local c = stageC
    c[1][1], c[1][2], c[1][3] = -STAGE, fy, -STAGE
    c[2][1], c[2][2], c[2][3] = STAGE, fy, -STAGE
    c[3][1], c[3][2], c[3][3] = STAGE, fy, STAGE
    c[4][1], c[4][2], c[4][3] = -STAGE, fy, STAGE
    gc:beginPath()
    for k = 1, 4 do
      local x1, y1, x2, y2 = segment(v, c[k], c[k % 4 + 1])
      if x1 then gc:moveTo(x1, y1); gc:lineTo(x2, y2) end
    end
    gc:stroke()
  end

  function MR.drawFloor(gc, v)
    if v.kind ~= "persp" or not v.ocam or not MR.on() then return end
    local lo, hi = core.bounds(st.mesh)
    local fy = lo and min(0, lo[2]) or 0
    local S = STAGE
    if lo then S = max(S, abs(lo[1]) + 0.25, abs(hi[1]) + 0.25, abs(lo[3]) + 0.25, abs(hi[3]) + 0.25) end
    gc.color = COL.mirror
    gc.strokeWidth = 1
    gc:beginPath()
    local c = stageC
    for _, pl in ipairs(MR.planes()) do
      local a, at = pl[1], pl[2]
      if a == 2 then
        c[1][1], c[1][2], c[1][3] = -S, at, -S
        c[2][1], c[2][2], c[2][3] = S, at, -S
        c[3][1], c[3][2], c[3][3] = S, at, S
        c[4][1], c[4][2], c[4][3] = -S, at, S
        for k = 1, 4 do
          local x1, y1, x2, y2 = segment(v, c[k], c[k % 4 + 1])
          if x1 then gc:moveTo(x1, y1); gc:lineTo(x2, y2) end
        end
      else
        local b = 4 - a
        c[1][2], c[2][2] = fy, fy
        c[1][a], c[2][a] = at, at
        c[1][b], c[2][b] = -S, S
        local x1, y1, x2, y2 = segment(v, c[1], c[2])
        if x1 then gc:moveTo(x1, y1); gc:lineTo(x2, y2) end
      end
    end
    gc:stroke()
  end

  local function mirrorLine(gc, v, A, B)
    local x1, y1, x2, y2 = segment(v, A, B)
    if not x1 then return end
    local n = max(1, floor(sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) / 3))
    local P = mirP
    local open = false
    for i = 0, n do
      local t = i / n
      P[1], P[2], P[3] = A[1] + (B[1] - A[1]) * t, A[2] + (B[2] - A[2]) * t, A[3] + (B[3] - A[3]) * t
      local sx, sy = toCanvas(v, P)
      if sx and vertexVisible(v, P) then
        if not open then gc:moveTo(sx, sy); open = true else gc:lineTo(sx, sy) end
      else
        open = false
      end
    end
  end
  function MR.draw(gc, v)
    if v.kind ~= "persp" or not v.buf or not v.rcam or not MR.on() then return end
    local mesh = st.mesh
    local verts = mesh.verts
    gc.color = COL.mirror
    gc.strokeWidth = 1
    gc:beginPath()
    local A, B = stageC[1], stageC[2]
    local cam = v.ocam
    for _, pl in ipairs(MR.planes()) do
      local a, at = pl[1], pl[2]
      for _, f in ipairs(mesh.faces) do
        local n, np = #f.v, 0

        local nx, ny, nz = 0, 0, 0
        for i = 1, n do
          local p, q = verts[f.v[i]], verts[f.v[i % n + 1]]
          nx, ny, nz = nx + (p[2] - q[2]) * (p[3] + q[3]), ny + (p[3] - q[3]) * (p[1] + q[1]), nz + (p[1] - q[1]) * (p[2] + q[2])
        end
        local p1 = verts[f.v[1]]
        local facing
        if cam.persp then
          facing = nx * (cam.pos[1] - p1[1]) + ny * (cam.pos[2] - p1[2]) + nz * (cam.pos[3] - p1[3])
        else
          facing = nx * cam.F[1] + ny * cam.F[2] + nz * cam.F[3]
        end
        if facing <= 0 and not f.ds and not st.xray then n = 0 end
        for i = 1, n do
          local p, q = verts[f.v[i]], verts[f.v[i % n + 1]]
          local sp, sq = p[a] - at, q[a] - at
          if (sp < 0) ~= (sq < 0) then
            local t = sp / (sp - sq)
            np = np + 1
            mirX[np], mirY[np], mirZ[np] = p[1] + (q[1] - p[1]) * t, p[2] + (q[2] - p[2]) * t, p[3] + (q[3] - p[3]) * t
          end
        end
        for k = 1, np - 1, 2 do
          A[1], A[2], A[3] = mirX[k], mirY[k], mirZ[k]
          B[1], B[2], B[3] = mirX[k + 1], mirY[k + 1], mirZ[k + 1]
          mirrorLine(gc, v, A, B)
        end
      end
    end
    gc:stroke()
  end

  local ANT = 4

  local function drawAnts(gc, segs, n, colA, colB)
    n = n or #segs
    if n < 4 then return end
    local phase = (st.ants or 0) % (2 * ANT)
    gc.strokeWidth = 1
    for pass = 0, 1 do
      gc.color = pass == 0 and (colA or COL.antsA) or (colB or COL.antsB)
      gc:beginPath()
      local any = false
      for i = 1, n - 3, 4 do
        local x1, y1, x2, y2 = segs[i], segs[i + 1], segs[i + 2], segs[i + 3]
        local dx, dy = x2 - x1, y2 - y1
        local len = sqrt(dx * dx + dy * dy)
        if len >= 0.5 then
          local ux, uy = dx / len, dy / len
          local pos, k = -phase, 0
          while pos < len do
            if k % 2 == pass then
              local a, b = max(0, pos), min(len, pos + ANT)
              if b > a then
                gc:moveTo(floor(x1 + ux * a) + 0.5, floor(y1 + uy * a) + 0.5)
                gc:lineTo(floor(x1 + ux * b) + 0.5, floor(y1 + uy * b) + 0.5)
                any = true
              end
            end
            pos, k = pos + ANT, k + 1
          end
        end
      end
      if any then gc:stroke() end
    end
  end

  local function maskAnts(gc, v, m)
    if v.antsStamp ~= v.stamp or v.antsOx ~= v.ox or v.antsOy ~= v.oy then
      local mf, s = m.fid, v.scale
      local W, H = m.w, m.h
      local runs = v.antsPix or {}
      local rn, count = 0, 0
      antsGen = antsGen + 1
      local gen = antsGen

      local lIdx, lNext, lGen, rIdx, rNext, rGen = antsLIdx, antsLNext, antsLGen, antsRIdx, antsRNext, antsRGen

      for y = max(0, m.by0), min(H - 1, m.by1) do
        local row = y * W
        local tIdx, tNext, bIdx, bNext
        for x = max(0, m.bx0), min(W - 1, m.bx1) do
          local i = row + x + 1
          if mf[i] > 0 then
            local cx, cy = v.ox + x * s, v.oy + y * s
            if x > 0 and not (mf[i - 1] > 0) then
              if lGen[x] == gen and lNext[x] == cy then runs[lIdx[x]] = runs[lIdx[x]] + s
              else
                runs[rn + 1], runs[rn + 2], runs[rn + 3], runs[rn + 4] = cx, cy, s, 0
                lIdx[x], lGen[x] = rn + 3, gen; rn = rn + 4
              end
              lNext[x] = cy + s; count = count + s
            end
            if x < W - 1 and not (mf[i + 1] > 0) then
              if rGen[x] == gen and rNext[x] == cy then runs[rIdx[x]] = runs[rIdx[x]] + s
              else
                runs[rn + 1], runs[rn + 2], runs[rn + 3], runs[rn + 4] = cx + s - 1, cy, s, 0
                rIdx[x], rGen[x] = rn + 3, gen; rn = rn + 4
              end
              rNext[x] = cy + s; count = count + s
            end
            if y > 0 and not (mf[i - W] > 0) then
              if tNext == cx then runs[tIdx] = runs[tIdx] + s
              else
                runs[rn + 1], runs[rn + 2], runs[rn + 3], runs[rn + 4] = cx, cy, s, 1
                tIdx = rn + 3; rn = rn + 4
              end
              tNext = cx + s; count = count + s
            end
            if y < H - 1 and not (mf[i + W] > 0) then
              if bNext == cx then runs[bIdx] = runs[bIdx] + s
              else
                runs[rn + 1], runs[rn + 2], runs[rn + 3], runs[rn + 4] = cx, cy + s - 1, s, 1
                bIdx = rn + 3; rn = rn + 4
              end
              bNext = cx + s; count = count + s
            end
          end
        end
      end
      v.antsPix, v.antsN, v.antsCount, v.antsStamp, v.antsOx, v.antsOy = runs, rn, count, v.stamp, v.ox, v.oy
    end

    local runs, rn = v.antsPix, v.antsN or 0
    local phase = (st.ants or 0) % (2 * ANT)
    for pass = 0, 1 do
      gc.color = pass == 0 and COL.antsA or COL.antsB
      for j = 1, rn, 4 do
        local x, y, len, hz = runs[j], runs[j + 1], runs[j + 2], runs[j + 3]
        if hz == 1 then
          local a, e = x, x + len
          while a < e do
            local k = (a + y + phase) // ANT
            local b = min(e, (k + 1) * ANT - y - phase)
            if k % 2 == pass then gc:fillRect(RX(a, y, b - a, 1)) end
            a = b
          end
        else
          local a, e = y, y + len
          while a < e do
            local k = (x + a + phase) // ANT
            local b = min(e, (k + 1) * ANT - x - phase)
            if k % 2 == pass then gc:fillRect(RX(x, a, 1, b - a)) end
            a = b
          end
        end
      end
    end
  end

  local function antsRect(gc, x0, y0, x1, y1)
    local q = SEG
    q[1], q[2], q[3], q[4] = x0, y0, x1, y0
    q[5], q[6], q[7], q[8] = x1, y0, x1, y1
    q[9], q[10], q[11], q[12] = x1, y1, x0, y1
    q[13], q[14], q[15], q[16] = x0, y1, x0, y0
    drawAnts(gc, q, 16)
  end
  local function handleBox(gc, x, y, s)
    s = s or 5
    local h = floor(s / 2)
    gc.color = COL.handleBorder
    gc:fillRect(RX(floor(x) - h - 1, floor(y) - h - 1, s + 2, s + 2))
    gc.color = COL.handle
    gc:fillRect(RX(floor(x) - h, floor(y) - h, s, s))
  end

  local function selectionOutline(vertexEdgesOnly)
    local mesh = st.mesh
    local tf = targetFaces()
    local cnt = olCnt
    for i = 1, olN do cnt[olKeys[i]] = nil end
    olN = 0
    for fi in pairs(tf) do
      local f = mesh.faces[fi]
      if f then
        local fv = f.v
        local n = #fv
        for i = 1, n do
          local a, b = fv[i], fv[i % n + 1]
          local key = a < b and a * EK + b or b * EK + a
          local c = cnt[key]
          if c then cnt[key] = c + 1 else cnt[key] = 1; olN = olN + 1; olKeys[olN] = key end
        end
      end
    end
    local out = 0
    if not vertexEdgesOnly then
      for i = 1, olN do
        local key = olKeys[i]
        if cnt[key] == 1 then out = out + 1; OUT_A[out], OUT_B[out] = key // EK, key % EK end
      end
    end
    if st.mode ~= "face" then
      local seen = olSeen
      for i = 1, olSeenN do seen[olSeenKeys[i]] = nil end
      olSeenN = 0
      for _, f in ipairs(mesh.faces) do
        local fv = f.v
        local n = #fv
        for i = 1, n do
          local a, b = fv[i], fv[i % n + 1]
          if st.selV[a] and st.selV[b] then
            local key = a < b and a * EK + b or b * EK + a
            if not cnt[key] and not seen[key] then
              seen[key] = true; olSeenN = olSeenN + 1; olSeenKeys[olSeenN] = key
              out = out + 1; OUT_A[out], OUT_B[out] = a, b
            end
          end
        end
      end
      for _, e in ipairs(mesh.edges or {}) do
        local a, b = e[1], e[2]
        if st.selV[a] and st.selV[b] then out = out + 1; OUT_A[out], OUT_B[out] = a, b end
      end
    end
    return out
  end

  local function selectionBox(v)
    local vs = selVerts()
    local u0, u1, w0, w1 = math.huge, -math.huge, math.huge, -math.huge
    local any = false
    for vi in pairs(vs) do
      local p = st.mesh.verts[vi]
      if p then
        any = true
        local u, w = core.dot(p, v.R), core.dot(p, v.U)
        u0, u1, w0, w1 = min(u0, u), max(u1, u), min(w0, w), max(w1, w)
      end
    end
    if not any then return nil end
    return { u0 = u0, u1 = u1, w0 = w0, w1 = w1 }
  end
  local function boxToCanvas(v, b)
    local cx, cy = v.ox + v.ocam.cx, v.oy + v.ocam.cy
    return cx + (b.u0 - v.panX) * v.zoom, cy - (b.w1 - v.panY) * v.zoom,
      cx + (b.u1 - v.panX) * v.zoom, cy - (b.w0 - v.panY) * v.zoom
  end
  local HANDLE_OFF = 4
  local function handlePoints(v)
    if v.kind ~= "ortho" or toolAction() ~= "model" or st.xform ~= "move" then return nil end
    local b = selectionBox(v)
    if not b then return nil end
    local x0, y0, x1, y1 = boxToCanvas(v, b)
    local wide, tall = (x1 - x0) >= 2, (y1 - y0) >= 2
    if not wide and not tall then return nil end
    local off = (st.mode == "vertex") and (HANDLE_OFF + 5) or HANDLE_OFF
    x0, y0, x1, y1 = x0 - off, y0 - off, x1 + off, y1 + off
    local mx, my = (x0 + x1) / 2, (y0 + y1) / 2
    local pts = {}
    local function add(x, y, side) pts[#pts + 1] = { x, y, side } end
    if wide and tall then add(x0, y0, "lt"); add(x1, y0, "rt"); add(x0, y1, "lb"); add(x1, y1, "rb") end
    if tall then add(mx, y0, "t"); add(mx, y1, "b") end
    if wide then add(x0, my, "l"); add(x1, my, "r") end
    return pts, b
  end

  local function drawMeshOverlay(gc, v)
    local mesh = st.mesh
    local painting = toolAction() ~= "model"

    if st.xray and v.kind == "persp" and not painting then
      gc.color = COL.selShade
      for fi in pairs(targetFaces()) do
        local f = mesh.faces[fi]
        if f then
          local ok = true
          gc:beginPath()
          for k, vi in ipairs(f.v) do
            local x, y = toCanvas(v, mesh.verts[vi])
            if not x then ok = false; break end
            if k == 1 then gc:moveTo(x, y) else gc:lineTo(x, y) end
          end
          if ok then gc:closePath(); gc:fill() end
        end
      end
    end

    if v.kind ~= "persp" or st.wire3d or st.xray then
      local seen = {}
      gc.color = (st.xray and COL.xrayEdge) or (v.kind == "persp" and COL.edgeHidden) or COL.edge
      gc.strokeWidth = 1
      gc:beginPath()
      for _, f in ipairs(mesh.faces) do
        local n = #f.v
        for i = 1, n do
          local a, b = f.v[i], f.v[i % n + 1]
          local key = a < b and (a .. "_" .. b) or (b .. "_" .. a)
          if not seen[key] then
            seen[key] = true
            local x1, y1, x2, y2 = segment(v, mesh.verts[a], mesh.verts[b])
            if x1 and x2 then gc:moveTo(x1, y1); gc:lineTo(x2, y2) end
          end
        end
      end

      if not painting then
        for _, e in ipairs(mesh.edges or {}) do
          local a, b = mesh.verts[e[1]], mesh.verts[e[2]]
          if a and b then
            local x1, y1, x2, y2 = segment(v, a, b)
            if x1 and x2 then gc:moveTo(x1, y1); gc:lineTo(x2, y2) end
          end
        end
      end
      gc:stroke()
    end
    if painting and not (toolAction() == "fill" and not st.objMode) then return end

    local screenAnts = v.kind == "persp" and v.buf
    if screenAnts then
      local m = v.maskBuf
      if v.hasMask and m and m.w == v.buf.w and m.h == v.buf.h then
        maskAnts(gc, v, m)
      end
    end
    local segs, ns = SEG, 0
    for e = 1, selectionOutline(screenAnts) do
      local x1, y1, x2, y2 = segment(v, mesh.verts[OUT_A[e]], mesh.verts[OUT_B[e]])
      if x1 and x2 then segs[ns + 1], segs[ns + 2], segs[ns + 3], segs[ns + 4] = x1, y1, x2, y2; ns = ns + 4 end
    end

    st.edgeOnFaces = 0
    if screenAnts then
      local px, py = PX, PY
      for fi in pairs(targetFaces()) do
        local f = mesh.faces[fi]
        if f then
          local np, ok = 0, true
          for _, vi in ipairs(f.v) do
            local x, y = toCanvas(v, mesh.verts[vi])
            if not x then ok = false; break end
            np = np + 1; px[np], py[np] = x, y
          end
          if ok and np >= 2 then
            local area, longest = 0, 0
            for k = 1, np do
              local k2 = k % np + 1
              area = area + px[k] * py[k2] - px[k2] * py[k]
              longest = max(longest, sqrt((px[k2] - px[k]) ^ 2 + (py[k2] - py[k]) ^ 2))
            end

            if abs(area) / 2 < 2 * longest then
              st.edgeOnFaces = st.edgeOnFaces + 1
              local ia, ib, best = 1, 2, -1
              for i = 1, np do
                for j = i + 1, np do
                  local d2 = (px[i] - px[j]) ^ 2 + (py[i] - py[j]) ^ 2
                  if d2 > best then ia, ib, best = i, j, d2 end
                end
              end
              segs[ns + 1], segs[ns + 2], segs[ns + 3], segs[ns + 4] = px[ia], py[ia], px[ib], py[ib]; ns = ns + 4
            end
          end
        end
      end
    end
    drawAnts(gc, segs, ns)
    LC.draw(gc, v)

    local selected = selVerts()
    for i, p in ipairs(st.mode == "vertex" and mesh.verts or {}) do
      if selected[i] or vertexVisible(v, p) then
        local x, y = toCanvas(v, p)
        if x then
          if selected[i] then handleBox(gc, x, y, 3)
          else gc.color = COL.vert; gc:fillRect(RX(floor(x) - 1, floor(y) - 1, 3, 3)) end
        end
      end
    end

    local pts = handlePoints(v)
    if pts then for _, h in ipairs(pts) do handleBox(gc, h[1], h[2], 5) end end
    local d = st.drag
    if d and d.view == v and (d.type == "scale" or d.type == "rotate" or d.type == "scale3d" or d.type == "rotate3d") then
      gc.color = COL.antsA
      gc:beginPath(); gc:moveTo(d.px, d.py); gc:lineTo(d.cx or d.px, d.cy or d.py); gc:stroke()
      handleBox(gc, d.px, d.py, 5)
    end
  end

  local function uvToCanvas(v, u, w)
    local r = v.rect
    return r.x + r.w / 2 + (u - v.panX) * v.zoom, r.y + r.h / 2 + (w - v.panY) * v.zoom
  end
  local function canvasToUV(v, x, y)
    local r = v.rect
    return (x - r.x - r.w / 2) / v.zoom + v.panX, (y - r.y - r.h / 2) / v.zoom + v.panY
  end
  local function fitUV(v)
    local tw, th = texSize()
    local r = v.rect
    if not r then return end
    v.zoom = max(1, min((r.w - 20) / tw, (r.h - 20) / th))
    v.panX, v.panY = tw / 2, th / 2
    v.fitted = true
  end

  local function drawUV(gc, v, r)
    if not v.fitted then fitUV(v) end
    local tex = getTex()
    local tw, th = tex.w, tex.h
    gc.color = COL.win
    gc:fillRect(RX(r.x, r.y, r.w, r.h))
    local z = v.zoom
    do
      local cx0, cy0 = uvToCanvas(v, 0, 0)
      local cx1, cy1 = uvToCanvas(v, tw, th)
      local ax, ay = max(floor(cx0), r.x), max(floor(cy0), r.y)
      local bx, by = min(floor(cx1), r.x + r.w), min(floor(cy1), r.y + r.h)
      if bx > ax and by > ay then checkerRect(gc, ax, ay, bx, by, 8 * z, floor(cx0), floor(cy0)) end
    end
    for ty = -1, 1 do
      for tx = -1, 1 do
        local x, y = uvToCanvas(v, tx * tw, ty * th)
        local dst = RY(floor(x), floor(y), floor(tw * z + 0.5), floor(th * z + 0.5))
        local center = tx == 0 and ty == 0
        local ok = pcall(function() gc.opacity = center and 255 or 60 end)
        if center or ok then gc:drawImage(tex.img, RX(0, 0, tw, th), dst) end
      end
    end
    pcall(function() gc.opacity = 255 end)
    local x0, y0 = uvToCanvas(v, 0, 0)
    if z >= 8 then
      gc.color = COL.pixGrid; gc.strokeWidth = 1
      gc:beginPath()
      for i = 0, tw do local x = floor(x0 + i * z) + 0.5; gc:moveTo(x, y0); gc:lineTo(x, y0 + th * z) end
      for j = 0, th do local y = floor(y0 + j * z) + 0.5; gc:moveTo(x0, y); gc:lineTo(x0 + tw * z, y) end
      gc:stroke()
    end
    gc.color = COL.texBorder
    gc:strokeRect(RX(floor(x0) - 1, floor(y0) - 1, floor(tw * z + 0.5) + 2, floor(th * z + 0.5) + 2))
    local mesh = st.mesh
    local tf = targetFaces()
    local function polyPath(f)
      gc:beginPath()
      for k, t in ipairs(f.uv) do
        local x, y = uvToCanvas(v, t[1], t[2])
        if k == 1 then gc:moveTo(x, y) else gc:lineTo(x, y) end
      end
      gc:closePath()
    end
    gc.strokeWidth = 1

    local segs, ns = SEG, 0
    local seen = uvEdgeSeen
    for k in pairs(seen) do seen[k] = nil end
    for fi, f in ipairs(mesh.faces) do
      if not tf[fi] and uvVisible(fi) then
        local n = #f.uv
        for k = 1, n do
          local a, b = f.uv[k], f.uv[k % n + 1]
          local ka, kb = a[1] .. "," .. a[2], b[1] .. "," .. b[2]
          local key = ka < kb and ka .. ";" .. kb or kb .. ";" .. ka
          if not seen[key] then
            seen[key] = true
            local x1, y1 = uvToCanvas(v, a[1], a[2])
            local x2, y2 = uvToCanvas(v, b[1], b[2])
            segs[ns + 1], segs[ns + 2], segs[ns + 3], segs[ns + 4] = x1, y1, x2, y2; ns = ns + 4
          end
        end
      end
    end
    drawAnts(gc, segs, ns, COL.antsDimA, COL.antsDimB)
    ns = 0
    for fi, f in ipairs(mesh.faces) do
      if tf[fi] then
        gc.color = COL.selShade; polyPath(f); gc:fill()
        local n = #f.uv
        for k = 1, n do
          local a, b = f.uv[k], f.uv[k % n + 1]
          local x1, y1 = uvToCanvas(v, a[1], a[2])
          local x2, y2 = uvToCanvas(v, b[1], b[2])
          segs[ns + 1], segs[ns + 2], segs[ns + 3], segs[ns + 4] = x1, y1, x2, y2; ns = ns + 4
        end
      end
    end
    drawAnts(gc, segs, ns)

    if st.mode == "face" then
      for fi in pairs(tf) do
        local f = mesh.faces[fi]
        if f then
          for _, t in ipairs(f.uv) do
            local x, y = uvToCanvas(v, t[1], t[2])
            handleBox(gc, x, y, 5)
          end
        end
      end
    end
    if st.mode ~= "face" then
      for fi, f in ipairs(mesh.faces) do
        for k, t in ipairs(f.uv) do
          local x, y = uvToCanvas(v, t[1], t[2])
          if st.uvSel[fi .. ":" .. k] then handleBox(gc, x, y, 5)
          elseif st.selV[f.v[k]] then gc.color = COL.vert; gc:fillRect(RX(floor(x) - 1, floor(y) - 1, 3, 3)) end
        end
      end
    end
  end

  local function touchpadOn() return PLUGIN.preferences.touchpad == true end

  local function snapOn() return PLUGIN.preferences.snap ~= false end
  local function snapping(ev)
    local on = snapOn()
    if ev and ev.ctrlKey then on = not on end
    return on
  end

  local GRID_SHOWN = 16
  local function gridText() return string.format("Grid %g", st.grid * GRID_SHOWN) end
  local function modeButtons(r)
    local x, y = r.x + 6, r.y + 6
    local uvW = st.uvBtnW or 56
    local toolW = st.toolsBtnW or 44
    local toolButton = {mode="tools",x=x,y=y,w=toolW,h=MODE_BTN_H,text="Tools"}
    x = x + toolW + 4

    local mw = st.modeBtnW or 70
    local list0 = { mode = "objmode", x = x, y = y, w = mw, h = MODE_BTN_H, text = st.objMode and "Object Mode" or "Edit Mode" }
    x = x + mw + 4
    local list = { toolButton, list0, { mode = "vertex", x = x, y = y, w = MODE_BTN_W, h = MODE_BTN_H },
      { mode = "edge", x = x + MODE_BTN_W - 1, y = y, w = MODE_BTN_W, h = MODE_BTN_H },
      { mode = "face", x = x + 2 * (MODE_BTN_W - 1), y = y, w = MODE_BTN_W, h = MODE_BTN_H },
      { mode = "uvwin", x = x + 3 * MODE_BTN_W + 2, y = y, w = uvW, h = MODE_BTN_H, text = "UV Editing" } }
    local nx = x + 3 * MODE_BTN_W + 2 + uvW + 4
    list[#list + 1] = { mode = "snap", x = nx, y = y, w = SNAP_BTN_W, h = MODE_BTN_H }
    nx = nx + SNAP_BTN_W - 1
    local gw = st.gridBtnW or 70
    list[#list + 1] = { mode = "grid", x = nx, y = y, w = gw, h = MODE_BTN_H }

    nx = nx + gw + 4

    list[#list + 1] = { mode = "mirA", x = nx, y = y, w = MIR_BTN_W, h = MODE_BTN_H, themeIcon = "horizontal_symmetry" }
    nx = nx + MIR_BTN_W - 1
    list[#list + 1] = { mode = "mirZ", x = nx, y = y, w = MIR_BTN_W, h = MODE_BTN_H, themeIcon = "vertical_symmetry" }
    nx = nx + MIR_BTN_W - 1
    local ow = st.mirOffW or 80
    list[#list + 1] = { mode = "miroff", x = nx, y = y, w = ow, h = MODE_BTN_H }
    local leftEnd = nx + ow

    local fx = r.x + r.w - 6 - MODE_BTN_W
    local tw, text = st.touchBtnW or 100, TOUCH_TEXT
    local tx = fx - 4 - tw
    if tx < leftEnd + 8 then tw, text = MODE_BTN_W, nil; tx = fx - 4 - tw end
    list[#list + 1] = { mode = "touchpad", x = tx, y = y, w = tw, h = MODE_BTN_H, text = text, withIcon = true }
    list[#list + 1] = { mode = "fullscreen", x = fx, y = y, w = MODE_BTN_W, h = MODE_BTN_H }
    return list
  end
  local function modeButtonAt(x, y)
    local r = st.rectOf[st.cur]
    if not r or r.view.kind ~= "persp" then return nil end
    for _, b in ipairs(modeButtons(r)) do
      if x >= b.x and y >= b.y and x < b.x + b.w and y < b.y + b.h then return b.mode, b end
    end
  end

  local function setGrid(g)
    g = tonumber(g)
    if not g or g ~= g or g <= 0 then return end
    g = max(1 / GRID_SHOWN, min(16, g))
    st.grid = g
    PLUGIN.preferences.grid = g
    say(string.format("Grid %g (1 = 1/16 unit)", g * GRID_SHOWN))
  end

  function MR.offText()
    local m = MR.state()
    return string.format("%s offset %g", m.last:upper(), core.clean(m.off[m.last] * GRID_SHOWN))
  end
  function MR.setOff(x)
    x = tonumber(x)
    if not x or x ~= x then return end
    local m = MR.state()
    m.off[m.last] = core.clean(max(-1000, min(1000, x)))
    MR.save()
    st.msg = MR.offText()
    invalidate(); repaint()
  end
  function MR.click(which)
    local m = MR.state()
    if which == "a" then
      if m.a == nil then m.a = "x" elseif m.a == "x" then m.a = "y" else m.a = nil end
      if m.a then m.last = m.a elseif m.z then m.last = "z" end
    else
      m.z = not m.z
      if m.z then m.last = "z" elseif m.a then m.last = m.a end
    end
    MR.save()
    local names = {}
    if m.a then names[#names + 1] = m.a:upper() end
    if m.z then names[#names + 1] = "Z" end
    say(#names > 0 and ("Mirror " .. table.concat(names, " + ") .. ": modeling and painting are mirrored")
      or "Mirror off")
    invalidate(); repaint()
  end
  function MR.openEntry()
    local m = MR.state()
    local d = Dialog { title = "Mirror offset" }
    d:number { id = "o", label = m.last:upper() .. " offset", text = string.format("%g", core.clean(m.off[m.last] * GRID_SHOWN)), decimals = 2 }
    d:label { text = "1 = 1/16 of a unit (one texture pixel at the default size)" }
    d:button { id = "ok", text = "&OK", focus = true }
    d:button { id = "cancel", text = "&Cancel" }
    d:show()
    if d.data.ok and tonumber(d.data.o) then MR.setOff(tonumber(d.data.o) / GRID_SHOWN) end
  end
  local function openGridEntry()
    local d = Dialog { title = "Grid size" }
    d:number { id = "g", label = "Grid size", text = string.format("%g", st.grid * GRID_SHOWN), decimals = 2 }
    d:label { text = "1 = 1/16 of a unit (one texture pixel at the default size)" }
    d:button { id = "ok", text = "&OK", focus = true }
    d:button { id = "cancel", text = "&Cancel" }
    d:show()
    if d.data.ok and tonumber(d.data.g) then setGrid(tonumber(d.data.g) / GRID_SHOWN) end
  end

  local function brushMask()
    local br, key
    pcall(function()
      br = (POLYPRITE_TEST and POLYPRITE_TEST.brush) or app.brush
      if br.type == BrushType.IMAGE and br.image then
        local img = br.image
        key = "img:" .. img.width .. "x" .. img.height .. ":" .. br.center.x .. "," .. br.center.y .. ":"
          .. tostring(img.colorMode) .. ":" .. img.bytes
      else
        key = tostring(br.type) .. ":" .. br.size .. ":" .. tostring(br.angle)
      end
    end)
    key = key or "default"
    if key == maskKey and maskCached then return maskCached end
    local m = { ox = {}, oy = {}, n = 0 }
    local seen = {}
    local function add(x, y)
      local k = x * 4096 + y
      if seen[k] then return false end
      seen[k] = true
      m.n = m.n + 1
      m.ox[m.n], m.oy[m.n] = x, y
      return true
    end
    pcall(function()
      if br and br.type == BrushType.IMAGE and br.image then
        local img, c, cm = br.image, br.center, br.image.colorMode
        local pc = app.pixelColor
        local spr = doc.spr
        m.raw, m.rgba, m.mode = {}, {}, cm
        for it in img:pixels() do
          local px = it()
          local a, rgba
          if cm == ColorMode.RGB then a, rgba = pc.rgbaA(px), px
          elseif cm == ColorMode.GRAY then
            a = pc.grayaA(px)
            local g = pc.grayaV(px)
            rgba = pc.rgba(g, g, g, a)
          else
            a = (px == ((spr and spr.transparentColor) or 0)) and 0 or 255
            local ok, col = pcall(function() return spr.palettes[1]:getColor(px) end)
            rgba = ok and col.rgbaPixel or 0
          end
          if a > 0 and add(it.x - c.x, it.y - c.y) then m.raw[m.n], m.rgba[m.n] = px, rgba end
        end
      elseif br then
        local n = max(1, min(64, br.size))
        if br.type == BrushType.LINE then
          local ang = math.rad(br.angle or 0)
          local ca, sa = math.cos(ang), math.sin(ang)
          for i = 0, n - 1 do
            local t = i - (n - 1) / 2
            add(floor(t * ca + 0.5), floor(-t * sa + 0.5))
          end
        else
          local circle = br.type == BrushType.CIRCLE
          local r0 = -floor((n - 1) / 2)
          local rr = (n / 2) ^ 2
          for oy = 0, n - 1 do
            for ox = 0, n - 1 do
              local dx, dy = ox - (n - 1) / 2, oy - (n - 1) / 2
              if not circle or n <= 2 or dx * dx + dy * dy <= rr then add(r0 + ox, r0 + oy) end
            end
          end
        end
      end
    end)
    if m.n == 0 then m.n, m.ox[1], m.oy[1], m.raw, m.rgba = 1, 0, 0, nil, nil end
    local ext = 1
    for i = 1, m.n do ext = max(ext, abs(m.ox[i]) * 2 + 1, abs(m.oy[i]) * 2 + 1) end
    m.extent = ext
    maskKey, maskCached = key, m
    return m
  end

  local function previewColor(rgba)
    local c = previewColors[rgba]
    if not c then
      local pc = app.pixelColor
      c = Color { r = pc.rgbaR(rgba), g = pc.rgbaG(rgba), b = pc.rgbaB(rgba), a = pc.rgbaA(rgba) }
      previewColors[rgba] = c
    end
    return c
  end
  local function drawBrushPreview(gc, v, id)
    if st.alt or st.mouseWin ~= id or not st.mx then return end
    local d = st.drag
    if d and d.type ~= "paint" then return end
    local act = toolAction()
    if act ~= "paint" and act ~= "erase" then return end
    local tex = getTex()
    local tw, th = tex.w, tex.h
    local m = brushMask()
    local erase = act == "erase" or aseToolId() == "blur"
    local plain = erase and COL.previewErase or app.fgColor
    local colored = m.rgba and not erase
    if v.kind == "uv" then
      if not v.rect then return end
      local u, w = canvasToUV(v, st.mx, st.my)
      local cu, cw = floor(u), floor(w)
      local z = v.zoom
      local size = max(1, floor(z + 0.5))
      if not colored then gc.color = plain end
      for i = 1, m.n do
        local x, y = uvToCanvas(v, cu + m.ox[i], cw + m.oy[i])
        if colored then gc.color = previewColor(m.rgba[i]) end
        gc:fillRect(RX(floor(x), floor(y), size, size))
      end
      return
    end
    local b, s = v.buf, v.scale
    if not b or not s then return end
    local W, H = b.w, b.h
    local px, py = floor((st.mx - v.ox) / s), floor((st.my - v.oy) / s)
    if px < 0 or py < 0 or px >= W or py >= H then return end
    local fid, ti = b.fid, b.ti
    local i0 = py * W + px + 1
    if fid[i0] <= 0 then return end
    local t0 = ti[i0] - 1
    local cx, cy = t0 % tw, t0 // tw

    local run = 1
    for dir = -1, 1, 2 do
      local x = px + dir
      while x >= 0 and x < W and fid[py * W + x + 1] > 0 and ti[py * W + x + 1] == t0 and run < 64 do run = run + 1; x = x + dir end
      local y = py + dir
      while y >= 0 and y < H and fid[y * W + px + 1] > 0 and ti[y * W + px + 1] == t0 and run < 64 do run = run + 1; y = y + dir end
    end
    MR.previewStamp(gc, v, m, px, py, BR.list(v, st.mx, st.my, fid[i0], cx, cy, m), run, colored, plain)

    if MR.on() then
      for _, mt in ipairs(MR.paintTexels(v, st.mx, st.my, fid[i0], cx, cy) or {}) do
        local sx, sy = core.project(v.rcam, mt[4])
        if sx then
          local hu, hv = core.uvAtPoint(st.mesh, mt[3], mt[4])
          MR.previewStamp(gc, v, m, floor(sx), floor(sy), BR.list(v, nil, nil, mt[3], mt[1], mt[2], m, hu, hv),
            run, colored, plain)
        end
      end
    end
  end

  function MR.previewStamp(gc, v, m, px, py, cnt, run, colored, plain)
    local b, s = v.buf, v.scale
    local W, H = b.w, b.h
    if px < 0 or py < 0 or px >= W or py >= H then return end
    local fid, ti = b.fid, b.ti
    local tex = getTex()
    local tw, th = tex.w, tex.h

    local set = previewSet
    for k = 1, previewN do set[previewKeys[k]] = nil end
    previewN = 0
    local bidx, bk = BR.idx, BR.k
    for i = 1, cnt do
      local key = bidx[i]
      if not set[key] then set[key] = bk[i]; previewN = previewN + 1; previewKeys[previewN] = key end
    end

    local R = (m.extent // 2 + 2) * run + 2
    local x0, x1, y0, y1 = max(0, px - R), min(W - 1, px + R), max(0, py - R), min(H - 1, py + R)
    local bx0, bx1, by0, by1
    while true do
      bx0, bx1, by0, by1 = W, -1, H, -1
      for y = y0, y1 do
        local row = y * W + 1
        for x = x0, x1 do
          local i = row + x
          if fid[i] > 0 and set[ti[i]] then
            if x < bx0 then bx0 = x end
            if x > bx1 then bx1 = x end
            if y < by0 then by0 = y end
            by1 = y
          end
        end
      end
      if bx1 < 0 then return end
      local grow = false
      if bx0 == x0 and x0 > 0 then x0 = max(0, x0 - R); grow = true end
      if bx1 == x1 and x1 < W - 1 then x1 = min(W - 1, x1 + R); grow = true end
      if by0 == y0 and y0 > 0 then y0 = max(0, y0 - R); grow = true end
      if by1 == y1 and y1 < H - 1 then y1 = min(H - 1, y1 + R); grow = true end
      if not grow then break end
      R = R * 2
    end
    if not colored then gc.color = plain end
    for y = by0, by1 do
      local row = y * W
      local x, xe = bx0, bx1
      while x <= xe do
        local i = row + x + 1
        local k = fid[i] > 0 and set[ti[i]]
        if k then
          local c = colored and m.rgba[k] or 0
          local x2 = x
          while x2 + 1 <= xe do
            local j = row + x2 + 2
            local k2 = fid[j] > 0 and set[ti[j]]
            if not k2 or (colored and m.rgba[k2] ~= c) then break end
            x2 = x2 + 1
          end
          if colored then gc.color = previewColor(c) end
          gc:fillRect(RX(v.ox + x * s, v.oy + y * s, (x2 - x + 1) * s, s))
          x = x2 + 1
        else
          x = x + 1
        end
      end
    end
  end

  local ACTION_NAMES = { paint = "Paint", erase = "Erase", pick = "Pick color", fill = "Fill",
    pan = "Pan", zoom = "Zoom", model = "Model" }

  local function paintView(id, ev)
    local bench = st.bench
    local tP0 = bench and os.clock()
    local gc = ev.context
    local W, H = gc.width, gc.height
    gc.antialias = false
    local hasStatus = statusOwner() == id
    local HB = H - (hasStatus and STATUS_H or 0)

    gc.color = COL.frameDark; gc:fillRect(RX(0, 0, W, HB))
    gc.color = COL.frameLight; gc:fillRect(RX(1, 1, W - 2, HB - 2))
    gc.color = COL.frameDark; gc:fillRect(RX(2, 2, W - 4, HB - 4))
    local B = 3
    local r = { view = V[id], id = id, x = B, y = B, w = max(8, W - 2 * B), h = max(8, HB - 2 * B) }
    st.rectOf[id] = r
    local v = r.view
    local tR0 = bench and os.clock()
    ensureRender(r)
    if bench and id == "persp" then
      local tr = os.clock() - tR0
      bench.render = bench.render + tr; bench.gcW, bench.gcH = W, H
      bench.scales = bench.scales or {}
      local s = r.view.scale or 0
      bench.scales[s] = (bench.scales[s] or 0) + 1
      bench.fr = { render = tr, scale = s }
    end
    gc:save()
    gc:beginPath(); gc:rect(RX(r.x, r.y, r.w, r.h)); gc:clip()
    if v.kind == "uv" then
      drawUV(gc, v, r)
    else
      if v.kind == "ortho" then drawStageOrtho(gc, v, r) else drawStage3D(gc, v, r); MR.drawFloor(gc, v) end
      local s = v.scale
      local bw = v.buf.w
      for _, sp in ipairs(v.buf.strips or {}) do
        local sh = sp.y1 - sp.y0 + 1
        gc:drawImage(sp.img, RX(0, 0, bw, sh), RY(r.x, r.y + sp.y0 * s, bw * s, sh * s))
      end
      MR.draw(gc, v)
      drawMeshOverlay(gc, v)
      Cursor.draw(gc, v)
      Cursor.drawObjectOrigin(gc,v)
    end
    drawBrushPreview(gc, v, id)
    local d = st.drag
    if d and d.view == v and (d.type == "box" or d.type == "uvbox") and d.x1 then
      antsRect(gc, min(d.x0, d.x1), min(d.y0, d.y1), max(d.x0, d.x1), max(d.y0, d.y1))
    end

    if v.kind == "persp" then
      st.toolsBtnW = gc:measureText("Tools").width + 14
      st.uvBtnW = gc:measureText("UV Editing").width + 10
      st.modeBtnW = max(gc:measureText("Object Mode").width, gc:measureText("Edit Mode").width) + 10
      st.gridBtnW = gc:measureText(gridText()).width + 2 * GRID_ARROW + 8
      local ti = ICONS.touchpad and ICONS.touchpad.white
      st.touchBtnW = 4 + (ti and ti.width or 0) + 4 + gc:measureText(TOUCH_TEXT).width + 6
      st.mirOffW = max(gc:measureText(MR.offText()).width, gc:measureText("X offset -00").width) + 2 * GRID_ARROW + 8
      for _, b in ipairs(modeButtons(r)) do
        local on
        if b.mode == "touchpad" then on = touchpadOn()
        elseif b.mode == "uvwin" then on = wins.uv ~= nil
        elseif b.mode == "snap" then on = snapOn()
        elseif b.mode == "grid" or b.mode == "miroff" then on = false
        elseif b.mode == "mirA" then on = MR.state().a ~= nil
        elseif b.mode == "mirZ" then on = MR.state().z
        elseif b.mode == "fullscreen" then on = viewPrefs().full
        elseif b.mode == "tools" then on = st.context and st.context.title == "Tools"
        elseif b.mode == "objmode" then on = false
        elseif (b.mode == "vertex" or b.mode == "edge" or b.mode == "face") and st.objMode then on = false
        else on = st.mode == b.mode end

        local themed = pcall(function()
          gc:drawThemeRect(on and "buttonset_item_pushed" or "buttonset_item_normal", RX(b.x, b.y, b.w, b.h))
        end)
        if not themed then
          gc.color = COL.btnBorder
          gc:fillRect(RX(b.x, b.y, b.w, b.h - 1))
          gc.color = on and COL.btnPushed or COL.btnFace
          gc:fillRect(RX(b.x + 1, b.y + 1, b.w - 2, b.h - 4))
        end
        local icons = ICONS[b.mode]
        local icon = icons and (on and (icons.pushed or icons.white) or (icons.normal or icons.black))
        if b.mode == "grid" or b.mode == "miroff" then
          gc.color = COL.btnText
          local text = b.mode == "grid" and gridText() or MR.offText()
          local tw = gc:measureText(text).width
          gc:fillText(text, b.x + floor((b.w - tw) / 2), b.y + 3)
          local cy = b.y + floor((b.h - 2) / 2)
          local ax = b.x + 3
          gc:beginPath(); gc:moveTo(ax + 4, cy - 3); gc:lineTo(ax, cy); gc:lineTo(ax + 4, cy + 3); gc:closePath(); gc:fill()
          ax = b.x + b.w - 4
          gc:beginPath(); gc:moveTo(ax - 4, cy - 3); gc:lineTo(ax, cy); gc:lineTo(ax - 4, cy + 3); gc:closePath(); gc:fill()
        elseif b.text and b.withIcon then
          local ix = b.x + 4
          if icon then
            local ih = min(icon.height, b.h - 5)
            local sy = (icon.height - ih) // 2
            gc:drawImage(icon, RX(0, sy, icon.width, ih),
              RY(ix, b.y + max(2, floor((b.h - 2 - ih) / 2)), icon.width, ih))
            ix = ix + icon.width + 4
          end
          gc.color = on and COL.btnTextOn or COL.btnText
          gc:fillText(b.text, ix, b.y + 3)
        elseif b.text then
          gc.color = on and COL.btnTextOn or COL.btnText
          local tw = gc:measureText(b.text).width
          gc:fillText(b.text, b.x + floor((b.w - tw) / 2), b.y + 3)
        elseif b.themeIcon and pcall(function() gc:drawThemeImage(b.themeIcon, Point(b.x + (b.w - 13) // 2, b.y + 1)) end) then
        elseif icon then
          gc:drawImage(icon, RX(0, 0, icon.width, icon.height),
            RY(b.x + floor((b.w - icon.width) / 2), b.y + floor((b.h - 2 - icon.height) / 2), icon.width, icon.height))
        end
      end
      gc.color = COL.viewName
      gc:fillText((v.viewName or "User") .. (v.ortho and " Ortho" or " Persp") .. (st.xray and "  X-ray" or ""), r.x + 6, r.y + 6 + MODE_BTN_H + 5)
      Cursor.objectInfo(gc,r,r.y+6+MODE_BTN_H+16)
    elseif v.kind == "ortho" then
      local function an(a) local s = (a[1] + a[2] + a[3]) > 0 and "+" or "-"; return s .. (abs(a[1]) > 0.5 and "X" or abs(a[2]) > 0.5 and "Y" or "Z") end
      gc.color = COL.viewName
      gc:fillText(an(v.R) .. " " .. an(v.U), r.x + 4, r.y + 3)
    end
    gc:restore()
    if st.alt and altPicks() and st.mouseWin == id and st.mx then
      local ok = pcall(function() gc:drawThemeImage("cursor_eyedropper", Point(floor(st.mx), floor(st.my) - 15)) end)
      if not ok then
        gc.color = COL.antsA
        gc:beginPath(); gc:moveTo(st.mx, st.my); gc:lineTo(st.mx + 8, st.my - 8); gc:stroke()
        gc:fillRect(RX(floor(st.mx) + 7, floor(st.my) - 11, 4, 4))
      end
    end
    if hasStatus then
      gc.color = COL.status
      gc:fillRect(RX(0, H - STATUS_H, W, STATUS_H))
      local act = toolAction()
      local what = ACTION_NAMES[act]
      if act == "model" then what = (st.objMode and "Object: " or "Edit: ") .. st.xform end
      local nsel = st.mode == "face" and (count(st.selF) .. " faces") or (count(st.selV) .. " verts")
      gc.color = COL.statusKey
      gc:fillText(what, 6, H - STATUS_H + 2)
      gc.color = COL.statusText
      local text = st.msg or string.format("%s | sel %s | V %d F %d | grid %g | Tab: %s",
        st.objMode and "Object Mode" or (st.mode .. " select"), nsel, #st.mesh.verts, #st.mesh.faces, st.grid * GRID_SHOWN,
        st.objMode and "edit" or "object mode")
      gc:fillText(text, 6 + gc:measureText(what).width + 10, H - STATUS_H + 2)
    end
    Cursor.drawPie(gc, id, W, HB)
    Cursor.drawContext(gc,id,W,HB)
    if bench and id == "persp" then
      local now = os.clock()
      bench.lua = bench.lua + (now - tP0)
      bench.paints = bench.paints + 1

      local fr = bench.fr or {}
      bench.fr = nil
      fr.lua = now - tP0
      fr.mem = collectgarbage("count")
      if bench.last then fr.dt = now - bench.last; bench.frames[#bench.frames + 1] = fr end
      bench.last = now
    end
  end

  local function pickFace(v, x, y)
    if v.kind == "uv" or not v.buf then return nil end
    if st.xray and v.ocam then
      local best, bd
      for fi, f in ipairs(st.mesh.faces) do
        local pts, cx, cy, ok = {}, 0, 0, true
        for k, vi in ipairs(f.v) do
          local sx, sy = toCanvas(v, st.mesh.verts[vi])
          if not sx then ok = false; break end
          pts[k] = { sx, sy }; cx, cy = cx + sx, cy + sy
        end
        if ok and isEditable(fi) and pointInPoly(x, y, pts) then
          local d = (cx / #pts - x) ^ 2 + (cy / #pts - y) ^ 2
          if not bd or d < bd then best, bd = fi, d end
        end
      end
      return best
    end
    local s = v.scale
    local px, py = floor((x - v.ox) / s), floor((y - v.oy) / s)
    local b = v.buf
    if px < 0 or py < 0 or px >= b.w or py >= b.h then return nil end
    local fi = b.fid[py * b.w + px + 1]
    if fi and fi > 0 and isEditable(fi) then return fi end
  end

  local function pickVertex(v, x, y, frontOnly)
    local best, bd, pts = nil, 9 * 9, {}
    for i, p in ipairs(st.mesh.verts) do
      if vertexVisible(v, p) then
        local sx, sy, iz = toCanvas(v, p)
        if sx then
          pts[i] = { sx, sy, iz }
          local d = (sx - x) ^ 2 + (sy - y) ^ 2
          if d < bd - 1e-6 or (best and abs(d - bd) <= 1e-6 and iz > pts[best][3]) then bd, best = d, i end
        end
      end
    end
    if not best then return nil end
    local set = {}
    if v.kind == "persp" then set[best] = true; return set end
    local bx, by = pts[best][1], pts[best][2]
    local front, fz = best, pts[best][3]
    for i, q in pairs(pts) do
      if (q[1] - bx) ^ 2 + (q[2] - by) ^ 2 < 2.5 then
        set[i] = true
        if q[3] > fz then front, fz = i, q[3] end
      end
    end
    if frontOnly then return { [front] = true } end
    return set
  end

  local function pickEdge(v, x, y)
    local mesh = st.mesh
    local evs = (not st.objMode and st.editObjs) and editableVerts() or nil
    local K = 1 << 26
    local seen = {}
    local ba, bb, bp, bd = nil, nil, nil, 6 * 6
    local function try(a, b)
      local key = a < b and a * K + b or b * K + a
      if seen[key] then return end
      seen[key] = true
      if evs and not (evs[a] and evs[b]) then return end
      local pa, pb = mesh.verts[a], mesh.verts[b]
      if not pa or not pb then return end
      local x1, y1 = toCanvas(v, pa)
      local x2, y2 = toCanvas(v, pb)
      if not x1 or not x2 then return end
      local dx, dy = x2 - x1, y2 - y1
      local l2 = dx * dx + dy * dy
      local t = l2 > 0 and max(0, min(1, ((x - x1) * dx + (y - y1) * dy) / l2)) or 0
      local d = (x1 + dx * t - x) ^ 2 + (y1 + dy * t - y) ^ 2
      if d < bd then
        local p = { pa[1] + (pb[1] - pa[1]) * t, pa[2] + (pb[2] - pa[2]) * t, pa[3] + (pb[3] - pa[3]) * t }
        if vertexVisible(v, p) then ba, bb, bp, bd = a, b, p, d end
      end
    end
    for fi, f in ipairs(mesh.faces) do
      if isEditable(fi) then
        local fv, n = f.v, #f.v
        for k = 1, n do try(fv[k], fv[k % n + 1]) end
      end
    end
    for _, e in ipairs(mesh.edges or {}) do try(e[1], e[2]) end
    return ba, bb, bp
  end

  local function hitTest(v, x, y, alt)
    if st.mode == "vertex" then return pickVertex(v, x, y, alt) end
    if st.mode == "edge" then
      local a, b = pickEdge(v, x, y)
      if a then return { [a] = true, [b] = true } end
      return nil
    end
    local fi = pickFace(v, x, y)
    if fi then return { [fi] = true } end
  end

  local function selSet() return st.mode ~= "face" and st.selV or st.selF end
  local function anySelectedIn(set)
    local cur = selSet()
    for k in pairs(set) do if cur[k] then return true end end
    return false
  end
  local function applyClickSelection(hit, shift)
    local cur = selSet()
    if shift then
      local allSel = true
      for k in pairs(hit) do if not cur[k] then allSel = false end end
      for k in pairs(hit) do cur[k] = (not allSel) or nil end
    else
      if st.mode ~= "face" then st.selV = {} else st.selF = {} end
      cur = selSet()
      for k in pairs(hit) do cur[k] = true end
    end
    st.uvSel = {}
  end

  local function nearestAxis(d, skip)
    local best, bv = nil, -1
    for i = 1, 3 do
      if i ~= skip and abs(d[i]) > bv then bv, best = abs(d[i]), i end
    end
    local a = { 0, 0, 0 }
    a[best] = d[best] >= 0 and 1 or -1
    return a, best
  end
  local function camAxes()
    local cam = V.persp.ocam or core.makeCam(V.persp, 400, 300, 1)
    local F, fi = nearestAxis(cam.F)
    local R, ri = nearestAxis(cam.R, fi)
    local U = nearestAxis(cam.U, fi)
    if U[ri] ~= 0 then U = nearestAxis(cam.U, ri) end
    return R, U, F
  end

  local function needSel()
    if next(selSet()) == nil then say("Select something first"); return false end
    return true
  end

  local function selectFaces(fset)
    st.selF, st.selV = {}, {}
    for fi in pairs(fset) do
      st.selF[fi] = true
      for _, vi in ipairs(st.mesh.faces[fi].v) do st.selV[vi] = true end
    end
    st.uvSel = {}
  end

  local function addPrimitive(kind)
    pushUndo()
    local tw, th = texSize()
    local faces = core.addPrimitive(st.mesh, kind, 1, st.sides, st.cursor)
    core.autoUV(st.mesh, faces, st.pxPerUnit, tw, th)
    local set = {}
    for _, fi in ipairs(faces) do set[fi] = true end
    if not st.objMode and st.editObjs then
      local id = (st.activeObj and st.editObjs[st.activeObj]) and st.activeObj or next(st.editObjs)
      for _, fi in ipairs(faces) do st.mesh.faces[fi].obj = id end
    else
      local id = core.newObject(st.mesh, faces, kind)
      core.setObjectOrigin(st.mesh,id,st.cursor)
      if st.objMode then st.activeObj = id end
    end
    selectFaces(set)
    say("Added " .. kind)
    changed()
  end

  local function opExtrude()
    if st.objMode then return say("Extrude works in Edit Mode (Tab)") end
    local tf = targetFaces()
    if next(tf) == nil then return say("Extrude: select faces") end
    pushUndo()
    local tw, th = texSize()

    tf = copySet(tf)
    local mf = MR.faces(tf)
    if next(mf) and MR.touch(tf, mf) then
      for fi in pairs(mf) do tf[fi] = true end
      mf = {}
    end
    if next(mf) then core.extrude(st.mesh, mf, st.grid, st.pxPerUnit, tw, th) end
    local cap = core.extrude(st.mesh, tf, st.grid, st.pxPerUnit, tw, th)
    if st.mode ~= "face" then st.selV = cap end
    say("Extruded — drag to move")
    changed()
  end

  local finishEditTool
  local function previewEditTool(d, amount, depth)
    st.mesh=core.clone(d.snap); st.selV=copySet(d.selV); st.selF=copySet(d.selF); st.uvSel={}
    d.noBoundary,d.bevelBlocked=false,false
    if amount <= 0 then d.amount,d.depth=0,0; st.msg=d.label .. " 0.000"; changed(); return end
    if not d.started then d.started=true; pushUndoSnap(d.snap) end
    local tw,th=texSize(); local selected
    if d.kind=="bevelEdge" then
      selected=core.bevelEdges(st.mesh,d.edges,amount,st.pxPerUnit,tw,th,d.segments)
      st.selV,st.selF=selected,{}
    elseif d.kind=="bevelVertex" then
      local caps, created
      selected,caps,created=core.bevelVertices(st.mesh,d.vertices,amount,st.pxPerUnit,tw,th)
      if not created then
        d.amount,d.bevelBlocked=amount,true
        say("Vertex bevel: no valid corner cut at this width")
        changed()
        return
      end
      if st.mode=="face" then
        local faces=copySet(d.selF)
        for _,fi in ipairs(caps) do faces[fi]=true end
        selectFaces(faces)
      else
        st.selV,st.selF=selected,{}
      end
    else
      local _,created = core.insetFaces(st.mesh,d.faces,amount,st.pxPerUnit,tw,th,depth,d.individual)
      if not created then
        d.amount,d.depth,d.noBoundary=amount,depth,true
        say("Inset: closed region has no border. Press I for Individual.")
        changed()
        return
      end
      selectFaces(d.faces)
    end
    d.amount,d.depth=amount,depth or 0
    st.msg=string.format("%s %.4f%s  |  move mouse; click/Enter confirm; right-click/Esc cancel%s",d.label,amount,
      (depth and depth~=0) and string.format("  depth %.4f",depth) or "",
      d.kind=="bevelEdge" and ("  |  segments "..d.segments.." (wheel)") or (d.kind=="inset" and (d.individual and "  |  Individual on (I)" or "  |  Individual off (I)") or ""))
    changed()
  end

  finishEditTool=function(cancel)
    local d=st.drag
    if not d or (d.type~="bevel" and d.type~="inset") then return end
    st.drag=nil
    if cancel or not d.started or d.noBoundary or d.bevelBlocked or d.amount<=0 then
      st.mesh=core.clone(d.snap); st.selV=copySet(d.selV); st.selF=copySet(d.selF); st.uvSel={}
      st.dirtyModel=d.wasDirty
      local message=d.label.." unchanged"
      if cancel then message=d.label.." cancelled"
      elseif d.noBoundary then message="Inset: select a region with a border or use Individual"
      elseif d.bevelBlocked then message="Vertex bevel unchanged: no valid cut at this width" end
      say(message)
      changed()
    else
      st.dirtyModel=true
      say(d.label.." applied")
      changed()
    end
  end

  local function startBevel(vertices)
    if st.objMode then return say("Bevel works in Edit Mode (Tab)") end
    local v=V.persp
    if not v.ocam then return say("Bevel: activate the 3D view first") end
    local vertexSet=copySet(selVerts()); local edges={}
    if vertices then
      if not next(vertexSet) then return say("Vertex bevel: select one or more corners") end
      for vi in pairs(vertexSet) do if not st.mesh.verts[vi] then vertexSet[vi]=nil end end
      if not next(vertexSet) then return say("Vertex bevel: select vertices first") end
    else
      if st.mode=="face" then
        for fi in pairs(st.selF) do local f=st.mesh.faces[fi]; if f then for i=1,#f.v do edges[core.edgeKey(f.v[i],f.v[i%#f.v+1])]=true end end end
      else
        for _,f in ipairs(st.mesh.faces) do for i=1,#f.v do local a,b=f.v[i],f.v[i%#f.v+1]
          if vertexSet[a] and vertexSet[b] then edges[core.edgeKey(a,b)]=true end
        end end
      end
      if not next(edges) then return say("Edge bevel: select one or more edges/faces first") end
    end
    local x,y=st.mx or (v.ox+v.ocam.cx),st.my or (v.oy+v.ocam.cy)
    st.drag={type="bevel",kind=vertices and "bevelVertex" or "bevelEdge",label=vertices and "Vertex bevel" or "Bevel",
      view=v,x0=x,y0=y,snap=core.clone(st.mesh),selV=copySet(st.selV),selF=copySet(st.selF),vertices=vertexSet,edges=edges,
      segments=1,amount=0,depth=0,started=false,wasDirty=st.dirtyModel,
      factor=max(1e-5,(v.dist or 1)/max(100,(v.ocam.h or 300)*1.1))}
    say(st.drag.label.."  |  move mouse to set width"..(not vertices and "; wheel changes segments" or "").."; click/Enter confirm; right-click/Esc cancel")
    repaint()
  end

  local function startInset()
    if st.drag and st.drag.type=="inset" then
      st.drag.individual=not st.drag.individual
      previewEditTool(st.drag,st.drag.amount,st.drag.depth)
      return
    end
    if st.objMode then return say("Inset works in Edit Mode (Tab)") end
    if st.drag then return end
    local faces = targetFaces()
    if not next(faces) then return say("Inset: select at least one complete face") end
    local v=V[st.cur] or V.persp
    if v.kind=="uv" or not v.ocam then v=V.persp end
    if not v.ocam then return say("Inset: activate a modeling view first") end
    local x,y=v.ox+v.ocam.cx,v.oy+v.ocam.cy
    if st.mouseWin and V[st.mouseWin]==v and st.mx and st.my then x,y=st.mx,st.my end
    st.drag={type="inset",kind="inset",label="Inset",view=v,x0=x,y0=y,snap=core.clone(st.mesh),
      selV=copySet(st.selV),selF=copySet(st.selF),faces=copySet(faces),amount=0,depth=0,individual=false,started=false,wasDirty=st.dirtyModel,
      factor=1/max(1,v.ocam.persp and v.ocam.k/max(0.1,v.dist or 1) or v.ocam.k)}
    say("Inset  |  move mouse: thickness; Ctrl+vertical: depth; I: toggle Individual; click/Enter confirm; right-click/Esc cancel")
    repaint()
  end

  local function opDelete()
    if not needSel() then return end
    pushUndo()
    local set = {}
    if st.mode == "face" then set = copySet(st.selF)
    elseif st.mode == "edge" then
      for fi, f in ipairs(st.mesh.faces) do
        local fv, n = f.v, #f.v
        for k = 1, n do
          if st.selV[fv[k]] and st.selV[fv[k % n + 1]] then set[fi] = true; break end
        end
      end
    else
      for fi, f in ipairs(st.mesh.faces) do
        for _, vi in ipairs(f.v) do if st.selV[vi] then set[fi] = true; break end end
      end
    end
    for fi in pairs(MR.faces(set)) do set[fi] = true end

    if st.mode == "vertex" then core.removeEdgesAt(st.mesh, st.selV)
    elseif st.mode == "edge" then
      local keep = {}
      for _, e in ipairs(st.mesh.edges or {}) do
        if not (st.selV[e[1]] and st.selV[e[2]]) then keep[#keep + 1] = e end
      end
      st.mesh.edges = keep
    end
    core.removeFaces(st.mesh, set)
    clearSel()
    changed()
  end

  local function opDuplicate(inPlace)
    local tf = targetFaces()
    if next(tf) == nil then return say("Duplicate: select faces") end
    pushUndo()
    local R = camAxes()
    local off = inPlace and { 0, 0, 0 } or { R[1] * st.grid * 4, R[2] * st.grid * 4, R[3] * st.grid * 4 }
    local origins={}
    if st.objMode then for id in pairs(st.selObj) do origins[id]=core.objectOrigin(st.mesh,id) end end

    local mnew, mverts = {}, {}
    for _, g in ipairs(MR.facesBy(tf)) do
      for fi in pairs(core.duplicate(st.mesh, g[2], core.reflectDir(off, g[1]))) do
        mnew[fi] = true
        for _, vi in ipairs(st.mesh.faces[fi].v) do mverts[vi] = true end
      end
    end
    local new = core.duplicate(st.mesh, tf, off)
    if st.objMode then
      local map = {}
      for fi in pairs(new) do
        local f = st.mesh.faces[fi]
        if not map[f.obj] then
          local id=f.obj
          map[id] = core.newObject(st.mesh, {}, objName(id))
          local p=origins[id]
          if p then core.setObjectOrigin(st.mesh,map[id],{p[1]+off[1],p[2]+off[2],p[3]+off[3]}) end
          local frame=(st.mesh.objFrames or {})[id]
          if frame then core.setObjectFrame(st.mesh,map[id],frame) end
        end
        f.obj = map[f.obj]
      end
      local newActive = map[st.activeObj]
      if newActive then st.activeObj = newActive end
      local mmap = {}
      for fi in pairs(mnew) do
        local f = st.mesh.faces[fi]
        if not mmap[f.obj] then mmap[f.obj] = core.newObject(st.mesh, {}, objName(f.obj)) end
        f.obj = mmap[f.obj]
      end
    end
    st.mirCands = inPlace and next(mverts) and mverts or nil
    selectFaces(new)
    say("Duplicated")
    changed()
  end

  local function opMerge()
    if st.objMode then return say("Merge works in Edit Mode (Tab)") end
    if st.mode == "face" or count(st.selV) < 2 then return say("Merge: select 2+ vertices") end
    pushUndo()
    local lo, hi = core.bounds(st.mesh, st.selV)
    local c = { (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2 }

    local groups = {}
    for _, r in ipairs(MR.on() and MR.refls() or {}) do
      local pts = {}
      for vi in pairs(st.selV) do pts[#pts + 1] = core.reflect(st.mesh.verts[vi], r) end
      groups[#groups + 1] = { pts, core.reflect(c, r) }
    end
    local k = core.mergeVerts(st.mesh, st.selV, c)
    local kp = k and { st.mesh.verts[k][1], st.mesh.verts[k][2], st.mesh.verts[k][3] }
    for _, g in ipairs(groups) do
      local idx = core.vertIndex(st.mesh, editableVerts())
      local atK = kp and core.vertsAt(idx, kp)
      local skip = atK and atK[1]
      local set, n = {}, 0
      for _, p in ipairs(g[1]) do
        for _, vi in ipairs(core.vertsAt(idx, p) or {}) do
          if vi ~= skip and not set[vi] then set[vi] = true; n = n + 1 end
        end
      end
      if n >= 2 then core.mergeVerts(st.mesh, set, g[2]) end
    end
    st.selV, st.selF = {}, {}
    if kp then
      local at = core.vertsAt(core.vertIndex(st.mesh), kp)
      if at then st.selV[at[1]] = true end
    end
    changed()
  end

  local function viewToward()
    local v = st.lastView or st.activeOrtho
    if v.kind == "persp" and v.ocam then return v.ocam.F end
    if v.kind == "ortho" then return v.F end
    return st.activeOrtho.F
  end

  local function opMakeEdge()
    local a, b
    for vi in pairs(st.selV) do if not a then a = vi else b = vi end end
    pushUndo()
    if not core.addEdge(st.mesh, a, b) then st.dirtyModel = false; return say("Make edge: these vertices are already joined") end
    if MR.on() then
      local pa, pb = st.mesh.verts[a], st.mesh.verts[b]
      local list = { { a, pa[1], pa[2], pa[3] }, { b, pb[1], pb[2], pb[3] } }
      local byR = {}
      for _, pr in ipairs((MR.pairs(list))) do
        local g = byR[pr[3]]
        if not g then g = {}; byR[pr[3]] = g end
        g[#g + 1] = pr[2]
      end
      for _, g in pairs(byR) do
        if #g == 2 then core.addEdge(st.mesh, g[1], g[2]) end
      end
    end
    say("Edge created")
    changed()
  end

  local function opFill()
    if st.objMode then return say("Make face / edge works in Edit Mode (Tab)") end
    if st.mode == "face" then return say("Make face / edge: select vertices or edges (vertex / edge select mode)") end
    local nsel = count(st.selV)
    if nsel == 2 then return opMakeEdge() end
    if nsel < 2 then return say("F: select 2 vertices for an edge, 3+ for a face") end
    pushUndo()
    local fi = core.fillFace(st.mesh, st.selV, viewToward())
    if not fi then st.dirtyModel = false; return say("Make face: vertices are collinear") end

    core.orientLikeNeighbours(st.mesh, fi)

    for _, f in ipairs(st.mesh.faces) do
      if f.obj then
        for _, vi in ipairs(f.v) do if st.selV[vi] then st.mesh.faces[fi].obj = f.obj; break end end
        if st.mesh.faces[fi].obj then break end
      end
    end
    if not st.mesh.faces[fi].obj then core.newObject(st.mesh, { fi }, "Object") end
    local tw, th = texSize()
    core.autoUV(st.mesh, { fi }, st.pxPerUnit, tw, th)

    if MR.on() then
      local list = {}
      for vi in pairs(st.selV) do local p = st.mesh.verts[vi]; list[#list + 1] = { vi, p[1], p[2], p[3] } end
      local byR = {}
      for _, pr in ipairs((MR.pairs(list))) do
        local g = byR[pr[3]]
        if not g then g = { n = 0, set = {} }; byR[pr[3]] = g end
        g.set[pr[2]] = true; g.n = g.n + 1
      end
      local toward = viewToward()
      for r, g in pairs(byR) do
        if g.n == #list then
          local mfi = core.fillFace(st.mesh, g.set, core.reflectDir(toward, r))
          if mfi then
            local src = st.mesh.faces[fi]

            local nf, nm = core.faceNormal(st.mesh, src), core.faceNormal(st.mesh, st.mesh.faces[mfi])
            if core.dot(core.reflectDir(nf, r), nm) < 0 then core.flipFace(st.mesh.faces[mfi]) end
            for _, f in ipairs(st.mesh.faces) do
              if f.obj and f ~= st.mesh.faces[mfi] then
                for _, vi in ipairs(f.v) do if g.set[vi] then st.mesh.faces[mfi].obj = f.obj; break end end
                if st.mesh.faces[mfi].obj then break end
              end
            end
            if not st.mesh.faces[mfi].obj then st.mesh.faces[mfi].obj = src.obj end
            core.autoUV(st.mesh, { mfi }, st.pxPerUnit, tw, th)
          end
        end
      end
    end
    say("Face created")
    changed()
  end

  local function opFlip()
    local tf = targetFaces()
    if next(tf) == nil then return say("Flip: select faces") end
    pushUndo()
    for fi in pairs(MR.faces(tf)) do core.flipFace(st.mesh.faces[fi]) end
    for fi in pairs(tf) do core.flipFace(st.mesh.faces[fi]) end
    changed()
  end

  local function opDoubleSided()
    local tf = targetFaces()
    if next(tf) == nil then return say("Double-sided: select faces") end
    pushUndo()
    local any = false
    for fi in pairs(tf) do if not st.mesh.faces[fi].ds then any = true end end
    for fi in pairs(MR.faces(tf)) do st.mesh.faces[fi].ds = any end
    for fi in pairs(tf) do st.mesh.faces[fi].ds = any end
    say(any and "Faces are double-sided" or "Faces are single-sided")
    changed()
  end

  local function opWeld()
    pushUndo()
    local n = core.weld(st.mesh, 1e-4)
    if n == 0 then st.dirtyModel = false end
    clearSel()
    say("Welded " .. n .. " vertices")
    changed()
  end

  function MR.pairs(list, cands)
    if not cands and not st.objMode and st.editObjs then cands = editableVerts() end
    return core.mirrorPairs(st.mesh, list, MR.refls(), cands)
  end
  function MR.drag(d)
    if not d.list or not MR.on() then return end
    if not d.mir then d.mir = { MR.pairs(d.list, d.mirCands) } end
    core.applyMirror(st.mesh, d.mir[1], d.mir[2])
  end

  function MR.follow(list)
    local moved = {}
    if not MR.on() then return moved end
    local prs, lock = MR.pairs(list)
    core.applyMirror(st.mesh, prs, lock)
    for _, pr in ipairs(prs) do moved[pr[2]] = true end
    return moved
  end

  function MR.facesBy(fset)
    local out, seen = {}, {}
    if not MR.on() or next(fset) == nil then return out end
    for _, r in ipairs(MR.refls()) do
      local set, any = {}, false
      for fi in pairs(core.mirrorFaces(st.mesh, fset, { r }, isEditable)) do
        if not seen[fi] then seen[fi] = true; set[fi] = true; any = true end
      end
      if any then out[#out + 1] = { r, set } end
    end
    return out
  end
  function MR.faces(fset)
    local all = {}
    for _, g in ipairs(MR.facesBy(fset)) do for fi in pairs(g[2]) do all[fi] = true end end
    return all
  end

  function MR.touch(a, b)
    local vs = {}
    for fi in pairs(a) do for _, vi in ipairs(st.mesh.faces[fi].v) do vs[vi] = true end end
    for fi in pairs(b) do for _, vi in ipairs(st.mesh.faces[fi].v) do if vs[vi] then return true end end end
    return false
  end

  local function transformVerts(vset, fn, transformFrame)
    Cursor.transformOrigins(fn,nil,transformFrame)
    local list = {}
    for vi in pairs(vset) do
      local p = st.mesh.verts[vi]
      list[#list + 1] = { vi, p[1], p[2], p[3] }
      local q = fn(p)
      p[1], p[2], p[3] = q[1], q[2], q[3]
    end
    return MR.follow(list)
  end

  local function opRotate(sign)
    if not needSel() then return end
    pushUndo()
    local vs = selVerts()
    local c = pivotOf(vs)
    local _, _, F = camAxes()
    local function rotate(p) return core.rotatePoint(p,c,F,sign*pi/2,true) end
    transformVerts(vs,rotate,rotate)
    changed()
  end

  local function opMirror(axis)
    if not needSel() then return end
    pushUndo()
    local vs = selVerts()
    local c = pivotOf(vs)
    local R = axis or camAxes()
    local function reflect(p)
      local d = (p[1] - c[1]) * R[1] + (p[2] - c[2]) * R[2] + (p[3] - c[3]) * R[3]
      return {p[1]-2*d*R[1],p[2]-2*d*R[2],p[3]-2*d*R[3]}
    end
    local followed = transformVerts(vs,reflect,reflect)
    for _, f in ipairs(st.mesh.faces) do
      local all, mirrored = true, true
      for _, vi in ipairs(f.v) do
        if not vs[vi] then all = false end
        if not followed[vi] then mirrored = false end
      end
      if all or mirrored then core.flipFace(f) end
    end
    changed()
  end

  local ADD_SHAPES = { "Cube", "Plane", "Wall", "Pyramid", "Cylinder", "Cone", "Prism", "Sphere" }
  local function closeAddMenu()
    if o.addDlg then local d = o.addDlg; o.addDlg = nil; pcall(function() d:close() end) end
  end
  local SEGMENTED = { Cylinder = true, Cone = true, Sphere = true }

  local function focus3D()
    local w = wins.persp
    if w then modifyView(w, { id = "view", focus = true }) end
  end
  o.focus3D = focus3D
  local function showAddMenu()
    closeAddMenu()
    local chosen = st.addKind or "Cube"
    local d
    d = Dialog { title = "Add", onclose = function()
      if o.addDlg == d then o.addDlg = nil; focus3D() end
    end }
    for i, name in ipairs(ADD_SHAPES) do
      d:radio { id = "shape" .. i, text = name, selected = (name == chosen), onclick = function()
        chosen = name
        pcall(function() d:modify { id = "sides", visible = SEGMENTED[name] == true } end)
      end }
      d:newrow()
    end
    d:number { id = "sides", label = "Segments", text = tostring(st.sides), decimals = 0, visible = SEGMENTED[chosen] == true }
    d:separator()
    d:button { id = "add", text = "Add", focus = true, onclick = function()
      st.sides = max(3, min(32, floor(d.data.sides or st.sides)))
      st.addKind = chosen
      closeAddMenu()
      addPrimitive(chosen)
      focus3D()
    end }
    d:button { id = "cancel", text = "Cancel", onclick = function() closeAddMenu(); focus3D() end }
    o.addDlg = d
    d:show { wait = false }

    pcall(function()
      local wb, b = wins.persp.dlg.bounds, d.bounds
      local x = wb.x + floor(st.mx or 40) + 8
      local y = wb.y + floor(st.my or 40)
      local W, H = app.window.width, app.window.height
      d.bounds = Rectangle(max(0, min(W - b.width, x)), max(0, min(H - b.height, y)), b.width, b.height)
    end)
  end

  local function opSelectAll()
    if st.mode ~= "face" then for i in ipairs(st.mesh.verts) do st.selV[i] = true end
    else for i in ipairs(st.mesh.faces) do st.selF[i] = true end end
    changed()
  end
  local function opDeselect() clearSel(); changed() end

  local function opLinked()
    local vs = selVerts()
    if next(vs) == nil then return say("Linked: select something first") end
    local verts, faces = core.linkedVerts(st.mesh, vs)
    if st.mode ~= "face" then st.selV = verts else st.selF = faces end
    changed()
  end

  local function faceUnderMouse()
    local v = st.mouseWin and V[st.mouseWin]
    if not v or v.kind == "uv" or not st.mx then return nil end
    return pickFace(v, st.mx, st.my)
  end

  local function opLinkedUnderMouse()
    local fi = faceUnderMouse()
    if not fi then return opLinked() end
    local start = {}
    for _, vi in ipairs(st.mesh.faces[fi].v) do start[vi] = true end
    local verts, faces = core.linkedVerts(st.mesh, start)
    if st.mode ~= "face" and not st.objMode then
      for vi in pairs(verts) do st.selV[vi] = true end
    else
      for fj in pairs(faces) do st.selF[fj] = true end
      if st.objMode then st.activeObj = st.mesh.faces[fi].obj end
    end
    st.uvSel = {}
    changed()
  end

  local function setObjectMode(on)
    if on == st.objMode or st.drag then return end
    if on then
      local objs = st.editObjs
      if not objs then
        objs = {}
        for fi in pairs(targetFaces()) do local f = st.mesh.faces[fi]; if f and f.obj then objs[f.obj] = true end end
      end
      st.editSelMode = st.mode
      st.mode = "face"
      st.objMode, st.editObjs = true, nil
      st.selF, st.selV, st.uvSel = facesOfObjects(objs), {}, {}
      say("Object Mode")
    else
      local objs = {}
      for id in pairs(st.selObj) do objs[id] = true end
      if next(objs) == nil then
        local fi = faceUnderMouse()
        if fi then objs[st.mesh.faces[fi].obj] = true
        else
          local only, n = nil, 0
          local seen = {}
          for _, f in ipairs(st.mesh.faces) do if f.obj and not seen[f.obj] then seen[f.obj] = true; only = f.obj; n = n + 1 end end
          if n == 1 then objs[only] = true end
        end
      end
      if next(objs) == nil then return say("Click an object first, then Tab to edit it") end
      st.objMode, st.editObjs = false, objs
      if not (st.activeObj and objs[st.activeObj]) then st.activeObj = next(objs) end
      st.mode = st.editSelMode or "face"
      st.selF, st.selV, st.uvSel = {}, {}, {}
      say("Edit Mode: " .. objName(st.activeObj))
    end
    changed()
  end

  local function opJoin()
    if not st.objMode then return say("Join works in Object Mode (Tab)") end
    if count(st.selObj) < 2 then return say("Join: select 2 or more objects (Shift+click)") end
    pushUndo()
    local a = st.activeObj
    for _, f in ipairs(st.mesh.faces) do if st.selObj[f.obj] then f.obj = a end end
    st.selF = facesOfObjects({ [a] = true })
    say("Joined into " .. objName(a))
    changed()
  end

  local function opSeparate()
    if st.objMode then return opJoin() end
    local tf = targetFaces()
    if next(tf) == nil then return say("Separate: select faces") end
    pushUndo()
    local src = st.mesh.faces[next(tf)].obj
    local id = core.separate(st.mesh, tf, objName(src))
    clearSel()
    say("Separated into " .. objName(id))
    changed()
  end
  o.setObjectMode = setObjectMode

  local LOOP_COLOR = C(255, 214, 0)

  function LC.edgeAt(v, x, y)
    local fi = pickFace(v, x, y)
    local f = fi and st.mesh.faces[fi]
    if not f or #f.v ~= 4 then return nil end
    local best, bd
    for j = 1, 4 do
      local x1, y1 = toCanvas(v, st.mesh.verts[f.v[j]])
      local x2, y2 = toCanvas(v, st.mesh.verts[f.v[j % 4 + 1]])
      if x1 and x2 then
        local dx, dy = x2 - x1, y2 - y1
        local l2 = dx * dx + dy * dy
        local t = l2 > 0 and max(0, min(1, ((x - x1) * dx + (y - y1) * dy) / l2)) or 0
        local d = (x1 + dx * t - x) ^ 2 + (y1 + dy * t - y) ^ 2
        if not bd or d < bd then best, bd = j, d end
      end
    end
    return fi, best
  end

  function LC.brushSize(delta)
    local br = (POLYPRITE_TEST and POLYPRITE_TEST.brush) or app.brush
    local ok, nb = pcall(function()
      if br.type == BrushType.IMAGE then return nil end
      local n = max(1, min(64, br.size + delta))
      return Brush { type = br.type, size = n, angle = br.angle, pattern = br.pattern }
    end)
    if not ok or not nb then return say("A custom brush keeps its size") end
    if POLYPRITE_TEST and POLYPRITE_TEST.brush then POLYPRITE_TEST.brush = nb
    else pcall(function() app.brush = nb end) end
    say("Brush size " .. nb.size)
  end

  function LC.loopSelect(v, ev)
    local fi, j = LC.edgeAt(v, ev.x, ev.y)
    if not fi then return say("Loop select: point at an edge of a 4-sided face") end
    local f = st.mesh.faces[fi]
    if st.mode ~= "face" then
      local verts = core.edgeLoop(st.mesh, f.v[j], f.v[j % 4 + 1], isEditable)
      if not ev.shiftKey then st.selV = {} end
      for vi in pairs(verts) do st.selV[vi] = true end
    else
      local ring = core.loopRing(st.mesh, fi, j, isEditable)
      if not ev.shiftKey then st.selF = {} end
      for _, r in ipairs(ring and ring.faces or {}) do st.selF[r[1]] = true end
    end
    st.uvSel = {}
    changed()
  end

  function MR.ringOfEdge(a, b)
    for fi, f in ipairs(st.mesh.faces) do
      if #f.v == 4 and isEditable(fi) then
        for j = 1, 4 do
          local p, q = f.v[j], f.v[j % 4 + 1]
          if (p == a and q == b) or (p == b and q == a) then return core.loopRing(st.mesh, fi, j, isEditable) end
        end
      end
    end
  end
  function MR.loopCut(lc, d)
    if not MR.on() then return core.loopCut(st.mesh, lc.ring, lc.n, d) end
    local m = st.mesh
    local ts = core.loopCutParams(lc.n, d)
    local idx = core.vertIndex(m)
    local onRing = {}
    for _, r in ipairs(lc.ring.faces) do onRing[r[2] .. "_" .. r[3]] = true; onRing[r[4] .. "_" .. r[5]] = true end
    local all, others = {}, {}
    for i, t in ipairs(ts) do all[i] = t end
    for _, r in ipairs(MR.refls()) do
      local ps = core.vertsAt(idx, core.reflect(m.verts[lc.ring.s0], r))
      local pe = core.vertsAt(idx, core.reflect(m.verts[lc.ring.e0], r))
      ps, pe = ps and ps[1], pe and pe[1]
      if ps and pe and not onRing[ps .. "_" .. pe] then
        if onRing[pe .. "_" .. ps] then
          for _, t in ipairs(ts) do all[#all + 1] = 1 - t end
        else
          others[#others + 1] = { ps, pe }
        end
      end
    end
    table.sort(all)
    local uniq = {}
    for _, t in ipairs(all) do if #uniq == 0 or t - uniq[#uniq] > 1e-6 then uniq[#uniq + 1] = t end end
    local nv, ne = core.loopCut(m, lc.ring, #uniq, 0, uniq)
    local done = {}
    for _, e in ipairs(others) do
      local ring = not done[e[1] .. "_" .. e[2]] and MR.ringOfEdge(e[1], e[2])
      if ring and #ring.faces > 0 then
        for _, r in ipairs(ring.faces) do done[r[2] .. "_" .. r[3]] = true; done[r[3] .. "_" .. r[2]] = true end
        local t2 = uniq
        if ring.s0 ~= e[1] then
          t2 = {}
          for i = #uniq, 1, -1 do t2[#t2 + 1] = 1 - uniq[i] end
        end
        local v2, e2 = core.loopCut(m, ring, #t2, 0, t2)
        for _, x in ipairs(v2) do nv[#nv + 1] = x end
        for _, x in ipairs(e2) do ne[#ne + 1] = x end
      end
    end
    return nv, ne
  end
  function LC.start()
    if st.objMode then return say("Loop cut works in Edit Mode (Tab)") end
    if toolAction() ~= "model" or st.drag then return end
    st.loopCut = { phase = "preview", n = 1 }
    LC.hover()
    say("Loop cut: wheel = number of cuts, click = cut, then move to slide and click; RMB / Esc cancels")
  end
  function LC.hover()
    local lc = st.loopCut
    local v = V.persp
    lc.ring = nil
    if not st.mx or not v.ocam then return repaint() end
    local fi, j = LC.edgeAt(v, st.mx, st.my)
    if fi and j then lc.ring = core.loopRing(st.mesh, fi, j, isEditable) end
    repaint()
  end
  function LC.apply()
    local lc = st.loopCut
    if not lc.ring then LC.cancel(); return end
    pushUndo()
    lc.phase, lc.d = "slide", 0
    lc.snap = core.clone(st.mesh)
    lc.x0, lc.y0 = st.mx, st.my

    local v = V.persp
    local x1, y1 = toCanvas(v, st.mesh.verts[lc.ring.s0])
    local x2, y2 = toCanvas(v, st.mesh.verts[lc.ring.e0])
    lc.dx, lc.dy = (x2 or 0) - (x1 or 0), (y2 or 0) - (y1 or 0)
    lc.newVerts, lc.newEdges = MR.loopCut(lc, 0)
    st.drag = { type = "loopslide", view = v, grab = true }
    st.msg = "Edge slide: move the mouse, click to confirm (RMB / Esc: keep them in the middle)"
    invalidate(); repaint()
  end
  function LC.slide(x, y)
    local lc = st.loopCut
    local l2 = lc.dx * lc.dx + lc.dy * lc.dy
    if l2 < 1 then return end
    local _, d = core.loopCutParams(lc.n, ((x - lc.x0) * lc.dx + (y - lc.y0) * lc.dy) / l2)
    if d == lc.d then return end
    lc.d = d
    st.mesh = core.clone(lc.snap)
    lc.newVerts, lc.newEdges = MR.loopCut(lc, d)
    invalidate(); repaint()
  end
  function LC.finish(keep)
    local lc = st.loopCut
    if not keep and lc.d ~= 0 then
      st.mesh = core.clone(lc.snap)
      lc.newVerts, lc.newEdges = MR.loopCut(lc, 0)
    end
    st.loopCut, st.drag = nil, nil

    st.selF, st.selV, st.uvSel = {}, {}, {}
    if st.mode ~= "face" then for _, vi in ipairs(lc.newVerts) do st.selV[vi] = true end end
    say(lc.n == 1 and "Loop cut" or (lc.n .. " loop cuts"))
    changed()
  end
  function LC.cancel()
    st.loopCut = nil
    st.msg = nil
    repaint()
  end
  local lcA, lcB = { 0, 0, 0 }, { 0, 0, 0 }
  function LC.draw(gc, v)
    local lc = st.loopCut
    if not lc or v.kind ~= "persp" then return end
    gc.color = LOOP_COLOR
    gc.strokeWidth = 1
    gc:beginPath()
    local verts = st.mesh.verts
    if lc.phase == "preview" and lc.ring then
      local ts = core.loopCutParams(lc.n, 0)
      local refls = MR.on() and MR.refls() or {}
      for _, r in ipairs(lc.ring.faces) do
        local ps, pe, qs, qe = verts[r[2]], verts[r[3]], verts[r[4]], verts[r[5]]
        for i = 1, lc.n do
          local t = ts[i]
          for k = 1, 3 do lcA[k] = ps[k] + (pe[k] - ps[k]) * t; lcB[k] = qs[k] + (qe[k] - qs[k]) * t end
          local x1, y1, x2, y2 = segment(v, lcA, lcB)
          if x1 then gc:moveTo(x1, y1); gc:lineTo(x2, y2) end
          for _, rf in ipairs(refls) do
            x1, y1, x2, y2 = segment(v, core.reflect(lcA, rf), core.reflect(lcB, rf))
            if x1 then gc:moveTo(x1, y1); gc:lineTo(x2, y2) end
          end
        end
      end
    elseif lc.phase == "slide" and lc.newEdges then
      local e = lc.newEdges
      for i = 1, #e - 1, 2 do
        local x1, y1, x2, y2 = segment(v, verts[e[i]], verts[e[i + 1]])
        if x1 then gc:moveTo(x1, y1); gc:lineTo(x2, y2) end
      end
    end
    gc:stroke()
  end

  local function frameView(v, lo, hi)
    local c = { (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2 }
    local ext = { hi[1] - lo[1], hi[2] - lo[2], hi[3] - lo[3] }
    local radius = max(0.25, sqrt(ext[1] ^ 2 + ext[2] ^ 2 + ext[3] ^ 2) / 2)
    if v.kind == "ortho" then
      v.panX = core.dot(c, v.R); v.panY = core.dot(c, v.U)
      local r = v.rect
      local ew, eh = abs(core.dot(ext, v.R)), abs(core.dot(ext, v.U))
      if r then v.zoom = max(4, min(400, min((r.w - 30) / max(ew, 0.5), (r.h - 30) / max(eh, 0.5)))) end
    elseif v.kind == "persp" then
      v.target = c
      v.dist = radius * 2.6 + 0.3
    end
    v.dirty = true
  end

  local function opFrame(all, view)
    local vs = selVerts()
    local lo, hi = core.bounds(st.mesh, not all and next(vs) and vs or nil)
    if not lo then lo, hi = { -1, -1, -1 }, { 1, 1, 1 } end
    if view then
      frameView(view, lo, hi)
    else
      for _, v in pairs(V) do
        if v.kind == "uv" then if v.rect then fitUV(v) end else frameView(v, lo, hi) end
      end
    end
    changed()
  end

  local function opNudge(dx, dy)
    if not needSel() then return end
    pushUndo()
    local R, U = camAxes()
    local g = st.grid
    transformVerts(selVerts(), function(p)
      return { core.clean(p[1] + (R[1] * dx + U[1] * dy) * g), core.clean(p[2] + (R[2] * dx + U[2] * dy) * g),
        core.clean(p[3] + (R[3] * dx + U[3] * dy) * g) }
    end)
    changed()
  end

  local function uvPoints()
    local pts = {}
    if st.mode ~= "face" and next(st.uvSel) then
      for key in pairs(st.uvSel) do
        local fi, ci = key:match("(%d+):(%d+)")
        local f = st.mesh.faces[tonumber(fi)]
        if f and f.uv[tonumber(ci)] then pts[#pts + 1] = f.uv[tonumber(ci)] end
      end
    else
      for _, fi in ipairs(setList(targetFaces())) do
        for _, t in ipairs(st.mesh.faces[fi].uv) do pts[#pts + 1] = t end
      end
    end
    return pts
  end

  local function opUnwrap()
    local l = setList(targetFaces())
    if #l == 0 then for i in ipairs(st.mesh.faces) do l[#l + 1] = i end end
    if #l == 0 then return end
    pushUndo()
    local tw, th = texSize()
    local s = core.unwrap(st.mesh, l, st.pxPerUnit, tw, th)
    if s then say(string.format("Unwrapped %d faces at %.1f px/unit", #l, s))
    else say("Unwrap: does not fit — enlarge the texture (Sprite > Canvas Size)") end
    changed()
  end

  local function opProject()
    local l = setList(targetFaces())
    if #l == 0 then return say("Project: select faces") end
    pushUndo()
    local v = st.lastView
    local R, U
    if v and v.kind == "persp" and v.ocam then R, U = v.ocam.R, v.ocam.U else R, U = st.activeOrtho.R, st.activeOrtho.U end
    core.projectUV(st.mesh, l, R, U, st.pxPerUnit)
    say("Projected UVs from " .. ((v and v.kind == "persp") and "3D view" or st.activeOrtho.name))
    changed()
  end

  local function imageLayers(spr)
    local out = {}
    local function walk(layers)
      for _, l in ipairs(layers) do
        if l.isGroup then walk(l.layers)
        elseif l.isImage and not l.isTilemap then out[#out + 1] = l end
      end
    end
    walk(spr.layers)
    return out
  end

  local function doAutoUV(gap)
    local spr = doc.spr
    if not spriteAlive(spr) or #st.mesh.faces == 0 then return end
    local tw, th = spr.width, spr.height
    local all, oldUV = {}, {}
    for fi, f in ipairs(st.mesh.faces) do
      all[#all + 1] = fi
      oldUV[fi] = {}
      for k, t in ipairs(f.uv) do oldUV[fi][k] = { t[1], t[2] } end
    end
    local work = core.clone(st.mesh)
    local s = core.fitUnwrap(work, all, tw, th, gap)
    if not s then return say("Auto UV: the model does not fit this texture") end

    local frame = (app.sprite == spr and app.frame) or spr.frames[1]
    local jobs = {}
    for _, layer in ipairs(imageLayers(spr)) do
      local cel = layer:cel(frame)
      if cel then
        local src = Image(spr.spec)
        local ok = pcall(function() src:drawImage(cel.image, cel.position, 255, BlendMode.SRC) end)
        if not ok then src:drawImage(cel.image, cel.position) end
        local dst
        if layer.isBackground then dst = src:clone()
        else
          dst = Image(spr.spec)
          if spr.colorMode == ColorMode.INDEXED then dst:clear(spr.transparentColor) end
        end
        core.remapTexture(oldUV, work.faces, tw, th,
          function(x, y) return src:getPixel(x, y) end,
          function(x, y, c) dst:drawPixel(x, y, c) end)
        jobs[#jobs + 1] = { cel = cel, img = dst }
      end
    end
    local ser = core.serialize(work)
    st.mesh = work
    st.savedModel, st.dirtyModel = ser, false
    pcall(function()
      app.transaction("Auto UV", function()
        for _, j in ipairs(jobs) do j.cel.image = j.img; j.cel.position = Point(0, 0) end
        writeModel(spr.properties(EXT), ser)
      end)
    end)
    st.pxPerUnit = s
    st.texDirty = true
    V.uv.fitted = false
    if not wins.uv then openView("uv") end
    say(string.format("Auto UV: %g px per unit over the whole %dx%d texture", s, tw, th))
    app.refresh()
    changed()
  end

  local function opAutoUV()
    local gap = tonumber(PLUGIN.preferences.uvGap) or 1
    local d = Dialog { title = "Auto UV" }
    d:number { id = "gap", label = "Gap between islands (px)", text = tostring(gap), decimals = 0,
      onchange = function()
        pcall(function() d:modify { id = "gapSlider", value = max(0, min(16, floor(tonumber(d.data.gap) or 0))) } end)
      end }
    d:slider { id = "gapSlider", min = 0, max = 16, value = max(0, min(16, gap)),
      onchange = function() pcall(function() d:modify { id = "gap", text = tostring(d.data.gapSlider) } end) end }
    d:button { id = "ok", text = "&OK", focus = true }
    d:button { id = "cancel", text = "&Cancel" }
    d:show()
    if not d.data.ok then return end
    gap = max(0, min(64, floor(tonumber(d.data.gap) or gap)))
    PLUGIN.preferences.uvGap = gap
    doAutoUV(gap)
    if o.focus3D then o.focus3D() end
  end
  local function opUV(kind, factor)
    local pts = uvPoints()
    if #pts == 0 then return say("UV: select faces") end
    pushUndo()
    core.transformUV(pts, kind, factor)
    changed()
  end

  local EXPORT_FORMATS = {
    { "obj", "OBJ (.obj + .mtl + texture)" },
    { "fbx", "FBX (.fbx + texture)" },
    { "glb", "glTF binary (.glb, texture inside)" },
    { "gltf", "glTF (.gltf, texture inside)" },
    { "ply", "PLY (.ply + texture)" },
    { "stl", "STL (.stl, shape only)" },
  }
  local function exportModel()
    if #st.mesh.faces == 0 then return app.alert("Nothing to export.") end
    local prefs = PLUGIN and PLUGIN.preferences or {}
    local ext = prefs.exportType or "obj"
    local label = EXPORT_FORMATS[1][2]
    local labels, byLabel = {}, {}
    for _, f in ipairs(EXPORT_FORMATS) do
      labels[#labels + 1] = f[2]
      byLabel[f[2]] = f[1]
      if f[1] == ext then label = f[2] end
    end
    local stem = app.fs.joinPath(app.fs.userDocsPath, "model")
    if spriteAlive(doc.spr) and app.fs.filePath(doc.spr.filename) ~= "" then
      stem = app.fs.filePathAndTitle(doc.spr.filename)
    end
    local d = Dialog { title = "Export 3D Model" }
    d:combobox { id = "fmt", label = "Format", option = label, options = labels,
      onchange = function()
        local e = byLabel[d.data.fmt] or "obj"
        local cur = d.data.path
        if cur and cur ~= "" then
          pcall(function() d:modify { id = "path", filename = app.fs.filePathAndTitle(cur) .. "." .. e } end)
        end
      end }
    d:file { id = "path", label = "File", save = true, filename = stem .. "." .. ext, filetypes = modelio.WRITE_TYPES }
    d:button { id = "ok", text = "Export", focus = true }
    d:button { id = "cancel", text = "Cancel" }
    d:show()
    if not d.data.ok then return end
    local path = d.data.path
    if not path or path == "" then return end
    ext = byLabel[d.data.fmt] or "obj"
    local given = (app.fs.fileExtension(path) or ""):lower()
    local known = false
    for _, t in ipairs(modelio.WRITE_TYPES) do if t == given then known = true end end
    if known then ext = given else path = path .. "." .. ext end
    prefs.exportType = ext
    local tex = getTex()
    local ok, res = pcall(function()
      local tmp = modelio.tempPath("png")
      tex.img:saveAs(tmp)
      local png = modelio.readFile(tmp)
      os.remove(tmp)
      local cutout = false
      local pc = app.pixelColor
      for _, c in ipairs(tex.data) do if pc.rgbaA(c) < 255 then cutout = true; break end end
      return modelio.write(path, st.mesh, { w = tex.w, h = tex.h, png = png, img = tex.img, cutout = cutout })
    end)
    if ok then
      local names = {}
      for _, f in ipairs(res) do names[#names + 1] = app.fs.fileName(f) end
      say("Exported " .. table.concat(names, ", "))
    else
      app.alert("Export failed: " .. tostring(res))
    end
  end

  local function renderTurntable()
    if #st.mesh.faces == 0 then return app.alert("Nothing to render.") end
    local d = Dialog { title = "Render Turntable" }
    d:number { id = "size", label = "Size (px)", text = "128", decimals = 0 }
    d:number { id = "frames", label = "Frames", text = "24", decimals = 0 }
    d:number { id = "ms", label = "Frame time (ms)", text = "80", decimals = 0 }
    d:check { id = "shade", label = "Shading", selected = st.shading }
    d:button { id = "ok", text = "Render", focus = true }
    d:button { id = "cancel", text = "Cancel" }
    d:show()
    if not d.data.ok then return end
    local size = max(8, min(1024, floor(d.data.size or 128)))
    local frames = max(1, min(360, floor(d.data.frames or 24)))
    local dur = max(10, floor(d.data.ms or 80)) / 1000
    local tex = getTex()
    local lo, hi = core.bounds(st.mesh)
    local c = { (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2 }
    local radius = max(0.1, sqrt((hi[1] - lo[1]) ^ 2 + (hi[2] - lo[2]) ^ 2 + (hi[3] - lo[3]) ^ 2) / 2)
    local view = { kind = "persp", yaw = V.persp.yaw, pitch = V.persp.pitch, target = c, dist = radius * 2.75 }
    local mesh = st.mesh
    local spr = Sprite(size, size, ColorMode.RGB)
    spr.filename = "turntable"
    app.transaction("Turntable", function()
      for i = 1, frames do
        if i > 1 then spr:newEmptyFrame() end
        view.yaw = V.persp.yaw + (i - 1) / frames * pi * 2
        local b = core.newBuffer(size, size)
        core.render(mesh, core.makeCam(view, size, size, 1), b, tex, { shading = d.data.shade, backfaces = true })
        spr:newCel(spr.layers[1], i, core.bufferToImage(b, Image(size, size, ColorMode.RGB)), Point(0, 0))
        spr.frames[i].duration = dur
      end
    end)
    app.refresh()
  end

  local function pixelFor(spr, color)
    local cm = spr.colorMode
    if cm == ColorMode.INDEXED then return color.index
    elseif cm == ColorMode.GRAY then return color.grayPixel end
    return color.rgbaPixel
  end
  local function transparentPixel(spr)
    if spr.colorMode == ColorMode.INDEXED then return spr.transparentColor end
    return 0
  end

  local function texelAt(v, x, y)
    local tex = getTex()
    if v.kind == "uv" then
      local u, w = canvasToUV(v, x, y)
      return floor(u) % tex.w, floor(w) % tex.h, nil
    end
    local s = v.scale
    local px, py = floor((x - v.ox) / s), floor((y - v.oy) / s)
    local b = v.buf
    if not b or px < 0 or py < 0 or px >= b.w or py >= b.h then return nil end
    local i = py * b.w + px + 1
    local fi = b.fid[i] or 0
    if fi > 0 and (v.kind == "persp" or st.orthoTex) then
      local ti = b.ti[i] - 1
      return ti % tex.w, ti // tex.w, fi
    end
  end

  local function paintTarget()
    local spr = doc.spr
    if not spriteAlive(spr) then return nil end
    local layer, frame = app.layer, app.frame
    if app.sprite ~= spr then layer, frame = nil, nil end
    frame = frame or spr.frames[1]
    layer = layer or spr.layers[1]
    if not layer or layer.isGroup or not layer.isImage or layer.isTilemap then
      say("Select a normal image layer to paint on"); return nil
    end
    local work = Image(spr.spec)
    local cel = layer:cel(frame)
    if cel then
      local ok = pcall(function() work:drawImage(cel.image, cel.position, 255, BlendMode.SRC) end)
      if not ok then work:drawImage(cel.image, cel.position) end
    end
    return spr, layer, frame, work
  end

  local function commitPaint(spr, layer, frame, work, label)
    doc.selfCommit = true
    local ok, err = pcall(function()
      app.transaction(label or "Paint on 3D model", function()
        local cel = layer:cel(frame)
        if cel then cel.image = work; cel.position = Point(0, 0)
        else spr:newCel(layer, frame, work, Point(0, 0)) end
      end)
    end)
    doc.selfCommit = false
    if not ok then say("Paint failed: " .. tostring(err)) end
    st.texDirty = true
    getTex()
    app.refresh()
    repaint()
  end

  local function pickColor(v, ev)
    local tex = getTex()
    local c = 0
    if v.kind == "uv" then
      local u, w = canvasToUV(v, ev.x, ev.y)
      if u >= 0 and w >= 0 and u < tex.w and w < tex.h then c = tex.data[floor(w) * tex.w + floor(u) + 1] end
    elseif v.buf then
      local s, b = v.scale, v.buf
      local px, py = floor((ev.x - v.ox) / s), floor((ev.y - v.oy) / s)
      if px >= 0 and py >= 0 and px < b.w and py < b.h then
        local i = py * b.w + px + 1
        if (b.cfid[i] or 0) > 0 and b.cdep[i] > -math.huge then c = tex.data[b.cti[i]] or 0 end
      end
    end
    local col
    if (c >> 24) & 255 == 0 then
      col = Color { r = 0, g = 0, b = 0, a = 0 }
      pcall(function()
        if doc.spr.colorMode == ColorMode.INDEXED then col = Color { index = doc.spr.transparentColor } end
      end)
    else
      col = Color { r = c & 255, g = (c >> 8) & 255, b = (c >> 16) & 255, a = (c >> 24) & 255 }
    end
    if ev.button == MouseButton.RIGHT then app.bgColor = col else app.fgColor = col end
    say(((c >> 24) & 255 == 0) and "Picked: transparent" or string.format("Picked: #%02x%02x%02x", c & 255, (c >> 8) & 255, (c >> 16) & 255))
  end

  local function worldAt(v, x, y)
    local cam, b = v.ocam, v.buf
    if v.kind == "uv" or not cam or not b then return nil end
    local s = v.scale
    local px, py = floor((x - v.ox) / s), floor((y - v.oy) / s)
    if px < 0 or py < 0 or px >= b.w or py >= b.h then return nil end
    local i = py * b.w + px + 1
    if (b.fid[i] or 0) == 0 then return nil end
    local iz = b.dep[i]
    local R, U, F = cam.R, cam.U, cam.F
    local xc, yc = (x - v.ox - cam.cx) / cam.k, -(y - v.oy - cam.cy) / cam.k
    if cam.persp then
      local zc = 1 / iz
      return { cam.pos[1] + (R[1] * xc + U[1] * yc - F[1]) * zc, cam.pos[2] + (R[2] * xc + U[2] * yc - F[2]) * zc,
        cam.pos[3] + (R[3] * xc + U[3] * yc - F[3]) * zc }
    end
    local u, w = cam.panX + xc, cam.panY + yc
    return { R[1] * u + U[1] * w + F[1] * iz, R[2] * u + U[2] * w + F[2] * iz, R[3] * u + U[3] * w + F[3] * iz }
  end

  function BR.list(v, x, y, fi, tx, ty, m, hu, hv)
    local tex = getTex()
    local tw, th = tex.w, tex.h
    local idx, kk, ff = BR.idx, BR.k, BR.f
    local mesh = st.mesh
    if fi and v.kind ~= "uv" and mesh.faces[fi] then
      if not hu and x then
        local P = worldAt(v, x, y)
        if P then hu, hv = core.uvAtPoint(mesh, fi, P) end
      end
      if hu then
        if not st.adj or st.adjMesh ~= mesh then st.adj, st.wrapCache, st.adjMesh = core.edgeFaces(mesh), {}, mesh end
        return core.brushTexels(mesh, st.adj, fi, hu, hv, tx, ty, m.ox, m.oy, m.n, tw, th, idx, kk, st.wrapCache, ff)
      end
    end
    for k = 1, m.n do
      idx[k] = ((ty + m.oy[k]) % th) * tw + ((tx + m.ox[k]) % tw) + 1
      kk[k], ff[k] = k, false
    end
    return m.n
  end

  local function paintBegin(v, ev, erase)
    local spr, layer, frame, work = paintTarget()
    if not spr then return end
    local color = (ev.button == MouseButton.RIGHT) and app.bgColor or app.fgColor
    local mask = brushMask()
    local blur = not erase and aseToolId() == "blur"

    local brushPix
    if mask.raw and not erase and not blur then
      brushPix = {}
      local pc = app.pixelColor
      for i = 1, mask.n do
        if mask.mode == spr.colorMode then brushPix[i] = mask.raw[i]
        else
          local c = mask.rgba[i]
          brushPix[i] = pixelFor(spr, Color { r = pc.rgbaR(c), g = pc.rgbaG(c), b = pc.rgbaB(c), a = pc.rgbaA(c) })
        end
      end
    end
    st.drag = { type = "paint", view = v, layer = layer, frame = frame, spr = spr, work = work,
      pixel = erase and transparentPixel(spr) or pixelFor(spr, color),
      rgba = erase and 0 or color.rgbaPixel, mask = mask, brushPix = brushPix,
      blur = not erase and aseToolId() == "blur" or nil,
      lx = ev.x, ly = ev.y, x0 = ev.x, y0 = ev.y }
  end

  local function stamp(d, tex, cnt)
    local m = d.mask
    local img = tex.img
    local okDraw, drawPixel = pcall(function() return img.drawPixel end)
    local ww, wh = d.work.width, d.work.height
    local bp, brgba = d.brushPix, m.rgba
    local tw = tex.w
    local bidx, bk = BR.idx, BR.k

    local bout
    if d.blur then
      if not st.adj or st.adjMesh ~= st.mesh then st.adj, st.wrapCache, st.adjMesh = core.edgeFaces(st.mesh), {}, st.mesh end
      bout = BR.out
      core.blurTexels(st.mesh, st.adj, tex.data, tw, tex.h, bidx, BR.f, cnt, st.wrapCache, bout)
    end
    local rgbMode = d.spr.colorMode == ColorMode.RGB
    local pc = app.pixelColor
    for i = 1, cnt do
      local t = bidx[i] - 1
      local x, y = t % tw, t // tw
      if x < ww and y < wh then
        local pix, rgba = d.pixel, d.rgba
        if bp then local k = bk[i]; pix, rgba = bp[k], brgba[k] end
        if bout then
          rgba = bout[i]
          if rgbMode then pix = rgba
          elseif rgba >> 24 == 0 then pix = transparentPixel(d.spr)
          else
            pix = pixelFor(d.spr, Color { r = pc.rgbaR(rgba), g = pc.rgbaG(rgba), b = pc.rgbaB(rgba), a = pc.rgbaA(rgba) })
          end
        end
        d.work:drawPixel(x, y, pix)
        local idx = y * tex.w + x + 1
        local old = tex.data[idx]
        if old ~= rgba then st.noteTexel(idx, old, rgba); tex.data[idx] = rgba end
        if okDraw and drawPixel then pcall(drawPixel, img, x, y, rgba) end
      end
    end
  end

  local function paintAt(d, x, y)
    local v = d.view
    local tex = getTex()
    local steps = max(1, floor(max(abs(x - d.lx), abs(y - d.ly)) / max(1, (v.scale or 1))))
    local touched = false
    for i = 0, steps do
      local t = i / steps
      local sx, sy = d.lx + (x - d.lx) * t, d.ly + (y - d.ly) * t
      local tx, ty, fi = texelAt(v, sx, sy)
      if tx then
        stamp(d, tex, BR.list(v, sx, sy, fi, tx, ty, d.mask)); touched = true

        if fi and MR.on() then
          local key = (fi * tex.h + ty) * tex.w + tx
          if d.mirKey ~= key then d.mirKey, d.mirT = key, MR.paintTexels(v, sx, sy, fi, tx, ty) end
          for _, mt in ipairs(d.mirT or {}) do
            local hu, hv = core.uvAtPoint(st.mesh, mt[3], mt[4])
            stamp(d, tex, BR.list(v, nil, nil, mt[3], mt[1], mt[2], d.mask, hu, hv))
          end
        end
      end
    end
    d.lx, d.ly = x, y
    if touched then
      st.lastPaint = worldAt(v, x, y) or st.lastPaint
      repaint()
    end
  end

  local SH = { tools = { line = true, rectangle = true, filled_rectangle = true, ellipse = true, filled_ellipse = true } }

  function SH.island(fi0)
    local m = st.mesh
    local K = 1 << 26
    local byEdge = {}
    for fi, f in ipairs(m.faces) do
      local n = #f.v
      for k = 1, n do
        local a, b = f.v[k], f.v[k % n + 1]
        local key = a < b and a * K + b or b * K + a
        local l = byEdge[key]
        if not l then l = {}; byEdge[key] = l end
        l[#l + 1] = fi
      end
    end
    local function uvOf(f, vi)
      for k, x in ipairs(f.v) do if x == vi then return f.uv[k] end end
    end
    local function same(p, q) return p and q and abs(p[1] - q[1]) < 1e-4 and abs(p[2] - q[2]) < 1e-4 end
    local set, list = { [fi0] = true }, { fi0 }
    local i = 1
    while list[i] do
      local f = m.faces[list[i]]
      local n = #f.v
      for k = 1, n do
        local a, b = f.v[k], f.v[k % n + 1]
        for _, g in ipairs(byEdge[a < b and a * K + b or b * K + a]) do
          if not set[g] then
            local gf = m.faces[g]
            if same(uvOf(gf, a), f.uv[k]) and same(uvOf(gf, b), f.uv[k % n + 1]) then
              set[g] = true; list[#list + 1] = g
            end
          end
        end
      end
      i = i + 1
    end
    return set
  end

  function SH.cover(faces, tw, th)
    local probes = { { 0.5, 0.5 }, { 0.02, 0.02 }, { 0.98, 0.02 }, { 0.02, 0.98 }, { 0.98, 0.98 } }
    local cov = {}
    for fi in pairs(faces) do
      local f = st.mesh.faces[fi]
      local poly = {}
      local u0, v0, u1, v1 = math.huge, math.huge, -math.huge, -math.huge
      for k, t in ipairs(f.uv) do
        poly[k] = { t[1], t[2] }
        u0, v0, u1, v1 = min(u0, t[1]), min(v0, t[2]), max(u1, t[1]), max(v1, t[2])
      end
      if (u1 - u0) * (v1 - v0) <= 4 * tw * th then
        for y = floor(v0), math.ceil(v1) - 1 do
          for x = floor(u0), math.ceil(u1) - 1 do
            for _, pr in ipairs(probes) do
              if pointInPoly(x + pr[1], y + pr[2], poly) then cov[(y % th) * tw + x % tw] = true; break end
            end
          end
        end
      end
    end
    return cov
  end

  function SH.faceMap(fi)
    local m = st.mesh
    local f = m.faces[fi]
    local best, bk = -1, 2
    local P = m.verts
    for k = 2, #f.v - 1 do
      local a, b, c = P[f.v[1]], P[f.v[k]], P[f.v[k + 1]]
      local n = core.cross({ b[1] - a[1], b[2] - a[2], b[3] - a[3] }, { c[1] - a[1], c[2] - a[2], c[3] - a[3] })
      local l = core.dot(n, n)
      if l > best then best, bk = l, k end
    end
    if best <= 1e-14 then return nil end
    local a, b, c = P[f.v[1]], P[f.v[bk]], P[f.v[bk + 1]]
    local e1 = { b[1] - a[1], b[2] - a[2], b[3] - a[3] }
    local e2 = { c[1] - a[1], c[2] - a[2], c[3] - a[3] }
    local t0, t1, t2 = f.uv[1], f.uv[bk], f.uv[bk + 1]
    local d11, d12, d22 = core.dot(e1, e1), core.dot(e1, e2), core.dot(e2, e2)
    return { p0 = a, n = core.cross(e1, e2), e1 = e1, e2 = e2, det = d11 * d22 - d12 * d12,
      d11 = d11, d12 = d12, d22 = d22, t0 = t0, t1 = t1, t2 = t2 }
  end

  function SH.uvAt(v, fm, x, y)
    local cam = v.ocam
    if not cam then return nil end
    local R, U, F = cam.R, cam.U, cam.F
    local xc, yc = (x - v.ox - cam.cx) / cam.k, -(y - v.oy - cam.cy) / cam.k
    local o, d
    if cam.persp then
      o = cam.pos
      d = { R[1] * xc + U[1] * yc - F[1], R[2] * xc + U[2] * yc - F[2], R[3] * xc + U[3] * yc - F[3] }
    else
      local u, w = cam.panX + xc, cam.panY + yc
      o = { R[1] * u + U[1] * w, R[2] * u + U[2] * w, R[3] * u + U[3] * w }
      d = F
    end
    local nd = core.dot(fm.n, d)
    if abs(nd) < 1e-12 then return nil end
    local p0 = fm.p0
    local t = ((p0[1] - o[1]) * fm.n[1] + (p0[2] - o[2]) * fm.n[2] + (p0[3] - o[3]) * fm.n[3]) / nd
    if cam.persp and t <= 0 then return nil end
    local q = { o[1] + d[1] * t - p0[1], o[2] + d[2] * t - p0[2], o[3] + d[3] * t - p0[3] }
    local r1, r2 = core.dot(q, fm.e1), core.dot(q, fm.e2)
    local a = (r1 * fm.d22 - r2 * fm.d12) / fm.det
    local b = (r2 * fm.d11 - r1 * fm.d12) / fm.det
    local t0, t1, t2 = fm.t0, fm.t1, fm.t2
    return t0[1] + a * (t1[1] - t0[1]) + b * (t2[1] - t0[1]), t0[2] + a * (t1[2] - t0[2]) + b * (t2[2] - t0[2])
  end

  function SH.texel(d, x, y)
    local v = d.view
    local u, w
    if v.kind == "uv" then u, w = canvasToUV(v, x, y)
    elseif d.fmap then u, w = SH.uvAt(v, d.fmap, x, y) end
    if not u then return nil end
    return floor(u), floor(w)
  end
  function SH.start(d, ev)
    local v = d.view
    local tex = getTex()
    d.shape = aseToolId()
    d.shTouched = {}
    if v.kind ~= "uv" then
      local _, _, fi = texelAt(v, ev.x, ev.y)
      if not fi then d.shDead = true; return end
      d.fmap = SH.faceMap(fi)
      if not d.fmap then d.shDead = true; return end
      d.cover = SH.cover(SH.island(fi), tex.w, tex.h)
    end
    d.sx, d.sy = SH.texel(d, ev.x, ev.y)
    if not d.sx then d.shDead = true; return end
    SH.move(d, ev)
  end

  function SH.points(kind, x0, y0, x1, y1, put)
    if kind == "line" then
      local dx, dy = abs(x1 - x0), -abs(y1 - y0)
      local sx, sy = x0 < x1 and 1 or -1, y0 < y1 and 1 or -1
      local err = dx + dy
      while true do
        put(x0, y0, true)
        if x0 == x1 and y0 == y1 then break end
        local e2 = 2 * err
        if e2 >= dy then err = err + dy; x0 = x0 + sx end
        if e2 <= dx then err = err + dx; y0 = y0 + sy end
      end
      return
    end
    if x0 > x1 then x0, x1 = x1, x0 end
    if y0 > y1 then y0, y1 = y1, y0 end
    local filled = kind == "filled_rectangle" or kind == "filled_ellipse"
    if kind == "rectangle" or kind == "filled_rectangle" then
      for y = y0, y1 do
        for x = x0, x1 do
          local edge = x == x0 or x == x1 or y == y0 or y == y1
          if edge or filled then put(x, y, edge) end
        end
      end
      return
    end

    local rowMin, rowMax = {}, {}
    local function plot(x, y)
      put(x, y, true)
      if not rowMin[y] or x < rowMin[y] then rowMin[y] = x end
      if not rowMax[y] or x > rowMax[y] then rowMax[y] = x end
    end
    local a, b = x1 - x0, y1 - y0
    local b1 = b & 1
    local dx, dy = 4 * (1 - a) * b * b, 4 * (b1 + 1) * a * a
    local err = dx + dy + b1 * a * a
    local ya = y0 + (b + 1) // 2
    local yb = ya - b1
    local aa, bb = 8 * a * a, 8 * b * b
    repeat
      plot(x1, ya); plot(x0, ya); plot(x0, yb); plot(x1, yb)
      local e2 = 2 * err
      if e2 <= dy then ya = ya + 1; yb = yb - 1; dy = dy + aa; err = err + dy end
      if e2 >= dx or 2 * err > dy then x0 = x0 + 1; x1 = x1 - 1; dx = dx + bb; err = err + dx end
    until x0 > x1
    while ya - yb < b do
      plot(x0 - 1, ya); plot(x1 + 1, ya); ya = ya + 1
      plot(x0 - 1, yb); plot(x1 + 1, yb); yb = yb - 1
    end
    if filled then
      for y, lo in pairs(rowMin) do
        for x = lo + 1, rowMax[y] - 1 do put(x, y, false) end
      end
    end
  end

  function SH.compute(d, ex, ey, shift)
    local tex = getTex()
    local tw, th = tex.w, tex.h
    local x0, y0, x1, y1 = d.sx, d.sy, ex, ey
    if shift then
      local dx, dy = x1 - x0, y1 - y0
      if d.shape == "line" then
        local ax, ay = abs(dx), abs(dy)
        if ax > 2 * ay then dy = 0 elseif ay > 2 * ax then dx = 0
        else local s = max(ax, ay); dx, dy = dx < 0 and -s or s, dy < 0 and -s or s end
      else
        local s = max(abs(dx), abs(dy))
        dx, dy = dx < 0 and -s or s, dy < 0 and -s or s
      end
      x1, y1 = x0 + dx, y0 + dy
    end
    local m, bp = d.mask, d.brushPix
    local out = {}
    local cover, uv = d.cover, d.view.kind == "uv"
    local function set(x, y, pix, rgba)
      if uv then
        if x < 0 or y < 0 or x >= tw or y >= th then return end
      else
        x, y = x % tw, y % th
      end
      local key = y * tw + x
      if cover and not cover[key] then return end
      out[key] = { pix, rgba }
    end
    SH.points(d.shape, x0, y0, x1, y1, function(x, y, outline)
      if outline then
        for i = 1, m.n do
          if bp then set(x + m.ox[i], y + m.oy[i], bp[i], m.rgba[i])
          else set(x + m.ox[i], y + m.oy[i], d.pixel, d.rgba) end
        end
      elseif not out[((y % th) * tw + x % tw)] then
        set(x, y, d.pixel, d.rgba)
      end
    end)
    return out
  end

  function SH.move(d, ev)
    if d.shDead then return end
    local ex, ey = SH.texel(d, ev.x, ev.y)
    if not ex then return end
    local key = ex .. "," .. ey .. "," .. tostring(ev.shiftKey)
    if key == d.shKey then return end
    d.shKey = key
    local tex = getTex()
    local data, img, tw = tex.data, tex.img, tex.w
    local old = d.shTouched
    pcall(function()
      for k, c in pairs(old) do img:drawPixel(k % tw, k // tw, c) end
    end)
    for k, c in pairs(old) do
      if data[k + 1] ~= c then st.noteTexel(k + 1, data[k + 1], c); data[k + 1] = c end
    end
    old = {}
    d.shPix = SH.compute(d, ex, ey, ev.shiftKey)
    for k, e in pairs(d.shPix) do
      local c = data[k + 1]
      old[k] = c
      if c ~= e[2] then st.noteTexel(k + 1, c, e[2]); data[k + 1] = e[2] end
    end
    pcall(function() for k, e in pairs(d.shPix) do img:drawPixel(k % tw, k // tw, e[2]) end end)
    d.shTouched = old
    repaint()
  end

  function SH.finish(d)
    if d.shDead or not d.shPix or next(d.shPix) == nil then return false end
    local tw, ww, wh = getTex().w, d.work.width, d.work.height
    for k, e in pairs(d.shPix) do
      local x, y = k % tw, k // tw
      if x < ww and y < wh then d.work:drawPixel(x, y, e[1]) end
    end
    local v = d.view
    st.lastPaint = (v.kind ~= "uv" and worldAt(v, st.mx or 0, st.my or 0)) or st.lastPaint
    return true
  end

  local function fillSelection(v, ev)
    local tx, ty = texelAt(v, ev.x, ev.y)
    if not tx then return end
    local spr, layer, frame, work = paintTarget()
    if not spr then return end
    local color = (ev.button == MouseButton.RIGHT) and app.bgColor or app.fgColor
    local pixel = pixelFor(spr, color)
    local tw, th = work.width, work.height
    local target = work:getPixel(tx, ty)
    if target == pixel then return end
    local probes = { { 0.5, 0.5 }, { 0.02, 0.02 }, { 0.98, 0.02 }, { 0.02, 0.98 }, { 0.98, 0.98 } }
    local n = 0
    local faces = copySet(targetFaces())
    for fi in pairs(MR.faces(faces)) do faces[fi] = true end
    for fi in pairs(faces) do
      local f = st.mesh.faces[fi]
      if f then
        local poly = {}
        local u0, v0, u1, v1 = math.huge, math.huge, -math.huge, -math.huge
        for k, t in ipairs(f.uv) do
          poly[k] = { t[1], t[2] }
          u0, v0, u1, v1 = min(u0, t[1]), min(v0, t[2]), max(u1, t[1]), max(v1, t[2])
        end
        for y = floor(v0), math.ceil(v1) - 1 do
          for x = floor(u0), math.ceil(u1) - 1 do
            for _, pr in ipairs(probes) do
              if pointInPoly(x + pr[1], y + pr[2], poly) then
                local px, py = x % tw, y % th
                if work:getPixel(px, py) == target then work:drawPixel(px, py, pixel); n = n + 1 end
                break
              end
            end
          end
        end
      end
    end
    if n > 0 then commitPaint(spr, layer, frame, work, "Fill selection on 3D model") end
  end

  local function fillAt(v, ev)
    if not st.objMode and next(targetFaces()) then return fillSelection(v, ev) end
    local tx, ty, fi = texelAt(v, ev.x, ev.y)
    if not tx then return end
    local spr, layer, frame, work = paintTarget()
    if not spr then return end
    local color = (ev.button == MouseButton.RIGHT) and app.bgColor or app.fgColor
    local pixel = pixelFor(spr, color)
    local tw, th = work.width, work.height

    local probes = { { 0.5, 0.5 }, { 0.02, 0.02 }, { 0.98, 0.02 }, { 0.02, 0.98 }, { 0.98, 0.98 } }
    local n = 0
    local function flood(tx, ty, fi)
      local poly
      if fi then
        poly = {}
        for k, t in ipairs(st.mesh.faces[fi].uv) do poly[k] = { t[1], t[2] } end
      end
      local function inside(x, y)
        if not poly then return true end
        for sy = -1, 1 do
          for sx = -1, 1 do
            for _, pr in ipairs(probes) do
              if pointInPoly(x + pr[1] + sx * tw, y + pr[2] + sy * th, poly) then return true end
            end
          end
        end
        return false
      end
      local target = work:getPixel(tx, ty)
      if target == pixel then return end
      local seen, stack = {}, { { tx, ty } }
      while #stack > 0 do
        local p = table.remove(stack)
        local x, y = p[1], p[2]
        local key = y * tw + x
        if not seen[key] and x >= 0 and y >= 0 and x < tw and y < th then
          seen[key] = true
          if work:getPixel(x, y) == target and inside(x, y) then
            work:drawPixel(x, y, pixel)
            n = n + 1
            stack[#stack + 1] = { x + 1, y }; stack[#stack + 1] = { x - 1, y }
            stack[#stack + 1] = { x, y + 1 }; stack[#stack + 1] = { x, y - 1 }
          end
        end
      end
    end

    local mirrored = MR.paintTexels(v, ev.x, ev.y, fi, tx, ty) or {}
    flood(tx, ty, fi)
    for _, mt in ipairs(mirrored) do flood(mt[1], mt[2], mt[3]) end
    if n > 0 then commitPaint(spr, layer, frame, work, "Fill on 3D model") end
  end

  local start3DMove
  local stopCamAnim
  local setMode

  local function pickVertexAt(v, x, y)
    local best, bd = nil, 8 * 8
    local ev = (not st.objMode and st.editObjs) and editableVerts() or nil
    for i, p in ipairs(st.mesh.verts) do
      local sx, sy = toCanvas(v, p)
      if sx and (not ev or ev[i]) then
        local d = (sx - x) ^ 2 + (sy - y) ^ 2
        if d <= bd and vertexVisible(v, p) then best, bd = i, d end
      end
    end
    return best
  end
  local function startMove(v, ev)
    local list = {}
    for vi in pairs(selVerts()) do local p = st.mesh.verts[vi]; list[#list + 1] = { vi, p[1], p[2], p[3] } end
    st.drag = { type = "move", view = v, x0 = ev.x, y0 = ev.y, list = list, snap = core.clone(st.mesh), started = false }
  end

  local function startXform(v, ev, kind)
    local vs = selVerts()
    if next(vs) == nil then return say(kind .. ": select something first") end
    local c = pivotOf(vs)
    local px, py = toCanvas(v, c)
    local list = {}
    for vi in pairs(vs) do local p = st.mesh.verts[vi]; list[#list + 1] = { vi, p[1], p[2], p[3] } end
    st.drag = { type = kind, view = v, x0 = ev.x, y0 = ev.y, px = px or ev.x, py = py or ev.y, c = c, list = list,
      snap = core.clone(st.mesh), started = false }
    if v.kind == "persp" then
      st.drag.R, st.drag.U, st.drag.F = camAxes()
      st.drag.uniform = true
    end
  end

  local function uvMouseDown(v, ev)
    local u, w = canvasToUV(v, ev.x, ev.y)
    local mesh = st.mesh
    if st.mode ~= "face" then
      local best, bd = nil, 8 * 8
      for fi, f in ipairs(mesh.faces) do
        for k, t in ipairs(f.uv) do
          local x, y = uvToCanvas(v, t[1], t[2])
          local d = (x - ev.x) ^ 2 + (y - ev.y) ^ 2
          if d < bd then bd, best = d, fi .. ":" .. k end
        end
      end
      if best then
        local fi, k = best:match("(%d+):(%d+)")
        local t0 = mesh.faces[tonumber(fi)].uv[tonumber(k)]
        local group = {}
        for fj, f in ipairs(mesh.faces) do
          for kk, t in ipairs(f.uv) do
            if abs(t[1] - t0[1]) < 1e-6 and abs(t[2] - t0[2]) < 1e-6 then group[fj .. ":" .. kk] = true end
          end
        end
        if ev.shiftKey then
          local on = not st.uvSel[best]
          for key in pairs(group) do st.uvSel[key] = on or nil end
        elseif not st.uvSel[best] then
          st.uvSel = group
        end
      end
      if best and st.uvSel[best] then
        local pts = {}
        for key in pairs(st.uvSel) do
          local a, b = key:match("(%d+):(%d+)")
          local f = mesh.faces[tonumber(a)]
          if f and f.uv[tonumber(b)] then local t = f.uv[tonumber(b)]; pts[#pts + 1] = { t, t[1], t[2] } end
        end
        st.drag = { type = "uvmove", view = v, x0 = ev.x, y0 = ev.y, pts = pts, snap = core.clone(mesh), started = false }
      elseif not best then
        st.drag = { type = "uvbox", view = v, x0 = ev.x, y0 = ev.y, shift = ev.shiftKey }
      end
    else
      local corner, cd = nil, 6 * 6
      for fi in pairs(targetFaces()) do
        local f = mesh.faces[fi]
        if f then
          for _, t in ipairs(f.uv) do
            local x, y = uvToCanvas(v, t[1], t[2])
            local d = (x - ev.x) ^ 2 + (y - ev.y) ^ 2
            if d <= cd then corner, cd = t, d end
          end
        end
      end
      if corner then
        local u0, w0 = corner[1], corner[2]
        local pts = {}
        for fi in pairs(targetFaces()) do
          for _, t in ipairs(mesh.faces[fi].uv) do
            if abs(t[1] - u0) < 1e-6 and abs(t[2] - w0) < 1e-6 then pts[#pts + 1] = { t, t[1], t[2] } end
          end
        end
        st.drag = { type = "uvmove", view = v, x0 = ev.x, y0 = ev.y, pts = pts, snap = core.clone(mesh), started = false }
        return changed()
      end
      local hit
      for fi = #mesh.faces, 1, -1 do
        local pts = {}
        for k, t in ipairs(mesh.faces[fi].uv) do pts[k] = { t[1], t[2] } end
        if uvVisible(fi) and pointInPoly(u, w, pts) and (not hit or (st.selF[fi] and not st.selF[hit])) then hit = fi end
      end
      if hit then
        if ev.shiftKey then st.selF[hit] = (not st.selF[hit]) or nil
        elseif not st.selF[hit] then st.selF = { [hit] = true } end
        if st.selF[hit] then
          local pts = {}
          for fi in pairs(st.selF) do
            for _, t in ipairs(mesh.faces[fi].uv) do pts[#pts + 1] = { t, t[1], t[2] } end
          end
          st.drag = { type = "uvmove", view = v, x0 = ev.x, y0 = ev.y, pts = pts, snap = core.clone(mesh), started = false,
            clickOnly = (not ev.shiftKey and not st.inDouble) and { f = hit } or nil }
        end
      else
        st.drag = { type = "uvbox", view = v, x0 = ev.x, y0 = ev.y, shift = ev.shiftKey }
      end
    end
    changed()
  end

  local function startPan(v, ev)
    st.drag = { type = "pan", view = v, x0 = ev.x, y0 = ev.y, panX = v.panX, panY = v.panY,
      target = v.target and { v.target[1], v.target[2], v.target[3] } }
  end

  local function zoomView(v, x, y, f)
    if v.kind == "persp" then
      v.dist = max(0.3, min(200, v.dist / f))
    elseif v.kind == "ortho" and v.ocam then
      local cx, cy = v.ox + v.ocam.cx, v.oy + v.ocam.cy
      local wu, wv = v.panX + (x - cx) / v.zoom, v.panY - (y - cy) / v.zoom
      v.zoom = max(2, min(2000, v.zoom * f))
      v.panX, v.panY = wu - (x - cx) / v.zoom, wv + (y - cy) / v.zoom
    elseif v.kind == "uv" and v.rect then
      local u, w = canvasToUV(v, x, y)
      v.zoom = max(0.25, min(64, v.zoom * f))
      local u2, w2 = canvasToUV(v, x, y)
      v.panX, v.panY = v.panX + (u - u2), v.panY + (w - w2)
    end
    v.dirty = true
    repaint()
  end

  local function rayAt(cam, v, x, y)
    local R, U, F = cam.R, cam.U, cam.F
    local xc, yc = (x - v.ox - cam.cx) / cam.k, -(y - v.oy - cam.cy) / cam.k
    if cam.persp then
      return cam.pos, { R[1] * xc + U[1] * yc - F[1], R[2] * xc + U[2] * yc - F[2], R[3] * xc + U[3] * yc - F[3] }
    end
    local u, w = cam.panX + xc, cam.panY + yc
    local far = 1000
    return { R[1] * u + U[1] * w + F[1] * far, R[2] * u + U[2] * w + F[2] * far, R[3] * u + U[3] * w + F[3] * far },
      { -F[1], -F[2], -F[3] }
  end

  function MR.paintTexels(v, x, y, fi, tx, ty)
    local m = st.mesh
    local f = fi and m.faces[fi]
    if not f or v.kind ~= "persp" or not v.ocam or not MR.on() then return nil end
    local tex = getTex()
    local P = core.pointAtUV(m, f, tx + 0.5, ty + 0.5)
    local nrm = core.faceNormal(m, f)
    if not P then
      local O, D = rayAt(v.ocam, v, x, y)
      local A = m.verts[f.v[1]]
      local den = core.dot(D, nrm)
      if abs(den) < 1e-9 then return nil end
      local t = ((A[1] - O[1]) * nrm[1] + (A[2] - O[2]) * nrm[2] + (A[3] - O[3]) * nrm[3]) / den
      P = { O[1] + D[1] * t, O[2] + D[2] * t, O[3] + D[3] * t }
    end
    local out = {}
    for _, r in ipairs(MR.refls()) do
      local q = core.reflect(P, r)
      local g, u, w = core.surfaceUV(m, q, core.reflectDir(nrm, r), 0.05)
      if g then
        local mx, my = floor(u) % tex.w, floor(w) % tex.h
        if not (mx == tx and my == ty) then out[#out + 1] = { mx, my, g, q } end
      end
    end
    return out
  end
  local function rayPlane(O, D, P0, N)
    local den = core.dot(D, N)
    if abs(den) < 1e-6 then return nil end
    local t = (core.dot(P0, N) - core.dot(O, N)) / den
    if t <= 0 then return nil end
    return { O[1] + D[1] * t, O[2] + D[2] * t, O[3] + D[3] * t }
  end

  function Cursor.draw(gc, v)
    local x, y = toCanvas(v, st.cursor)
    if not x then return end
    gc:save()
    for i = 0, 7 do
      local a, b = i*pi/4, (i+1)*pi/4
      gc.color = i%2 == 0 and Cursor.red or Cursor.white
      gc:beginPath()
      gc:moveTo(x+6*math.cos(a), y+6*math.sin(a))
      gc:lineTo(x+6*math.cos(b), y+6*math.sin(b))
      gc:stroke()
    end
    gc.color = Cursor.white
    gc:beginPath()
    gc:moveTo(x-9,y); gc:lineTo(x+9,y)
    gc:moveTo(x,y-9); gc:lineTo(x,y+9)
    gc:stroke()
    gc:restore()
  end

  function Cursor.place(v, x, y)
    local cam, buffer = v.ocam, v.buf
    if not cam or not buffer then return end
    local px, py = floor((x-v.ox)/v.scale), floor((y-v.oy)/v.scale)
    local depth
    if px >= 0 and py >= 0 and px < buffer.w and py < buffer.h then
      depth = buffer.dep[py*buffer.w+px+1]
      -- Use the raster sample center so the ray and interpolated depth agree.
      if depth and depth > -math.huge and depth < math.huge then
        x, y = v.ox+(px+0.5)*v.scale, v.oy+(py+0.5)*v.scale
      else
        depth = nil
      end
    end
    local origin, direction = rayAt(cam, v, x, y)
    local point
    if depth then
      local t = cam.persp and 1/depth or (core.dot(origin, cam.F)-depth)
      point = {origin[1]+t*direction[1], origin[2]+t*direction[2], origin[3]+t*direction[3]}
    else
      point = rayPlane(origin, direction, st.cursor, cam.F)
    end
    if point then Cursor.set(point) end
  end

  function Cursor.closeMenu()
    local dialog = o.cursorDlg
    if dialog then
      o.cursorDlg = nil
      dialog:close()
    end
  end

  function Cursor.menu(title, populate)
    if st.drag or st.loopCut then return end
    Cursor.closeMenu()
    local dialog
    dialog = Dialog{title=title, onclose=function()
      if o.cursorDlg == dialog then o.cursorDlg = nil end
      if not o.closing then focus3D() end
    end}
    local function button(label, action)
      dialog:button{text=label, onclick=function()
        action(dialog.data)
        Cursor.closeMenu()
      end}
      dialog:newrow()
    end
    populate(dialog, button)
    button("Cancel", function() end)
    o.cursorDlg = dialog
    dialog:show{wait=false}
  end

  function Cursor.coordinates()
    Cursor.menu("3D Cursor", function(dialog, button)
      for _, axis in ipairs({{"x", 1}, {"y", 3}, {"z", 2}}) do
        dialog:number{id=axis[1], label=axis[1]:upper(), text=tostring(st.cursor[axis[2]]), decimals=5}
      end
      button("Apply", function(data)
        if data.x and data.y and data.z then Cursor.set({data.x, data.z, data.y}) end
      end)
    end)
  end

  function Cursor.activeCenter()
    local active = st.activeElement
    if st.objMode then
      if st.activeObj and st.selObj[st.activeObj] then return core.objectOrigin(st.mesh,st.activeObj) end
      return nil
    end
    if not active or active.mode ~= st.mode then return nil end
    if active.mode == "face" then
      local face = st.mesh.faces[active.index]
      if face == active.ref and st.selF[active.index] then return core.faceCenter(st.mesh, face) end
      return nil
    end
    for index, point in pairs(active.points) do
      if st.mesh.verts[index] ~= point or not st.selV[index] then return nil end
    end
    return core.selectionCenter(st.mesh, active.points, false)
  end

  function Cursor.markActive(hit)
    if st.objMode then return end
    local active = { mode = st.mode }
    if st.mode == "face" then
      active.index = next(hit)
      active.ref = st.mesh.faces[active.index]
    else
      active.points = {}
      for index in pairs(hit) do active.points[index] = st.mesh.verts[index] end
    end
    st.activeElement = active
  end

  function Cursor.openPie(title, items, key)
    if st.drag or st.loopCut or st.pie then return end
    Cursor.closeMenu()
    local id = st.cur
    if not id or id == "uv" or not st.rectOf[id] then id = "persp" end
    local r = st.rectOf[id]
    if not r then return end
    local x, y = r.x+r.w/2, r.y+r.h/2
    if st.mouseWin == id and st.mx and st.my and st.mx >= r.x and st.mx < r.x+r.w
      and st.my >= r.y and st.my < r.y+r.h then x, y = st.mx, st.my end
    st.pie = {title=title, items=items, id=id, key=key, x=x, y=y}
    repaint()
  end

  function Cursor.updatePie(x, y)
    local pie = st.pie
    if not pie or st.cur ~= pie.id then return end
    local slot = core.pieSector(x-pie.x, y-pie.y, 15)
    if slot ~= pie.slot then pie.slot = slot; repaint() end
  end

  function Cursor.finishPie(confirm, stayIfEmpty)
    local pie = st.pie
    if not pie then return end
    local item = pie.slot and pie.items[pie.slot]
    if confirm and stayIfEmpty and not item then return end
    st.pie = nil
    if confirm and item and item[2] then item[2]() end
    repaint()
  end

  function Cursor.drawPie(gc, id, w, h)
    local pie = st.pie
    if not pie or id ~= pie.id then return end
    local margin = min(115,w*0.34)
    local x = max(margin,min(w-margin,pie.x))
    local y = max(56,min(h-56,pie.y))
    local positions = {{1,0},{0.66,0.62},{0,1},{-0.66,0.62},
                       {-1,0},{-0.66,-0.62},{0,-1},{0.66,-0.62}}
    local rx, ry = min(120,w*0.23), min(69,h*0.30)
    gc.color = COL.frameDark
    gc:beginPath()
    for i=0,24 do
      local a=i*pi/12
      local px,py=x+17*math.cos(a),y+17*math.sin(a)
      if i==0 then gc:moveTo(px,py) else gc:lineTo(px,py) end
    end
    gc:closePath(); gc:fill()
    gc.color = Cursor.white
    gc:fillText(pie.title, x-gc:measureText(pie.title).width/2, y-6)
    for i=1,8 do
      local item=pie.items[i]
      if item then
        local width=gc:measureText(item[1]).width+14
        local direction=positions[i]
        local px=max(4,min(w-width-4,x+direction[1]*rx-width/2))
        local py=max(3,min(h-20,y+direction[2]*ry-9))
        local selected=pie.slot==i and item[2]
        gc.color=selected and COL.btnPushed or COL.frameDark
        gc:fillRect(RX(floor(px),floor(py),width,18))
        gc.color=selected and COL.btnText or item[2] and Cursor.white or Cursor.inactive
        gc:fillText(item[1],px+7,py+2)
        item.bounds={px,py,width,18}
      end
    end
  end

  function Cursor.clickPie(ev)
    local pie=st.pie
    if st.cur ~= pie.id or ev.button == MouseButton.RIGHT then
      Cursor.finishPie(false)
      return
    end
    if ev.button ~= MouseButton.LEFT then return end
    for i,item in pairs(pie.items) do
      local b=item.bounds
      if b and ev.x>=b[1] and ev.x<b[1]+b[3] and ev.y>=b[2] and ev.y<b[2]+b[4] then
        pie.slot=i
        Cursor.finishPie(true)
        return
      end
    end
    Cursor.updatePie(ev.x,ev.y)
    Cursor.finishPie(true)
  end

  function Cursor.pivots(key)
    local function choose(mode)
      return function() st.pivot=mode; say("Pivot: " .. mode) end
    end
    Cursor.openPie("Pivot", {
      [1]={"3D Cursor",choose("3D Cursor")},
      [3]={"Individual Origins"},
      [5]={"Bounding Box Center",choose("Bounding Box Center")},
      [6]={"Active Element",Cursor.activeCenter() and choose("Active Element")},
      [7]={"Median Point",choose("Median Point")},
    }, key)
  end

  function Cursor.snapObjects(target, geometryOnly)
    local mesh, owners, groups = st.mesh, {}, {}
    for _,face in ipairs(mesh.faces) do
      local id=face.obj
      if id and not groups[id] then groups[id]={} end
      for _,index in ipairs(face.v) do
        local owner=owners[index]
        if owner and owner~=id and (st.selObj[id] or st.selObj[owner]) then
          return say("Snap: separate shared object vertices first")
        end
        owners[index]=id
        if id then groups[id][index]=true end
      end
    end
    pushUndo()
    for id in pairs(st.selObj) do
      local origin=core.objectOrigin(mesh,id)
      if origin then
        local position=target(origin)
        local from=geometryOnly and core.selectionCenter(mesh,groups[id],false) or origin
        for index in pairs(groups[id]) do
          local p=mesh.verts[index]
          for axis=1,3 do p[axis]=p[axis]+position[axis]-from[axis] end
        end
        core.setObjectOrigin(mesh,id,geometryOnly and origin or position)
      end
    end
    changed()
  end

  function Cursor.snapMenu(key)
    local function toGrid(p)
      return {core.snap(p[1], st.grid), core.snap(p[2], st.grid), core.snap(p[3], st.grid)}
    end
    local vertices = selVerts()
    local editable = next(vertices) ~= nil
    local active = Cursor.activeCenter()
    local function move(fn)
      pushUndo()
      transformVerts(vertices, fn)
      changed()
    end
    Cursor.openPie("Snap", {
      [1]={"Selection to Grid",editable and function()
        if st.objMode then Cursor.snapObjects(toGrid) else move(toGrid) end
      end},
      [2]={"Cursor to Active",active and function() Cursor.set(active) end},
      [3]={"Cursor to Selected",editable and function()
        local center = Cursor.center(vertices)
        if center then Cursor.set(center) end
      end},
      [4]={"Cursor to World Origin",function() Cursor.set({0, 0, 0}) end},
      [5]={"Cursor to Grid",function() Cursor.set(toGrid(st.cursor)) end},
      [6]={"Selection to Cursor (Keep Offset)",editable and function()
        local center = Cursor.center(vertices)
        if not center then return end
        local dx, dy, dz = st.cursor[1]-center[1], st.cursor[2]-center[2], st.cursor[3]-center[3]
        move(function(p) return {p[1]+dx, p[2]+dy, p[3]+dz} end)
      end},
      [7]={"Selection to Cursor",editable and function()
        local target=function() return st.cursor end
        if st.objMode then Cursor.snapObjects(target) else move(target) end
      end},
      [8]={"Selection to Active",editable and active and function()
        local target=function() return active end
        if st.objMode then Cursor.snapObjects(target) else move(target) end
      end},
    }, key)
  end

  function Cursor.centerView()
    local v = V[st.cur] or V.persp
    if v.kind == "uv" then v = V.persp end
    if v.kind == "persp" then
      v.target = { st.cursor[1], st.cursor[2], st.cursor[3] }
    else
      v.panX, v.panY = core.dot(st.cursor, v.R), core.dot(st.cursor, v.U)
    end
    v.dirty = true
    repaint()
  end

  function Cursor.triangulate()
    if st.objMode or st.drag then return end
    local faces = targetFaces()
    if not next(faces) then return say("Triangulate: select faces in Edit Mode") end
    local count, added = core.triangulateFaces(st.mesh, faces)
    if count == 0 then return say("Triangulate: no suitable faces") end
    pushUndo()
    if st.mode == "face" then
      for fi in pairs(added) do faces[fi] = true end
      selectFaces(faces)
    end
    st.activeElement = nil
    say("Triangulated " .. count .. " faces")
    changed()
  end

  function Cursor.mergeDistance()
    if st.objMode or st.drag then return end
    local vertices = selVerts()
    if not next(vertices) then return say("Merge by Distance: select vertices in Edit Mode") end
    Cursor.menu("Merge by Distance", function(dialog, button)
      dialog:number{id="distance", label="Distance", text="0.0001", decimals=6}
      button("Merge", function(data)
        local distance = tonumber(data.distance)
        if not distance or distance <= 0 or distance == math.huge then return say("Enter a positive distance") end
        local count = core.weld(st.mesh, distance, vertices)
        if count == 0 then return say("No selected vertices within the distance") end
        pushUndo()
        clearSel()
        st.activeElement = nil
        say("Merged " .. count .. " vertices")
        changed()
      end)
    end)
  end

  function Cursor.objectInfo(gc, r, y)
    local function xyz(p)
      return string.format("X %.3f   Y %.3f   Z %.3f", p[1], p[3], p[2])
    end
    local info = st.objectInfo
    if not info then
      local id, vertices, faceCount = st.activeObj, {}, 0
      if id then
        for _, f in ipairs(st.mesh.faces) do
          if f.obj == id then
            faceCount = faceCount + 1
            for _, index in ipairs(f.v) do vertices[index]=true end
          end
        end
      end
      info = {"World Origin   X 0   Y 0   Z 0"}
      if faceCount > 0 then
        local lo,hi = core.bounds(st.mesh, vertices)
        table.insert(info,1,string.format("%s   |   %d vertices / %d faces",objName(id),count(vertices),faceCount))
        info[#info+1]="Bounds Center   "..xyz({(lo[1]+hi[1])/2,(lo[2]+hi[2])/2,(lo[3]+hi[3])/2})
        info[#info+1]="Dimensions   "..xyz({hi[1]-lo[1],hi[2]-lo[2],hi[3]-lo[3]})
        info[#info+1]="Object Origin   "..xyz(core.objectOrigin(st.mesh,id))
        if st.objMode then
          local rot,stretch=core.objectFrameParts(st.mesh,id)
          local level=sqrt(rot[1][1]^2+rot[1][3]^2)
          local x=level>1e-8 and atan(rot[3][2],rot[2][2]) or 0
          local y=atan(-rot[1][2],level)
          local z=level>1e-8 and atan(rot[1][3],rot[1][1]) or atan(-rot[3][1],rot[3][3])
          info[#info+1]="Rotation °   "..xyz({core.clean(math.deg(x)),core.clean(math.deg(z)),core.clean(math.deg(y))})
          info[#info+1]="Scale   "..xyz({stretch[1][1],stretch[2][2],stretch[3][3]})
        end
      end
      st.objectInfo = info
    end
    local x = r.x+5
    local lines = {table.unpack(info)}
    lines[#lines+1] = "3D Cursor   "..xyz(st.cursor)
    local width = 0
    for _,line in ipairs(lines) do width=max(width,gc:measureText(line).width) end
    gc.color=Cursor.panel
    gc:fillRect(RX(x,y,min(r.w-10,width+12),#lines*14+6))
    for i,line in ipairs(lines) do
      gc.color=i==1 and Cursor.white or Cursor.inactive
      gc:fillText(line,x+6,y+4+(i-1)*14)
    end
  end

  function Cursor.drawObjectOrigin(gc,v)
    if not st.objMode or not st.activeObj or not st.selObj[st.activeObj] then return end
    local p=(st.mesh.objOrigins or {})[st.activeObj]
    if not p then
      if st.originMarkerId~=st.activeObj or st.originMarkerMesh~=st.mesh then
        st.originMarkerId,st.originMarkerMesh=st.activeObj,st.mesh
        st.originMarker=core.objectOrigin(st.mesh,st.activeObj)
      end
      p=st.originMarker
    end
    if p then
      local x,y=toCanvas(v,p)
      if x then
        gc.color=Cursor.panel; gc:fillRect(RX(floor(x)-3,floor(y)-3,7,7))
        gc.color=COL.statusKey; gc:fillRect(RX(floor(x)-1,floor(y)-1,3,3))
      end
    end
  end

  function Cursor.copyObjects()
    if not st.objMode or not next(st.selObj) then return end
    local mesh=core.newMesh()
    core.copyObjects(st.mesh,mesh,st.selObj)
    objectClipboard={mesh=mesh,objects={}}
    for _,f in ipairs(mesh.faces) do objectClipboard.objects[f.obj]=true end
    say("Copied object meshes and UVs")
  end

  function Cursor.pasteObjects()
    if not st.objMode or not objectClipboard then return end
    pushUndo()
    local faces=core.copyObjects(objectClipboard.mesh,st.mesh,objectClipboard.objects)
    selectFaces(faces)
    if next(faces) then st.activeObj=st.mesh.faces[next(faces)].obj end
    say("Pasted object meshes")
    changed()
  end

  function Cursor.renameObject()
    if not st.objMode or not st.activeObj then return end
    local id = st.activeObj
    Cursor.menu("Rename Active Object", function(dialog,button)
      dialog:entry{id="name",label="Name",text=objName(id),focus=true}
      dialog:newrow()
      button("Rename", function(data)
        local name=(data.name or ""):gsub("^%s+",""):gsub("%s+$",""):gsub("[\r\n]"," ")
        if name=="" or name==objName(id) then return end
        st.mesh.objNames[id] = core.uniqueName(st.mesh,name)
        pushUndo()
        say("Renamed to "..objName(id))
        changed()
      end)
    end)
  end

  function Cursor.setObjectOrigins(toCursor)
    if not st.objMode or not next(st.selObj) then return end
    pushUndo()
    for id in pairs(st.selObj) do
      local origin=toCursor and st.cursor or core.selectionCenter(st.mesh,core.objectVertices(st.mesh,id),false)
      if origin then core.setObjectOrigin(st.mesh,id,origin) end
    end
    say(toCursor and "Object origins moved to 3D Cursor" or "Object origins moved to median of geometry")
    changed()
  end

  function Cursor.applyItems()
    local function apply(label,location,rotation,scale)
      return {label,function()
        if not st.objMode or not next(st.selObj) then return end
        pushUndo()
        for id in pairs(st.selObj) do core.applyObjectTransform(st.mesh,id,location,rotation,scale) end
        say("Applied "..label)
        changed()
      end}
    end
    return {
      apply("Location",true,false,false),
      apply("Rotation",false,true,false),
      apply("Scale",false,false,true),
      apply("All Transforms",true,true,true),
      apply("Rotation & Scale",false,true,true),
    }
  end

  function Cursor.openContext(x,y,applyOnly)
    local context = {x=x,y=y,id=st.cur,first=1}
    function context.show(title, items)
      context.title,context.items,context.first,context.hover = title,items,1,nil
      st.context = context
      repaint()
    end
    local function sub(title,items)
      return function()
        local entries={}
        for _,entry in ipairs(items) do entries[#entries+1]=entry end
        entries[#entries+1]={"Back", context.root}
        context.show(title,entries)
      end
    end
    function context.root()
      if st.objMode then
        context.show("Object",{
          {"Shade Smooth"}, {"Shade Auto Smooth"}, {"Shade Flat (current)"},
          {"Convert To",nil,nil,true},
          {"Set Origin",sub("Set Origin",{
            {"Geometry to Origin",function() Cursor.snapObjects(function(p) return p end,true) end},
            {"Origin to Geometry",function() Cursor.setObjectOrigins(false) end},
            {"Origin to 3D Cursor",function() Cursor.setObjectOrigins(true) end},
          }),nil,true},
          {"Apply",sub("Apply",Cursor.applyItems()),"Ctrl+A",true},
          {"Copy Objects",Cursor.copyObjects,"Ctrl+C"},
          {"Paste Objects",objectClipboard and Cursor.pasteObjects,"Ctrl+V"},
          {"Duplicate Objects",function() opDuplicate(true); o.actions.grab() end,"Shift+D"},
          {"Duplicate Linked",nil,"Alt+D"},
          {"Rename Active Object",Cursor.renameObject,"F2"},
          {"Mirror",sub("Mirror",{
            {"X Global",function() opMirror({1,0,0}) end},
            {"Y Global",function() opMirror({0,0,1}) end},
            {"Z Global",function() opMirror({0,1,0}) end},
          }),nil,true},
          {"Snap",function()
            st.mx,st.my,st.mouseWin=x,y,context.id
            Cursor.snapMenu()
          end,nil,true},
          {"Parent",nil,nil,true}, {"Move to Collection",nil,"M"},
          {"Insert Keyframe",nil,"I"}, {"Insert Keyframe with Keying Set",nil,"K"},
          {"Delete",opDelete,"X"},
        })
      else
        context.show("Face",{
          {"Inset Faces",startInset,"I"},
          {"Extrude Faces",opExtrude,"E"},
          {"Triangulate Faces",Cursor.triangulate,"Ctrl+T"},
          {"Flip Normals",opFlip},
          {"Delete Faces",opDelete,"X"},
        })
      end
    end
    if applyOnly then context.show("Apply",Cursor.applyItems()) else context.root() end
  end

  function Cursor.openTools(x,y)
    local menu = {id=st.cur,x=x,y=y,title="Tools",first=1}
    local function show(title, entries)
      menu.title,menu.items,menu.first,menu.hover=title,entries,1,nil
      st.context=menu
      repaint()
    end
    local function item(label,tool)
      return {label,function()
        local ok=pcall(function() app.tool=tool end)
        if ok and aseToolId()==tool then
          if st.alt then o.setAlt(false) end
          updateCursor()
          say(label.." selected")
        else
          say("Tool unavailable: "..label)
        end
      end,aseToolId()==tool and "Active" or nil}
    end
    local main
    local function shapes()
      show("Shape Tools",{
        item("Line","line"),item("Curve","curve"),item("Rectangle","rectangle"),
        item("Filled Rectangle","filled_rectangle"),item("Ellipse","ellipse"),
        item("Filled Ellipse","filled_ellipse"),item("Contour","contour"),item("Polygon","polygon"),
        {"Back",main},
      })
    end
    main=function()
      show("Tools",{
        {"Native toolbar / 2D Texture",function() st.showNativeToolsOnUp=true end},
        item("Model / Move","move"),item("Pencil","pencil"),item("Eraser","eraser"),
        item("Eyedropper","eyedropper"),item("Paint Bucket","paint_bucket"),item("Spray","spray"),
        {"Shape Tools",shapes,nil,true},item("Blur","blur"),item("Jumble","jumble"),
        item("Hand","hand"),item("Zoom","zoom"),
      })
    end
    main()
  end

  function Cursor.contextHit(context,x,y)
    local r=context.bounds
    if not r or x<r.x or x>=r.x+r.w or y<r.y+22 or y>=r.y+r.h-3 then return nil end
    return context.first+floor((y-r.y-22)/17)
  end

  function Cursor.drawContext(gc,id,w,h)
    local context=st.context
    if not context or context.id~=id then return end
    local rowCount=min(#context.items,max(1,floor((h-30)/17)))
    local height,width=25+rowCount*17,min(290,w-8)
    local x=max(4,min(w-width-4,context.x))
    local y=max(3,min(h-height-3,context.y))
    context.bounds={x=x,y=y,w=width,h=height}
    context.rows=rowCount
    gc.color=Cursor.panel
    gc:fillRect(RX(x,y,width,height))
    gc.color=Cursor.white
    gc:fillText(context.title,x+9,y+4)
    gc.color=COL.btnBorder
    gc:fillRect(RX(x+5,y+20,width-10,1))
    for row=0,rowCount-1 do
      local index=context.first+row
      local entry=context.items[index]
      local top=y+22+row*17
      if context.hover==index and entry[2] then
        gc.color=COL.btnPushed
        gc:fillRect(RX(x+3,top,width-6,17))
      end
      gc.color=entry[2] and Cursor.white or Cursor.inactive
      gc:fillText(entry[1],x+9,top+2)
      local suffix=entry[3] or (entry[4] and ">" or nil)
      if suffix then gc:fillText(suffix,x+width-gc:measureText(suffix).width-9,top+2) end
    end
  end

  function Cursor.contextClick(ev)
    local context=st.context
    local index=Cursor.contextHit(context,ev.x,ev.y)
    local entry=index and context.items[index]
    if ev.button==MouseButton.LEFT and entry then
      if not entry[2] then return say(entry[1].." is unavailable in this workspace") end
      st.context=nil
      st.mx,st.my,st.mouseWin=context.x,context.y,context.id
      entry[2]()
    else
      st.context=nil
    end
    repaint()
  end

  function Cursor.applyKey(k,code)
    local context=st.context
    if not context or context.title~="Apply" then return false end
    local direction=0
    if code=="ArrowDown" or k=="down" then direction=1
    elseif code=="ArrowUp" or k=="up" then direction=-1 end
    if direction~=0 then
      context.hover=(context.hover or (direction>0 and 0 or 1))
      context.hover=(context.hover-1+direction)%#context.items+1
      local rows=context.rows or #context.items
      context.first=min(context.hover,max(context.first,context.hover-rows+1))
      repaint()
      return true
    end
    if code=="Enter" or code=="NumpadEnter" or k=="enter" then
      local entry=context.items[context.hover or 1]
      st.context=nil
      if entry and entry[2] then entry[2]() end
      return true
    end
    return false
  end

  start3DMove = function(v, x, y, grab, anchor)
    local cam = v.ocam
    local N = nearestAxis(cam.F)
    local O, D = rayAt(cam, v, x, y)
    local P0
    if anchor then
      P0 = { anchor[1], anchor[2], anchor[3] }
    elseif grab then
      local center = Cursor.center(selVerts()) or {0, 0, 0}
      P0 = rayPlane(O, D, center, N) or center
    else
      local s, b = v.scale, v.buf
      local px, py = floor((x - v.ox) / s), floor((y - v.oy) / s)
      local iz = (px >= 0 and py >= 0 and px < b.w and py < b.h) and b.dep[py * b.w + px + 1] or nil
      if iz and iz > -math.huge and iz < math.huge then
        if cam.persp then
          local zc = 1 / iz
          P0 = { O[1] + D[1] * zc, O[2] + D[2] * zc, O[3] + D[3] * zc }
        else
          local u, w = cam.panX + (x - v.ox - cam.cx) / cam.k, cam.panY - (y - v.oy - cam.cy) / cam.k
          local R, U, F = cam.R, cam.U, cam.F
          P0 = { R[1] * u + U[1] * w + F[1] * iz, R[2] * u + U[2] * w + F[2] * iz, R[3] * u + U[3] * w + F[3] * iz }
        end
      else
        P0 = Cursor.center(selVerts()) or {0, 0, 0}
      end
    end
    local list = {}
    for vi in pairs(selVerts()) do local p = st.mesh.verts[vi]; list[#list + 1] = { vi, p[1], p[2], p[3] } end
    st.drag = { type = "move3d", view = v, x0 = x, y0 = y, cam = cam, P0 = P0, N = N, list = list,
      snap = core.clone(st.mesh), started = false, grab = grab, mirCands = grab and st.mirCands or nil }
    st.mirCands = nil
  end

  local function startExtrude()
    local tf = copySet(targetFaces())
    if next(tf) == nil then return say("E: select faces to extrude") end
    local v = V.persp
    if not v.ocam then return end
    local pre = core.clone(st.mesh)
    local selSnap = { f = {}, v = {} }
    for k in pairs(st.selF) do selSnap.f[k] = true end
    for k in pairs(st.selV) do selSnap.v[k] = true end

    local mf = MR.faces(tf)
    if next(mf) and MR.touch(tf, mf) then
      for fi in pairs(mf) do tf[fi] = true; if st.mode == "face" then st.selF[fi] = true end end
      mf = {}
    end

    local n = { 0, 0, 0 }
    for fi in pairs(tf) do
      local fn = core.faceNormal(st.mesh, st.mesh.faces[fi])
      n[1], n[2], n[3] = n[1] + fn[1], n[2] + fn[2], n[3] + fn[3]
    end
    n = core.norm(n)
    if n[1] == 0 and n[2] == 0 and n[3] == 0 then
      st.selF, st.selV = selSnap.f, selSnap.v
      return say("E: faces point in opposite directions")
    end
    local tw, th = texSize()
    local mcap = next(mf) and core.extrude(st.mesh, mf, 0, st.pxPerUnit, tw, th) or nil
    local cap = core.extrude(st.mesh, tf, 0, st.pxPerUnit, tw, th)
    if st.mode ~= "face" then st.selV = cap end
    local x, y = st.mx or (v.ox + v.ocam.cx), st.my or (v.oy + v.ocam.cy)
    st.mirCands = mcap
    start3DMove(v, x, y, true)
    local d = st.drag
    d.snap, d.selSnap, d.extrude = pre, selSnap, true
    d.axis = n
    d.P0 = pivotOf(selVerts())
    st.dirtyModel = true
    st.msg = "Extrude: move the mouse, click to confirm, RMB/Esc to cancel"
    changed()
  end

  local function finishGrab(cancel)
    local d = st.drag
    if not d or not d.grab then return end
    st.drag = nil
    if cancel then
      st.mesh = d.snap
      st.dirtyModel = false
      if d.selSnap then st.selF, st.selV = d.selSnap.f, d.selSnap.v end
      st.msg = d.extrude and "Extrude cancelled" or (d.type == "rotate3d" and "Rotate cancelled")
        or (d.type == "scale3d" and "Scale cancelled") or "Move cancelled"
    else
      st.msg = nil
    end
    changed()
  end

  local function onmousedown(ev)
    if st.context then return Cursor.contextClick(ev) end
    if st.pie then return Cursor.clickPie(ev) end
    if st.loopCut then
      local lc = st.loopCut
      if ev.button == MouseButton.RIGHT then
        if lc.phase == "preview" then LC.cancel() else LC.finish(false) end
      elseif ev.button == MouseButton.LEFT then
        if lc.phase == "preview" then st.mx, st.my = ev.x, ev.y; LC.hover(); LC.apply() else LC.finish(true) end
      end
      return
    end
    if st.drag and (st.drag.type=="bevel" or st.drag.type=="inset") then
      if ev.button==MouseButton.RIGHT then finishEditTool(true)
      elseif ev.button==MouseButton.LEFT then finishEditTool(false) end
      return
    end
    if st.drag and st.drag.grab then return finishGrab(ev.button == MouseButton.RIGHT) end
    local dbl = st.dblAt and st.dblAt.pending and abs(ev.x - st.dblAt.x) <= 4 and abs(ev.y - st.dblAt.y) <= 4
    st.dblAt = nil
    st.inDouble = dbl
    if ev.altKey and ev.button ~= MouseButton.MIDDLE and not ev.spaceKey then
      local r = rectAt(ev.x, ev.y)
      if r and not altPicks() then
        if r.view.kind == "persp" and ev.button == MouseButton.LEFT then LC.loopSelect(r.view, ev) end
      elseif r then pickColor(r.view, ev) end
      return
    end
    local mb, mbBox = modeButtonAt(ev.x, ev.y)
    if mb == "snap" then
      PLUGIN.preferences.snap = not snapOn()
      say(snapOn() and "Snapping on (hold Ctrl to move freely)" or "Snapping off (hold Ctrl to snap)")
      return
    elseif mb == "grid" then
      if ev.x < mbBox.x + GRID_ARROW + 2 then setGrid(st.grid / 2)
      elseif ev.x >= mbBox.x + mbBox.w - GRID_ARROW - 2 then setGrid(st.grid * 2)
      else st.drag = { type = "gridscrub", view = V.persp, x0 = ev.x, y0 = ev.y, g0 = st.grid, moved = false } end
      return
    elseif mb == "mirA" then return MR.click("a")
    elseif mb == "mirZ" then return MR.click("z")
    elseif mb == "miroff" then
      local m = MR.state()
      if ev.x < mbBox.x + GRID_ARROW + 2 then MR.setOff(m.off[m.last] - 1 / GRID_SHOWN)
      elseif ev.x >= mbBox.x + mbBox.w - GRID_ARROW - 2 then MR.setOff(m.off[m.last] + 1 / GRID_SHOWN)
      else st.drag = { type = "mirscrub", view = V.persp, x0 = ev.x, y0 = ev.y, o0 = m.off[m.last], moved = false } end
      return
    elseif mb == "fullscreen" then return toggleMax(st.cur)
    elseif mb == "tools" then return Cursor.openTools(mbBox.x,mbBox.y+mbBox.h+3)
    elseif mb == "uvwin" then return o.actions.toggleUVWindow()
    elseif mb == "touchpad" then
      PLUGIN.preferences.touchpad = not touchpadOn()
      say(touchpadOn() and "Touchpad: 2 fingers orbit, Cmd+2 fingers zoom, Shift+2 fingers pan, pinch zoom"
        or "Mouse: wheel zooms, right/middle drag orbits")
      return
    elseif mb == "objmode" then return setObjectMode(not st.objMode)
    elseif mb then setMode(mb); return end
    if maxBoxAt(ev.x, ev.y) then return toggleMax(st.cur) end
    local r = rectAt(ev.x, ev.y)
    if not r then return end
    local v = r.view
    st.msg = nil
    st.lastView = v
    if v.kind == "ortho" then st.activeOrtho = v end
    if v.kind ~= "uv" and ev.shiftKey and ev.button == MouseButton.RIGHT then
      return Cursor.place(v, ev.x, ev.y)
    end
    local act = toolAction()
    if v.kind == "persp" and ev.button == MouseButton.RIGHT and not ev.spaceKey then
      local fi = pickFace(v,ev.x,ev.y)
      local object = fi and st.mesh.faces[fi].obj
      local eligible = st.objMode and (next(st.selObj) or (act=="model" and object))
        or not st.objMode and (st.mode=="face" and next(st.selF) or act=="model" and fi)
      if eligible then
        st.drag={type="orbit",view=v,x0=ev.x,y0=ev.y,yaw=v.yaw,pitch=v.pitch,
          moved=false,noPick=true,contextFace=fi,contextOnClick=true}
        return
      end
    end
    if v.kind == "persp" and (ev.button == MouseButton.MIDDLE or ev.spaceKey or act == "pan"
      or (ev.button == MouseButton.RIGHT and (act == "model" or not pickFace(v, ev.x, ev.y)))) then
      if ev.shiftKey then return startPan(v, ev) end
      st.drag = { type = "orbit", view = v, x0 = ev.x, y0 = ev.y, yaw = v.yaw, pitch = v.pitch, moved = false, noPick = true }
      return
    end
    local offTexture = false
    if v.kind == "uv" and v.rect then
      local u, w = canvasToUV(v, ev.x, ev.y)
      local tw, th = texSize()
      offTexture = u < 0 or w < 0 or u >= tw or w >= th
    end
    if ev.button == MouseButton.MIDDLE or ev.spaceKey or act == "pan"
      or (ev.button == MouseButton.RIGHT and (act == "model" or offTexture)) then
      return startPan(v, ev)
    end
    if act == "zoom" then return zoomView(v, ev.x, ev.y, (ev.altKey or ev.button == MouseButton.RIGHT) and (1 / 1.5) or 1.5) end
    if act == "pick" then pickColor(v, ev); return end
    if (act == "paint" or act == "erase" or act == "fill") and st.xray and v.kind == "persp" then
      return say("X-ray is on: painting is off (press Z)")
    end
    if act == "paint" or act == "erase" then
      paintBegin(v, ev, act == "erase")
      if st.drag and st.drag.type == "paint" and act == "paint" and SH.tools[aseToolId()] then
        SH.start(st.drag, ev)
      elseif st.drag and st.drag.type == "paint" then
        if ev.shiftKey and st.lastPaint then
          local sx, sy = toCanvas(v, st.lastPaint)
          if sx then st.drag.lx, st.drag.ly = sx, sy end
        end
        paintAt(st.drag, ev.x, ev.y)
      end
      return
    end
    if act == "fill" then return fillAt(v, ev) end

    if v.kind == "uv" then return uvMouseDown(v, ev) end
    if v.kind == "persp" then
      if st.xform ~= "move" then startXform(v, ev, st.xform); repaint(); return end

      if st.mode == "edge" then
        local a, b, p = pickEdge(v, ev.x, ev.y)
        if a then
          local both = st.selV[a] and st.selV[b]
          if ev.shiftKey then
            if both then st.selV[a], st.selV[b] = nil, nil else st.selV[a], st.selV[b] = true, true end
          elseif not both then st.selV = { [a] = true, [b] = true } end
          st.uvSel = {}
          if st.selV[a] and st.selV[b] then
            Cursor.markActive({[a]=true,[b]=true})
            start3DMove(v, ev.x, ev.y, false, p)
            if not ev.shiftKey and not dbl then st.drag.clickOnly = { e = { a, b } } end
          end
          changed()
        else
          st.drag = { type = "box", view = v, x0 = ev.x, y0 = ev.y, shift = ev.shiftKey }
        end
        return
      end
      if st.mode == "vertex" then
        local vi = pickVertexAt(v, ev.x, ev.y)
        if vi then
          if ev.shiftKey then st.selV[vi] = (not st.selV[vi]) or nil
          elseif not st.selV[vi] then st.selV = { [vi] = true } end
          st.uvSel = {}
          if st.selV[vi] then
            Cursor.markActive({[vi]=true})
            start3DMove(v, ev.x, ev.y, false, st.mesh.verts[vi])
            if not ev.shiftKey and not dbl then st.drag.clickOnly = { v = vi } end
          end
          changed()
        else
          st.drag = { type = "box", view = v, x0 = ev.x, y0 = ev.y, shift = ev.shiftKey }
        end
        return
      end

      local fi = pickFace(v, ev.x, ev.y)
      if fi then
        local hit = { [fi] = true }
        if st.objMode then
          local obj = st.mesh.faces[fi].obj
          hit = facesOfObjects({ [obj] = true })
          st.activeObj = obj
        end
        if ev.shiftKey or not st.selF[fi] then applyClickSelection(hit, ev.shiftKey) end
        if st.selF[fi] then
          Cursor.markActive(hit)
          start3DMove(v, ev.x, ev.y)
          if not ev.shiftKey and not dbl then st.drag.clickOnly = { f = fi } end
        end
        changed()
      else
        st.drag = { type = "box", view = v, x0 = ev.x, y0 = ev.y, shift = ev.shiftKey }
      end
      return
    end
    if st.xform == "move" then
      local pts, hb = handlePoints(v)
      if pts then
        for _, h in ipairs(pts) do
          if abs(ev.x - h[1]) <= 5 and abs(ev.y - h[2]) <= 5 then
            local list = {}
            for vi in pairs(selVerts()) do local p = st.mesh.verts[vi]; list[#list + 1] = { vi, p[1], p[2], p[3] } end
            st.drag = { type = "handle", side = h[3], view = v, x0 = ev.x, y0 = ev.y, hb = hb, list = list,
              snap = core.clone(st.mesh), started = false }
            return
          end
        end
      end
      local hit = hitTest(v, ev.x, ev.y, ev.altKey)
      if hit then
        if ev.shiftKey or not anySelectedIn(hit) then applyClickSelection(hit, ev.shiftKey) end
        if anySelectedIn(hit) then Cursor.markActive(hit); startMove(v, ev) end
        changed()
      else
        st.drag = { type = "box", view = v, x0 = ev.x, y0 = ev.y, shift = ev.shiftKey }
      end
    else
      startXform(v, ev, st.xform)
      repaint()
    end
  end

  local function setAlt(on)
    on = on and true or false
    if st.alt == on then return end
    st.alt = on
    updateCursor()
    repaint()
  end
  o.setAlt = setAlt

  local function onmousemove(ev)
    st.mx, st.my, st.mouseWin = ev.x, ev.y, st.cur
    if st.context then
      local hover=Cursor.contextHit(st.context,ev.x,ev.y)
      if hover~=st.context.hover then st.context.hover=hover; repaint() end
      return
    end
    if st.pie then return Cursor.updatePie(ev.x, ev.y) end
    if st.loopCut and st.cur == "persp" then
      if st.loopCut.phase == "preview" then LC.hover() else LC.slide(ev.x, ev.y) end
      return
    end
    if (ev.altKey and true or false) ~= (st.alt or false) then setAlt(ev.altKey) end
    if st.alt then repaint() end
    local r = rectAt(ev.x, ev.y)
    if r and r.view.kind == "ortho" and not st.drag then st.hover = r.view end
    local d = st.drag
    if not d then
      local act = toolAction()
      if act == "paint" or act == "erase" then repaint() end
      return
    end
    local v = d.view
    local dx, dy = ev.x - d.x0, ev.y - d.y0
    if d.type=="bevel" or d.type=="inset" then
      if v ~= V[st.cur] then return end
      local precision=ev.shiftKey and 0.1 or 1
      local travel=d.kind=="bevelVertex" and sqrt(dx*dx+dy*dy) or dx
      local amount, depth=max(0,travel*d.factor*precision), 0
      if d.type=="inset" then
        depth=d.depth
        if ev.ctrlKey then
          if not d.depthDrag then d.depthDrag={y=ev.y,depth=depth} end
          amount=d.amount
          depth=d.depthDrag.depth+(d.depthDrag.y-ev.y)*d.factor*precision
        else
          if d.depthDrag then
            d.widthBase,d.x0,d.y0=d.amount,ev.x,ev.y
            d.depthDrag=nil
          end
          dx,dy=ev.x-d.x0,ev.y-d.y0
          local distance=d.widthBase and dx or sqrt(dx*dx+dy*dy)
          amount=max(0,(d.widthBase or 0)+distance*d.factor*precision)
        end
      end
      if d.amount~=amount or d.depth~=depth then previewEditTool(d,amount,depth) end
      return
    end
    if d.type == "gridscrub" then
      local steps = (dx >= 0) and floor(dx / 12) or -floor(-dx / 12)
      if steps ~= 0 then d.moved = true end
      if d.moved then setGrid(d.g0 * 2 ^ steps) end
      return
    end
    if d.type == "mirscrub" then
      local steps = (dx >= 0) and floor(dx / 4) or -floor(-dx / 4)
      if steps ~= 0 then d.moved = true end
      if d.moved then MR.setOff(d.o0 + steps / GRID_SHOWN) end
      return
    end
    if d.type == "pan" then
      if v.kind == "ortho" then
        v.panX = d.panX - dx / v.zoom; v.panY = d.panY + dy / v.zoom
      elseif v.kind == "persp" then
        local k = v.dist / (v.ocam.h * 1.1)
        local R, U = v.ocam.R, v.ocam.U
        for i = 1, 3 do v.target[i] = d.target[i] - R[i] * dx * k + U[i] * dy * k end
      else
        v.panX = d.panX - dx / v.zoom; v.panY = d.panY - dy / v.zoom
      end
      v.dirty = true; repaint()
    elseif d.type == "orbit" then
      if abs(dx) + abs(dy) > 3 then d.moved = true end
      if d.moved then
        stopCamAnim()
        if v.autoOrtho then v.ortho, v.autoOrtho = false, false end
        v.viewName = nil
        v.yaw = d.yaw - dx * 0.012
        v.pitch = max(-1.55, min(1.55, d.pitch + dy * 0.012))
        v.dirty = true; repaint()
      end
    elseif d.type == "move" then
      local du, dv = dx / v.zoom, -dy / v.zoom
      if snapping(ev) then du, dv = core.snap(du, st.grid), core.snap(dv, st.grid) end
      if du == 0 and dv == 0 and not d.started then return end
      if not d.started then d.started = true; pushUndoSnap(d.snap) end
      local R, U = v.R, v.U
      Cursor.transformOrigins(function(p)
        return {p[1]+R[1]*du+U[1]*dv,p[2]+R[2]*du+U[2]*dv,p[3]+R[3]*du+U[3]*dv}
      end,d.snap)
      for _, e in ipairs(d.list) do
        local p = st.mesh.verts[e[1]]
        for i = 1, 3 do p[i] = core.clean(e[i + 1] + R[i] * du + U[i] * dv) end
      end
      st.msg = string.format("move %g, %g", du, dv)
      MR.drag(d)
      changed()
    elseif d.type == "rotate" then
      local a0 = atan(-(d.y0 - d.py), d.x0 - d.px)
      local a1 = atan(-(ev.y - d.py), ev.x - d.px)
      local ang = a1 - a0
      if snapping(ev) then ang = core.snap(ang, pi / 12) end
      if ang == 0 and not d.started then return end
      if not d.started then d.started = true; pushUndoSnap(d.snap) end
      d.cx, d.cy = ev.x, ev.y
      local function rotate(p) return core.rotatePoint(p,d.c,d.F or v.F,ang,true) end
      Cursor.transformOrigins(rotate,d.snap,rotate)
      for _, e in ipairs(d.list) do
        local q = core.rotatePoint({ e[2], e[3], e[4] }, d.c, d.F or v.F, ang)
        local p = st.mesh.verts[e[1]]
        p[1], p[2], p[3] = q[1], q[2], q[3]
      end
      st.msg = string.format("rotate %d°", floor(ang * 180 / pi + 0.5))
      MR.drag(d)
      changed()
    elseif d.type == "scale" then
      local function factor(cur, start, pc)
        local d0 = start - pc
        if abs(d0) < 12 then return 1 + (cur - start) / 60 end
        return (cur - pc) / d0
      end
      local fx, fy, fz = factor(ev.x, d.x0, d.px), factor(ev.y, d.y0, d.py), 1
      local uniform = ev.shiftKey or d.uniform
      if uniform then
        local d0 = max(12, sqrt((d.x0 - d.px) ^ 2 + (d.y0 - d.py) ^ 2))
        fx = sqrt((ev.x - d.px) ^ 2 + (ev.y - d.py) ^ 2) / d0
        fy, fz = fx, fx
      end
      if snapping(ev) then fx, fy, fz = core.snap(fx, 0.125), core.snap(fy, 0.125), core.snap(fz, 0.125) end
      fx, fy, fz = max(0, fx), max(0, fy), max(0, fz)
      if fx == 1 and fy == 1 and fz == 1 and not d.started then return end
      if not d.started then d.started = true; pushUndoSnap(d.snap) end
      d.cx, d.cy = ev.x, ev.y
      local c, R, U, F = d.c, d.R or v.R, d.U or v.U, d.F or v.F
      local function scale(p)
        local offset={p[1]-c[1],p[2]-c[2],p[3]-c[3]}
        local a,b,z=core.dot(offset,R)*fx,core.dot(offset,U)*fy,core.dot(offset,F)*fz
        return {c[1]+R[1]*a+U[1]*b+F[1]*z,c[2]+R[2]*a+U[2]*b+F[2]*z,c[3]+R[3]*a+U[3]*b+F[3]*z}
      end
      Cursor.transformOrigins(scale,d.snap,scale)
      for _, e in ipairs(d.list) do
        local q = scale({e[2],e[3],e[4]})
        local p = st.mesh.verts[e[1]]
        for i = 1, 3 do p[i] = core.clean(q[i]) end
      end
      st.msg = uniform and string.format("scale %g", fx) or string.format("scale %g x %g", fx, fy)
      MR.drag(d)
      changed()
    elseif d.type == "box" or d.type == "uvbox" then
      d.x1, d.y1 = ev.x, ev.y
      repaint()
    elseif d.type == "rotate3d" or d.type == "scale3d" then
      d.cx, d.cy = ev.x, ev.y
      local c, px, py = d.c, d.px, d.py
      local names = { [1] = "X", [2] = "Z", [3] = "Y" }
      local axisName = ""
      if d.axis then for i = 1, 3 do if d.axis[i] ~= 0 then axisName = " " .. names[i] end end end
      local apply
      if d.type == "rotate3d" then
        local ang = atan(-(ev.y - py), ev.x - px) - atan(-(d.y0 - py), d.x0 - px)
        ang = (ang + pi) % (2 * pi) - pi
        if snapping(ev) then ang = core.snap(ang, pi / 12) end

        local camF = v.ocam.F
        local axis = d.axis or nearestAxis(camF)
        local a = ang
        if core.dot(axis, camF) < 0 then a = -a end
        apply = function(o) return core.rotatePoint(o, c, axis, a,true) end
        st.msg = string.format("Rotate%s %d°   (click: OK, RMB/Esc: cancel, X/Y/Z: lock axis)", axisName, floor(ang * 180 / pi + 0.5))
        if ang == 0 and not d.started then repaint(); return end
      else
        local d0 = sqrt((d.x0 - px) ^ 2 + (d.y0 - py) ^ 2)
        local dist = sqrt((ev.x - px) ^ 2 + (ev.y - py) ^ 2)
        local f
        if d0 >= 60 then f = dist / d0 else f = 1 + (dist - d0) / 60 end
        if snapping(ev) then f = core.snap(f, 0.125) end
        f = max(0, f)
        local A = d.axis
        apply = function(o)
          local dx3, dy3, dz3 = o[1] - c[1], o[2] - c[2], o[3] - c[3]
          if A then
            local t = (dx3 * A[1] + dy3 * A[2] + dz3 * A[3]) * (f - 1)
            return { o[1] + A[1] * t, o[2] + A[2] * t, o[3] + A[3] * t }
          end
          return { c[1] + dx3 * f, c[2] + dy3 * f, c[3] + dz3 * f }
        end
        st.msg = string.format("Scale%s %g   (click: OK, RMB/Esc: cancel, X/Y/Z: lock axis)", axisName, f)
        if f == 1 and not d.started then repaint(); return end
      end
      if not d.started then d.started = true; pushUndoSnap(d.snap) end
      Cursor.transformOrigins(apply,d.snap,apply)
      for _, e in ipairs(d.list) do
        local q = apply({ e[2], e[3], e[4] })
        local p = st.mesh.verts[e[1]]
        p[1], p[2], p[3] = core.clean(q[1]),core.clean(q[2]),core.clean(q[3])
      end
      MR.drag(d)
      changed()
    elseif d.type == "move3d" then
      local cam, N, P0 = d.cam, d.N, d.P0
      local delta
      local A = d.axis or (ev.shiftKey and N) or nil
      if A then
        local ax, ay = toCanvas(v, P0)
        local bx, by = toCanvas(v, { P0[1] + A[1], P0[2] + A[2], P0[3] + A[3] })
        if not ax or not bx then return end
        local sx, sy = bx - ax, by - ay
        local l2 = sx * sx + sy * sy
        if l2 < 1e-6 then return end
        local amt = (dx * sx + dy * sy) / l2
        if snapping(ev) then amt = core.snap(amt, st.grid) end
        delta = { A[1] * amt, A[2] * amt, A[3] * amt }
      else
        local O, D = rayAt(cam, v, ev.x, ev.y)
        local H = rayPlane(O, D, P0, N)
        if not H then return end
        delta = { H[1] - P0[1], H[2] - P0[2], H[3] - P0[3] }
        for i = 1, 3 do if N[i] ~= 0 then delta[i] = 0 end end
      end
      if not A then
        for i = 1, 3 do delta[i] = (not snapping(ev)) and delta[i] or core.snap(delta[i], st.grid) end
      end
      for i = 1, 3 do delta[i] = core.clean(delta[i]) end
      if delta[1] == 0 and delta[2] == 0 and delta[3] == 0 and not d.started then return end
      if not d.started then d.started = true; pushUndoSnap(d.snap) end
      Cursor.transformOrigins(function(p) return {p[1]+delta[1],p[2]+delta[2],p[3]+delta[3]} end,d.snap)
      for _, e in ipairs(d.list) do
        local p = st.mesh.verts[e[1]]
        for i = 1, 3 do p[i] = core.clean(e[i + 1] + delta[i]) end
      end
      st.msg = string.format("%s %g, %g, %g%s", d.extrude and "Extrude" or (d.grab and "G move" or "move"),
        core.clean(delta[1]), core.clean(delta[2]), core.clean(delta[3]),
        d.grab and "   (click: OK, RMB/Esc: cancel" .. (d.extrude and ")" or ", X/Y/Z: lock axis)") or "")
      MR.drag(d)
      changed()
    elseif d.type == "handle" then
      local hb, side = d.hb, d.side
      local du, dw = dx / v.zoom, -dy / v.zoom
      local function sn(x) return (not snapping(ev)) and x or core.snap(x, st.grid) end
      local fx, fy, au, aw = 1, 1, hb.u0, hb.w0
      local wu, ww = hb.u1 - hb.u0, hb.w1 - hb.w0
      if wu > 1e-9 then
        if side:find("r") then fx = (max(hb.u0, sn(hb.u1 + du)) - hb.u0) / wu; au = hb.u0
        elseif side:find("l") then fx = (hb.u1 - min(hb.u1, sn(hb.u0 + du))) / wu; au = hb.u1 end
      end
      if ww > 1e-9 then
        if side:find("t") then fy = (max(hb.w0, sn(hb.w1 + dw)) - hb.w0) / ww; aw = hb.w0
        elseif side:find("b") then fy = (hb.w1 - min(hb.w1, sn(hb.w0 + dw))) / ww; aw = hb.w1 end
      end
      if fx == 1 and fy == 1 and not d.started then return end
      if not d.started then d.started = true; pushUndoSnap(d.snap) end
      local R, U = v.R, v.U
      local function scale(p)
        local u,w=core.dot(p,R),core.dot(p,U)
        local du2,dw2=(u-au)*(fx-1),(w-aw)*(fy-1)
        return {p[1]+R[1]*du2+U[1]*dw2,p[2]+R[2]*du2+U[2]*dw2,p[3]+R[3]*du2+U[3]*dw2}
      end
      Cursor.transformOrigins(scale,d.snap,scale)
      for _, e in ipairs(d.list) do
        local q = scale({e[2],e[3],e[4]})
        local p = st.mesh.verts[e[1]]
        for i = 1, 3 do p[i] = core.clean(q[i]) end
      end
      st.msg = string.format("size %g x %g", core.clean(wu * fx), core.clean(ww * fy))
      MR.drag(d)
      changed()
    elseif d.type == "uvmove" then
      local du, dv = core.round(dx / v.zoom), core.round(dy / v.zoom)
      if du == 0 and dv == 0 and not d.started then return end
      if not d.started then d.started = true; pushUndoSnap(d.snap) end
      for _, e in ipairs(d.pts) do e[1][1], e[1][2] = e[2] + du, e[3] + dv end
      st.msg = string.format("uv move %d, %d", du, dv)
      changed()
    elseif d.type == "paint" then
      if d.shape then SH.move(d, ev) else paintAt(d, ev.x, ev.y) end
    end
  end

  local function onmouseup(ev)
    if st.showNativeToolsOnUp then
      st.showNativeToolsOnUp=nil
      textureMode[doc.uid]=true
      sync()
      return
    end
    st.dblAt = nil
    local d = st.drag
    if d and (d.grab or d.type=="inset" or d.type=="bevel") then return end
    st.drag = nil
    if not d then return end
    local v = d.view
    if d.contextOnClick and not d.moved and ev.button==MouseButton.RIGHT then
      local face=d.contextFace and st.mesh.faces[d.contextFace]
      if face then
        if st.objMode then
          local id=face.obj
          if id and not st.selObj[id] then selectFaces(facesOfObjects({[id]=true})) end
          st.activeObj=id
        elseif not next(targetFaces()) then
          setMode("face")
          selectFaces({[d.contextFace]=true})
        end
      end
      st.mx,st.my,st.mouseWin=ev.x,ev.y,st.cur
      changed()
      Cursor.openContext(ev.x,ev.y)
      return
    end
    if d.type == "gridscrub" then
      if not d.moved then openGridEntry() end
      return
    end
    if d.type == "mirscrub" then
      if not d.moved then MR.openEntry() end
      return
    end
    if d.type == "orbit" and not d.moved and not d.noPick then
      local hit = hitTest(v, ev.x, ev.y, true)
      if hit then applyClickSelection(hit, d.shift)
      elseif not d.shift then if st.mode ~= "face" then st.selV = {} else st.selF = {} end end
      changed()
    elseif d.type == "box" and v.kind == "persp" and st.mode ~= "face" then
      if not d.shift then st.selV = {} end
      if d.x1 and (abs(d.x1 - d.x0) >= 3 or abs(d.y1 - d.y0) >= 3) then
        local x0, x1 = min(d.x0, d.x1), max(d.x0, d.x1)
        local y0, y1 = min(d.y0, d.y1), max(d.y0, d.y1)
        for i, p in ipairs(st.mesh.verts) do
          local x, y = toCanvas(v, p)
          if x and x >= x0 and x <= x1 and y >= y0 and y <= y1 and vertexVisible(v, p) then st.selV[i] = true end
        end
      end
      st.uvSel = {}
      changed()
    elseif d.type == "box" and v.kind == "persp" and st.xray then
      if not d.shift then st.selF = {} end
      if d.x1 and (abs(d.x1 - d.x0) >= 3 or abs(d.y1 - d.y0) >= 3) then
        local x0, x1 = min(d.x0, d.x1), max(d.x0, d.x1)
        local y0, y1 = min(d.y0, d.y1), max(d.y0, d.y1)
        for fi, f in ipairs(st.mesh.faces) do
          local all = true
          for _, vi in ipairs(f.v) do
            local x, y = toCanvas(v, st.mesh.verts[vi])
            if not x or x < x0 or x > x1 or y < y0 or y > y1 then all = false; break end
          end
          if all then st.selF[fi] = true end
        end
      end
      st.uvSel = {}
      changed()
    elseif d.type == "box" and v.kind == "persp" then
      if not d.shift then st.selF = {} end
      if d.x1 and (abs(d.x1 - d.x0) >= 3 or abs(d.y1 - d.y0) >= 3) then
        local s, b = v.scale, v.buf
        local x0, x1 = floor((min(d.x0, d.x1) - v.ox) / s), floor((max(d.x0, d.x1) - v.ox) / s)
        local y0, y1 = floor((min(d.y0, d.y1) - v.oy) / s), floor((max(d.y0, d.y1) - v.oy) / s)
        for y = max(0, y0), min(b.h - 1, y1) do
          for x = max(0, x0), min(b.w - 1, x1) do
            local fi = b.fid[y * b.w + x + 1]
            if fi and fi > 0 then st.selF[fi] = true end
          end
        end
      end
      st.uvSel = {}
      changed()
    elseif d.type == "box" then
      if not d.x1 or (abs(d.x1 - d.x0) < 3 and abs(d.y1 - d.y0) < 3) then
        if not d.shift then if st.mode ~= "face" then st.selV = {} else st.selF = {} end end
      else
        local x0, x1 = min(d.x0, d.x1), max(d.x0, d.x1)
        local y0, y1 = min(d.y0, d.y1), max(d.y0, d.y1)
        local inside = {}
        for i, p in ipairs(st.mesh.verts) do
          local x, y = toCanvas(v, p)
          if x and x >= x0 and x <= x1 and y >= y0 and y <= y1 then inside[i] = true end
        end
        if not d.shift then if st.mode ~= "face" then st.selV = {} else st.selF = {} end end
        if st.mode ~= "face" then
          for i in pairs(inside) do st.selV[i] = true end
        else
          for fi, f in ipairs(st.mesh.faces) do
            local all = true
            for _, vi in ipairs(f.v) do if not inside[vi] then all = false; break end end
            if all then st.selF[fi] = true end
          end
        end
      end
      st.uvSel = {}
      changed()
    elseif d.type == "uvbox" then
      local x0, x1 = min(d.x0, d.x1 or d.x0), max(d.x0, d.x1 or d.x0)
      local y0, y1 = min(d.y0, d.y1 or d.y0), max(d.y0, d.y1 or d.y0)
      local tiny = (x1 - x0) < 3 and (y1 - y0) < 3
      if st.mode ~= "face" then
        if not d.shift then st.uvSel = {} end
        if not tiny then
          for fi, f in ipairs(st.mesh.faces) do
            for k, t in ipairs(f.uv) do
              local x, y = uvToCanvas(v, t[1], t[2])
              if x >= x0 and x <= x1 and y >= y0 and y <= y1 then st.uvSel[fi .. ":" .. k] = true end
            end
          end
        end
      else
        if not d.shift then st.selF = {} end
        if not tiny then
          for fi, f in ipairs(st.mesh.faces) do
            local all = true
            for _, t in ipairs(f.uv) do
              local x, y = uvToCanvas(v, t[1], t[2])
              if not (x >= x0 and x <= x1 and y >= y0 and y <= y1) then all = false; break end
            end
            if all then st.selF[fi] = true end
          end
        end
      end
      changed()
    elseif d.type == "paint" then
      if not d.shape or SH.finish(d) then commitPaint(d.spr, d.layer, d.frame, d.work, d.blur and "Blur on 3D model" or nil) end
    elseif d.type == "move" or d.type == "scale" or d.type == "rotate" or d.type == "uvmove" or d.type == "handle"
      or d.type == "move3d" then
      if not d.started and d.clickOnly then
        if d.clickOnly.v then st.selV = { [d.clickOnly.v] = true } end
        if d.clickOnly.e then st.selV = { [d.clickOnly.e[1]] = true, [d.clickOnly.e[2]] = true } end
        if d.clickOnly.f then st.selF = { [d.clickOnly.f] = true } end
        st.uvSel = {}
      end
      st.msg = nil
      changed()
    end
  end

  local function orbitBy(v, fx, fy)
    stopCamAnim()
    if v.autoOrtho then v.ortho, v.autoOrtho = false, false end
    v.viewName = nil
    v.yaw = v.yaw - fx * 0.012
    v.pitch = max(-1.55, min(1.55, v.pitch + fy * 0.012))
    v.dirty = true
    repaint()
  end
  local function panBy(v, fx, fy)
    local cam = v.ocam
    if not cam then return end
    local k = v.dist / (cam.h * 1.1)
    for i = 1, 3 do v.target[i] = v.target[i] - cam.R[i] * fx * k + cam.U[i] * fy * k end
    v.dirty = true
    repaint()
  end
  local function onwheel(ev)
    if st.context then
      local c=st.context
      c.first=max(1,min(#c.items-(c.rows or #c.items)+1,c.first+(ev.deltaY>0 and 1 or -1)))
      c.hover=Cursor.contextHit(c,ev.x,ev.y)
      repaint()
      return
    end
    if st.pie then return end
    local modal=st.drag
    if modal and modal.type=="bevel" and modal.kind=="bevelEdge" then
      local dy=ev.deltaY or 0
      if dy~=0 then
        modal.segments=max(1,min(8,modal.segments+(dy<0 and 1 or -1)))
        previewEditTool(modal,modal.amount,0)
        return
      end
    end
    if st.loopCut and st.loopCut.phase == "preview" then
      local dy = ev.deltaY or 0
      if dy ~= 0 then
        st.loopCut.n = max(1, min(32, st.loopCut.n + (dy < 0 and 1 or -1)))
        say("Loop cut: " .. st.loopCut.n .. (st.loopCut.n == 1 and " cut" or " cuts"))
      end
      return
    end
    if modeButtonAt(ev.x, ev.y) == "grid" then
      local dy = ev.deltaY or 0
      if dy ~= 0 then setGrid(dy < 0 and st.grid * 2 or st.grid / 2) end
      return
    end
    if modeButtonAt(ev.x, ev.y) == "miroff" then
      local dy, m = ev.deltaY or 0, MR.state()
      if dy ~= 0 then MR.setOff(m.off[m.last] + (dy < 0 and 1 or -1) / GRID_SHOWN) end
      return
    end

    local act = toolAction()
    if (act == "paint" or act == "erase") and (ev.ctrlKey or ev.metaKey) then
      local dy = ev.deltaY or 0
      if dy == 0 then return end

      st.brushWheel = (st.brushWheel or 0) + dy
      local need = touchpadOn() and 4 or 1
      while math.abs(st.brushWheel) >= need do
        local up = st.brushWheel < 0
        st.brushWheel = st.brushWheel + (up and need or -need)
        LC.brushSize(up and 1 or -1)
      end
      return
    end
    local r = rectAt(ev.x, ev.y)
    if not r then return end
    local v = r.view
    local dx, dy = ev.deltaX or 0, ev.deltaY or 0
    if dx == 0 and dy == 0 then return end
    if v.kind == "uv" and touchpadOn() then
      if ev.metaKey or ev.ctrlKey then
        return zoomView(v, ev.x, ev.y, math.exp(-dy * 0.03))
      end
      v.panX, v.panY = v.panX + dx / v.zoom, v.panY + dy / v.zoom
      return repaint()
    end
    if v.kind ~= "persp" or not touchpadOn() then
      if dy == 0 then return end
      return zoomView(v, ev.x, ev.y, dy > 0 and (1 / 1.15) or 1.15)
    end

    local fx, fy = -dx, -dy
    if ev.metaKey or ev.ctrlKey then
      v.dist = max(0.3, min(200, v.dist * math.exp(dy * 0.03)))
      v.dirty = true
      repaint()
    elseif ev.shiftKey then
      panBy(v, fx, fy)
    else
      orbitBy(v, fx, fy)
    end
  end

  local function ontouchmagnify(ev)
    local r = rectAt(ev.x, ev.y)
    local v = r and r.view or V.persp
    local m = ev.magnification or 0
    if m == 0 then return end
    if v.kind == "persp" then
      v.dist = max(0.3, min(200, v.dist / (1 + m)))
      v.dirty = true
      repaint()
    else
      zoomView(v, ev.x, ev.y, 1 + m)
    end
  end

  local function ondblclick(ev)
    if st.context or st.pie then return end
    if maxBoxAt(ev.x, ev.y) or modeButtonAt(ev.x, ev.y) then return end
    if ev.altKey or toolAction() ~= "model" then return end
    local r = rectAt(ev.x, ev.y)
    if not r then return end
    local v = r.view
    local hit
    if v.kind == "persp" then
      if st.mode == "vertex" then hit = pickVertexAt(v, ev.x, ev.y)
      elseif st.mode == "edge" then hit = pickEdge(v, ev.x, ev.y)
      else hit = pickFace(v, ev.x, ev.y) end
    elseif v.kind == "uv" and st.mode == "face" then
      local u, w = canvasToUV(v, ev.x, ev.y)
      for fi = #st.mesh.faces, 1, -1 do
        local pts = {}
        for k, t in ipairs(st.mesh.faces[fi].uv) do pts[k] = { t[1], t[2] } end
        if pointInPoly(u, w, pts) then hit = fi; break end
      end
    end
    if not hit then return end
    st.drag = nil
    if st.mode ~= "face" then
      if not ev.shiftKey then st.selV = {} end
      st.selV[hit] = true
    else
      if not ev.shiftKey then st.selF = {} end
      st.selF[hit] = true
    end
    opLinked()

    st.dblAt = { x = ev.x, y = ev.y, pending = true }
  end

  setMode = function(m)
    if st.objMode then
      setObjectMode(false)
      if st.objMode then return end
    end
    if m == st.mode then return end
    st.uvSel = {}
    if m == "vertex" or m == "edge" then
      if st.mode == "face" then
        local vs = {}
        for fi in pairs(st.selF) do
          local f = st.mesh.faces[fi]
          if f then for _, vi in ipairs(f.v) do vs[vi] = true end end
        end
        st.selV, st.selF = vs, {}
      end
    else
      st.selF, st.selV = targetFaces(), {}
    end
    st.mode = m
    say((m == "vertex" and "Vertex" or m == "edge" and "Edge" or "Face") .. " mode")
    changed()
  end

  local function setXform(x)
    st.xform = x
    if toolAction() ~= "model" then pcall(function() app.tool = "move" end) end
    say(x:sub(1, 1):upper() .. x:sub(2) .. " (drag in TOP / FRONT / RIGHT)")
  end

  local TOOL_KEYS = { b = "pencil", e = "eraser", h = "hand",
    v = "move", m = "rectangular_marquee" }

  local CAM_STEPS = 10
  local function camStep()
    local a = st.camAnim
    if not a then return false end
    local v = V.persp
    a.i = a.i + 1
    local t = min(1, a.i / CAM_STEPS)
    local e = t * t * (3 - 2 * t)
    if t >= 1 then
      v.yaw, v.pitch = a.yaw, a.pitch
      v.ortho, v.autoOrtho = true, true
      st.camAnim = nil
      if o.camTimer then pcall(function() o.camTimer:stop() end) end
    else
      v.yaw, v.pitch = a.y0 + a.dy * e, a.p0 + (a.pitch - a.p0) * e
      v.ortho = false
    end
    v.dirty = true
    repaint()
    return st.camAnim ~= nil
  end
  stopCamAnim = function()
    if st.camAnim then
      st.camAnim = nil
      if o.camTimer then pcall(function() o.camTimer:stop() end) end
    end
  end
  local function setView(name, yaw, pitch)
    local v = V.persp
    local dy = (yaw - v.yaw + pi) % (2 * pi) - pi
    st.camAnim = { y0 = v.yaw, p0 = v.pitch, dy = dy, yaw = yaw, pitch = pitch, i = 0 }
    v.viewName = name
    if not o.camTimer then
      o.camTimer = Timer { interval = 0.02, ontick = function()
        if not ALIVE or overlay ~= o then return end
        pcall(camStep)
      end }
    end
    local ok = pcall(function() o.camTimer:start() end)
    if not ok then while camStep() do end end
    repaint()
  end
  o.camStep = camStep
  o.camProgress = function() return st.camAnim and st.camAnim.i or nil end
  local function viewKey(digit, shift)
    if digit == "1" then if shift then setView("Back", pi, 0) else setView("Front", 0, 0) end
    elseif digit == "3" then if shift then setView("Left", -pi / 2, 0) else setView("Right", pi / 2, 0) end
    elseif digit == "7" then if shift then setView("Bottom", 0, -pi / 2) else setView("Top", 0, pi / 2) end
    elseif digit == "5" then
      if st.camAnim then while camStep() do end end
      local v = V.persp
      v.ortho, v.autoOrtho = not v.ortho, false
      v.dirty = true
      changed()
    else return false end
    return true
  end

  local function startGrab()
    if next(selVerts()) == nil then return say("G: select something first") end
    local v = V.persp
    if not v.ocam then return end
    local x, y = st.mx or (v.ox + v.ocam.cx), st.my or (v.oy + v.ocam.cy)
    start3DMove(v, x, y, true)
    st.msg = "G move   (click: OK, RMB/Esc: cancel, X/Y/Z: lock axis)"
    repaint()
  end

  local function startModal(kind)
    if next(selVerts()) == nil then return say((kind == "rotate" and "R" or "S") .. ": select something first") end
    local v = V.persp
    if not v.ocam then return end
    local c = pivotOf(selVerts())
    local px, py = toCanvas(v, c)
    if not px then return end
    local x, y = st.mx or (px + 60), st.my or py
    if kind == "rotate" and abs(x - px) + abs(y - py) < 8 then x = px + 60 end
    local list = {}
    for vi in pairs(selVerts()) do local p = st.mesh.verts[vi]; list[#list + 1] = { vi, p[1], p[2], p[3] } end
    local selSnap = { f = {}, v = {} }
    for k in pairs(st.selF) do selSnap.f[k] = true end
    for k in pairs(st.selV) do selSnap.v[k] = true end
    st.drag = { type = kind .. "3d", view = v, grab = true, x0 = x, y0 = y, px = px, py = py, cx = x, cy = y,
      c = c, list = list, snap = core.clone(st.mesh), selSnap = selSnap, started = false }
    st.msg = (kind == "rotate" and "Rotate" or "Scale") .. "   (click: OK, RMB/Esc: cancel, X/Y/Z: lock axis)"
    repaint()
  end
  local SHIFT_DIGITS = { ["!"] = "1", ["#"] = "3", ["%"] = "5", ["&"] = "7" }

  local function toTexture()
    textureMode[doc.uid] = true
    sync()
  end

  local function isAltKey(k, code) return k == "alt" or k == "option" or code == "AltLeft" or code == "AltRight" end
  local function onkeyup(ev)
    st.fKey = nil
    local code = ev.code or ""
    local key = (ev.key or ""):lower()
    if st.pie and st.pie.key and (code == st.pie.key or key == st.pie.key) then
      st.pie.key = nil
      Cursor.finishPie(true, true)
      pcall(function() ev:stopPropagation() end)
      return
    end
    if isAltKey((ev.key or ""):lower(), code) then setAlt(false) end
    if code:match("^Control") or code:match("^Meta") or code:match("^OS") then
      pcall(function() ev:stopPropagation() end)
    end
  end
  local function onkeydown(ev)
    st.fKey = nil
    local k = (ev.key or ""):lower()
    local code = ev.code or ""

    local letter = code:match("^Key(%a)$")
    if letter and (k == "" or (#k == 1 and k:byte() < 32)) then k = letter:lower() end
    if st.pie then
      if code == "Escape" or k == "escape" then Cursor.finishPie(false)
      elseif code == "Enter" or code == "NumpadEnter" or k == "enter" then Cursor.finishPie(true) end
      if not ((ev.ctrlKey or ev.metaKey) and k == "s") then
        pcall(function() ev:stopPropagation() end)
        return
      end
      Cursor.finishPie(false)
    end
    if st.context then
      if Cursor.applyKey(k,code) then
        pcall(function() ev:stopPropagation() end)
        return
      end
      st.context=nil
      repaint()
      if code=="Escape" or k=="escape" then
        pcall(function() ev:stopPropagation() end)
        return
      end
    end

    if code:match("^Control") or code:match("^Meta") or code:match("^OS") then
      pcall(function() ev:stopPropagation() end)
      return
    end
    if st.loopCut then
      local lc = st.loopCut
      if code == "Escape" or k == "escape" then
        if lc.phase == "preview" then LC.cancel() else LC.finish(false) end
        pcall(function() ev:stopPropagation() end)
        return
      elseif lc.phase == "slide" then
        if code == "Enter" or code == "NumpadEnter" or k == "enter" or k == "return" then LC.finish(true) end
        pcall(function() ev:stopPropagation() end)
        return
      elseif not (ev.ctrlKey and k == "r") and not isAltKey(k, code) and k ~= ""
        and not code:match("^Control") and not code:match("^Shift") and not code:match("^Meta") then
        LC.cancel()
      end
    end
    if isAltKey(k, code) then setAlt(true); pcall(function() ev:stopPropagation() end); return end
    local ctrl = ev.ctrlKey or ev.metaKey
    local handled = true
    if st.hover then st.activeOrtho = st.hover end
    local digit = code:match("^Digit(%d)$") or code:match("^Numpad(%d)$") or k:match("^(%d)$") or SHIFT_DIGITS[k]
    local d = st.drag
    if d and (d.type=="bevel" or d.type=="inset") then
      if code=="Escape" or k=="escape" then finishEditTool(true)
      elseif code=="Enter" or code=="NumpadEnter" or k=="enter" or k=="return" then finishEditTool(false) end
      if d.type=="inset" and k=="i" and not ctrl and not ev.shiftKey and (ev.repeatCount or 0)==0 then startInset() end
      pcall(function() ev:stopPropagation() end)
      return
    end
    if d and d.grab then
      local axes = { x = { 1, 0, 0 }, y = { 0, 0, 1 }, z = { 0, 1, 0 } }
      local names = { x = "X (left/right)", y = "Y (forward/back)", z = "Z (up/down)" }
      if axes[k] then
        if d.axisKey == k then d.axis, d.axisKey = nil, nil else d.axis, d.axisKey = axes[k], k end
        say("G move: " .. (d.axisKey and names[k] or "free"))
        if st.mx then onmousemove({ x = st.mx, y = st.my }) end
      elseif code == "Escape" or k == "escape" then finishGrab(true)
      elseif code == "Enter" or code == "NumpadEnter" or k == "enter" or k == "return" then finishGrab(false)
      end
      pcall(function() ev:stopPropagation() end)
      return
    end
    if st.cur ~= "uv" and not ctrl and not ev.altKey and not ev.shiftKey and k == "i" and not st.objMode then
      if (ev.repeatCount or 0)==0 then startInset() end
    elseif st.cur ~= "uv" and not ctrl and not ev.altKey and ev.shiftKey and k == "s" then
      Cursor.snapMenu(code ~= "" and code or k)
    elseif st.cur ~= "uv" and not ctrl and not ev.altKey and ev.shiftKey and k == "c" then
      Cursor.set({0, 0, 0})
      opFrame(true, V[st.cur])
    elseif st.cur ~= "uv" and not ctrl and not ev.altKey and not ev.shiftKey
      and (code == "NumpadDecimal" or code == "NumpadPeriod") then
      if next(selVerts()) then opFrame(false, V[st.cur]) end
    elseif st.cur ~= "uv" and not ctrl and not ev.altKey and not ev.shiftKey and (code == "Period" or k == ".") then
      Cursor.pivots(code ~= "" and code or k)
    elseif st.cur == "uv" and not ctrl and (k == "r" or k == "x" or k == "y" or k == "=" or k == "+" or k == "-") then
      if k == "r" then opUV("rot") elseif k == "x" then opUV("flipu") elseif k == "y" then opUV("flipv")
      elseif k == "-" then opUV("scale", 0.5) else opUV("scale", 2) end
    elseif code == "Tab" or k == "tab" then setObjectMode(not st.objMode)
    elseif not ctrl and k == "z" then
      st.xray = not st.xray
      say(st.xray and "X-ray on: wireframe, select through the model (Z)" or "X-ray off")
      changed()
    elseif not ctrl and k == "u" then opAutoUV()
    elseif digit then
      viewKey(digit, ctrl)
    elseif not ctrl and k == "g" then
      if toolAction() == "model" then startGrab()
      else pcall(function() app.tool = "paint_bucket" end); repaint() end
    elseif ctrl and k == "z" and ev.shiftKey then redo()
    elseif ctrl and k == "z" then undo()
    elseif ctrl and k == "y" then redo()
    elseif ctrl and not ev.shiftKey and not ev.altKey and k == "s" and app.sprite == doc.spr then
      pcall(function() ev:stopPropagation() end)
      flushModel(doc)
      app.command.SaveFile()
      return
    elseif st.cur ~= "uv" and st.objMode and toolAction()=="model" and ctrl and not ev.shiftKey and k=="c" and next(st.selObj) then Cursor.copyObjects()
    elseif st.cur ~= "uv" and st.objMode and toolAction()=="model" and ctrl and not ev.shiftKey and k=="v" and objectClipboard then Cursor.pasteObjects()
    elseif st.cur ~= "uv" and st.objMode and code=="F2" and st.activeObj then Cursor.renameObject()
    elseif ctrl and k == "d" then opDuplicate()
    elseif ctrl and k == "j" then opJoin()
    elseif ctrl and k == "r" then LC.start()
    elseif ctrl and not ev.shiftKey and not ev.altKey and k == "t" and not st.objMode and toolAction() == "model" then Cursor.triangulate()
    elseif ctrl and ev.shiftKey and k == "b" and toolAction() == "model" then startBevel(true)
    elseif ctrl and k == "b" and toolAction() == "model" then startBevel(false)
    elseif not ctrl and k == "d" and ev.shiftKey then
      if toolAction() == "model" then opDuplicate(true); if not st.drag then startGrab() end
      else say("Shift+D duplicates in modeling: pick a modeling tool first (e.g. Move, V)") end
    elseif not ctrl and k == "p" then opSeparate()
    elseif ctrl and not ev.shiftKey and not ev.altKey and k=="a" and st.cur~="uv" and st.objMode then
      if not next(st.selObj) then say("Apply: select an object first") else
        local r=st.rectOf[st.cur]
        if r then
          local useMouse=st.mouseWin==st.cur and st.mx and st.my and rectAt(st.mx,st.my)
          Cursor.openContext(useMouse and st.mx or r.x+r.w/2,useMouse and st.my or r.y+r.h/2,true)
        end
      end
    elseif ctrl and k == "a" then opSelectAll()
    elseif not ctrl and k == "a" and ev.shiftKey then showAddMenu()
    elseif not ctrl and k == "a" then opSelectAll()
    elseif ctrl then handled = false
    elseif k == "e" and not ev.shiftKey and toolAction() == "model" then startExtrude()
    elseif k == "x" and not ev.shiftKey then
      if toolAction() == "model" then opDelete()
      else pcall(function() app.command.SwitchColors() end) end
    elseif TOOL_KEYS[k] and not ev.shiftKey then
      pcall(function() app.tool = TOOL_KEYS[k] end)
      repaint()
    elseif k == "r" and not ev.shiftKey and toolAction() == "model" then startModal("rotate")
    elseif k == "s" and not ev.shiftKey and toolAction() == "model" then startModal("scale")
    elseif code == "Delete" or code == "Backspace" or k == "delete" or k == "backspace" then opDelete()
    elseif k == "n" then opFlip()
    elseif k == "f" and not ev.shiftKey and toolAction() == "model" then st.fKey = true; opFill()
    elseif k == "l" then opLinkedUnderMouse()
    elseif code == "Home" or k == "home" then
      if st.cur == "uv" then opFrame() else opFrame(true, V[st.cur]) end
    elseif k == "[" then opRotate(1)
    elseif k == "]" then opRotate(-1)
    elseif k == "-" then setGrid(st.grid / 2)
    elseif k == "=" or k == "+" then setGrid(st.grid * 2)
    elseif code == "ArrowLeft" or k == "arrowleft" or k == "left" then opNudge(-1, 0)
    elseif code == "ArrowRight" or k == "arrowright" or k == "right" then opNudge(1, 0)
    elseif code == "ArrowUp" or k == "arrowup" or k == "up" then opNudge(0, 1)
    elseif code == "ArrowDown" or k == "arrowdown" or k == "down" then opNudge(0, -1)
    else handled = false end
    if handled then pcall(function() ev:stopPropagation() end) end
  end

  local function closeView(id)
    local w = wins[id]
    if not w then return end
    wins[id] = nil
    w.closing = true
    pcall(function() w.dlg:close() end)
  end

  local function remember(id)
    local w = wins[id]
    if not w then return end
    local ok, b = pcall(function() return w.dlg.bounds end)
    if not ok or not b then return end
    local safe=keepWithinEditor(b,editorRect())
    if not sameRect(b,safe) then setBounds(w,safe); b=w.lastSet or safe end
    if id ~= "persp" then
      PLUGIN.preferences.uvWindow = { x = b.x, y = b.y, w = b.width, h = b.height }
      return
    end
    if viewPrefs().full then
      if w.lastSet and not sameRect(b, w.lastSet) then
        setViewPref({ full = false, x = b.x, y = b.y, w = b.width, h = b.height })
      else
        local r = editorRect()
        if not sameRect(b, r) then setBounds(w, r) end
      end
    else
      setViewPref({ x = b.x, y = b.y, w = b.width, h = b.height })
    end
  end

  local function bind(id, fn)
    return function(ev)
      if overlay ~= o then return end
      st.cur = id
      return fn(ev)
    end
  end

  openView = function(id)
    if wins[id] then return end
    local w = { id = id }
    local dlg = Dialog { title = VIEW_TITLES[id], resizeable = true, onclose = function()
      if w.closing then return end
      wins[id] = nil
      if st.pie and st.pie.id == id then st.pie = nil end
      if st.context and st.context.id == id then st.context = nil end
      if id == "persp" then
        for _, other in pairs(wins) do other.closing = true; pcall(function() other.dlg:close() end) end
        for k in pairs(wins) do wins[k] = nil end
        textureMode[doc.uid] = true
      end
    end }
    dlg:canvas { id = "view", width = 160, height = 110, hexpand = true, vexpand = true,
      onpaint = bind(id, function(ev) paintView(id, ev) end),
      onmousedown = bind(id, onmousedown), onmousemove = bind(id, onmousemove), onmouseup = bind(id, onmouseup),
      onwheel = bind(id, onwheel), ondblclick = bind(id, ondblclick), onkeydown = bind(id, onkeydown),
      ontouchmagnify = bind(id, ontouchmagnify), onkeyup = bind(id, onkeyup) }
    w.dlg = dlg
    wins[id] = w
    local b
    if id == "persp" then
      b = viewPrefs().full and editorRect() or windowedBounds()
    else
      local u, r = PLUGIN.preferences.uvWindow, editorRect()
      if type(u) == "table" and tonumber(u.w) and u.w >= 80 then b = Rectangle(u.x, u.y, u.w, u.h)
      else b = Rectangle(r.x + floor(r.width * 0.55), r.y + 30, floor(r.width * 0.42), floor(r.height * 0.75)) end
      V.uv.fitted = false
    end
    b=keepWithinEditor(b,editorRect())
    dlg:show { wait = false, bounds = b }
    setBounds(w, b)
    updateCursor()
    V[id].dirty = true
  end

  local function toggleUVWindow()
    if wins.uv then remember("uv"); closeView("uv") else openView("uv") end
    changed()
  end

  local function resetWindows()
    setViewPref({ full = true })
    for _, w in pairs(wins) do setBounds(w, editorRect()) end
    changed()
  end

  local function benchmark(onDone)
    if st.bench or not wins.persp then return end
    local frames = 300

    local phases = { { name = "nothing selected", sel = false }, { name = "all selected", sel = true },
      { name = "close-up", sel = false, dist = 1.0 }, { name = "close-up, all selected", sel = true, dist = 1.0 },

      { name = "painting", sel = false, paint = true },
      { name = "painting close-up", sel = false, paint = true, dist = 1.0 } }
    local savedF, savedV, savedYaw, savedDist = st.selF, st.selV, V.persp.yaw, V.persp.dist
    local lines, details, phase = {}, {}, 0
    local timer
    local function startPhase()
      phase = phase + 1
      local p = phases[phase]
      if p.sel then st.selF, st.selV = {}, {}; for fi in ipairs(st.mesh.faces) do st.selF[fi] = true end
      else st.selF, st.selV = {}, {} end
      V.persp.dist = p.dist or savedDist
      V.persp.yaw = savedYaw
      V.persp.dirty = true
      st.bench = { paints = 0, lua = 0, render = 0, t0 = os.clock(), name = p.name, frames = {}, paint = p.paint, tick = 0 }
    end
    local function finish()
      pcall(function() timer:stop() end)
      st.bench = nil
      st.selF, st.selV, V.persp.yaw, V.persp.dist = savedF, savedV, savedYaw, savedDist
      local text = table.concat(lines, "\n") .. "\n" .. table.concat(details, "\n")
      pcall(function()
        local f = io.open(app.fs.joinPath(app.fs.userConfigPath, "polyprite-bench.txt"), "w")
        f:write(text, "\n"); f:close()
      end)
      st.msg = "FPS test: " .. table.concat(lines, "  |  ")
      changed()
      if onDone then onDone(text) end
    end
    startPhase()
    timer = Timer { interval = 0.001, ontick = function()
      if not ALIVE or overlay ~= o then pcall(function() timer:stop() end); st.bench = nil; return end
      local b = st.bench
      if not b then return end
      if b.paints >= frames then
        local wall = os.clock() - b.t0
        local n = b.paints
        local sc = {}
        for k, c in pairs(b.scales or {}) do sc[#sc + 1] = string.format("%dpx x%d", k, c) end
        table.sort(sc)

        local fs = b.frames
        local sorted = {}
        for i, f in ipairs(fs) do sorted[i] = f end
        table.sort(sorted, function(a, c) return a.dt > c.dt end)
        local function low(frac)
          local k = max(1, floor(#sorted * frac + 0.5))
          local sum = 0
          for i = 1, k do sum = sum + sorted[i].dt end
          return k / max(1e-9, sum)
        end
        local gcDrops = 0
        for i = 2, #fs do if fs[i].mem < fs[i - 1].mem then gcDrops = gcDrops + 1 end end
        lines[#lines + 1] = string.format("%s: %.0f fps, 1%% low %.0f, 0.1%% low %.0f, worst %.1f ms (frame %.1f ms = Lua %.1f [render %.1f: raster %.1f, image %.1f] + Aseprite %.1f) canvas %dx%d, render pixel %s, GC drops %d",
          b.name, n / wall, low(0.01), low(0.001), (sorted[1] and sorted[1].dt or 0) * 1000, wall * 1000 / n, b.lua * 1000 / n,
          b.render * 1000 / n, (b.core or 0) * 1000 / n, (b.toImage or 0) * 1000 / n, (wall - b.lua) * 1000 / n,
          b.gcW or 0, b.gcH or 0, table.concat(sc, " "), gcDrops)

        for i = 1, min(5, #sorted) do
          local f = sorted[i]
          local idx = 0
          for j, g in ipairs(fs) do if g == f then idx = j end end
          local prev = fs[idx - 1]
          details[#details + 1] = string.format("  %s slow frame #%d: %.1f ms (Lua %.1f, render %.1f, %dpx, heap %.0f KB -> %.0f KB)",
            b.name, idx, f.dt * 1000, (f.lua or 0) * 1000, (f.render or 0) * 1000, f.scale or 0, prev and prev.mem or 0, f.mem or 0)
        end
        if phase < #phases then startPhase() else return finish() end
      end
      if b.paint then
        local v = V.persp
        local pb = v.buf
        b.tick = b.tick + 1
        if b.tick == 120 then
          b = { paints = 0, lua = 0, render = 0, t0 = os.clock(), name = b.name, frames = {}, paint = true, tick = 120 }
          st.bench = b
        end
        if pb and b.tick > 3 then
          local tex = getTex()
          local x = (b.tick * 2) % pb.w
          local i = (pb.h // 2) * pb.w + x + 1
          if (pb.cfid[i] or 0) > 0 then
            local t = pb.cti[i] - 1
            local tx, ty = t % tex.w, t // tex.w
            for dy = -1, 1 do
              for dx = -1, 1 do
                local k = ((ty + dy) % tex.h) * tex.w + (tx + dx) % tex.w + 1
                local c = tex.data[k]
                st.noteTexel(k, c, c)
              end
            end
          end
        end
      else
        V.persp.yaw = V.persp.yaw + 0.02
        V.persp.dirty = true
      end
      repaint()
    end }
    st.msg = "FPS test running..."
    timer:start()
  end

  o.toolbar = function() local r = st.rectOf.persp; return r and modeButtons(r) or {} end
  o.mirror = MR
  o.actions = {
    benchmark = benchmark,
    add = addPrimitive, unwrap = opUnwrap, project = opProject, uv = opUV,
    mirror = opMirror, doubleSided = opDoubleSided, weld = opWeld, extrude = opExtrude, fill = opFill,
    bevelEdges = function() startBevel(false) end, bevelVertices = function() startBevel(true) end, inset = startInset,
    turntable = renderTurntable, exportOBJ = exportModel, frame = opFrame, autoUV = opAutoUV,
    toggleShading = function() st.shading = not st.shading; changed() end,
    toggleOrthoTex = function() st.orthoTex = not st.orthoTex; changed() end,
    toggleWire = function() st.wire3d = not st.wire3d; changed() end,
    pivotMenu = Cursor.pivots, snapMenu = Cursor.snapMenu, cursorCoordinates = Cursor.coordinates,
    centerViewToCursor = Cursor.centerView,
    triangulate = Cursor.triangulate, mergeDistance = Cursor.mergeDistance,
    grab = startGrab,
    canInset = function() return (st.drag and st.drag.type=="inset") or (not st.objMode and next(targetFaces())~=nil) end,
    pixelSize = function(n) st.pixelSize = n; changed() end,
    repaint = repaint, resetWindows = resetWindows, toggleUVWindow = toggleUVWindow,
    isOpen = function(id) return wins[id] ~= nil end,
    rememberAll = function() for id in pairs(wins) do remember(id) end end,

    commandKey = function(name)
      if name == "Stroke" and toolAction() == "model" and wins.persp then startModal("scale"); return true end

      if name == "Fill" and toolAction() == "model" and wins.persp then
        if st.fKey then st.fKey = nil else opFill() end
        return true
      end
      return false
    end,
  }

  st.ants = 0
  st.lastAct,st.lastTool = toolAction(),aseToolId()

  local function antsStep()
    if not ALIVE or overlay ~= o then return end
    local act,tool = toolAction(),aseToolId()
    if act ~= st.lastAct then
      st.lastAct,st.lastTool=act,tool
      updateCursor(); changed()
      return
    end
    if tool ~= st.lastTool then
      st.lastTool=tool
      updateCursor(); repaint()
    end
    local d = st.drag
    local boxing = d and (d.type == "box" or d.type == "uvbox")
    if boxing or ((act == "model" or act == "fill") and (next(st.selF) or next(st.selV) or next(st.uvSel))) then
      st.ants = (st.ants + 1) % 8
      repaint()
    end
  end
  o.antsBeat = 0
  o.antsStep = antsStep

  local function restoreQuality()
    if not ALIVE or overlay ~= o then return end
    local v = V.persp
    local still = (o.antsBeat - (v.moveBeat or -10)) >= 2
    if v.scale and v.dynBase and v.scale > v.dynBase and still then
      v.camKey = nil
      v.dirty = true
      repaint()
    elseif still and not st.drag then
      prewarmBuffers(v)
    end
  end
  o.restoreQuality = restoreQuality
  o.antsTimer = Timer { interval = 0.1, ontick = function()
    o.antsBeat = o.antsBeat + 1
    pcall(antsStep)
    pcall(restoreQuality)
  end }
  pcall(function() o.antsTimer:start() end)
  overlay = o
  openView("persp")
  st.msg = st.msg or "LMB select / drag to move · RMB or Space: orbit (Shift: pan) · wheel zoom · paint with Aseprite tools"
  repaint()
end

sync = function()
  for uid, d in pairs(docs) do
    if not spriteAlive(d.spr) then docs[uid] = nil end
  end
  local spr = app.sprite
  local recovered, nf = false, nil
  if spr and spriteAlive(spr) and not is3D(spr) then
    local ok, r, n = pcall(recoverModel, spr)
    recovered, nf = ok and r, n
  end
  local doc = (spr and is3D(spr)) and getDoc(spr) or nil
  if doc and recovered then
    doc.st.msg = "Recovered the 3D model (" .. tostring(nf) .. " faces). Aseprite opened the file read-only: use File > Save As to keep it."

    if not POLYPRITE_TEST then
      local t
      t = Timer { interval = 0.4, ontick = function()
        t:stop()
        local r = app.alert { title = "Aseprite Model Maker 3D",
          text = { "This file was saved by an older version of the plugin, and Aseprite",
                   "could not read its 3D model. The model was recovered (" .. tostring(nf) .. " faces).",
                   "", "Aseprite opened the file read-only, so Ctrl+S will not work.",
                   "Use Save As (you can keep the same name) to save it fixed." },
          buttons = { "Save As...", "Later" } }
        if r == 1 and app.sprite == spr then pcall(function() app.command.SaveFileAs() end) end
      end }
      t:start()
    end
  end
  if doc then hideTimeline() else restoreTimeline() end
  if doc and not textureMode[doc.uid] then
    closePill()
    if not overlay or overlay.doc ~= doc then
      closeOverlay()
      showOverlay(doc)
    end
  else
    closeOverlay()
    if doc then showPill(doc) else closePill() end
  end
end

local tickN = 0
local function tick()
  tickN = tickN + 1

  if themeSignature() ~= themeSig then
    applyTheme()
    if overlay then pcall(overlay.actions.repaint) end
  end

  if overlay and overlay.camProgress then
    local i = overlay.camProgress()
    if i and i == overlay.lastCamI then pcall(function() while overlay.camStep() do end end) end
    overlay.lastCamI = overlay.camProgress()
  end

  if overlay and overlay.antsStep then
    if overlay.antsBeat == overlay.seenBeat then
      overlay.antsBeat = overlay.antsBeat + 3
      pcall(overlay.antsStep); pcall(overlay.antsStep)
      if overlay.restoreQuality then pcall(overlay.restoreQuality) end
    end
    overlay.seenBeat = overlay.antsBeat
  end
  if overlay and tickN % 3 == 0 then overlay.actions.rememberAll() end
  local spr = app.sprite
  local want = spr and is3D(spr)
  if (want and not overlay and not pill) or (not want and (overlay or pill))
    or (overlay and textureMode[overlay.doc.uid])
    or (overlay and spr and overlay.doc.spr ~= spr) then
    sync()
  end
end

local SHAPES = { "Cube", "Cylinder", "Sphere", "Pyramid", "Cone", "Prism", "Plane", "Wall" }

local function defaultPalette(spr)
  pcall(function() app.command.LoadPalette { preset = "default" } end)
  local pal = spr.palettes[1]
  if #pal >= 2 and pal:getColor(0).rgbaPixel == pal:getColor(#pal - 1).rgbaPixel then
    pcall(function() spr:setPalette(Palette { fromResource = "DB32" }) end)
  end
end

local function makeModelSprite(img, mesh, undoName, title)
  local spr = Sprite(img.width, img.height, ColorMode.RGB)
  if title then pcall(function() spr.filename = title end) end
  defaultPalette(spr)
  app.transaction(undoName, function()
    local layer = spr.layers[1]
    layer.name = "Texture"
    local cel = layer:cel(1)
    if cel then cel.image = img; cel.position = Point(0, 0) else spr:newCel(layer, 1, img, Point(0, 0)) end
    local p = spr.properties(EXT)
    p.is3d = true
    p.uid = newUid()
    writeModel(p, core.serialize(mesh))
  end)
  sync()
  return spr
end

local function newModel()
  local d = Dialog { title = "New 3D Model" }
  d:number { id = "w", label = "Texture size", text = "128", decimals = 0 }
  d:number { id = "h", text = "128", decimals = 0 }
  d:combobox { id = "shape", label = "Start with", option = "Cube", options = { "Cube", "Cylinder", "Sphere", "Pyramid", "Cone", "Plane", "Empty" } }
  d:color { id = "base", label = "Base color", color = Color { r = 150, g = 150, b = 158 } }
  d:button { id = "ok", text = "&OK", focus = true }
  d:button { id = "cancel", text = "&Cancel" }
  d:show()
  local data = d.data
  if not data.ok then return end
  local w, h = max(8, min(2048, floor(data.w or 128))), max(8, min(2048, floor(data.h or 128)))
  local mesh = core.newMesh()
  if data.shape ~= "Empty" then
    local faces = core.addPrimitive(mesh, data.shape, 1, 8)
    core.autoUV(mesh, faces, 16, w, h)
    core.newObject(mesh, faces, data.shape)
  end
  local img = Image(w, h, ColorMode.RGB)
  img:clear(data.base.rgbaPixel)
  makeModelSprite(img, mesh, "New 3D Model")
end

local IMPORT_SIZES = { "As in the file", "Fit in 1 unit", "Fit in 2 units", "Fit in 4 units", "Fit in 8 units" }

local function importModel(path, opts)
  local prefs = PLUGIN and PLUGIN.preferences or {}
  if not path then
    local d = Dialog { title = "Import 3D Model" }
    d:file { id = "path", label = "File", open = true, filename = prefs.importPath or "",
      filetypes = modelio.READ_TYPES }
    d:label { text = "OBJ, FBX, glTF / GLB, PLY, STL" }
    d:combobox { id = "size", label = "Size", option = prefs.importSize or IMPORT_SIZES[1], options = IMPORT_SIZES }
    d:check { id = "quads", label = "Triangles", text = "Join into quads", selected = prefs.importQuads ~= false }
    d:combobox { id = "maxTex", label = "Largest texture", option = tostring(prefs.importMaxTex or 1024),
      options = { "256", "512", "1024", "2048", "4096" } }
    d:button { id = "ok", text = "Import", focus = true }
    d:button { id = "cancel", text = "Cancel" }
    d:show()
    if not d.data.ok then return end
    path = d.data.path
    if not path or path == "" then return end
    opts = { size = d.data.size, quads = d.data.quads, maxTex = tonumber(d.data.maxTex) or 1024 }
    prefs.importPath, prefs.importSize, prefs.importQuads, prefs.importMaxTex = path, opts.size, opts.quads, opts.maxTex
  end
  opts = opts or {}
  local ok, mesh, img, info = pcall(modelio.import, path, { quads = opts.quads, maxTex = opts.maxTex or 1024 })
  if not ok then
    local msg = tostring(mesh):gsub("^.-modelio%.lua:%d+: ", "")
    if app.isUIAvailable then app.alert { title = "Import 3D Model", text = { "Could not import " .. app.fs.fileName(path) .. ":", msg } } end
    return nil, msg
  end
  if #mesh.faces == 0 then
    if app.isUIAvailable then app.alert("No faces found in " .. app.fs.fileName(path) .. ".") end
    return nil, "no faces"
  end
  local fit = tonumber((opts.size or ""):match("Fit in (%d+)"))
  if fit then
    local lo, hi = core.bounds(mesh)
    local ext = max(hi[1] - lo[1], hi[2] - lo[2], hi[3] - lo[3])
    if ext > 0 then
      local k = fit / ext
      local cx, cz = (lo[1] + hi[1]) / 2, (lo[3] + hi[3]) / 2
      for _, v in ipairs(mesh.verts) do
        v[1], v[2], v[3] = (v[1] - cx) * k, (v[2] - lo[2]) * k, (v[3] - cz) * k
      end
    end
  end
  if #mesh.faces > 20000 and app.isUIAvailable then
    local r = app.alert { title = "Import 3D Model",
      text = { app.fs.fileName(path) .. " has " .. #mesh.faces .. " faces.", "Big models make the 3D view slow. Import anyway?" },
      buttons = { "Import", "Cancel" } }
    if r ~= 1 then return end
  end
  local spr = makeModelSprite(img, mesh, "Import 3D Model", app.fs.fileTitle(path))

  pcall(function()
    local seen, list = {}, {}
    for it in img:pixels() do
      local c = it()
      if app.pixelColor.rgbaA(c) > 0 and not seen[c] then
        seen[c] = true
        list[#list + 1] = c
        if #list > 256 then return end
      end
    end
    if #list >= 2 then
      local pal = Palette(#list)
      for i, c in ipairs(list) do pal:setColor(i - 1, Color(c)) end
      spr:setPalette(pal)
    end
  end)
  if #info.notes > 0 and app.isUIAvailable then
    app.alert { title = "Import 3D Model", text = info.notes }
  end
  return spr, info
end

local function convertSprite()
  local spr = app.sprite
  if not spr then return end
  if is3D(spr) then textureMode[getDoc(spr).uid] = nil; return sync() end
  local mesh = core.newMesh()
  local faces = core.addPrimitive(mesh, "Cube", 1, 8)
  core.autoUV(mesh, faces, 16, spr.width, spr.height)
  core.newObject(mesh, faces, "Cube")
  app.transaction("Make 3D Model", function()
    local p = spr.properties(EXT)
    p.is3d = true; p.uid = newUid(); writeModel(p, core.serialize(mesh))
  end)
  sync()
end

local function withOverlay(fn)
  return function() if overlay then fn(overlay.actions) end end
end
local function overlayOpen() return overlay ~= nil end

function init(plugin)
  PLUGIN = plugin

  local prefs = plugin.preferences
  local previous = tonumber(prefs.prefVersion) or 0
  if previous < 2 then
    prefs.marginAdj, prefs.wins, prefs.views = nil, nil, nil
  end
  if previous < 3 then
    prefs.window3d = { full = false }
    prefs.prefVersion = 3
  end
  ALIVE = true
  core = dofile(app.fs.joinPath(plugin.path, "core.lua"))
  modelio = dofile(app.fs.joinPath(plugin.path, "modelio.lua"))
  modelio.init(core)

  local function makeIcon(src)
    local pc = app.pixelColor
    local x0, y0, x1, y1 = src.width, src.height, -1, -1
    for it in src:pixels() do
      if pc.rgbaA(it()) > 0 then x0, y0, x1, y1 = min(x0, it.x), min(y0, it.y), max(x1, it.x), max(y1, it.y) end
    end
    if x1 < 0 then return nil end
    local w, h = x1 - x0 + 1, y1 - y0 + 1
    local white, black = Image(w, h, ColorMode.RGB), Image(w, h, ColorMode.RGB)
    for y = 0, h - 1 do
      for x = 0, w - 1 do
        local a = pc.rgbaA(src:getPixel(x0 + x, y0 + y))
        if a > 0 then
          white:drawPixel(x, y, pc.rgba(255, 255, 255, a))
          black:drawPixel(x, y, pc.rgba(0, 0, 0, a))
        end
      end
    end
    return { white = white, black = black }
  end
  for mode, file in pairs({ vertex = "icon_vertex_small.png", edge = "icon_edge_small.png", face = "icon_face_small.png" }) do
    pcall(function() ICONS[mode] = makeIcon(Image { fromFile = app.fs.joinPath(plugin.path, file) }) end)
  end
  pcall(function()
    local rows = {
      ".#####.",
      "#.....#",
      "#.....#",
      "#######",
      "#..#..#",
      ".#####.",
    }
    local img = Image(#rows[1], #rows, ColorMode.RGB)
    for y, row in ipairs(rows) do
      for x = 1, #row do
        if row:sub(x, x) == "#" then img:drawPixel(x - 1, y - 1, app.pixelColor.rgba(255, 255, 255, 255)) end
      end
    end
    ICONS.touchpad = makeIcon(img)
  end)
  pcall(function()
    local rows = { "#######", "#..#..#", "#..#..#", "#######", "#..#..#", "#..#..#", "#######" }
    local img = Image(7, 7, ColorMode.RGB)
    for y, row in ipairs(rows) do
      for x = 1, 7 do
        if row:sub(x, x) == "#" then img:drawPixel(x - 1, y - 1, app.pixelColor.rgba(255, 255, 255, 255)) end
      end
    end
    ICONS.uvwin = makeIcon(img)
  end)
  pcall(function()
    local rows = { "##...##", ".......", "##...##", "##...##", "##...##", ".##.##.", "..###.." }
    local img = Image(7, 7, ColorMode.RGB)
    for y, row in ipairs(rows) do
      for x = 1, 7 do
        if row:sub(x, x) == "#" then img:drawPixel(x - 1, y - 1, app.pixelColor.rgba(255, 255, 255, 255)) end
      end
    end
    ICONS.snap = makeIcon(img)
  end)
  pcall(function()
    local rows = { "##...##", "#.....#", ".......", ".......", ".......", "#.....#", "##...##" }
    local img = Image(7, 7, ColorMode.RGB)
    for y, row in ipairs(rows) do
      for x = 1, 7 do
        if row:sub(x, x) == "#" then img:drawPixel(x - 1, y - 1, app.pixelColor.rgba(255, 255, 255, 255)) end
      end
    end
    ICONS.fullscreen = makeIcon(img)
  end)

  for mode, rows in pairs({
    mirA = { "...#...", ".......", "##.#.##", "##.#.##", "##...##", "##.#.##", "##...##", "##.#.##", "##...##", "...#..." },
    mirZ = { "..######.", "..######.", ".........", "#.##.####", ".........", "..######.", "..######." },
  }) do
    pcall(function()
      local img = Image(#rows[1], #rows, ColorMode.RGB)
      for y, row in ipairs(rows) do
        for x = 1, #row do
          if row:sub(x, x) == "#" then img:drawPixel(x - 1, y - 1, app.pixelColor.rgba(255, 255, 255, 255)) end
        end
      end
      ICONS[mode] = makeIcon(img)
    end)
  end
  applyTheme()

  plugin:newCommand { id = "PolypriteNewModel", title = "New 3D Model...", group = "file_new", onclick = newModel }
  plugin:newCommand { id = "PolypriteImportModel", title = "Import 3D Model...", group = "file_import",
    onclick = function() importModel() end }
  plugin:newCommand { id = "PolypriteExportModel", title = "Export 3D Model...", group = "file_export",
    onclick = withOverlay(function(a) a.exportOBJ() end), onenabled = overlayOpen }

  plugin:newMenuGroup { id = "polyprite_menu", title = "3D Model", group = "sprite_crop" }
  plugin:newCommand { id = "PolypriteToggleView", title = "3D View / Texture", group = "polyprite_menu",
    onclick = function()
      local spr = app.sprite
      if not spr then return end
      if not is3D(spr) then return convertSprite() end
      local doc = getDoc(spr)
      textureMode[doc.uid] = (not textureMode[doc.uid]) or nil
      sync()
    end,
    onenabled = function() return app.sprite ~= nil end,
    onchecked = function() return overlay ~= nil end }
  plugin:newCommand { id = "PolypriteConvert", title = "Make This Sprite a 3D Model", group = "polyprite_menu",
    onclick = convertSprite, onenabled = function() return app.sprite ~= nil and not is3D(app.sprite) end }
  plugin:newCommand { id = "PolypriteImportModel2", title = "Import Model...", group = "polyprite_menu",
    onclick = function() importModel() end }
  plugin:newMenuSeparator { group = "polyprite_menu" }

  plugin:newMenuGroup { id = "polyprite_add", title = "Add Shape", group = "polyprite_menu" }
  for _, s in ipairs(SHAPES) do
    plugin:newCommand { id = "PolypriteAdd" .. s, title = s, group = "polyprite_add",
      onclick = withOverlay(function(a) a.add(s) end), onenabled = overlayOpen }
  end
  local items = {
    { "Extrude", "PolypriteExtrude", function(a) a.extrude() end },
    { "Bevel Edges... (Ctrl+B)", "PolypriteBevelEdges", function(a) a.bevelEdges() end },
    { "Bevel Vertices... (Ctrl+Shift+B)", "PolypriteBevelVertices", function(a) a.bevelVertices() end },
    { "Inset Faces... (I)", "PolypriteInsetFaces", function(a) a.inset() end },
    { "Mirror Selection", "PolypriteMirror", function(a) a.mirror() end },
    { "Toggle Double-Sided Faces", "PolypriteDoubleSided", function(a) a.doubleSided() end },
    { "Weld Overlapping Vertices", "PolypriteWeld", function(a) a.weld() end },
    { "-" },
    { "Unwrap UVs", "PolypriteUnwrap", function(a) a.unwrap() end },
    { "Project UVs from View", "PolypriteProject", function(a) a.project() end },
    { "UV Rotate 90°", "PolypriteUVRot", function(a) a.uv("rot") end },
    { "UV Flip Horizontal", "PolypriteUVFlipU", function(a) a.uv("flipu") end },
    { "UV Flip Vertical", "PolypriteUVFlipV", function(a) a.uv("flipv") end },
    { "UV Scale x2", "PolypriteUVScaleUp", function(a) a.uv("scale", 2) end },
    { "UV Scale /2", "PolypriteUVScaleDown", function(a) a.uv("scale", 0.5) end },
    { "-" },
    { "Toggle Shading", "PolypriteShading", function(a) a.toggleShading() end },
    { "Toggle Texture in Side Views", "PolypriteOrthoTex", function(a) a.toggleOrthoTex() end },
    { "Toggle Wireframe in 3D", "PolypriteWire", function(a) a.toggleWire() end },
    { "Transform Pivot Point...", "PolypritePivot", function(a) a.pivotMenu() end },
    { "Snap...", "PolypriteSnap", function(a) a.snapMenu() end },
    { "3D Cursor...", "PolypriteCursor", function(a) a.cursorCoordinates() end },
    { "Center View to Cursor", "PolypriteCenterViewToCursor", function(a) a.centerViewToCursor() end },
    { "Triangulate Faces (Ctrl+T)", "PolypriteTriangulate", function(a) a.triangulate() end },
    { "Merge by Distance...", "PolypriteMergeDistance", function(a) a.mergeDistance() end },
    { "-" },
    { "Render Turntable...", "PolypriteTurntable", function(a) a.turntable() end },
    { "Export Model...", "PolypriteExportOBJ", function(a) a.exportOBJ() end },
  }
  for _, it in ipairs(items) do
    if it[1] == "-" then plugin:newMenuSeparator { group = "polyprite_menu" }
    else
      local enabled = overlayOpen
      if it[2] == "PolypriteInsetFaces" then enabled = function()
        return overlay ~= nil and overlay.actions.canInset()
      end end
      plugin:newCommand { id = it[2], title = it[1], group = "polyprite_menu",
        onclick = withOverlay(it[3]), onenabled = enabled }
    end
  end
  plugin:newMenuSeparator { group = "polyprite_menu" }
  plugin:newCommand { id = "PolypriteUVEditor", title = "UV Editor", group = "polyprite_menu",
    onclick = withOverlay(function(a) a.toggleUVWindow() end), onenabled = overlayOpen }
  plugin:newCommand { id = "PolypriteAutoUV", title = "Auto UV (Fill Texture)", group = "polyprite_menu",
    onclick = withOverlay(function(a) a.autoUV() end), onenabled = overlayOpen }
  plugin:newCommand { id = "PolypriteResetWindows", title = "Fit 3D Window to Editor", group = "polyprite_menu",
    onclick = withOverlay(function(a) a.resetWindows() end), onenabled = overlayOpen }
  plugin:newCommand { id = "PolypriteBenchmark", title = "FPS Test", group = "polyprite_menu",
    onclick = withOverlay(function(a) a.benchmark() end), onenabled = overlayOpen }

  if app.isUIAvailable then
    LISTENERS[#LISTENERS + 1] = app.events:on("sitechange", function() if ALIVE then pcall(sync) end end)
    LISTENERS[#LISTENERS + 1] = app.events:on("beforesitechange", function()
      if ALIVE and overlay then flushModel(overlay.doc) end
    end)
    LISTENERS[#LISTENERS + 1] = app.events:on("beforecommand", function(ev)
      if ALIVE and overlay and app.sprite == overlay.doc.spr then
        local ok, used = pcall(function() return overlay.actions.commandKey(ev.name) end)
        if ok and used then pcall(function() ev:stopPropagation() end) end
      end
    end)
    TIMER = Timer { interval = 0.3, ontick = function() if ALIVE then pcall(tick) end end }
    TIMER:start()
  end
end

function exit(plugin)
  ALIVE = false
  if TIMER then pcall(function() TIMER:stop() end); TIMER = nil end
  for _, id in ipairs(LISTENERS) do pcall(function() app.events:off(id) end) end
  LISTENERS = {}
  if overlay then pcall(function() overlay.actions.rememberAll() end) end
  for _, d in pairs(docs) do
    pcall(function() d.spr.events:off(d.changeId) end)
    pcall(function() d.spr.events:off(d.saveId) end)
  end
  for _, d in pairs(docs) do flushModel(d) end
  closeOverlay()
  closePill()
  restoreTimeline()
end

if POLYPRITE_TEST then
  POLYPRITE_TEST.alive = function() return ALIVE end
  POLYPRITE_TEST.tick = function() return tick() end
  POLYPRITE_TEST.sync = function() return sync() end
  POLYPRITE_TEST.newModel = newModel
  POLYPRITE_TEST.importModel = importModel
  POLYPRITE_TEST.modelio = function() return modelio end
  POLYPRITE_TEST.overlay = function() return overlay end
  POLYPRITE_TEST.readModel, POLYPRITE_TEST.writeModel, POLYPRITE_TEST.recoverModel = readModel, writeModel, recoverModel
  POLYPRITE_TEST.pill = function() return pill end
  POLYPRITE_TEST.guessMargins = guessMargins
end
