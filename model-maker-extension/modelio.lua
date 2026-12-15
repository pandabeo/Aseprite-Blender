local M = {}

local floor, min, max, abs, sqrt = math.floor, math.min, math.max, math.abs, math.sqrt
local sin, cos, rad = math.sin, math.cos, math.rad
local sunpack, spack, schar, sbyte = string.unpack, string.pack, string.char, string.byte
local tconcat = table.concat
local core

function M.init(c) core = c end

M.READ_TYPES = { "obj", "fbx", "glb", "gltf", "ply", "stl" }
M.WRITE_TYPES = { "obj", "fbx", "glb", "gltf", "ply", "stl" }

local function readFile(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("a")
  f:close()
  return s
end
local function writeFile(path, s)
  local f = assert(io.open(path, "wb"))
  f:write(s)
  f:close()
end
local function dirOf(path) return path:match("^(.*)[/\\]") or "." end
local function baseName(p) return p:match("([^/\\]+)$") or p end
local function isAbs(p) return p:match("^%a:[/\\]") or p:match("^[/\\]") end
local function join(d, f) if isAbs(f) then return f end return d .. "/" .. f end
local function exists(p)
  local f = io.open(p, "rb")
  if f then f:close(); return true end
  return false
end
local function urlDecode(s) return (s:gsub("%%(%x%x)", function(h) return schar(tonumber(h, 16)) end)) end

local function findFile(dir, name, extra)
  if not name or name == "" then return nil end
  name = name:gsub("\\", "/")
  local cands = { name, join(dir, name), join(dir, baseName(name)) }
  for _, d in ipairs(extra or {}) do cands[#cands + 1] = join(d, baseName(name)) end
  for _, c in ipairs(cands) do if exists(c) then return c end end
  return nil
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64D, B64E = {}, {}
for i = 1, 64 do B64D[sbyte(B64, i)] = i - 1; B64E[i - 1] = B64:sub(i, i) end
function M.b64decode(s)
  local out, n, part, pn = {}, 0, {}, 0
  local acc, bits = 0, 0
  for i = 1, #s do
    local v = B64D[sbyte(s, i)]
    if v then
      acc = ((acc << 6) | v) & 0xffffff
      bits = bits + 6
      if bits >= 8 then
        bits = bits - 8
        pn = pn + 1
        part[pn] = (acc >> bits) & 255
        if pn == 4096 then n = n + 1; out[n] = schar(table.unpack(part, 1, pn)); pn = 0 end
      end
    end
  end
  if pn > 0 then n = n + 1; out[n] = schar(table.unpack(part, 1, pn)) end
  return tconcat(out)
end
function M.b64encode(s)
  local out, n = {}, 0
  for i = 1, #s, 3 do
    local a, b, c = sbyte(s, i, i + 2)
    local v = (a << 16) | ((b or 0) << 8) | (c or 0)
    n = n + 1
    out[n] = B64E[v >> 18] .. B64E[(v >> 12) & 63] .. (b and B64E[(v >> 6) & 63] or "=") .. (c and B64E[v & 63] or "=")
  end
  return tconcat(out)
end

local ARRAY = {}
local function arr(t) return setmetatable(t or {}, ARRAY) end
M.arr = arr

function M.jsonDecode(s)
  local pos = 1
  local function ws() pos = s:find("[^ \t\r\n]", pos) or #s + 1 end
  local value
  local function str()
    local out, n = {}, 0
    pos = pos + 1
    while true do
      local a, b = s:find('["\\]', pos)
      if not a then error("JSON: unfinished string") end
      n = n + 1; out[n] = s:sub(pos, a - 1)
      if s:sub(a, a) == '"' then pos = a + 1; break end
      local e = s:sub(a + 1, a + 1)
      if e == "u" then
        local cp = tonumber(s:sub(a + 2, a + 5), 16)
        pos = a + 6
        if cp >= 0xd800 and cp <= 0xdbff and s:sub(pos, pos + 1) == "\\u" then
          local lo = tonumber(s:sub(pos + 2, pos + 5), 16)
          cp = 0x10000 + ((cp - 0xd800) << 10) + (lo - 0xdc00)
          pos = pos + 6
        end
        n = n + 1; out[n] = utf8.char(cp)
      else
        local map = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
        n = n + 1; out[n] = map[e] or e
        pos = a + 2
      end
    end
    return tconcat(out)
  end
  value = function()
    ws()
    local c = s:sub(pos, pos)
    if c == "{" then
      local t = {}
      pos = pos + 1; ws()
      if s:sub(pos, pos) == "}" then pos = pos + 1; return t end
      while true do
        ws()
        local k = str()
        ws(); pos = pos + 1
        t[k] = value()
        ws()
        local d = s:sub(pos, pos); pos = pos + 1
        if d == "}" then return t end
      end
    elseif c == "[" then
      local t, n = arr(), 0
      pos = pos + 1; ws()
      if s:sub(pos, pos) == "]" then pos = pos + 1; return t end
      while true do
        n = n + 1; t[n] = value()
        ws()
        local d = s:sub(pos, pos); pos = pos + 1
        if d == "]" then return t end
      end
    elseif c == '"' then return str()
    elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
    elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
    elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
    else
      local a, b = s:find("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
      if not a then error("JSON: unexpected '" .. c .. "' at " .. pos) end
      pos = b + 1
      return tonumber(s:sub(a, b))
    end
  end
  return value()
end

local function jstr(s)
  return '"' .. s:gsub('[%c"\\]', function(c)
    if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" end
    return string.format("\\u%04x", sbyte(c))
  end) .. '"'
end
function M.jsonEncode(v)
  local out, n = {}, 0
  local function put(x) n = n + 1; out[n] = x end
  local function enc(x)
    local t = type(x)
    if t == "table" then
      if getmetatable(x) == ARRAY then
        put("[")
        for i = 1, #x do if i > 1 then put(",") end; enc(x[i]) end
        put("]")
      else
        put("{")
        local keys = {}
        for k in pairs(x) do keys[#keys + 1] = k end
        table.sort(keys)
        for i, k in ipairs(keys) do
          if i > 1 then put(",") end
          put(jstr(k)); put(":"); enc(x[k])
        end
        put("}")
      end
    elseif t == "string" then put(jstr(x))
    elseif t == "number" then
      if math.type(x) == "integer" then put(tostring(x)) else put(string.format("%.9g", x)) end
    elseif t == "boolean" then put(tostring(x))
    else put("null") end
  end
  enc(v)
  return tconcat(out)
end

local LBASE = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 }
local LEXT = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }
local DBASE = { 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073,
  4097, 6145, 8193, 12289, 16385, 24577 }
local DEXT = { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 }
local CLORDER = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }

local function huff(lengths, n)
  local count, symbol, offs = {}, {}, {}
  for i = 0, 15 do count[i] = 0 end
  for s = 0, n - 1 do local l = lengths[s] or 0; count[l] = count[l] + 1 end
  offs[1] = 0
  for i = 1, 14 do offs[i + 1] = offs[i] + count[i] end
  for s = 0, n - 1 do
    local l = lengths[s] or 0
    if l ~= 0 then symbol[offs[l]] = s; offs[l] = offs[l] + 1 end
  end
  return count, symbol
end

function M.inflate(src, skipHeader)
  local pos = skipHeader == false and 1 or 3
  local bitbuf, bitcnt = 0, 0
  local out, on = {}, 0
  local function bits(need)
    while bitcnt < need do
      local b = sbyte(src, pos)
      if not b then error("inflate: unexpected end of data") end
      bitbuf = bitbuf | (b << bitcnt)
      pos = pos + 1
      bitcnt = bitcnt + 8
    end
    local v = bitbuf & ((1 << need) - 1)
    bitbuf = bitbuf >> need
    bitcnt = bitcnt - need
    return v
  end
  local function decode(count, symbol)
    local code, first, index = 0, 0, 0
    for len = 1, 15 do
      if bitcnt == 0 then
        local b = sbyte(src, pos)
        if not b then error("inflate: unexpected end of data") end
        bitbuf, bitcnt, pos = b, 8, pos + 1
      end
      code = code | (bitbuf & 1)
      bitbuf = bitbuf >> 1
      bitcnt = bitcnt - 1
      local c = count[len]
      if code - c < first then return symbol[index + (code - first)] end
      index = index + c
      first = (first + c) << 1
      code = code << 1
    end
    error("inflate: bad code")
  end
  local fixedL, fixedD
  repeat
    local last = bits(1)
    local kind = bits(2)
    if kind == 0 then
      bitbuf, bitcnt = 0, 0
      local len = sunpack("<I2", src, pos)
      pos = pos + 4
      for i = pos, pos + len - 1 do on = on + 1; out[on] = sbyte(src, i) end
      pos = pos + len
    else
      local lc, ls, dc, ds
      if kind == 1 then
        if not fixedL then
          local l = {}
          for s = 0, 143 do l[s] = 8 end
          for s = 144, 255 do l[s] = 9 end
          for s = 256, 279 do l[s] = 7 end
          for s = 280, 287 do l[s] = 8 end
          local c1, s1 = huff(l, 288)
          local d = {}
          for s = 0, 29 do d[s] = 5 end
          local c2, s2 = huff(d, 30)
          fixedL, fixedD = { c1, s1 }, { c2, s2 }
        end
        lc, ls, dc, ds = fixedL[1], fixedL[2], fixedD[1], fixedD[2]
      elseif kind == 2 then
        local nlen, ndist, ncode = bits(5) + 257, bits(5) + 1, bits(4) + 4
        local cl = {}
        for i = 1, 19 do cl[CLORDER[i]] = 0 end
        for i = 1, ncode do cl[CLORDER[i]] = bits(3) end
        local cc, cs = huff(cl, 19)
        local lens, i = {}, 0
        while i < nlen + ndist do
          local sym = decode(cc, cs)
          if sym < 16 then lens[i] = sym; i = i + 1
          else
            local rep, val = 0, 0
            if sym == 16 then val = lens[i - 1]; rep = 3 + bits(2)
            elseif sym == 17 then rep = 3 + bits(3)
            else rep = 11 + bits(7) end
            for _ = 1, rep do lens[i] = val; i = i + 1 end
          end
        end
        local ll, dl = {}, {}
        for s = 0, nlen - 1 do ll[s] = lens[s] end
        for s = 0, ndist - 1 do dl[s] = lens[nlen + s] end
        lc, ls = huff(ll, nlen)
        dc, ds = huff(dl, ndist)
      else
        error("inflate: bad block type")
      end
      while true do
        local sym = decode(lc, ls)
        if sym < 256 then on = on + 1; out[on] = sym
        elseif sym == 256 then break
        else
          sym = sym - 256
          local len = LBASE[sym] + bits(LEXT[sym])
          local dsym = decode(dc, ds) + 1
          local dist = DBASE[dsym] + bits(DEXT[dsym])
          local from = on - dist
          for k = 1, len do out[on + k] = out[from + k] end
          on = on + len
        end
      end
    end
  until last == 1
  local parts = {}
  for i = 1, on, 4096 do parts[#parts + 1] = schar(table.unpack(out, i, min(on, i + 4095))) end
  return tconcat(parts)
end

local function mident() return { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 } end
local function mmul(a, b)
  local r = {}
  for i = 0, 3 do
    for j = 0, 3 do
      local s = 0
      for k = 0, 3 do s = s + a[i * 4 + k + 1] * b[k * 4 + j + 1] end
      r[i * 4 + j + 1] = s
    end
  end
  return r
end
local function mtrans(x, y, z) local m = mident(); m[4], m[8], m[12] = x, y, z; return m end
local function mscale(x, y, z) local m = mident(); m[1], m[6], m[11] = x, y, z; return m end
local function mrotx(a) local c, s = cos(a), sin(a); return { 1, 0, 0, 0, 0, c, -s, 0, 0, s, c, 0, 0, 0, 0, 1 } end
local function mroty(a) local c, s = cos(a), sin(a); return { c, 0, s, 0, 0, 1, 0, 0, -s, 0, c, 0, 0, 0, 0, 1 } end
local function mrotz(a) local c, s = cos(a), sin(a); return { c, -s, 0, 0, s, c, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 } end
local function mquat(x, y, z, w)
  return { 1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 0,
    2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), 0,
    2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y), 0, 0, 0, 0, 1 }
end
local function mapply(m, p)
  local x, y, z = p[1], p[2], p[3]
  return { m[1] * x + m[2] * y + m[3] * z + m[4], m[5] * x + m[6] * y + m[7] * z + m[8], m[9] * x + m[10] * y + m[11] * z + m[12] }
end
local function mdet3(m)
  return m[1] * (m[6] * m[11] - m[7] * m[10]) - m[2] * (m[5] * m[11] - m[7] * m[9]) + m[3] * (m[5] * m[10] - m[6] * m[9])
end

local function minv(m)
  local d = mdet3(m)
  if abs(d) < 1e-30 then return mident() end
  local a, b, c, e, f, g, h, i, j = m[1], m[2], m[3], m[5], m[6], m[7], m[9], m[10], m[11]
  local r = {
    (f * j - g * i) / d, (c * i - b * j) / d, (b * g - c * f) / d, 0,
    (g * h - e * j) / d, (a * j - c * h) / d, (c * e - a * g) / d, 0,
    (e * i - f * h) / d, (b * h - a * i) / d, (a * f - b * e) / d, 0, 0, 0, 0, 1 }
  local tx, ty, tz = m[4], m[8], m[12]
  r[4] = -(r[1] * tx + r[2] * ty + r[3] * tz)
  r[8] = -(r[5] * tx + r[6] * ty + r[7] * tz)
  r[12] = -(r[9] * tx + r[10] * ty + r[11] * tz)
  return r
end

local function meuler(x, y, z, order)
  local R = { X = mrotx(rad(x)), Y = mroty(rad(y)), Z = mrotz(rad(z)) }
  order = order or "XYZ"
  local a, b, c = order:sub(1, 1), order:sub(2, 2), order:sub(3, 3)
  return mmul(R[c], mmul(R[b], R[a]))
end

local function toSRGB(c)
  c = max(0, min(1, c or 1))
  local s = c <= 0.0031308 and c * 12.92 or 1.055 * c ^ (1 / 2.4) - 0.055
  return floor(s * 255 + 0.5)
end
local function fromSRGB(b)
  local c = b / 255
  return c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
end

local function readMTL(path, dir, mats, byName)
  local src = readFile(path)
  if not src then return end
  local cur
  for line in src:gmatch("[^\r\n]+") do
    local key, rest = line:match("^%s*(%S+)%s*(.-)%s*$")
    if key == "newmtl" then
      cur = { name = rest, color = { 255, 255, 255 } }
      mats[#mats + 1] = cur
      byName[rest] = #mats
    elseif cur and key == "Kd" then
      local r, g, b = rest:match("(%S+)%s+(%S+)%s+(%S+)")
      if r then cur.color = { toSRGB(tonumber(r)), toSRGB(tonumber(g)), toSRGB(tonumber(b)) } end
    elseif cur and key == "map_Kd" then
      local name = rest
      while true do
        local opt, after = name:match("^(%-%a+)%s+(.*)$")
        if not opt then break end
        local nargs = (opt == "-s" or opt == "-o" or opt == "-t") and 3 or (opt == "-mm") and 2 or 1
        for _ = 1, nargs do after = after:gsub("^%S+%s*", "", 1) end
        name = after
      end
      cur.image = { path = findFile(dir, name), name = name }
    end
  end
end

local function readOBJ(path)
  local src = assert(readFile(path), "cannot read the file")
  local dir = dirOf(path)
  local P, T = {}, {}
  local mats, byName = {}, {}
  local objects = {}
  local obj, mat = nil, 0
  local function newObj(name)
    obj = { name = name, faces = {}, gverts = true }
    objects[#objects + 1] = obj
  end
  for line in src:gmatch("[^\r\n]+") do
    local c1, c2 = sbyte(line, 1, 2)
    if c1 == 118 and c2 == 32 then
      local x, y, z = line:match("^v%s+(%S+)%s+(%S+)%s+(%S+)")
      P[#P + 1] = { tonumber(x), tonumber(y), tonumber(z) }
    elseif c1 == 118 and c2 == 116 then
      local u, v = line:match("^vt%s+(%S+)%s*(%S*)")
      T[#T + 1] = { tonumber(u) or 0, tonumber(v) or 0 }
    elseif c1 == 102 and c2 == 32 then
      if not obj then newObj("Object") end
      local fv, fuv, hasUV = {}, {}, true
      for tok in line:sub(3):gmatch("%S+") do
        local a, b = tok:match("^(-?%d+)/?(-?%d*)")
        a = tonumber(a)
        if a then
          if a < 0 then a = #P + 1 + a end
          fv[#fv + 1] = a
          local t = tonumber(b)
          if t then
            if t < 0 then t = #T + 1 + t end
            fuv[#fuv + 1] = T[t] and { T[t][1], T[t][2] } or { 0, 0 }
          else hasUV = false end
        end
      end
      if #fv >= 3 then obj.faces[#obj.faces + 1] = { v = fv, uv = hasUV and fuv or nil, mat = mat } end
    elseif line:match("^%s*o%s") or line:match("^%s*g%s") then
      local name = line:match("^%s*[og]%s+(.-)%s*$")
      if not obj or #obj.faces > 0 then newObj(name) else obj.name = name end
    elseif line:match("^%s*usemtl%s") then
      local name = line:match("^%s*usemtl%s+(.-)%s*$")
      mat = byName[name] or 0
    elseif line:match("^%s*mtllib%s") then
      local name = line:match("^%s*mtllib%s+(.-)%s*$")
      local mp = findFile(dir, name)
      if mp then readMTL(mp, dirOf(mp), mats, byName) end
    end
  end

  for _, o in ipairs(objects) do
    local map, verts = {}, {}
    for _, f in ipairs(o.faces) do
      for k, vi in ipairs(f.v) do
        local ni = map[vi]
        if not ni then
          local p = P[vi] or { 0, 0, 0 }
          verts[#verts + 1] = { p[1], p[2], p[3] }
          ni = #verts
          map[vi] = ni
        end
        f.v[k] = ni
      end
    end
    o.verts = verts
  end
  return { objects = objects, materials = mats }
end

local ASIZE = { f = 4, d = 8, l = 8, i = 4, b = 1 }
local AFMT = { f = "f", d = "d", l = "i8", i = "i4", b = "B" }

local function fbxArray(p)
  if type(p) ~= "table" or not p.arr then return p end
  if p.vals then return p.vals end
  local raw, n, t = p.raw, p.n, p.arr
  if p.enc == 1 then raw = M.inflate(raw) end
  local vals = {}
  local f1 = "<" .. AFMT[t]
  local step = 512
  local fk = "<" .. string.rep(AFMT[t], step)
  local sz = ASIZE[t]
  local i, at = 0, 1
  while i + step <= n do
    local chunk = { sunpack(fk, raw, at) }
    for k = 1, step do vals[i + k] = chunk[k] end
    i = i + step
    at = at + step * sz
  end
  while i < n do i = i + 1; vals[i], at = sunpack(f1, raw, at) end
  p.vals = vals
  return vals
end

local function parseFBX(data)
  if data:sub(1, 20) ~= "Kaydara FBX Binary  " then
    error("this FBX file is text (ASCII) FBX: export it again as binary FBX (Blender's default)")
  end
  local version = sunpack("<I4", data, 24)
  local wide = version >= 7500
  local pos = 28
  local function node()
    local endOff, nprops, plen, nameLen
    if wide then endOff, nprops, plen, pos = sunpack("<I8I8I8", data, pos)
    else endOff, nprops, plen, pos = sunpack("<I4I4I4", data, pos) end
    nameLen = sbyte(data, pos); pos = pos + 1
    if endOff == 0 then return nil end
    local name = data:sub(pos, pos + nameLen - 1)
    pos = pos + nameLen
    local props = {}
    for i = 1, nprops do
      local t = data:sub(pos, pos)
      pos = pos + 1
      if t == "Y" then props[i], pos = sunpack("<i2", data, pos)
      elseif t == "C" then props[i], pos = sunpack("<B", data, pos)
      elseif t == "I" then props[i], pos = sunpack("<i4", data, pos)
      elseif t == "F" then props[i], pos = sunpack("<f", data, pos)
      elseif t == "D" then props[i], pos = sunpack("<d", data, pos)
      elseif t == "L" then props[i], pos = sunpack("<i8", data, pos)
      elseif t == "S" or t == "R" then
        local len
        len, pos = sunpack("<I4", data, pos)
        props[i] = data:sub(pos, pos + len - 1)
        pos = pos + len
      elseif ASIZE[t] then
        local n, enc, clen
        n, enc, clen, pos = sunpack("<I4I4I4", data, pos)
        props[i] = { arr = t, n = n, enc = enc, raw = data:sub(pos, pos + clen - 1) }
        pos = pos + clen
      else
        error("FBX: unknown property type '" .. t .. "'")
      end
    end
    local kids = {}
    while pos < endOff + 1 do
      local c = node()
      if not c then break end
      kids[#kids + 1] = c
    end
    pos = endOff + 1
    return { name = name, props = props, kids = kids }
  end
  local root = { kids = {} }
  while pos < #data do
    local n = node()
    if not n then break end
    root.kids[#root.kids + 1] = n
  end
  return root
end
local function kid(n, name)
  for _, c in ipairs(n and n.kids or {}) do if c.name == name then return c end end
end

local function props70(n)
  local out = {}
  local p = kid(n, "Properties70")
  for _, c in ipairs(p and p.kids or {}) do
    if c.name == "P" then out[c.props[1]] = { table.unpack(c.props, 5) } end
  end
  return out
end
local function fbxName(s) return (s or ""):match("^(.-)%z\1") or s or "" end

local function readFBX(path)
  local data = assert(readFile(path), "cannot read the file")
  local dir = dirOf(path)
  local root = parseFBX(data)
  local objs = kid(root, "Objects")
  local conns = kid(root, "Connections")
  if not objs then error("FBX: no objects") end
  local byId = {}
  for _, n in ipairs(objs.kids) do if n.props[1] then byId[n.props[1]] = n end end
  local childrenOf, parentsOf = {}, {}
  for _, c in ipairs(conns and conns.kids or {}) do
    if c.name == "C" then
      local ch, par, prop = c.props[2], c.props[3], c.props[4]
      childrenOf[par] = childrenOf[par] or {}
      table.insert(childrenOf[par], { id = ch, prop = prop })
      parentsOf[ch] = parentsOf[ch] or {}
      table.insert(parentsOf[ch], { id = par, prop = prop })
    end
  end
  local function kidsOf(id, nodeName)
    local out = {}
    for _, e in ipairs(childrenOf[id] or {}) do
      local n = byId[e.id]
      if n and n.name == nodeName then out[#out + 1] = { node = n, prop = e.prop } end
    end
    return out
  end

  local gs = props70(kid(root, "GlobalSettings"))
  local function gi(k, d) return gs[k] and gs[k][1] or d end
  local up, upS = gi("UpAxis", 1), gi("UpAxisSign", 1)
  local front, frontS = gi("FrontAxis", 2), gi("FrontAxisSign", 1)
  local coord, coordS = gi("CoordAxis", 0), gi("CoordAxisSign", 1)
  local unit = gi("UnitScaleFactor", 1) / 100
  local A = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1 }
  A[0 * 4 + coord + 1] = coordS * unit
  A[1 * 4 + up + 1] = upS * unit
  A[2 * 4 + front + 1] = frontS * unit

  local ORDERS = { [0] = "XYZ", "XZY", "YZX", "YXZ", "ZXY", "ZYX", "XYZ" }
  local function localMatrix(model)
    local p = props70(model)
    local function v3(k, d)
      local t = p[k]
      if not t then return d[1], d[2], d[3] end
      return t[1], t[2], t[3]
    end
    local order = ORDERS[p.RotationOrder and p.RotationOrder[1] or 0] or "XYZ"
    local T = mtrans(v3("Lcl Translation", { 0, 0, 0 }))
    local rx, ry, rz = v3("Lcl Rotation", { 0, 0, 0 })
    local R = meuler(rx, ry, rz, order)
    local S = mscale(v3("Lcl Scaling", { 1, 1, 1 }))
    local Roff = mtrans(v3("RotationOffset", { 0, 0, 0 }))
    local Rp = mtrans(v3("RotationPivot", { 0, 0, 0 }))
    local Rpre = meuler(v3("PreRotation", { 0, 0, 0 }))
    local Rpost = meuler(v3("PostRotation", { 0, 0, 0 }))
    local Soff = mtrans(v3("ScalingOffset", { 0, 0, 0 }))
    local Sp = mtrans(v3("ScalingPivot", { 0, 0, 0 }))
    local m = mmul(T, mmul(Roff, mmul(Rp, mmul(Rpre, mmul(R, mmul(minv(Rpost), minv(Rp)))))))
    m = mmul(m, mmul(Soff, mmul(Sp, mmul(S, minv(Sp)))))
    local G = mmul(mtrans(v3("GeometricTranslation", { 0, 0, 0 })),
      mmul(meuler(v3("GeometricRotation", { 0, 0, 0 })), mscale(v3("GeometricScaling", { 1, 1, 1 }))))
    return m, G
  end
  local worldCache = {}
  local function world(id)
    if worldCache[id] then return worldCache[id] end
    local n = byId[id]
    if not n or n.name ~= "Model" then return mident() end
    local m = localMatrix(n)
    for _, e in ipairs(parentsOf[id] or {}) do
      local pn = byId[e.id]
      if pn and pn.name == "Model" then m = mmul(world(e.id), m); break end
    end
    worldCache[id] = m
    return m
  end

  local mats, matIdx = {}, {}
  local function material(mid)
    if matIdx[mid] then return matIdx[mid] end
    local mn = byId[mid]
    local p = props70(mn)
    local c = p.DiffuseColor or p.Diffuse or { 1, 1, 1 }
    local m = { name = fbxName(mn.props[2]), color = { toSRGB(c[1]), toSRGB(c[2]), toSRGB(c[3]) } }
    local texs = kidsOf(mid, "Texture")
    local tex
    for _, t in ipairs(texs) do if t.prop == "DiffuseColor" or t.prop == "Maya|baseColor" or t.prop == "base_color" then tex = t.node end end
    tex = tex or (texs[1] and texs[1].node)
    if tex then
      local rel = kid(tex, "RelativeFilename"); rel = rel and rel.props[1]
      local abs_ = kid(tex, "FileName"); abs_ = abs_ and abs_.props[1]
      local fbm = { join(dir, (baseName(path):gsub("%.[^.]*$", "")) .. ".fbm") }
      local file = findFile(dir, rel, fbm) or findFile(dir, abs_, fbm)

      local bytes
      for _, v in ipairs(kidsOf(tex.props[1], "Video")) do
        local content = kid(v.node, "Content")
        if content and type(content.props[1]) == "string" and #content.props[1] > 0 then bytes = content.props[1] end
      end
      if file then m.image = { path = file }
      elseif bytes then m.image = { bytes = bytes, name = rel or abs_ or "texture.png" }
      else m.image = { name = rel or abs_ } end
    end
    mats[#mats + 1] = m
    matIdx[mid] = #mats
    return #mats
  end

  local objects = {}
  for _, n in ipairs(objs.kids) do
    if n.name == "Model" then
      local geoms = kidsOf(n.props[1], "Geometry")
      local g = geoms[1] and geoms[1].node
      if g and g.props[3] == "Mesh" then
        local local_, Gm = localMatrix(n)
        local W = mmul(A, mmul(world(n.props[1]), Gm))
        local flip = mdet3(W) < 0
        local modelMats = {}
        for _, mm in ipairs(kidsOf(n.props[1], "Material")) do modelMats[#modelMats + 1] = material(mm.node.props[1]) end
        local V = fbxArray(kid(g, "Vertices").props[1])
        local PVI = fbxArray(kid(g, "PolygonVertexIndex").props[1])
        local verts = {}
        for i = 1, #V // 3 do verts[i] = mapply(W, { V[i * 3 - 2], V[i * 3 - 1], V[i * 3] }) end

        local uvl = kid(g, "LayerElementUV")
        local UV, UVI, uvMap, uvRef
        if uvl then
          UV = fbxArray(kid(uvl, "UV").props[1])
          local ui = kid(uvl, "UVIndex")
          UVI = ui and fbxArray(ui.props[1])
          uvMap = kid(uvl, "MappingInformationType").props[1]
          uvRef = kid(uvl, "ReferenceInformationType").props[1]
        end
        local ml = kid(g, "LayerElementMaterial")
        local MI, miMap
        if ml then
          MI = fbxArray(kid(ml, "Materials").props[1])
          miMap = kid(ml, "MappingInformationType").props[1]
        end
        local faces = {}
        local corner, poly = 0, 0
        local fv, fuv = {}, {}
        for k = 1, #PVI do
          local idx = PVI[k]
          local last = idx < 0
          if last then idx = -idx - 1 end
          corner = corner + 1
          fv[#fv + 1] = idx + 1
          if UV then
            local j = (uvMap == "ByPolygonVertex") and (corner - 1) or idx
            if uvRef == "IndexToDirect" and UVI then j = UVI[j + 1] or 0 end
            fuv[#fuv + 1] = { UV[j * 2 + 1] or 0, UV[j * 2 + 2] or 0 }
          end
          if last then
            poly = poly + 1
            local mi = 0
            if MI then mi = (miMap == "AllSame") and MI[1] or (MI[poly] or 0) end
            local f = { v = fv, uv = UV and fuv or nil, mat = modelMats[mi + 1] or 0 }
            if flip then
              local rv, ru = {}, {}
              for q = #fv, 1, -1 do rv[#rv + 1] = fv[q]; if UV then ru[#ru + 1] = fuv[q] end end
              f.v, f.uv = rv, UV and ru or nil
            end
            if #f.v >= 3 then faces[#faces + 1] = f end
            fv, fuv = {}, {}
          end
        end
        objects[#objects + 1] = { name = fbxName(n.props[2]), verts = verts, faces = faces }
      end
    end
  end
  return { objects = objects, materials = mats }
end

local CTYPE = { [5120] = { "i1", 1, 127 }, [5121] = { "B", 1, 255 }, [5122] = { "i2", 2, 32767 },
  [5123] = { "I2", 2, 65535 }, [5125] = { "I4", 4, nil }, [5126] = { "f", 4, nil } }
local NCOMP = { SCALAR = 1, VEC2 = 2, VEC3 = 3, VEC4 = 4, MAT4 = 16 }

local function readGLTF(path)
  local data = assert(readFile(path), "cannot read the file")
  local dir = dirOf(path)
  local json, bin
  if data:sub(1, 4) == "glTF" then
    local _, _, total = sunpack("<I4I4I4", data, 1)
    local pos = 13
    while pos < min(total, #data) do
      local len, kind = sunpack("<I4I4", data, pos)
      local chunk = data:sub(pos + 8, pos + 7 + len)
      if kind == 0x4E4F534A then json = M.jsonDecode(chunk)
      elseif kind == 0x004E4942 then bin = chunk end
      pos = pos + 8 + len
    end
  else
    json = M.jsonDecode(data)
  end
  assert(json, "glTF: no JSON")
  local function uriBytes(uri)
    if uri:sub(1, 5) == "data:" then return M.b64decode(uri:match(",(.*)$") or "") end
    local p = findFile(dir, urlDecode(uri))
    return p and readFile(p), p
  end
  local buffers = {}
  for i, b in ipairs(json.buffers or {}) do buffers[i] = b.uri and uriBytes(b.uri) or bin end
  local function view(i)
    local bv = json.bufferViews[i + 1]
    return buffers[bv.buffer + 1], (bv.byteOffset or 0), bv.byteStride, bv.byteLength
  end
  local function accessor(i)
    local a = json.accessors[i + 1]
    local ct = CTYPE[a.componentType]
    local nc = NCOMP[a.type]
    local out = {}
    if a.bufferView == nil then for k = 1, a.count * nc do out[k] = 0 end; return out, nc end
    local buf, off, stride = view(a.bufferView)
    off = off + (a.byteOffset or 0)
    stride = stride or ct[2] * nc
    local fmt = "<" .. string.rep(ct[1], nc)
    local norm = a.normalized and ct[3]
    local k = 0
    for e = 0, a.count - 1 do
      local vals = { sunpack(fmt, buf, off + e * stride + 1) }
      for c = 1, nc do
        local v = vals[c]
        if norm then v = max(-1, v / norm) end
        k = k + 1
        out[k] = v
      end
    end
    return out, nc
  end

  local mats = {}
  for i, m in ipairs(json.materials or {}) do
    local pbr = m.pbrMetallicRoughness or {}
    local f = pbr.baseColorFactor or { 1, 1, 1, 1 }
    local mat = { name = m.name or ("Material" .. i), color = { toSRGB(f[1]), toSRGB(f[2]), toSRGB(f[3]) },
      texCoord = pbr.baseColorTexture and pbr.baseColorTexture.texCoord or 0 }
    local ti = pbr.baseColorTexture and pbr.baseColorTexture.index
    local tex = ti and json.textures and json.textures[ti + 1]
    local img = tex and tex.source and json.images and json.images[tex.source + 1]
    if img then
      if img.bufferView then
        local buf, off, _, len = view(img.bufferView)
        mat.image = { bytes = buf:sub(off + 1, off + len), name = img.name or "texture.png" }
      elseif img.uri then
        if img.uri:sub(1, 5) == "data:" then mat.image = { bytes = M.b64decode(img.uri:match(",(.*)$") or ""), name = "texture.png" }
        else mat.image = { path = findFile(dir, urlDecode(img.uri)), name = urlDecode(img.uri) } end
      end
    end
    mats[i] = mat
  end

  local objects = {}
  local function nodeMatrix(n)
    if n.matrix then
      local m = n.matrix
      return { m[1], m[5], m[9], m[13], m[2], m[6], m[10], m[14], m[3], m[7], m[11], m[15], 0, 0, 0, 1 }
    end
    local t = n.translation or { 0, 0, 0 }
    local r = n.rotation or { 0, 0, 0, 1 }
    local s = n.scale or { 1, 1, 1 }
    return mmul(mtrans(t[1], t[2], t[3]), mmul(mquat(r[1], r[2], r[3], r[4]), mscale(s[1], s[2], s[3])))
  end
  local function visit(ni, parent)
    local n = json.nodes[ni + 1]
    local W = mmul(parent, nodeMatrix(n))
    if n.mesh then
      local mesh = json.meshes[n.mesh + 1]
      local flip = mdet3(W) < 0
      local verts, faces = {}, {}
      for _, pr in ipairs(mesh.primitives or {}) do
        local mode = pr.mode or 4
        if (mode == 4 or mode == 5 or mode == 6) and pr.attributes.POSITION then
          local base = #verts
          local P = accessor(pr.attributes.POSITION)
          for i = 1, #P // 3 do verts[base + i] = mapply(W, { P[i * 3 - 2], P[i * 3 - 1], P[i * 3] }) end
          local mi = pr.material and pr.material + 1 or 0
          local tc = mats[mi] and mats[mi].texCoord or 0
          local UVa = pr.attributes["TEXCOORD_" .. tc]
          local UV = UVa and accessor(UVa)
          local I
          if pr.indices then I = accessor(pr.indices) else I = {}; for i = 1, #P // 3 do I[i] = i - 1 end end
          local tris = {}
          if mode == 4 then for i = 1, #I - 2, 3 do tris[#tris + 1] = { I[i], I[i + 1], I[i + 2] } end
          elseif mode == 5 then
            for i = 1, #I - 2 do
              if i % 2 == 1 then tris[#tris + 1] = { I[i], I[i + 1], I[i + 2] } else tris[#tris + 1] = { I[i + 1], I[i], I[i + 2] } end
            end
          else for i = 2, #I - 1 do tris[#tris + 1] = { I[1], I[i], I[i + 1] } end end
          for _, t in ipairs(tris) do
            if flip then t[2], t[3] = t[3], t[2] end
            local f = { v = { base + t[1] + 1, base + t[2] + 1, base + t[3] + 1 }, mat = mi }
            if UV then
              f.uv = {}
              for k = 1, 3 do f.uv[k] = { UV[t[k] * 2 + 1] or 0, 1 - (UV[t[k] * 2 + 2] or 0) } end
            end
            faces[#faces + 1] = f
          end
        end
      end
      if #faces > 0 then objects[#objects + 1] = { name = n.name or mesh.name or "Mesh", verts = verts, faces = faces, split = true } end
    end
    for _, c in ipairs(n.children or {}) do visit(c, W) end
  end
  local sc = json.scenes and json.scenes[(json.scene or 0) + 1]
  local roots = sc and sc.nodes
  if not roots then
    roots = {}
    local isChild = {}
    for _, n in ipairs(json.nodes or {}) do for _, c in ipairs(n.children or {}) do isChild[c] = true end end
    for i = 0, #(json.nodes or {}) - 1 do if not isChild[i] then roots[#roots + 1] = i end end
  end
  for _, r in ipairs(roots) do visit(r, mident()) end
  return { objects = objects, materials = mats }
end

local PLYT = { char = "i1", int8 = "i1", uchar = "B", uint8 = "B", short = "i2", int16 = "i2", ushort = "I2", uint16 = "I2",
  int = "i4", int32 = "i4", uint = "I4", uint32 = "I4", float = "f", float32 = "f", double = "d", float64 = "d" }
local function zup(x, y, z) return { x, z, -y } end

local function readPLY(path)
  local data = assert(readFile(path), "cannot read the file")
  local hEnd = data:find("end_header\r?\n")
  assert(data:sub(1, 3) == "ply" and hEnd, "not a PLY file")
  local header = data:sub(1, hEnd - 1)
  local bodyStart = data:find("\n", hEnd) + 1
  local fmt, elems, texFile = "ascii", {}, nil
  for line in header:gmatch("[^\r\n]+") do
    local w = {}
    for t in line:gmatch("%S+") do w[#w + 1] = t end
    if w[1] == "format" then fmt = w[2]
    elseif w[1] == "element" then elems[#elems + 1] = { name = w[2], count = tonumber(w[3]), props = {} }
    elseif w[1] == "property" then
      local e = elems[#elems]
      if w[2] == "list" then e.props[#e.props + 1] = { name = w[5], list = true, ct = PLYT[w[3]], it = PLYT[w[4]] }
      else e.props[#e.props + 1] = { name = w[3], t = PLYT[w[2]] } end
    elseif w[1] == "comment" and (w[2] == "TextureFile" or w[2] == "texturefile") then
      texFile = line:match("[Tt]exture[Ff]ile%s+(.-)%s*$")
    end
  end
  local en = fmt == "binary_big_endian" and ">" or "<"
  local pos = bodyStart
  local tokens, ti
  if fmt == "ascii" then
    tokens, ti = {}, 0
    for t in data:sub(bodyStart):gmatch("%S+") do tokens[#tokens + 1] = t end
  end
  local function read(t)
    if tokens then ti = ti + 1; return tonumber(tokens[ti]) end
    local v
    v, pos = sunpack(en .. t, data, pos)
    return v
  end
  local verts, vuv, faces = {}, {}, {}
  for _, e in ipairs(elems) do
    for i = 1, e.count do
      local rec = {}
      for _, p in ipairs(e.props) do
        if p.list then
          local n = read(p.ct)
          local l = {}
          for k = 1, n do l[k] = read(p.it) end
          rec[p.name] = l
        else rec[p.name] = read(p.t) end
      end
      if e.name == "vertex" then
        verts[i] = zup(rec.x or 0, rec.y or 0, rec.z or 0)
        local u = rec.s or rec.u or rec.texture_u or rec.texture_s
        local v = rec.t or rec.v or rec.texture_v or rec.texture_t
        if u then vuv[i] = { u, v or 0 } end
      elseif e.name == "face" then
        local l = rec.vertex_indices or rec.vertex_index
        if l and #l >= 3 then
          local f = { v = {}, mat = 1 }
          local tc = rec.texcoord
          local hasUV = tc and #tc >= 2 * #l or (vuv[l[1] + 1] ~= nil)
          if hasUV then f.uv = {} end
          for k, vi in ipairs(l) do
            f.v[k] = vi + 1
            if hasUV then
              if tc and #tc >= 2 * #l then f.uv[k] = { tc[2 * k - 1], tc[2 * k] }
              else local t = vuv[vi + 1] or { 0, 0 }; f.uv[k] = { t[1], t[2] } end
            end
          end
          faces[#faces + 1] = f
        end
      end
    end
  end
  local mat = { name = "Material", color = { 255, 255, 255 } }
  if texFile then mat.image = { path = findFile(dirOf(path), texFile), name = texFile } end
  return { objects = { { name = (baseName(path):gsub("%.[^.]*$", "")), verts = verts, faces = faces } },
    materials = { mat } }
end

local function readSTL(path)
  local data = assert(readFile(path), "cannot read the file")
  local verts, faces = {}, {}
  local n = #data >= 84 and sunpack("<I4", data, 81) or -1
  if n >= 0 and 84 + n * 50 == #data then
    local pos = 85
    for _ = 1, n do
      local v = { sunpack("<fffffffff", data, pos + 12) }
      local b = #verts
      verts[b + 1] = zup(v[1], v[2], v[3]); verts[b + 2] = zup(v[4], v[5], v[6]); verts[b + 3] = zup(v[7], v[8], v[9])
      faces[#faces + 1] = { v = { b + 1, b + 2, b + 3 }, mat = 1 }
      pos = pos + 50
    end
  else
    local cur = {}
    for x, y, z in data:gmatch("vertex%s+(%S+)%s+(%S+)%s+(%S+)") do
      verts[#verts + 1] = zup(tonumber(x), tonumber(y), tonumber(z))
      cur[#cur + 1] = #verts
      if #cur == 3 then faces[#faces + 1] = { v = cur, mat = 1 }; cur = {} end
    end
  end
  return { objects = { { name = (baseName(path):gsub("%.[^.]*$", "")), verts = verts, faces = faces, split = true } },
    materials = { { name = "Material", color = { 200, 200, 205 } } } }
end

function M.read(path)
  local ext = (path:match("%.([^./\\]+)$") or ""):lower()
  if ext == "obj" then return readOBJ(path)
  elseif ext == "fbx" then return readFBX(path)
  elseif ext == "glb" or ext == "gltf" then return readGLTF(path)
  elseif ext == "ply" then return readPLY(path)
  elseif ext == "stl" then return readSTL(path) end
  error("unsupported file type ." .. ext .. " (supported: " .. tconcat(M.READ_TYPES, ", ") .. ")")
end

local function weld(o)
  local map, verts, key = {}, {}, {}
  for i, p in ipairs(o.verts) do
    local k = string.format("%.5f %.5f %.5f", p[1], p[2], p[3])
    local j = key[k]
    if not j then verts[#verts + 1] = p; j = #verts; key[k] = j end
    map[i] = j
  end
  local faces = {}
  for _, f in ipairs(o.faces) do
    local nv, nuv = {}, f.uv and {} or nil
    for k, vi in ipairs(f.v) do
      local j = map[vi]
      if j and j ~= nv[#nv] then nv[#nv + 1] = j; if nuv then nuv[#nuv + 1] = f.uv[k] end end
    end
    while #nv > 1 and nv[#nv] == nv[1] do nv[#nv] = nil; if nuv then nuv[#nuv] = nil end end
    if #nv >= 3 then f.v, f.uv = nv, nuv; faces[#faces + 1] = f end
  end
  o.verts, o.faces = verts, faces
end

local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function newell(P, idx)
  local n = { 0, 0, 0 }
  local m = #idx
  for i = 1, m do
    local a, c = P[idx[i]], P[idx[i % m + 1]]
    n[1] = n[1] + (a[2] - c[2]) * (a[3] + c[3])
    n[2] = n[2] + (a[3] - c[3]) * (a[1] + c[1])
    n[3] = n[3] + (a[1] - c[1]) * (a[2] + c[2])
  end
  return n
end
local function unit(n) local l = sqrt(dot(n, n)); if l < 1e-20 then return { 0, 0, 0 }, 0 end; return { n[1] / l, n[2] / l, n[3] / l }, l end

local function convex(P, idx, n)
  local m = #idx
  for i = 1, m do
    local a, b, c = P[idx[i]], P[idx[i % m + 1]], P[idx[(i + 1) % m + 1]]
    if dot(cross(sub(b, a), sub(c, b)), n) < -1e-12 then return false end
  end
  return true
end
local function earClip(P, idx, n)
  local ax = (abs(n[1]) > abs(n[2]) and abs(n[1]) > abs(n[3])) and 1 or (abs(n[2]) > abs(n[3]) and 2 or 3)
  local i1, i2 = ax == 1 and 2 or 1, ax == 3 and 2 or 3
  local sgn = n[ax] >= 0 and 1 or -1
  local function p2(k) local p = P[idx[k]]; return p[i1], p[i2] end
  local function crs(ax_, ay, bx, by, cx, cy) return ((bx - ax_) * (cy - ay) - (by - ay) * (cx - ax_)) * sgn end
  local ring = {}
  for k = 1, #idx do ring[k] = k end
  local tris = {}
  local guard = 0
  while #ring > 3 and guard < 10000 do
    guard = guard + 1
    local found = false
    for r = 1, #ring do
      local a, b, c = ring[(r - 2) % #ring + 1], ring[r], ring[r % #ring + 1]
      local ax_, ay = p2(a); local bx, by = p2(b); local cx, cy = p2(c)
      if crs(ax_, ay, bx, by, cx, cy) > 1e-14 then
        local ear = true
        for _, q in ipairs(ring) do
          if q ~= a and q ~= b and q ~= c then
            local qx, qy = p2(q)
            if crs(ax_, ay, bx, by, qx, qy) >= 0 and crs(bx, by, cx, cy, qx, qy) >= 0 and crs(cx, cy, ax_, ay, qx, qy) >= 0 then ear = false; break end
          end
        end
        if ear then tris[#tris + 1] = { a, b, c }; table.remove(ring, r); found = true; break end
      end
    end
    if not found then break end
  end
  if #ring == 3 then tris[#tris + 1] = { ring[1], ring[2], ring[3] }
  elseif #ring > 3 then for k = 2, #ring - 1 do tris[#tris + 1] = { ring[1], ring[k], ring[k + 1] } end end
  return tris
end

local function fanFrom(P, idx, n, s)
  local m = #idx
  local a = P[idx[s]]
  for k = 1, m - 2 do
    local b, c = P[idx[(s + k - 1) % m + 1]], P[idx[(s + k) % m + 1]]
    if dot(cross(sub(b, a), sub(c, a)), n) <= 1e-12 then return false end
  end
  return true
end
local function rotate(t, s)
  if not t or s == 1 then return t end
  local r = {}
  for k = 1, #t do r[k] = t[(s + k - 2) % #t + 1] end
  return r
end
local function fixPolygons(o)
  local out = {}
  for _, f in ipairs(o.faces) do
    if #f.v <= 3 then out[#out + 1] = f
    else
      local n = unit(newell(o.verts, f.v))
      local start
      if convex(o.verts, f.v, n) then start = 1
      else for s = 1, #f.v do if fanFrom(o.verts, f.v, n, s) then start = s; break end end end
      if start then
        f.v, f.uv = rotate(f.v, start), rotate(f.uv, start)
        out[#out + 1] = f
      else
        for _, t in ipairs(earClip(o.verts, f.v, n)) do
          local g = { v = {}, uv = f.uv and {} or nil, mat = f.mat }
          for k = 1, 3 do g.v[k] = f.v[t[k]]; if g.uv then g.uv[k] = f.uv[t[k]] end end
          out[#out + 1] = g
        end
      end
    end
  end
  o.faces = out
end

local function joinQuads(o)
  local P, F = o.verts, o.faces
  local K = 1 << 26

  local e1, e2, many = {}, {}, {}
  local nx, ny, nz = {}, {}, {}
  for fi, f in ipairs(F) do
    local v = f.v
    if #v == 3 then
      local a, b, c = P[v[1]], P[v[2]], P[v[3]]
      local ux, uy, uz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
      local wx, wy, wz = c[1] - a[1], c[2] - a[2], c[3] - a[3]
      local x, y, z = uy * wz - uz * wy, uz * wx - ux * wz, ux * wy - uy * wx
      local l = sqrt(x * x + y * y + z * z)
      if l > 0 then nx[fi], ny[fi], nz[fi] = x / l, y / l, z / l end
      for k = 1, 3 do
        local p, q = v[k], v[k % 3 + 1]
        local key = p < q and p * K + q or q * K + p
        if not e1[key] then e1[key] = fi * 4 + k
        elseif not e2[key] then e2[key] = fi * 4 + k
        else many[key] = true end
      end
    end
  end
  local function uvSame(f, a, g, b)
    if not f.uv then return not g.uv end
    if not g.uv then return false end
    local s, t = f.uv[a], g.uv[b]
    return abs(s[1] - t[1]) < 1e-6 and abs(s[2] - t[2]) < 1e-6
  end

  local function shape(quad, mx, my, mz)
    local worst = 0
    for i = 1, 4 do
      local a, b, c = P[quad[(i + 2) % 4 + 1]], P[quad[i]], P[quad[i % 4 + 1]]
      local ux, uy, uz = a[1] - b[1], a[2] - b[2], a[3] - b[3]
      local wx, wy, wz = c[1] - b[1], c[2] - b[2], c[3] - b[3]
      local cx, cy, cz = wy * uz - wz * uy, wz * ux - wx * uz, wx * uy - wy * ux
      if cx * mx + cy * my + cz * mz <= 1e-14 then return nil end
      local lu, lw = sqrt(ux * ux + uy * uy + uz * uz), sqrt(wx * wx + wy * wy + wz * wz)
      local cs = abs(ux * wx + uy * wy + uz * wz) / (lu * lw)
      if cs > worst then worst = cs end
    end
    return worst
  end
  local cands = {}
  for key, i1 in pairs(e1) do
    local i2 = e2[key]
    if i2 and not many[key] then
      local fi, k, gi, j = i1 >> 2, i1 & 3, i2 >> 2, i2 & 3
      local f, g = F[fi], F[gi]
      local x, y = f.v[k], f.v[k % 3 + 1]
      if f.mat == g.mat and nx[fi] and nx[gi] and g.v[j] == y and g.v[j % 3 + 1] == x then
        local p = f.v[(k + 1) % 3 + 1]
        local q = g.v[(j + 1) % 3 + 1]
        local d = nx[fi] * nx[gi] + ny[fi] * ny[gi] + nz[fi] * nz[gi]
        if p ~= q and d > 0.94 and uvSame(f, k, g, j % 3 + 1) and uvSame(f, k % 3 + 1, g, j) then
          local quad = { x, q, y, p }
          local worst = shape(quad, nx[fi] + nx[gi], ny[fi] + ny[gi], nz[fi] + nz[gi])
          if worst then
            cands[#cands + 1] = { fi = fi, gi = gi, k = k, j = j, quad = quad, score = d - worst }
          end
        end
      end
    end
  end
  table.sort(cands, function(a, c)
    if a.score ~= c.score then return a.score > c.score end
    return a.fi < c.fi
  end)
  local used, merged = {}, {}
  for _, c in ipairs(cands) do
    if not used[c.fi] and not used[c.gi] then
      used[c.fi], used[c.gi] = true, true
      local f, g, k, j = F[c.fi], F[c.gi], c.k, c.j
      local uv
      if f.uv then uv = { f.uv[k], g.uv[(j + 1) % 3 + 1], f.uv[k % 3 + 1], f.uv[(k + 1) % 3 + 1] } end
      merged[min(c.fi, c.gi)] = { v = c.quad, uv = uv, mat = f.mat }
    end
  end
  local out = {}
  for fi, f in ipairs(F) do
    if merged[fi] then out[#out + 1] = merged[fi]
    elseif not used[fi] then out[#out + 1] = f end
  end
  o.faces = out
end

local function tempPath(ext)
  local dir = (app and app.fs and app.fs.tempPath) or nil
  local name = string.format("mm3d_%d_%d.%s", os.time(), math.random(1, 1e9), ext)
  if dir then return app.fs.joinPath(dir, name) end
  return os.tmpname() .. "." .. ext
end
local function loadImage(im)
  if not im then return nil end
  local path, tmp = im.path, nil
  if not path and im.bytes and #im.bytes > 0 then
    local ext = (im.name or ""):match("%.(%a+)$") or "png"
    if im.bytes:sub(2, 4) == "PNG" then ext = "png" elseif im.bytes:sub(1, 2) == "\255\216" then ext = "jpg" end
    tmp = tempPath(ext:lower())
    writeFile(tmp, im.bytes)
    path = tmp
  end
  if not path then return nil end
  local ok, img = pcall(function() return Image { fromFile = path } end)
  if tmp then os.remove(tmp) end
  if not ok or not img or img.width < 1 then return nil end
  if img.colorMode ~= ColorMode.RGB then
    local rgb = Image(img.width, img.height, ColorMode.RGB)
    rgb:drawImage(img, Point(0, 0))
    img = rgb
  end
  return img
end
local function shrink(img, maxSize)
  if img.width <= maxSize and img.height <= maxSize then return img end
  local s = maxSize / max(img.width, img.height)
  local w, h = max(1, floor(img.width * s + 0.5)), max(1, floor(img.height * s + 0.5))
  local out = Image(w, h, ColorMode.RGB)
  for y = 0, h - 1 do
    local sy = min(img.height - 1, floor((y + 0.5) / s))
    for x = 0, w - 1 do out:drawPixel(x, y, img:getPixel(min(img.width - 1, floor((x + 0.5) / s)), sy)) end
  end
  return out
end

local function pointIn(x, y, pts)
  local inside = false
  local j = #pts
  for i = 1, #pts do
    local xi, yi, xj, yj = pts[i][1], pts[i][2], pts[j][1], pts[j][2]
    if (yi > y) ~= (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi then inside = not inside end
    j = i
  end
  return inside
end

local function fillFace(img, uv, color)
  local u0, v0, u1, v1 = math.huge, math.huge, -math.huge, -math.huge
  for _, t in ipairs(uv) do u0, v0, u1, v1 = min(u0, t[1]), min(v0, t[2]), max(u1, t[1]), max(v1, t[2]) end
  local probes = { { 0.5, 0.5 }, { 0.02, 0.02 }, { 0.98, 0.02 }, { 0.02, 0.98 }, { 0.98, 0.98 } }
  local w, h = img.width, img.height
  for y = max(0, floor(v0) - 1), min(h - 1, floor(v1) + 1) do
    for x = max(0, floor(u0) - 1), min(w - 1, floor(u1) + 1) do
      local hit = false
      for _, pr in ipairs(probes) do if pointIn(x + pr[1], y + pr[2], uv) then hit = true; break end end
      if not hit then
        for _, t in ipairs(uv) do if floor(t[1]) == x and floor(t[2]) == y then hit = true; break end end
      end
      if hit then img:drawPixel(x, y, color) end
    end
  end
end

function M.import(path, opts)
  opts = opts or {}
  local scene = M.read(path)
  local scale = opts.scale or 1
  local maxTex = opts.maxTex or 2048
  local notes = {}

  for _, o in ipairs(scene.objects) do
    for _, p in ipairs(o.verts) do p[1], p[2], p[3] = p[1] * scale, p[2] * scale, p[3] * scale end
    weld(o)
    if o.split and opts.quads ~= false then joinQuads(o) end
    fixPolygons(o)
  end

  local images, byKey = {}, {}
  local missing = {}
  for mi, m in ipairs(scene.materials) do
    if m.image then
      local key = m.image.path or ("#" .. mi)
      local e = byKey[key]
      if e == nil then
        local img = loadImage(m.image)
        if img then
          img = shrink(img, maxTex)
          images[#images + 1] = { img = img }
          e = #images
        else
          e = false
          missing[#missing + 1] = baseName(m.image.name or m.image.path or "?")
        end
        byKey[key] = e
      end
      m.tex = e or nil
    end
  end
  if #missing > 0 then notes[#notes + 1] = "texture not found: " .. tconcat(missing, ", ") end

  local texFaces, colorFaces = 0, 0
  local usedTex = {}
  for _, o in ipairs(scene.objects) do
    for _, f in ipairs(o.faces) do
      local m = scene.materials[f.mat]
      if f.uv and m and m.tex then usedTex[m.tex] = true; f.tex = m.tex; texFaces = texFaces + 1
      else colorFaces = colorFaces + 1 end
    end
  end

  local pxPerUnit = 16
  local need = 0
  if colorFaces > 0 then
    for _, o in ipairs(scene.objects) do
      for _, f in ipairs(o.faces) do
        if not f.tex then
          local _, a = unit(newell(o.verts, f.v))
          need = need + (a / 2) * pxPerUnit * pxPerUnit + 4 * #f.v
        end
      end
    end
    need = need * 2.2
  end

  local list = {}
  for ti in pairs(usedTex) do list[#list + 1] = ti end
  table.sort(list, function(a, b) return images[a].img.height > images[b].img.height end)
  local W, H = 0, 0
  local place = {}
  if #list == 1 and need == 0 then
    local im = images[list[1]].img
    place[list[1]] = { x = 0, y = 0, w = im.width, h = im.height, single = true }
    W, H = im.width, im.height
  elseif #list > 0 then
    local area, widest = 0, 0
    for _, ti in ipairs(list) do local im = images[ti].img; area = area + im.width * im.height; widest = max(widest, im.width) end
    local rowW = max(widest, math.ceil(sqrt(area + need)))
    local x, y, rowH = 0, 0, 0
    for _, ti in ipairs(list) do
      local im = images[ti].img
      if x > 0 and x + im.width > rowW then x, y, rowH = 0, y + rowH, 0 end
      place[ti] = { x = x, y = y, w = im.width, h = im.height }
      x = x + im.width
      rowH = max(rowH, im.height)
      W = max(W, x)
    end
    H = y + rowH
    if need > 0 then
      W = max(W, rowW)
      W = math.ceil(W / 8) * 8
      H = math.ceil((H + max(16, need / W)) / 8) * 8
    end
  elseif need > 0 then
    local side = 64
    while side * side < need and side < maxTex do side = side * 2 end
    W, H = side, side
  end
  local img = Image(W, H, ColorMode.RGB)
  for _, ti in ipairs(list) do img:drawImage(images[ti].img, Point(place[ti].x, place[ti].y)) end

  local mesh = core.newMesh()
  local colorList = {}
  for _, o in ipairs(scene.objects) do
    if #o.faces > 0 then
      local base = #mesh.verts
      for i, p in ipairs(o.verts) do mesh.verts[base + i] = { p[1], p[2], p[3] } end
      local faceIdx = {}
      for _, f in ipairs(o.faces) do
        local nf = { v = {}, uv = {}, ds = false }
        for k, vi in ipairs(f.v) do nf.v[k] = base + vi; nf.uv[k] = { 0, 0 } end
        if f.tex then
          local pl = place[f.tex]
          if pl.single then
            for k, t in ipairs(f.uv) do nf.uv[k] = { t[1] * pl.w, (1 - t[2]) * pl.h } end
          else
            local u0, v0 = math.huge, math.huge
            for _, t in ipairs(f.uv) do u0, v0 = min(u0, t[1]), min(v0, t[2]) end
            local su, sv = floor(u0 + 1e-6), floor(v0 + 1e-6)
            for k, t in ipairs(f.uv) do
              local u, v = min(1, max(0, t[1] - su)), min(1, max(0, t[2] - sv))
              nf.uv[k] = { pl.x + u * pl.w, pl.y + (1 - v) * pl.h }
            end
          end
        end
        mesh.faces[#mesh.faces + 1] = nf
        faceIdx[#faceIdx + 1] = #mesh.faces
        if not f.tex then
          local m = scene.materials[f.mat]
          colorList[#colorList + 1] = { fi = #mesh.faces, color = m and m.color or { 200, 200, 205 } }
        end
      end
      core.newObject(mesh, faceIdx, o.name or "Object")
    end
  end

  if #colorList > 0 then
    local fl = {}
    for i, c in ipairs(colorList) do fl[i] = c.fi end
    core.autoUV(mesh, fl, pxPerUnit, W, H)
    local pc = app.pixelColor

    local count, dom, best = {}, nil, -1
    for _, c in ipairs(colorList) do
      c.px = pc.rgba(c.color[1], c.color[2], c.color[3], 255)
      count[c.px] = (count[c.px] or 0) + 1
      if count[c.px] > best then dom, best = c.px, count[c.px] end
    end
    local rects = {}
    for _, ti in ipairs(list) do rects[#rects + 1] = place[ti] end
    local strips = {}
    for y = 0, H - 1 do
      local spans = {}
      for _, r in ipairs(rects) do if y >= r.y and y < r.y + r.h then spans[#spans + 1] = r end end
      table.sort(spans, function(a, b) return a.x < b.x end)
      local x = 0
      spans[#spans + 1] = { x = W, w = 0 }
      for _, r in ipairs(spans) do
        if r.x > x then
          local w = r.x - x
          local st = strips[w]
          if not st then st = Image(w, 1, ColorMode.RGB); st:clear(dom); strips[w] = st end
          img:drawImage(st, Point(x, y))
        end
        x = max(x, r.x + r.w)
      end
    end
    local function overTexture(uv)
      local u0, v0, u1, v1 = math.huge, math.huge, -math.huge, -math.huge
      for _, t in ipairs(uv) do u0, v0, u1, v1 = min(u0, t[1]), min(v0, t[2]), max(u1, t[1]), max(v1, t[2]) end
      for _, r in ipairs(rects) do
        if u1 >= r.x - 1 and u0 <= r.x + r.w + 1 and v1 >= r.y - 1 and v0 <= r.y + r.h + 1 then return true end
      end
      return false
    end
    for _, c in ipairs(colorList) do
      local f = mesh.faces[c.fi]
      if c.px ~= dom or overTexture(f.uv) then fillFace(img, f.uv, c.px) end
    end
  end
  local info = { objects = #scene.objects, faces = #mesh.faces, verts = #mesh.verts, textures = #list, notes = notes }
  return mesh, img, info
end

local function byObject(m)
  local groups, at = {}, {}
  for fi, f in ipairs(m.faces) do
    local id = f.obj or 0
    local g = at[id]
    if not g then
      g = { name = (f.obj and m.objNames and m.objNames[f.obj]) or "Model", faces = {} }
      at[id] = g
      groups[#groups + 1] = g
    end
    g.faces[#g.faces + 1] = fi
  end
  return groups
end
local function faceNormal(m, f)
  local n = unit(newell(m.verts, f.v))
  return n
end

local function writeGLTF(path, m, tex, binary)
  local bin, blen = {}, 0
  local function add(s)
    bin[#bin + 1] = s
    blen = blen + #s
    local pad = (4 - blen % 4) % 4
    if pad > 0 then bin[#bin + 1] = string.rep("\0", pad); blen = blen + pad end
  end
  local views, accs = arr(), arr()
  local function view(s, target)
    local off = blen
    add(s)
    views[#views + 1] = { buffer = 0, byteOffset = off, byteLength = #s, target = target }
    return #views - 1
  end
  local nodes, meshes = arr(), arr()
  for _, g in ipairs(byObject(m)) do
    local pos, nrm, uv, idx = {}, {}, {}, {}
    local n = 0
    local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
    local ni = 0
    for _, fi in ipairs(g.faces) do
      local f = m.faces[fi]
      local nn = faceNormal(m, f)
      local first = n
      for k, vi in ipairs(f.v) do
        local p = m.verts[vi]
        pos[#pos + 1] = spack("<fff", p[1], p[2], p[3])
        nrm[#nrm + 1] = spack("<fff", nn[1], nn[2], nn[3])
        uv[#uv + 1] = spack("<ff", f.uv[k][1] / tex.w, f.uv[k][2] / tex.h)
        for c = 1, 3 do lo[c] = min(lo[c], p[c]); hi[c] = max(hi[c], p[c]) end
        n = n + 1
      end
      for k = 2, #f.v - 1 do
        idx[#idx + 1] = spack("<I4I4I4", first, first + k - 1, first + k)
        ni = ni + 3
      end
    end
    if n > 0 then
      local vp = view(tconcat(pos), 34962)
      accs[#accs + 1] = { bufferView = vp, componentType = 5126, count = n, type = "VEC3", min = arr(lo), max = arr(hi) }
      local vn = view(tconcat(nrm), 34962)
      accs[#accs + 1] = { bufferView = vn, componentType = 5126, count = n, type = "VEC3" }
      local vu = view(tconcat(uv), 34962)
      accs[#accs + 1] = { bufferView = vu, componentType = 5126, count = n, type = "VEC2" }
      local vi = view(tconcat(idx), 34963)
      accs[#accs + 1] = { bufferView = vi, componentType = 5125, count = ni, type = "SCALAR" }
      local a = #accs - 4
      meshes[#meshes + 1] = { name = g.name, primitives = arr({ { attributes = { POSITION = a, NORMAL = a + 1, TEXCOORD_0 = a + 2 },
        indices = a + 3, material = 0 } }) }
      nodes[#nodes + 1] = { name = g.name, mesh = #meshes - 1 }
    end
  end
  local imgView = view(tex.png)
  local sceneNodes = arr()
  for i = 1, #nodes do sceneNodes[i] = i - 1 end
  local json = {
    asset = { version = "2.0", generator = "Aseprite Model Maker 3D" },
    scene = 0, scenes = arr({ { nodes = sceneNodes } }), nodes = nodes, meshes = meshes,
    materials = arr({ { name = "Texture", doubleSided = true, alphaMode = tex.cutout and "MASK" or "OPAQUE",
      alphaCutoff = tex.cutout and 0.5 or nil,
      pbrMetallicRoughness = { baseColorTexture = { index = 0 }, metallicFactor = 0, roughnessFactor = 1 } } }),
    textures = arr({ { sampler = 0, source = 0 } }),

    samplers = arr({ { magFilter = 9728, minFilter = 9728 } }),
    images = arr({ { bufferView = imgView, mimeType = "image/png", name = tex.name } }),
    bufferViews = views, accessors = accs,
  }
  local data = tconcat(bin)
  if binary then
    json.buffers = arr({ { byteLength = #data } })
    local js = M.jsonEncode(json)
    js = js .. string.rep(" ", (4 - #js % 4) % 4)
    local out = "glTF" .. spack("<I4I4", 2, 12 + 8 + #js + 8 + #data)
      .. spack("<I4I4", #js, 0x4E4F534A) .. js .. spack("<I4I4", #data, 0x004E4942) .. data
    writeFile(path, out)
  else
    json.buffers = arr({ { byteLength = #data, uri = "data:application/octet-stream;base64," .. M.b64encode(data) } })
    writeFile(path, M.jsonEncode(json))
  end
end

local function fbxNode(name, props, kids) return { name = name, props = props or {}, kids = kids } end
local function P(t, v) return { t = t, v = v } end
local function fbxProps(list)
  local out = {}
  for _, p in ipairs(list) do
    local t, v = p.t, p.v
    if t == "I" then out[#out + 1] = "I" .. spack("<i4", v)
    elseif t == "L" then out[#out + 1] = "L" .. spack("<i8", v)
    elseif t == "D" then out[#out + 1] = "D" .. spack("<d", v)
    elseif t == "C" then out[#out + 1] = "C" .. spack("<B", v and 1 or 0)
    elseif t == "S" or t == "R" then out[#out + 1] = t .. spack("<I4", #v) .. v
    elseif t == "d" or t == "i" then
      local fmt = t == "d" and "<d" or "<i4"
      local parts = {}
      for i = 1, #v do parts[i] = spack(fmt, v[i]) end
      local raw = tconcat(parts)
      out[#out + 1] = t .. spack("<I4I4I4", #v, 0, #raw) .. raw
    end
  end
  return tconcat(out)
end
local function fbxWriteNode(n, offset)
  local props = fbxProps(n.props)
  local headLen = 13 + #n.name
  local body, at = {}, offset + headLen + #props
  if n.kids then
    for _, k in ipairs(n.kids) do
      local s = fbxWriteNode(k, at)
      body[#body + 1] = s
      at = at + #s
    end
    body[#body + 1] = string.rep("\0", 13)
    at = at + 13
  end
  return spack("<I4I4I4B", at, #n.props, #props, #n.name) .. n.name .. props .. tconcat(body)
end
local function p70(list)
  local kids = {}
  for _, e in ipairs(list) do
    local props = { P("S", e[1]), P("S", e[2]), P("S", e[3] or ""), P("S", e[4] or "") }
    for i = 5, #e do props[#props + 1] = e[i] end
    kids[#kids + 1] = fbxNode("P", props)
  end
  return fbxNode("Properties70", {}, kids)
end

local function writeFBX(path, m, tex, texName)
  local id = 1000000
  local function nid() id = id + 1; return id end
  local objects, conns = {}, {}
  local matId, texId = nid(), nid()
  for _, g in ipairs(byObject(m)) do
    local gid, mid = nid(), nid()

    local map, V, PVI, UV = {}, {}, {}, {}
    for _, fi in ipairs(g.faces) do
      local f = m.faces[fi]
      for k, vi in ipairs(f.v) do
        local j = map[vi]
        if not j then
          local p = m.verts[vi]
          V[#V + 1] = p[1]; V[#V + 1] = p[2]; V[#V + 1] = p[3]
          j = #V // 3 - 1
          map[vi] = j
        end
        PVI[#PVI + 1] = (k == #f.v) and (-j - 1) or j
        UV[#UV + 1] = f.uv[k][1] / tex.w
        UV[#UV + 1] = 1 - f.uv[k][2] / tex.h
      end
    end
    local uvi = {}
    for i = 1, #UV // 2 do uvi[i] = i - 1 end
    objects[#objects + 1] = fbxNode("Geometry", { P("L", gid), P("S", g.name .. "\0\1Geometry"), P("S", "Mesh") }, {
      fbxNode("Properties70", {}, {}),
      fbxNode("GeometryVersion", { P("I", 124) }),
      fbxNode("Vertices", { P("d", V) }),
      fbxNode("PolygonVertexIndex", { P("i", PVI) }),
      fbxNode("LayerElementUV", { P("I", 0) }, {
        fbxNode("Version", { P("I", 101) }),
        fbxNode("Name", { P("S", "UVMap") }),
        fbxNode("MappingInformationType", { P("S", "ByPolygonVertex") }),
        fbxNode("ReferenceInformationType", { P("S", "IndexToDirect") }),
        fbxNode("UV", { P("d", UV) }),
        fbxNode("UVIndex", { P("i", uvi) }),
      }),
      fbxNode("LayerElementMaterial", { P("I", 0) }, {
        fbxNode("Version", { P("I", 101) }),
        fbxNode("Name", { P("S", "") }),
        fbxNode("MappingInformationType", { P("S", "AllSame") }),
        fbxNode("ReferenceInformationType", { P("S", "IndexToDirect") }),
        fbxNode("Materials", { P("i", { 0 }) }),
      }),
      fbxNode("Layer", { P("I", 0) }, {
        fbxNode("Version", { P("I", 100) }),
        fbxNode("LayerElement", {}, { fbxNode("Type", { P("S", "LayerElementUV") }), fbxNode("TypedIndex", { P("I", 0) }) }),
        fbxNode("LayerElement", {}, { fbxNode("Type", { P("S", "LayerElementMaterial") }), fbxNode("TypedIndex", { P("I", 0) }) }),
      }),
    })
    objects[#objects + 1] = fbxNode("Model", { P("L", mid), P("S", g.name .. "\0\1Model"), P("S", "Mesh") }, {
      fbxNode("Version", { P("I", 232) }),
      p70({ { "Lcl Translation", "Lcl Translation", "", "A", P("D", 0), P("D", 0), P("D", 0) },
        { "Lcl Rotation", "Lcl Rotation", "", "A", P("D", 0), P("D", 0), P("D", 0) },
        { "Lcl Scaling", "Lcl Scaling", "", "A", P("D", 1), P("D", 1), P("D", 1) } }),
      fbxNode("Shading", { P("C", true) }),
      fbxNode("Culling", { P("S", "CullingOff") }),
    })
    conns[#conns + 1] = fbxNode("C", { P("S", "OO"), P("L", mid), P("L", 0) })
    conns[#conns + 1] = fbxNode("C", { P("S", "OO"), P("L", gid), P("L", mid) })
    conns[#conns + 1] = fbxNode("C", { P("S", "OO"), P("L", matId), P("L", mid) })
  end
  objects[#objects + 1] = fbxNode("Material", { P("L", matId), P("S", "Texture\0\1Material"), P("S", "") }, {
    fbxNode("Version", { P("I", 102) }),
    fbxNode("ShadingModel", { P("S", "lambert") }),
    fbxNode("MultiLayer", { P("I", 0) }),
    p70({ { "DiffuseColor", "Color", "", "A", P("D", 1), P("D", 1), P("D", 1) },
      { "DiffuseFactor", "Number", "", "A", P("D", 1) } }),
  })
  objects[#objects + 1] = fbxNode("Texture", { P("L", texId), P("S", texName .. "\0\1Texture"), P("S", "") }, {
    fbxNode("Type", { P("S", "TextureVideoClip") }),
    fbxNode("Version", { P("I", 202) }),
    fbxNode("TextureName", { P("S", texName .. "\0\1Texture") }),
    fbxNode("Media", { P("S", texName .. "\0\1Video") }),
    fbxNode("FileName", { P("S", (join(dirOf(path), texName):gsub("\\", "/"))) }),
    fbxNode("RelativeFilename", { P("S", texName) }),
  })
  conns[#conns + 1] = fbxNode("C", { P("S", "OP"), P("L", texId), P("L", matId), P("S", "DiffuseColor") })
  local root = {
    fbxNode("FBXHeaderExtension", {}, {
      fbxNode("FBXHeaderVersion", { P("I", 1003) }),
      fbxNode("FBXVersion", { P("I", 7400) }),
      fbxNode("Creator", { P("S", "Aseprite Model Maker 3D") }),
    }),
    fbxNode("GlobalSettings", {}, {
      fbxNode("Version", { P("I", 1000) }),
      p70({ { "UpAxis", "int", "Integer", "", P("I", 1) }, { "UpAxisSign", "int", "Integer", "", P("I", 1) },
        { "FrontAxis", "int", "Integer", "", P("I", 2) }, { "FrontAxisSign", "int", "Integer", "", P("I", 1) },
        { "CoordAxis", "int", "Integer", "", P("I", 0) }, { "CoordAxisSign", "int", "Integer", "", P("I", 1) },
        { "OriginalUpAxis", "int", "Integer", "", P("I", 1) }, { "OriginalUpAxisSign", "int", "Integer", "", P("I", 1) },
        { "UnitScaleFactor", "double", "Number", "", P("D", 100) },
        { "OriginalUnitScaleFactor", "double", "Number", "", P("D", 100) } }),
    }),
    fbxNode("Documents", {}, {
      fbxNode("Count", { P("I", 1) }),
      fbxNode("Document", { P("L", nid()), P("S", ""), P("S", "Scene") }, {
        fbxNode("RootNode", { P("L", 0) }),
      }),
    }),
    fbxNode("References", {}, {}),
    fbxNode("Objects", {}, objects),
    fbxNode("Connections", {}, conns),
  }
  local head = "Kaydara FBX Binary  \0\26\0" .. spack("<I4", 7400)
  local parts, at = { head }, #head
  for _, n in ipairs(root) do
    local s = fbxWriteNode(n, at)
    parts[#parts + 1] = s
    at = at + #s
  end
  parts[#parts + 1] = string.rep("\0", 13)

  parts[#parts + 1] = "\250\188\171\9\208\200\212\102\177\118\251\131\28\247\38\126" .. string.rep("\0", 4)
  at = at + 13 + 20
  parts[#parts + 1] = string.rep("\0", (16 - at % 16) % 16)
  parts[#parts + 1] = spack("<I4", 7400) .. string.rep("\0", 120)
    .. "\248\90\140\106\222\245\217\126\236\233\12\227\117\143\41\11"
  writeFile(path, tconcat(parts))
end

local function writePLY(path, m, tex, texName)
  local key, verts, faces = {}, {}, {}
  for _, f in ipairs(m.faces) do
    local idx = {}
    for k, vi in ipairs(f.v) do
      local u, v = f.uv[k][1] / tex.w, 1 - f.uv[k][2] / tex.h
      local kk = vi .. ":" .. string.format("%.6f:%.6f", u, v)
      local j = key[kk]
      if not j then
        local p = m.verts[vi]
        verts[#verts + 1] = spack("<fffff", p[1], -p[3], p[2], u, v)
        j = #verts - 1
        key[kk] = j
      end
      idx[k] = j
    end
    faces[#faces + 1] = spack("<B", #idx) .. spack("<" .. string.rep("i4", #idx), table.unpack(idx))
  end
  local header = tconcat({ "ply", "format binary_little_endian 1.0", "comment Aseprite Model Maker 3D",
    "comment TextureFile " .. texName, "element vertex " .. #verts, "property float x", "property float y", "property float z",
    "property float s", "property float t", "element face " .. #faces, "property list uchar int vertex_indices", "end_header", "" }, "\n")
  writeFile(path, header .. tconcat(verts) .. tconcat(faces))
end

local function writeSTL(path, m)
  local tris = {}
  for _, f in ipairs(m.faces) do
    local n = faceNormal(m, f)
    local a = m.verts[f.v[1]]
    for k = 2, #f.v - 1 do
      local b, c = m.verts[f.v[k]], m.verts[f.v[k + 1]]
      tris[#tris + 1] = spack("<ffffffffffffI2", n[1], -n[3], n[2], a[1], -a[3], a[2], b[1], -b[3], b[2], c[1], -c[3], c[2], 0)
    end
  end
  local head = "Aseprite Model Maker 3D" .. string.rep(" ", 80 - 23)
  writeFile(path, head .. spack("<I4", #tris) .. tconcat(tris))
end

function M.write(path, m, tex)
  local ext = (path:match("%.([^./\\]+)$") or ""):lower()
  local dir = dirOf(path)
  local title = baseName(path):gsub("%.[^.]*$", "")
  local texName = title .. "_tex.png"
  tex.name = texName
  local files = { path }
  local function savePNG()
    writeFile(join(dir, texName), tex.png)
    files[#files + 1] = join(dir, texName)
  end
  if ext == "obj" then
    local obj, mtl = core.toOBJ(m, tex.w, tex.h, title .. ".mtl", texName)
    writeFile(path, obj)
    writeFile(join(dir, title .. ".mtl"), mtl)
    files[#files + 1] = join(dir, title .. ".mtl")
    savePNG()
  elseif ext == "fbx" then writeFBX(path, m, tex, texName); savePNG()
  elseif ext == "glb" then writeGLTF(path, m, tex, true)
  elseif ext == "gltf" then writeGLTF(path, m, tex, false)
  elseif ext == "ply" then writePLY(path, m, tex, texName); savePNG()
  elseif ext == "stl" then writeSTL(path, m)
  else error("unsupported file type ." .. ext) end
  return files
end

M.readFile, M.writeFile, M.tempPath = readFile, writeFile, tempPath
return M
