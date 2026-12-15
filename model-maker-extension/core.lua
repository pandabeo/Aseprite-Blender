local M = {}

local floor, ceil, min, max, abs, sqrt, sin, cos =
  math.floor, math.ceil, math.min, math.max, math.abs, math.sqrt, math.sin, math.cos
local huge = math.huge

M.round = function(x) return floor(x + 0.5) end
local function snap(x, g) return floor(x / g + 0.5) * g end
M.snap = snap
local function clean(x)
  local r = floor(x * 1e5 + 0.5) / 1e5
  if r == 0 then r = 0.0 end
  return r
end
M.clean = clean

local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function cross(a, b)
  return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end
local function norm(a)
  local l = sqrt(dot(a, a))
  if l < 1e-12 then return { 0, 0, 0 }, 0 end
  return { a[1] / l, a[2] / l, a[3] / l }, l
end
M.dot, M.cross, M.norm = dot, cross, norm

function M.pieSector(dx, dy, deadZone)
  if dx*dx + dy*dy < deadZone*deadZone then return nil end
  return (floor(math.atan(dy, dx)/(math.pi/4)+0.5) % 8)+1
end

function M.newMesh() return { verts = {}, faces = {}, objNames = {}, objOrigins = {}, objFrames = {}, edges = {} } end

function M.clone(m)
  local c = M.newMesh()
  for k, n in pairs(m.objNames or {}) do c.objNames[k] = n end
  for k, p in pairs(m.objOrigins or {}) do c.objOrigins[k] = {p[1],p[2],p[3]} end
  for id, frame in pairs(m.objFrames or {}) do M.setObjectFrame(c,id,frame) end
  for i, e in ipairs(m.edges or {}) do c.edges[i] = { e[1], e[2] } end
  for i, v in ipairs(m.verts) do c.verts[i] = { v[1], v[2], v[3] } end
  for i, f in ipairs(m.faces) do
    local nf = { v = {}, uv = {}, ds = f.ds, obj = f.obj }
    for k = 1, #f.v do
      nf.v[k] = f.v[k]
      local t = f.uv[k] or { 0, 0 }
      nf.uv[k] = { t[1], t[2] }
    end
    c.faces[i] = nf
  end
  return c
end

function M.faceNormal(m, f)
  local nx, ny, nz = 0, 0, 0
  local vs, n = m.verts, #f.v
  for i = 1, n do
    local a, b = vs[f.v[i]], vs[f.v[i % n + 1]]
    nx = nx + (a[2] - b[2]) * (a[3] + b[3])
    ny = ny + (a[3] - b[3]) * (a[1] + b[1])
    nz = nz + (a[1] - b[1]) * (a[2] + b[2])
  end
  return norm({ nx, ny, nz })
end

function M.faceCenter(m, f)
  local x, y, z = 0, 0, 0
  for _, vi in ipairs(f.v) do local p = m.verts[vi]; x, y, z = x + p[1], y + p[2], z + p[3] end
  local n = #f.v
  return { x / n, y / n, z / n }
end

function M.compact(m,onlyDiscard)
  local used = {}
  for _, f in ipairs(m.faces) do for _, vi in ipairs(f.v) do used[vi] = true end end
  for _, e in ipairs(m.edges or {}) do used[e[1]] = true; used[e[2]] = true end
  local remap, nv = {}, {}
  for i, v in ipairs(m.verts) do
    if used[i] or (onlyDiscard and not onlyDiscard[i]) then nv[#nv + 1] = v; remap[i] = #nv end
  end
  m.verts = nv
  for _, f in ipairs(m.faces) do for k, vi in ipairs(f.v) do f.v[k] = remap[vi] end end
  for _, e in ipairs(m.edges or {}) do e[1], e[2] = remap[e[1]], remap[e[2]] end
  return remap
end

function M.cleanEdges(m)
  local edges = m.edges
  if not edges or #edges == 0 then m.edges = edges or {}; return end
  local K = 1 << 26
  local have = {}
  for _, f in ipairs(m.faces) do
    local fv, n = f.v, #f.v
    for i = 1, n do
      local a, b = fv[i], fv[i % n + 1]
      have[a < b and a * K + b or b * K + a] = true
    end
  end
  local out = {}
  for _, e in ipairs(edges) do
    local a, b = e[1], e[2]
    if a and b and a ~= b and m.verts[a] and m.verts[b] then
      local key = a < b and a * K + b or b * K + a
      if not have[key] then have[key] = true; out[#out + 1] = e end
    end
  end
  m.edges = out
end

function M.addEdge(m, a, b)
  if not a or not b or a == b then return nil end
  m.edges = m.edges or {}
  local n = #m.edges
  m.edges[n + 1] = { a, b }
  M.cleanEdges(m)
  if #m.edges == n then return nil end
  return #m.edges
end

function M.removeEdgesAt(m, vset)
  local out, removed = {}, 0
  for _, e in ipairs(m.edges or {}) do
    if vset[e[1]] or vset[e[2]] then removed = removed + 1 else out[#out + 1] = e end
  end
  m.edges = out
  return removed
end

function M.cleanFaces(m)
  local out = {}
  for _, f in ipairs(m.faces) do
    local nv, nuv = {}, {}
    local n = #f.v
    for i = 1, n do
      local nxt = f.v[i % n + 1]
      if f.v[i] ~= nxt then nv[#nv + 1] = f.v[i]; nuv[#nuv + 1] = f.uv[i] end
    end

    local seen, ok = {}, true
    for _, vi in ipairs(nv) do if seen[vi] then ok = false end; seen[vi] = true end
    if ok and #nv >= 3 then f.v, f.uv = nv, nuv; out[#out + 1] = f end
  end
  m.faces = out
  M.cleanEdges(m)
end

function M.removeFaces(m, set)
  local out = {}
  for i, f in ipairs(m.faces) do if not set[i] then out[#out + 1] = f end end
  m.faces = out
  return M.compact(m)
end

function M.nextObjId(m)
  local hi = 0
  for _, f in ipairs(m.faces) do if f.obj and f.obj > hi then hi = f.obj end end
  for id in pairs(m.objNames or {}) do if id > hi then hi = id end end
  return hi + 1
end

function M.uniqueName(m, base)
  base = (base or "Object"):gsub("%.%d%d%d$", "")
  local used = {}
  local alive = {}
  for _, f in ipairs(m.faces) do if f.obj then alive[f.obj] = true end end
  for id, n in pairs(m.objNames or {}) do if alive[id] then used[n] = true end end
  if not used[base] then return base end
  for i = 1, 999 do
    local n = string.format("%s.%03d", base, i)
    if not used[n] then return n end
  end
  return base
end

function M.newObject(m, faceList, name)
  m.objNames = m.objNames or {}
  local id = M.nextObjId(m)
  m.objNames[id] = M.uniqueName(m, name)
  for _, fi in ipairs(faceList) do m.faces[fi].obj = id end
  return id
end

-- Copy object meshes between documents, remapping indices and preserving UVs.
function M.copyObjects(source, destination, objects)
  local objectMap, vertexMap, faces = {}, {}, {}
  for _, face in ipairs(source.faces) do
    local id = face.obj
    if id and objects[id] then
      if not objectMap[id] then
        objectMap[id] = M.newObject(destination, {}, source.objNames[id])
        local p = source.objOrigins and source.objOrigins[id]
        if p then M.setObjectOrigin(destination,objectMap[id],p) end
        local frame = source.objFrames and source.objFrames[id]
        if frame then M.setObjectFrame(destination,objectMap[id],frame) end
      end
      local out = { v={}, uv={}, obj=objectMap[id], ds=face.ds }
      for i,index in ipairs(face.v) do
        if not vertexMap[index] then
          local p = source.verts[index]
          destination.verts[#destination.verts+1] = {p[1],p[2],p[3]}
          vertexMap[index] = #destination.verts
        end
        out.v[i],out.uv[i] = vertexMap[index],{face.uv[i][1],face.uv[i][2]}
      end
      destination.faces[#destination.faces+1] = out
      faces[#destination.faces] = true
    end
  end
  for _, edge in ipairs(source.edges or {}) do
    local a,b = vertexMap[edge[1]],vertexMap[edge[2]]
    if a and b then destination.edges[#destination.edges+1] = {a,b} end
  end
  return faces,objectMap
end

function M.objectVertices(m,id)
  local vertices={}
  for _,f in ipairs(m.faces) do
    if f.obj==id then for _,index in ipairs(f.v) do vertices[index]=true end end
  end
  return vertices
end

function M.objectOrigin(m,id)
  return (m.objOrigins or {})[id] or M.selectionCenter(m,M.objectVertices(m,id),true)
end

function M.setObjectOrigin(m,id,point)
  m.objOrigins=m.objOrigins or {}
  m.objOrigins[id]={point[1],point[2],point[3]}
end

local function identityFrame()
  return {{1,0,0},{0,1,0},{0,0,1}}
end

function M.setObjectFrame(m,id,frame)
  m.objFrames = m.objFrames or {}
  if not frame then m.objFrames[id]=nil; return end
  local result = {}
  local identity = true
  for i=1,3 do
    result[i] = {}
    for j=1,3 do
      local unit = i==j and 1 or 0
      local value = frame[i][j]
      if abs(value-unit)>1e-9 then identity=false else value=unit end
      result[i][j]=value
    end
  end
  m.objFrames[id] = not identity and result or nil
end

function M.transformObjectFrame(mesh,snapshot,id,transform)
  local old = (snapshot.objFrames or {})[id] or identityFrame()
  local zero = transform({0,0,0})
  local columns = {}
  for i,axis in ipairs(old) do
    local tip=transform(axis)
    columns[i]={tip[1]-zero[1],tip[2]-zero[2],tip[3]-zero[3]}
  end
  M.setObjectFrame(mesh,id,columns)
end

-- Factor the pending affine frame into a proper rotation and an upper
-- triangular stretch. Keep reflection in the signed stretch.
function M.objectFrameParts(m,id)
  local frame=(m.objFrames or {})[id] or identityFrame()
  local function perpendicular(a,b)
    local d=dot(a,b)
    return {a[1]-d*b[1],a[2]-d*b[2],a[3]-d*b[3]}
  end
  local function arbitraryPerpendicular(a)
    return norm(cross(a,abs(a[1])<0.8 and {1,0,0} or {0,1,0}))
  end
  local x,lenX=norm(frame[1])
  if lenX==0 then
    local normal,len=norm(cross(frame[2],frame[3]))
    if len>0 then x=normal else
      local axis,axisLen=norm(frame[2])
      if axisLen==0 then axis,axisLen=norm(frame[3]) end
      x=axisLen>0 and arbitraryPerpendicular(axis) or {1,0,0}
    end
  end
  local y,lenY=norm(perpendicular(frame[2],x))
  if lenY==0 then
    local side,len=norm(cross(frame[3],x))
    y=len>0 and side or arbitraryPerpendicular(x)
  end
  local z=norm(cross(x,y))
  return {x,y,z}, {{dot(x,frame[1]),0,0},
                   {dot(x,frame[2]),dot(y,frame[2]),0},
                   {dot(x,frame[3]),dot(y,frame[3]),dot(z,frame[3])}}
end

function M.applyObjectTransform(m,id,location,rotation,scale)
  if location then M.setObjectOrigin(m,id,{0,0,0}) end
  if rotation and scale then
    M.setObjectFrame(m,id,nil)
  elseif rotation or scale then
    local oriented,stretch=M.objectFrameParts(m,id)
    M.setObjectFrame(m,id,rotation and stretch or oriented)
  end
end

function M.ensureObjects(m)
  m.objNames = m.objNames or {}
  local missing = false
  for _, f in ipairs(m.faces) do if not f.obj then missing = true; break end end
  if not missing then return false end
  local vf = {}
  for fi, f in ipairs(m.faces) do
    if not f.obj then for _, vi in ipairs(f.v) do vf[vi] = vf[vi] or {}; vf[vi][#vf[vi] + 1] = fi end end
  end
  for fi, f in ipairs(m.faces) do
    if not f.obj then
      local id = M.nextObjId(m)
      m.objNames[id] = M.uniqueName(m, "Object")
      local stack = { fi }
      f.obj = id
      while #stack > 0 do
        local c = table.remove(stack)
        for _, vi in ipairs(m.faces[c].v) do
          for _, o in ipairs(vf[vi]) do
            if not m.faces[o].obj then m.faces[o].obj = id; stack[#stack + 1] = o end
          end
        end
      end
    end
  end
  return true
end

function M.separate(m, faceSet, name)
  local list = {}
  for fi in pairs(faceSet) do list[#list + 1] = fi end
  table.sort(list)
  if #list == 0 then return nil end
  local outside = {}
  for fi, f in ipairs(m.faces) do
    if not faceSet[fi] then for _, vi in ipairs(f.v) do outside[vi] = true end end
  end
  local copy = {}
  for _, fi in ipairs(list) do
    local f = m.faces[fi]
    for k, vi in ipairs(f.v) do
      if outside[vi] then
        if not copy[vi] then
          local p = m.verts[vi]
          m.verts[#m.verts + 1] = { p[1], p[2], p[3] }
          copy[vi] = #m.verts
        end
        f.v[k] = copy[vi]
      end
    end
  end
  return M.newObject(m, list, name)
end

local LEK = 1048576
local function ekey(a, b) if a < b then return a * LEK + b end return b * LEK + a end
M.edgeKey = ekey

function M.loopRing(m, fi, j, ok)
  ok = ok or function() return true end
  local faces = m.faces
  local f0 = faces[fi]
  if not f0 or #f0.v ~= 4 or not ok(fi) then return nil end
  local edgeFaces = {}
  for i, f in ipairs(faces) do
    if #f.v == 4 and ok(i) then
      for k = 1, 4 do
        local key = ekey(f.v[k], f.v[k % 4 + 1])
        local l = edgeFaces[key]
        if not l then l = {}; edgeFaces[key] = l end
        l[#l + 1] = i
      end
    end
  end
  local function cross(cur, s, e)
    local v = faces[cur].v
    for k = 1, 4 do
      local A, B, C, D = v[k], v[k % 4 + 1], v[(k + 1) % 4 + 1], v[(k + 2) % 4 + 1]
      if A == s and B == e then return D, C end
      if A == e and B == s then return C, D end
    end
  end
  local s0, e0 = f0.v[j], f0.v[j % 4 + 1]
  local k0 = ekey(s0, e0)
  local around = edgeFaces[k0] or { fi }
  local function walk(start)
    local out, seen = {}, {}
    local s, e, cur = s0, e0, start
    while cur and not seen[cur] do
      seen[cur] = true
      local s2, e2 = cross(cur, s, e)
      if not s2 then break end
      out[#out + 1] = { cur, s, e, s2, e2 }
      local k2 = ekey(s2, e2)
      if k2 == k0 then return out, true end
      local nxt
      for _, o in ipairs(edgeFaces[k2] or {}) do if o ~= cur then nxt = o end end
      s, e, cur = s2, e2, nxt
    end
    return out, false
  end
  local list, closed = walk(fi)
  if not closed then
    for _, o in ipairs(around) do
      if o ~= fi then
        local back = walk(o)
        for _, r in ipairs(back) do list[#list + 1] = r end
        break
      end
    end
  end
  return { faces = list, s0 = s0, e0 = e0, closed = closed }
end

function M.edgeLoop(m, a, b, ok)
  ok = ok or function() return true end
  local nb, edgeFaces = {}, {}
  for fi, f in ipairs(m.faces) do
    if ok(fi) then
      local n = #f.v
      for k = 1, n do
        local p, q = f.v[k], f.v[k % n + 1]
        nb[p] = nb[p] or {}; nb[q] = nb[q] or {}
        nb[p][q] = true; nb[q][p] = true
        local key = ekey(p, q)
        local l = edgeFaces[key]
        if not l then l = {}; edgeFaces[key] = l end
        l[#l + 1] = fi
      end
    end
  end
  local out = { [a] = true, [b] = true }
  local function walk(prev, cur)
    while true do
      local around, n = nb[cur] or {}, 0
      for _ in pairs(around) do n = n + 1 end
      if n ~= 4 then return end
      local came = edgeFaces[ekey(prev, cur)] or {}
      local nxt
      for w in pairs(around) do
        if w ~= prev then
          local shares = false
          for _, f1 in ipairs(edgeFaces[ekey(cur, w)] or {}) do
            for _, f2 in ipairs(came) do if f1 == f2 then shares = true end end
          end
          if not shares then nxt = w end
        end
      end
      if not nxt or out[nxt] then return end
      out[nxt] = true
      prev, cur = cur, nxt
    end
  end
  walk(a, b)
  walk(b, a)
  return out
end

function M.loopCutParams(n, d)
  local lim = 1 / (n + 1) - 0.02
  d = max(-lim, min(lim, d or 0))
  local ts = {}
  for i = 1, n do ts[i] = i / (n + 1) + d end
  return ts, d
end

function M.loopCut(m, ring, n, d, tsList)
  local ts = tsList or M.loopCutParams(n, d)
  n = #ts
  local verts = m.verts
  local onEdge = {}
  local newVerts, newEdges = {}, {}
  local function pointsOn(s, e)
    local k = ekey(s, e)
    local rec = onEdge[k]
    if not rec then
      rec = {}
      local ps, pe = verts[s], verts[e]
      for i = 1, n do
        local t = ts[i]
        verts[#verts + 1] = { clean(ps[1] + (pe[1] - ps[1]) * t), clean(ps[2] + (pe[2] - ps[2]) * t), clean(ps[3] + (pe[3] - ps[3]) * t) }
        rec[i] = #verts
        newVerts[#newVerts + 1] = #verts
      end
      rec.s = s
      onEdge[k] = rec
    end
    return rec
  end
  local function lerpUV(a, b, t) return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t } end
  for _, r in ipairs(ring.faces) do
    local fi, s, e, s2, e2 = r[1], r[2], r[3], r[4], r[5]
    local f = m.faces[fi]
    local v, uv = f.v, f.uv
    local kA
    for k = 1, 4 do
      if (v[k] == s and v[k % 4 + 1] == e) or (v[k] == e and v[k % 4 + 1] == s) then kA = k end
    end
    if kA then
      local kB, kC, kD = kA % 4 + 1, (kA + 1) % 4 + 1, (kA + 2) % 4 + 1
      local A, B, C, D = v[kA], v[kB], v[kC], v[kD]
      local uA, uB, uC, uD = uv[kA], uv[kB], uv[kC], uv[kD]
      local P, Q = pointsOn(s, e), pointsOn(s2, e2)
      local fromS = (A == s)
      local X, Y, XU, YU = { A }, { D }, { uA }, { uD }
      for i = 1, n do
        local idx = fromS and i or (n + 1 - i)
        local x = fromS and ts[idx] or (1 - ts[idx])
        X[#X + 1], Y[#Y + 1] = P[idx], Q[idx]
        XU[#XU + 1], YU[#YU + 1] = lerpUV(uA, uB, x), lerpUV(uD, uC, x)
        newEdges[#newEdges + 1] = P[idx]; newEdges[#newEdges + 1] = Q[idx]
      end
      X[#X + 1], Y[#Y + 1], XU[#XU + 1], YU[#YU + 1] = B, C, uB, uC
      for i = 1, n + 1 do
        local nf = { v = { X[i], X[i + 1], Y[i + 1], Y[i] },
          uv = { { XU[i][1], XU[i][2] }, { XU[i + 1][1], XU[i + 1][2] }, { YU[i + 1][1], YU[i + 1][2] }, { YU[i][1], YU[i][2] } },
          ds = f.ds, obj = f.obj }
        if i == 1 then m.faces[fi] = nf else m.faces[#m.faces + 1] = nf end
      end
    end
  end
  return newVerts, newEdges
end

function M.axisBasis(n)
  local ax, ay, az = abs(n[1]), abs(n[2]), abs(n[3])
  if ay >= ax and ay >= az then
    if n[2] >= 0 then return { 1, 0, 0 }, { 0, 0, -1 }, "+y" else return { 1, 0, 0 }, { 0, 0, 1 }, "-y" end
  elseif ax >= az then
    if n[1] >= 0 then return { 0, 0, -1 }, { 0, 1, 0 }, "+x" else return { 0, 0, 1 }, { 0, 1, 0 }, "-x" end
  else
    if n[3] >= 0 then return { 1, 0, 0 }, { 0, 1, 0 }, "+z" else return { -1, 0, 0 }, { 0, 1, 0 }, "-z" end
  end
end

local function projectFace(m, f, R, U, scale)
  for k, vi in ipairs(f.v) do
    local p = m.verts[vi]
    f.uv[k] = { dot(p, R) * scale, -dot(p, U) * scale }
  end
end

local function uvBounds(faces)
  local u0, v0, u1, v1 = huge, huge, -huge, -huge
  for _, f in ipairs(faces) do
    for _, t in ipairs(f.uv) do
      u0, v0 = min(u0, t[1]), min(v0, t[2]); u1, v1 = max(u1, t[1]), max(v1, t[2])
    end
  end
  return u0, v0, u1, v1
end
M.uvBounds = uvBounds

local function translateUV(faces, du, dv)
  for _, f in ipairs(faces) do for _, t in ipairs(f.uv) do t[1], t[2] = t[1] + du, t[2] + dv end end
end

function M.boxUV(m, f, scale, tw, th)
  local n = M.faceNormal(m, f)
  local R, U = M.axisBasis(n)
  projectFace(m, f, R, U, scale)
  for _, t in ipairs(f.uv) do t[1], t[2] = M.round(t[1]), M.round(t[2]) end
  local u0, v0 = uvBounds({ f })
  translateUV({ f }, -floor(u0 / tw) * tw, -floor(v0 / th) * th)
end

local function islands(m, faceIdx)
  local key, inSet = {}, {}
  for _, fi in ipairs(faceIdx) do
    inSet[fi] = true
    local _, _, k = M.axisBasis((M.faceNormal(m, m.faces[fi])))
    key[fi] = k
  end
  local edgeFaces = {}
  for _, fi in ipairs(faceIdx) do
    local f = m.faces[fi]
    local n = #f.v
    for i = 1, n do
      local a, b = f.v[i], f.v[i % n + 1]
      if a > b then a, b = b, a end
      local e = a .. "_" .. b
      edgeFaces[e] = edgeFaces[e] or {}
      table.insert(edgeFaces[e], fi)
    end
  end
  local seen, out = {}, {}
  for _, fi in ipairs(faceIdx) do
    if not seen[fi] then
      local isl, stack = {}, { fi }
      seen[fi] = true
      while #stack > 0 do
        local c = table.remove(stack)
        isl[#isl + 1] = c
        local f = m.faces[c]
        local n = #f.v
        for i = 1, n do
          local a, b = f.v[i], f.v[i % n + 1]
          if a > b then a, b = b, a end
          for _, o in ipairs(edgeFaces[a .. "_" .. b]) do
            if not seen[o] and key[o] == key[c] then seen[o] = true; stack[#stack + 1] = o end
          end
        end
      end
      out[#out + 1] = { faces = isl, key = key[fi] }
    end
  end
  return out
end

local function packBoxes(boxes, tw, th, occupied, gap)
  gap = gap or 1
  local rects = {}
  for _, r in ipairs(occupied or {}) do rects[#rects + 1] = r end
  local function free(x, y, w, h)
    local x0, y0, x1, y1 = x - gap, y - gap, x + w + gap, y + h + gap
    for _, r in ipairs(rects) do
      if x0 < r[3] and x1 > r[1] and y0 < r[4] and y1 > r[2] then return false, r[3] end
    end
    return true
  end
  for _, b in ipairs(boxes) do
    local placed = false
    for y = gap, th - b.h - gap do
      local x = gap
      while x <= tw - b.w - gap do
        local ok, skip = free(x, y, b.w, b.h)
        if ok then b.x, b.y = x, y; placed = true; break end
        x = max(x + 1, floor(skip) + gap)
      end
      if placed then break end
    end
    if not placed then return false end
    rects[#rects + 1] = { b.x, b.y, b.x + b.w, b.y + b.h }
  end
  return true
end

function M.usedUVRects(m, exclude, tw, th)
  local out = {}
  for fi, f in ipairs(m.faces) do
    if not (exclude and exclude[fi]) then
      local u0, v0, u1, v1 = uvBounds({ f })
      if u1 > u0 and v1 > v0 and u0 < tw and v0 < th and u1 > 0 and v1 > 0 then
        out[#out + 1] = { u0, v0, u1, v1 }
      end
    end
  end
  return out
end

function M.unwrap(m, faceIdx, scale, tw, th, occupied)
  if #faceIdx == 0 then return end
  local isl = islands(m, faceIdx)
  local s = scale
  for _ = 1, 30 do
    local boxes = {}
    for i, I in ipairs(isl) do
      local fs = {}
      for _, fi in ipairs(I.faces) do fs[#fs + 1] = m.faces[fi] end
      local R, U = M.axisBasis((M.faceNormal(m, fs[1])))
      for _, f in ipairs(fs) do projectFace(m, f, R, U, s) end
      for _, f in ipairs(fs) do for _, t in ipairs(f.uv) do t[1], t[2] = M.round(t[1]), M.round(t[2]) end end
      local u0, v0, u1, v1 = uvBounds(fs)
      translateUV(fs, -u0, -v0)
      boxes[i] = { fs = fs, w = u1 - u0, h = v1 - v0 }
    end
    table.sort(boxes, function(a, b) if a.h ~= b.h then return a.h > b.h end return a.w > b.w end)
    if packBoxes(boxes, tw, th, occupied) then
      for _, b in ipairs(boxes) do translateUV(b.fs, b.x, b.y) end
      return s
    end
    s = s * 0.85
    if s < 1 then return nil end
  end
end

local function layoutAt(m, isl, s, tw, th, gap)
  local boxes = {}
  for i, I in ipairs(isl) do
    local fs = {}
    for _, fi in ipairs(I.faces) do fs[#fs + 1] = m.faces[fi] end
    local R, U = M.axisBasis((M.faceNormal(m, fs[1])))
    local pts = {}
    local u0, v0, u1, v1 = huge, huge, -huge, -huge
    for _, f in ipairs(fs) do
      local list = {}
      for k, vi in ipairs(f.v) do
        local p = m.verts[vi]
        local u, w = M.round(dot(p, R) * s), M.round(-dot(p, U) * s)
        list[k] = { u, w }
        u0, v0, u1, v1 = min(u0, u), min(v0, w), max(u1, u), max(v1, w)
      end
      pts[f] = list
    end
    boxes[i] = { fs = fs, pts = pts, u0 = u0, v0 = v0, w = u1 - u0, h = v1 - v0 }
  end
  table.sort(boxes, function(a, b) if a.h ~= b.h then return a.h > b.h end return a.w > b.w end)
  if not packBoxes(boxes, tw, th, nil, gap) then return false end
  for _, b in ipairs(boxes) do
    for _, f in ipairs(b.fs) do
      for k, t in ipairs(b.pts[f]) do f.uv[k] = { t[1] - b.u0 + b.x, t[2] - b.v0 + b.y } end
    end
  end
  return true
end

function M.fitUnwrap(m, faceIdx, tw, th, gap)
  if #faceIdx == 0 then return nil end
  local isl = islands(m, faceIdx)

  local area = 0
  for _, I in ipairs(isl) do
    local R, U = M.axisBasis((M.faceNormal(m, m.faces[I.faces[1]])))
    local u0, v0, u1, v1 = huge, huge, -huge, -huge
    for _, fi in ipairs(I.faces) do
      for _, vi in ipairs(m.faces[fi].v) do
        local p = m.verts[vi]
        local u, w = dot(p, R), -dot(p, U)
        u0, v0, u1, v1 = min(u0, u), min(v0, w), max(u1, u), max(v1, w)
      end
    end
    area = area + max(u1 - u0, 1e-3) * max(v1 - v0, 1e-3)
  end
  local hi = max(1, floor(sqrt(tw * th / area)) + 1)

  local lo, best = 1, nil
  while lo <= hi do
    local mid = floor((lo + hi) / 2)
    local copy = M.clone(m)
    if layoutAt(copy, isl, mid, tw, th, gap) then best, lo = mid, mid + 1 else hi = mid - 1 end
  end
  if best then layoutAt(m, isl, best, tw, th, gap); return best end

  for _, s in ipairs({ 0.5, 0.25, 0.125 }) do
    if layoutAt(m, isl, s, tw, th, gap) then return s end
  end
  return nil
end

function M.remapTexture(oldUV, faces, tw, th, getOld, putNew)
  for fi, f in ipairs(faces) do
    local ou, nu = oldUV[fi], f.uv
    if ou and #ou == #nu then
      local ob = { huge, -huge, huge, -huge }
      for _, t in ipairs(ou) do ob[1], ob[2], ob[3], ob[4] = min(ob[1], t[1]), max(ob[2], t[1]), min(ob[3], t[2]), max(ob[4], t[2]) end
      ob[2], ob[4] = max(ob[1], ob[2] - 1e-4), max(ob[3], ob[4] - 1e-4)
      for k = 2, #nu - 1 do
        local A, B, Cc = nu[1], nu[k], nu[k + 1]
        local a, b, c = ou[1], ou[k], ou[k + 1]
        local area = (B[1] - A[1]) * (Cc[2] - A[2]) - (Cc[1] - A[1]) * (B[2] - A[2])
        if abs(area) > 1e-9 then
          local x0, x1 = floor(min(A[1], B[1], Cc[1])), ceil(max(A[1], B[1], Cc[1]))
          local y0, y1 = floor(min(A[2], B[2], Cc[2])), ceil(max(A[2], B[2], Cc[2]))
          for y = y0, y1 - 1 do
            for x = x0, x1 - 1 do
              local px, py = x + 0.5, y + 0.5
              local w0 = ((B[1] - px) * (Cc[2] - py) - (Cc[1] - px) * (B[2] - py)) / area
              local w1 = ((Cc[1] - px) * (A[2] - py) - (A[1] - px) * (Cc[2] - py)) / area
              local w2 = 1 - w0 - w1
              local function insideAt(qx, qy)
                local q0 = ((B[1] - qx) * (Cc[2] - qy) - (Cc[1] - qx) * (B[2] - qy)) / area
                local q1 = ((Cc[1] - qx) * (A[2] - qy) - (A[1] - qx) * (Cc[2] - qy)) / area
                return q0 >= -1e-6 and q1 >= -1e-6 and 1 - q0 - q1 >= -1e-6
              end

              if (w0 >= -1e-6 and w1 >= -1e-6 and w2 >= -1e-6) or insideAt(x + 0.02, y + 0.02)
                or insideAt(x + 0.98, y + 0.02) or insideAt(x + 0.02, y + 0.98) or insideAt(x + 0.98, y + 0.98) then
                local su = w0 * a[1] + w1 * b[1] + w2 * c[1]
                local sv = w0 * a[2] + w1 * b[2] + w2 * c[2]
                su = min(max(su, ob[1]), ob[2]); sv = min(max(sv, ob[3]), ob[4])
                putNew(x % tw, y % th, getOld(floor(su) % tw, floor(sv) % th))
              end
            end
          end
        end
      end
    end
  end
end

function M.autoUV(m, faceIdx, scale, tw, th)
  local set = {}
  for _, fi in ipairs(faceIdx) do set[fi] = true end
  local s = M.unwrap(m, faceIdx, scale, tw, th, M.usedUVRects(m, set, tw, th))
  if s and s >= scale * 0.5 then return s end
  for _, fi in ipairs(faceIdx) do M.boxUV(m, m.faces[fi], scale, tw, th) end
end

function M.projectUV(m, faceIdx, R, U, scale)
  local fs = {}
  for _, fi in ipairs(faceIdx) do fs[#fs + 1] = m.faces[fi] end
  if #fs == 0 then return end
  local ou, ov = uvBounds(fs)
  for _, f in ipairs(fs) do projectFace(m, f, R, U, scale) end
  for _, f in ipairs(fs) do for _, t in ipairs(f.uv) do t[1], t[2] = M.round(t[1]), M.round(t[2]) end end
  local u0, v0 = uvBounds(fs)
  translateUV(fs, ou - u0, ov - v0)
end

function M.transformUV(points, kind, factor)
  if #points == 0 then return end
  local u0, v0, u1, v1 = huge, huge, -huge, -huge
  for _, t in ipairs(points) do
    u0, v0 = min(u0, t[1]), min(v0, t[2]); u1, v1 = max(u1, t[1]), max(v1, t[2])
  end
  local cu, cv = (u0 + u1) / 2, (v0 + v1) / 2
  for _, t in ipairs(points) do
    local du, dv = t[1] - cu, t[2] - cv
    if kind == "rot" then du, dv = -dv, du
    elseif kind == "flipu" then du = -du
    elseif kind == "flipv" then dv = -dv
    elseif kind == "scale" then du, dv = du * factor, dv * factor end
    t[1], t[2] = cu + du, cv + dv
  end
  local n0u, n0v = huge, huge
  for _, t in ipairs(points) do n0u, n0v = min(n0u, t[1]), min(n0v, t[2]) end
  for _, t in ipairs(points) do t[1], t[2] = M.round(t[1] - n0u + u0), M.round(t[2] - n0v + v0) end
end

local function addPoly(m, idx, ds)
  local f = { v = idx, uv = {}, ds = ds or false }
  for k = 1, #idx do f.uv[k] = { 0, 0 } end
  m.faces[#m.faces + 1] = f
  return #m.faces
end

local function addVert(m, x, y, z)
  m.verts[#m.verts + 1] = { x, y, z }
  return #m.verts
end

local function lerpVertex(m, a, b, t)
  local p, q = m.verts[a], m.verts[b]
  return addVert(m, p[1] + (q[1] - p[1]) * t, p[2] + (q[2] - p[2]) * t, p[3] + (q[3] - p[3]) * t)
end

-- Chamfer selected mesh edges. edgeSet uses the same canonical keys as ekey().
function M.bevelEdges(m, edgeSet, width, uvScale, tw, th, segments)
  width = tonumber(width) or 0
  if width <= 0 then return {}, {} end
  segments = max(1, min(8, floor(tonumber(segments) or 1)))
  local edgeUses, sides, cuts = {}, {}, {}
  local plans, origin, bevelFaces, selected = {}, {}, {}, {}
  local function delta(a, b)
    local p, q = m.verts[a], m.verts[b]
    return {q[1]-p[1], q[2]-p[2], q[3]-p[3]}
  end

  for _, f in ipairs(m.faces) do
    for i, a in ipairs(f.v) do
      local b = f.v[i % #f.v + 1]
      local key = ekey(a, b)
      edgeUses[key] = (edgeUses[key] or 0) + 1
    end
  end
  for key in pairs(edgeSet) do
    if edgeUses[key] == 2 then sides[key] = {} end
  end
  if not next(sides) then return {}, {} end

  local function sharedCut(a, b, distance)
    local _, length = norm(delta(a, b))
    local t = min(0.45, distance / max(length, 1e-9))
    local key = a .. ":" .. b
    if not cuts[key] then cuts[key] = {lerpVertex(m, a, b, t), t} end
    origin[cuts[key][1]] = a
    return cuts[key]
  end

  -- Compute each face corner once. Two selected edges meet at the intersection
  -- of their offset lines, rather than each producing a point on the other edge.
  for fi, f in ipairs(m.faces) do
    local plan, normal = {}, M.faceNormal(m, f)
    plans[fi] = plan
    for i, a in ipairs(f.v) do
      local prev, following = (i - 2) % #f.v + 1, i % #f.v + 1
      local b, c = f.v[prev], f.v[following]
      local incoming, outgoing = sides[ekey(b, a)], sides[ekey(a, c)]
      if incoming or outgoing then
        local back, backLen = norm(delta(a, b))
        local forward, forwardLen = norm(delta(a, c))
        local inOffset = norm(cross(back, normal))
        local outOffset = norm(cross(normal, forward))
        local index, uv = nil, f.uv[i]
        if incoming and outgoing then
          local bisector = {inOffset[1]+outOffset[1], inOffset[2]+outOffset[2], inOffset[3]+outOffset[3]}
          local direction, magnitude = norm(bisector)
          if magnitude < 1e-8 then direction = outOffset end
          local distance = min(width / max(0.05, dot(direction, outOffset)), 0.45 * min(backLen, forwardLen))
          local p = m.verts[a]
          index = addVert(m, p[1]+direction[1]*distance, p[2]+direction[2]*distance, p[3]+direction[3]*distance)
        else
          local toward = incoming and following or prev
          local rail = incoming and forward or back
          local inward = incoming and inOffset or outOffset
          local cut = sharedCut(a, f.v[toward], width / max(0.05, abs(dot(rail, inward))))
          index = cut[1]
          local target = f.uv[toward]
          uv = {uv[1]+(target[1]-uv[1])*cut[2], uv[2]+(target[2]-uv[2])*cut[2]}
        end
        plan[i], origin[index], selected[index] = {index, uv}, a, true
        if outgoing then
          local side = outgoing[fi] or {}
          side.a, side.b, side.start = a, c, index
          outgoing[fi] = side
        end
        if incoming then
          local side = incoming[fi] or {}
          side.finish = index
          incoming[fi] = side
        end
      end
    end
  end

  for fi, f in ipairs(m.faces) do
    local vertices, uvs = {}, {}
    local function push(index, uv)
      vertices[#vertices+1], uvs[#uvs+1] = index, {uv[1], uv[2]}
    end
    for i, a in ipairs(f.v) do
      local corner = plans[fi][i]
      if corner then
        push(corner[1], corner[2])
      else
        local prev, following = (i - 2) % #f.v + 1, i % #f.v + 1
        local before, after = cuts[a .. ":" .. f.v[prev]], cuts[a .. ":" .. f.v[following]]
        local uv = f.uv[i]
        local function pushCut(cut, neighbor)
          local target = f.uv[neighbor]
          push(cut[1], {uv[1]+(target[1]-uv[1])*cut[2], uv[2]+(target[2]-uv[2])*cut[2]})
        end
        if before then pushCut(before, prev) end
        if not (before and after) then push(a, uv) end
        if after then pushCut(after, following) end
      end
    end
    f.v, f.uv = vertices, uvs
  end

  local function addFace(vertices, face)
    local uv, seen = {}, {}
    for _, index in ipairs(vertices) do
      if seen[index] then return end
      seen[index], uv[#uv+1] = true, {0, 0}
    end
    local fi = #m.faces + 1
    m.faces[fi] = {v=vertices, uv=uv, obj=face.obj, ds=face.ds}
    bevelFaces[#bevelFaces+1] = fi
  end
  for _, pair in pairs(sides) do
    local fi, a = next(pair)
    local _, b = next(pair, fi)
    if b then
      local bStart, bEnd = b.finish, b.start
      if a.a == b.a then bStart, bEnd = b.start, b.finish end
      local axis = norm(delta(a.a, a.b))
      local function profile(vertex, first, last, t)
        if t == 1 then return last end
        if first == last then return first end
        local p, q, o = m.verts[first], m.verts[last], m.verts[vertex]
        local along = (1-t)*dot(delta(vertex, first), axis) + t*dot(delta(vertex, last), axis)
        local s = 1-t
        local position = {}
        for k = 1, 3 do
          position[k] = s*s*p[k] + 2*s*t*(o[k]+axis[k]*along) + t*t*q[k]
        end
        local index = addVert(m, position[1], position[2], position[3])
        origin[index], selected[index] = vertex, true
        return index
      end
      local start, finish = a.start, a.finish
      for step = 1, segments do
        local nextStart = profile(a.a, a.start, bStart, step/segments)
        local nextFinish = profile(a.b, a.finish, bEnd, step/segments)
        local polygon = {finish, start}
        if nextStart ~= start then polygon[#polygon+1] = nextStart end
        if nextFinish ~= finish then polygon[#polygon+1] = nextFinish end
        if #polygon >= 3 then addFace(polygon, m.faces[fi]) end
        start, finish = nextStart, nextFinish
      end
    end
  end

  -- Close each junction using its real boundary, including every profile step.
  local boundary = {}
  for _, f in ipairs(m.faces) do
    for i, a in ipairs(f.v) do
      local b = f.v[i % #f.v + 1]
      if a ~= b and (origin[a] or origin[b]) and (origin[a] or a) == (origin[b] or b) then
        local key = ekey(a, b)
        if boundary[key] == nil then boundary[key] = {b, a, f}
        else boundary[key] = false end
      end
    end
  end
  local outgoing = {}
  for _, edge in pairs(boundary) do
    if edge then outgoing[edge[1]] = edge end
  end
  for start, first in pairs(outgoing) do
    local loop, edge = {}, first
    while edge do
      loop[#loop+1] = edge[1]
      outgoing[edge[1]] = nil
      if edge[2] == start then
        if #loop >= 3 then addFace(loop, first[3]) end
        break
      end
      edge = outgoing[edge[2]]
    end
  end

  if #bevelFaces > 0 then M.autoUV(m, bevelFaces, uvScale, tw, th) end
  local remap, selection = M.compact(m), {}
  for index in pairs(selected) do
    if remap[index] then selection[remap[index]] = true end
  end
  return selection, bevelFaces
end

-- Build chamfer caps from the order in which the original faces meet the vertex.
-- A vertex can have more than one disconnected fan of faces.
function M.bevelVertices(m,vertSet,width,uvScale,tw,th)
  width=tonumber(width) or 0
  if width<=0 then return {},{},false end
  local corners,blocked={},{}
  for _,edge in ipairs(m.edges or {}) do
    blocked[edge[1]],blocked[edge[2]]=true,true
  end
  for fi,f in ipairs(m.faces) do
    for i,vi in ipairs(f.v) do
      if vertSet[vi] then
        local list=corners[vi] or {}
        corners[vi]=list
        list[#list+1]={fi=fi,i=i,prev=f.v[(i-2)%#f.v+1],next=f.v[i%#f.v+1]}
      end
    end
  end
  local work={verts={},faces={}}
  for i,p in ipairs(m.verts) do work.verts[i]=p end
  local cuts,caps,selected,affected,removed={},{},{},{},{}
  local function delta(a,b)
    return {a[1]-b[1],a[2]-b[2],a[3]-b[3]}
  end
  local function edgeDistance(p,a,b)
    local d=delta(b,a)
    local length2=dot(d,d)
    local off=delta(p,a)
    local t=length2>0 and max(0,min(1,dot(off,d)/length2)) or 0
    return sqrt((off[1]-t*d[1])^2+(off[2]-t*d[2])^2+(off[3]-t*d[3])^2)
  end
  for vi,links in pairs(corners) do
    local nextLink, previousLink, objByNeighbor = {}, {}, {}
    local distance, valid = width, not blocked[vi]
    local p=m.verts[vi]
    for _,link in ipairs(links) do
      local f=m.faces[link.fi]
      local a,b=link.next,link.prev
      local owner=f.obj or 0
      if nextLink[a] or previousLink[b] or a==b or a==vi or b==vi
        or (objByNeighbor[a] and objByNeighbor[a]~=owner)
        or (objByNeighbor[b] and objByNeighbor[b]~=owner) then
        valid=false
        break
      end
      nextLink[a],previousLink[b]=link,link
      objByNeighbor[a],objByNeighbor[b]=owner,owner
    end
    if valid then
      for _,link in ipairs(links) do
        local f=m.faces[link.fi]
        for k,u in ipairs(f.v) do
          local v=f.v[k%#f.v+1]
          if u==vi or v==vi then
            local rail=delta(m.verts[u==vi and v or u],p)
            distance=min(distance,0.45*sqrt(dot(rail,rail)))
          else
            distance=min(distance,0.45*edgeDistance(p,m.verts[u],m.verts[v]))
          end
        end
      end
    end
    if valid and distance>1e-7 then
      local points={}
      local function cut(neighbor)
        if not points[neighbor] then
          local d=delta(m.verts[neighbor],p)
          local t=distance/sqrt(dot(d,d))
          local idx=addVert(work,p[1]+t*d[1],p[2]+t*d[2],p[3]+t*d[3])
          points[neighbor]={idx,t}
          selected[idx]=true
        end
        return points[neighbor][1]
      end
      local visited={}
      local function cap(start)
        local indices={cut(start)}
        local current,linksSeen,ds=start,0,true
        local first=nextLink[start]
        while nextLink[current] and not visited[current] do
          local link=nextLink[current]
          visited[current]=true
          linksSeen=linksSeen+1
          ds=ds and m.faces[link.fi].ds==true
          current=link.prev
          if current==start then break end
          indices[#indices+1]=cut(current)
        end
        if #indices>=3 and linksSeen>=2 then
          local uv={}
          for i=1,#indices do uv[i]={0,0} end
          caps[#caps+1]={v=indices,uv=uv,obj=m.faces[first.fi].obj,ds=ds}
        end
      end
      for start in pairs(nextLink) do
        if not previousLink[start] then cap(start) end
      end
      for start in pairs(nextLink) do
        if not visited[start] then cap(start) end
      end
      cuts[vi],removed[vi]=points,true
      for _,link in ipairs(links) do affected[link.fi]=true end
    end
  end
  if not next(affected) then return {},{},false end
  for fi in pairs(affected) do
    local f=m.faces[fi]
    local face={v={},uv={},ds=f.ds,obj=f.obj}
    for i,vi in ipairs(f.v) do
      local points=cuts[vi]
      if points then
        for _,j in ipairs({(i-2)%#f.v+1,i%#f.v+1}) do
          local cut=points[f.v[j]]
          local uv,target=f.uv[i],f.uv[j]
          face.v[#face.v+1]=cut[1]
          face.uv[#face.uv+1]={uv[1]+cut[2]*(target[1]-uv[1]),uv[2]+cut[2]*(target[2]-uv[2])}
        end
      else
        face.v[#face.v+1],face.uv[#face.uv+1]=vi,{f.uv[i][1],f.uv[i][2]}
      end
    end
    local normal,area=M.faceNormal(work,face)
    if area<1e-12 or dot(normal,M.faceNormal(m,f))<=0 or not M.faceTriangles(work,face) then
      return {},{},false
    end
    work.faces[fi]=face
  end
  for _,face in ipairs(caps) do
    if not M.faceTriangles(work,face) then return {},{},false end
  end
  m.verts=work.verts
  for fi,face in pairs(work.faces) do m.faces[fi]=face end
  local capIds={}
  for _,face in ipairs(caps) do
    m.faces[#m.faces+1]=face
    capIds[#capIds+1]=#m.faces
  end
  if #capIds>0 then M.autoUV(m,capIds,uvScale,tw,th) end
  local remap=M.compact(m,removed)
  local result={}
  for idx in pairs(selected) do if remap[idx] then result[remap[idx]]=true end end
  return result,capIds,true
end

-- Blender-style inset: shrink selected face polygons toward their centers and
-- add a quad border around each original perimeter edge.
local function insetFacesIndividual(m, faceSet, width, uvScale, tw, th, depth)
  width = max(1e-5, tonumber(width) or 0)
  depth = tonumber(depth) or 0
  local borders = {}
  for fi in pairs(faceSet) do
    local f=m.faces[fi]
    if f and #f.v >= 3 then
      local minEdge=huge
      for i=1,#f.v do
        local a,b=m.verts[f.v[i]],m.verts[f.v[i%#f.v+1]]
        minEdge=min(minEdge,sqrt((a[1]-b[1])^2+(a[2]-b[2])^2+(a[3]-b[3])^2))
      end
      local oldV,oldUV=f.v,f.uv; local inner,innerUV={},{}; local normal=M.faceNormal(m,f)
      for i,vi in ipairs(oldV) do
        local n=#oldV; local prev=m.verts[oldV[(i-2)%n+1]]; local p=m.verts[vi]; local nxt=m.verts[oldV[i%n+1]]
        local e0={p[1]-prev[1],p[2]-prev[2],p[3]-prev[3]}; local e1={nxt[1]-p[1],nxt[2]-p[2],nxt[3]-p[3]}
        local d0=norm(cross(normal,e0)); local d1=norm(cross(normal,e1))
        local denom=max(0.05,1+dot(d0,d1)); local off={(d0[1]+d1[1])*width/denom,(d0[2]+d1[2])*width/denom,(d0[3]+d1[3])*width/denom}
        local ol=sqrt(dot(off,off)); local cap=minEdge*0.45
        if ol>cap and ol>0 then off[1],off[2],off[3]=off[1]*cap/ol,off[2]*cap/ol,off[3]*cap/ol end
        inner[i]=addVert(m,p[1]+off[1]+normal[1]*depth,p[2]+off[2]+normal[2]*depth,p[3]+off[3]+normal[3]*depth)
        innerUV[i]={oldUV[i][1],oldUV[i][2]}
      end
      for i,vi in ipairs(oldV) do
        local j=i%#oldV+1; local id=#m.faces+1
        m.faces[id]={v={vi,oldV[j],inner[j],inner[i]},uv={{oldUV[i][1],oldUV[i][2]},{oldUV[j][1],oldUV[j][2]},{oldUV[j][1],oldUV[j][2]},{oldUV[i][1],oldUV[i][2]}},obj=f.obj,ds=f.ds}
        borders[#borders+1]=id
      end
      f.v,f.uv=inner,innerUV
    end
  end
  if #borders>0 then M.autoUV(m,borders,uvScale,tw,th) end
  return faceSet, #borders>0
end

-- Inset selected faces as connected regions by default, like Blender. Pressing
-- I while modal switches to the per-face variant above.
function M.insetFaces(m, faceSet, width, uvScale, tw, th, depth, individual)
  width=max(1e-5,tonumber(width) or 0); depth=tonumber(depth) or 0
  if individual then return insetFacesIndividual(m,faceSet,width,uvScale,tw,th,depth) end
  local edgeCount, boundary, inward, normals, minLen = {}, {}, {}, {}, {}
  for fi in pairs(faceSet) do
    local f=m.faces[fi]
    if f then for i=1,#f.v do
      local a,b=f.v[i],f.v[i%#f.v+1]; local key=ekey(a,b)
      edgeCount[key]=(edgeCount[key] or 0)+1
      boundary[key]={a=a,b=b,fi=fi}
    end end
  end
  for key,countFaces in pairs(edgeCount) do
    if countFaces~=1 then boundary[key]=nil end
  end
  if not next(boundary) then return faceSet,false end
  for key,e in pairs(boundary) do
    local f=m.faces[e.fi]; local n=M.faceNormal(m,f); local a,b=m.verts[e.a],m.verts[e.b]
    local edge={b[1]-a[1],b[2]-a[2],b[3]-a[3]}; local inside=norm(cross(n,edge))
    inward[e.a]=inward[e.a] or {}; inward[e.a][#inward[e.a]+1]=inside
    inward[e.b]=inward[e.b] or {}; inward[e.b][#inward[e.b]+1]=inside
    local len=sqrt(dot(edge,edge)); minLen[e.a]=min(minLen[e.a] or huge,len); minLen[e.b]=min(minLen[e.b] or huge,len)
    normals[e.a]=normals[e.a] or {0,0,0}; normals[e.b]=normals[e.b] or {0,0,0}
    for axis=1,3 do normals[e.a][axis]=normals[e.a][axis]+n[axis]; normals[e.b][axis]=normals[e.b][axis]+n[axis] end
  end
  local innerMap={}
  for vi,dirs in pairs(inward) do
    local off={0,0,0}; local count=#dirs
    if count==1 then for k=1,3 do off[k]=dirs[1][k]*width end
    else
      local sx,sy,sz=0,0,0
      for _,d in ipairs(dirs) do sx,sy,sz=sx+d[1],sy+d[2],sz+d[3] end
      local bis=norm({sx,sy,sz}); local denom=max(0.05,dot(bis,dirs[1]))
      local amount=width/denom; local cap=(minLen[vi] or huge)*0.45; amount=min(amount,cap)
      for k=1,3 do off[k]=bis[k]*amount end
    end
    local p=m.verts[vi]; local n=norm(normals[vi] or {0,0,1})
    innerMap[vi]=addVert(m,p[1]+off[1]+n[1]*depth,p[2]+off[2]+n[2]*depth,p[3]+off[3]+n[3]*depth)
  end
  for fi in pairs(faceSet) do
    local f=m.faces[fi]
    if f then for i,vi in ipairs(f.v) do if innerMap[vi] then f.v[i]=innerMap[vi] end end end
  end
  local borders={}
  for _,e in pairs(boundary) do
    local id=#m.faces+1; local f=m.faces[e.fi]
    m.faces[id]={v={e.a,e.b,innerMap[e.b],innerMap[e.a]},uv={{0,0},{1,0},{1,1},{0,1}},obj=f.obj,ds=f.ds}
    borders[#borders+1]=id
  end
  if #borders>0 then M.autoUV(m,borders,uvScale,tw,th) end
  return faceSet,true
end

function M.addPrimitive(m, kind, size, sides, at)
  local h = size / 2
  local ox, oy, oz = at and at[1] or 0, at and at[2] or 0, at and at[3] or 0
  local first = #m.faces + 1
  local function V(x, y, z) return addVert(m, ox + x, oy + y, oz + z) end
  sides = max(3, sides or 8)
  if kind == "Cube" then
    local a = V(-h, -h, h); local b = V(h, -h, h); local c = V(h, h, h); local d = V(-h, h, h)
    local e = V(-h, -h, -h); local f = V(h, -h, -h); local g = V(h, h, -h); local i = V(-h, h, -h)
    addPoly(m, { a, b, c, d })
    addPoly(m, { f, e, i, g })
    addPoly(m, { b, f, g, c })
    addPoly(m, { e, a, d, i })
    addPoly(m, { d, c, g, i })
    addPoly(m, { e, f, b, a })
  elseif kind == "Plane" then
    local a = V(-h, 0, h); local b = V(h, 0, h); local c = V(h, 0, -h); local d = V(-h, 0, -h)
    addPoly(m, { a, b, c, d }, true)
  elseif kind == "Wall" then
    local a = V(-h, -h, 0); local b = V(h, -h, 0); local c = V(h, h, 0); local d = V(-h, h, 0)
    addPoly(m, { a, b, c, d }, true)
  elseif kind == "Pyramid" then
    local a = V(-h, -h, h); local b = V(h, -h, h); local c = V(h, -h, -h); local d = V(-h, -h, -h)
    local t = V(0, h, 0)
    addPoly(m, { a, b, t }); addPoly(m, { b, c, t }); addPoly(m, { c, d, t }); addPoly(m, { d, a, t })
    addPoly(m, { d, c, b, a })
  elseif kind == "Cylinder" or kind == "Cone" or kind == "Prism" then
    if kind == "Prism" then sides = 3 end
    local bot, top = {}, {}
    for i = 0, sides - 1 do
      local ang = (i + 0.5) / sides * math.pi * 2
      local x, z = clean(sin(ang) * h), clean(cos(ang) * h)
      bot[#bot + 1] = V(x, -h, z)
      if kind ~= "Cone" then top[#top + 1] = V(x, h, z) end
    end
    local apex = (kind == "Cone") and V(0, h, 0) or nil
    for i = 1, sides do
      local j = i % sides + 1
      if apex then addPoly(m, { bot[i], bot[j], apex })
      else addPoly(m, { bot[i], bot[j], top[j], top[i] }) end
    end
    local capB = {}
    for i = sides, 1, -1 do capB[#capB + 1] = bot[i] end
    addPoly(m, capB)
    if not apex then addPoly(m, top) end
  elseif kind == "Sphere" then
    local rings = max(3, floor(sides / 2) + 1)
    local rows = {}
    for r = 1, rings - 1 do
      local phi = r / rings * math.pi
      local y, rr = clean(cos(phi) * h), sin(phi) * h
      local row = {}
      for i = 0, sides - 1 do
        local ang = i / sides * math.pi * 2
        row[#row + 1] = V(clean(sin(ang) * rr), y, clean(cos(ang) * rr))
      end
      rows[#rows + 1] = row
    end
    local top, bot = V(0, h, 0), V(0, -h, 0)
    for i = 1, sides do
      local j = i % sides + 1
      addPoly(m, { rows[1][i], rows[1][j], top })
      for r = 1, #rows - 1 do
        addPoly(m, { rows[r + 1][i], rows[r + 1][j], rows[r][j], rows[r][i] })
      end
      addPoly(m, { rows[#rows][j], rows[#rows][i], bot })
    end
  end
  local out = {}
  for i = first, #m.faces do out[#out + 1] = i end
  return out
end

function M.extrude(m, faceSet, dist, uvScale, tw, th)
  local dir = {}
  local list = {}
  for fi in pairs(faceSet) do list[#list + 1] = fi end
  table.sort(list)
  if #list == 0 then return {} end
  for _, fi in ipairs(list) do
    local f = m.faces[fi]
    local n = #f.v
    for i = 1, n do dir[f.v[i] .. "_" .. f.v[i % n + 1]] = true end
  end
  local newIdx, capSet = {}, {}
  for _, fi in ipairs(list) do
    for _, vi in ipairs(m.faces[fi].v) do
      if not newIdx[vi] then
        local p = m.verts[vi]
        newIdx[vi] = addVert(m, p[1], p[2], p[3])
        capSet[newIdx[vi]] = true
      end
    end
  end
  local avg = { 0, 0, 0 }
  for _, fi in ipairs(list) do
    local f = m.faces[fi]
    local n = #f.v
    local nn = M.faceNormal(m, f)
    avg[1], avg[2], avg[3] = avg[1] + nn[1], avg[2] + nn[2], avg[3] + nn[3]
    for i = 1, n do
      local a, b = f.v[i], f.v[i % n + 1]
      if not dir[b .. "_" .. a] then
        local fiNew = addPoly(m, { a, b, newIdx[b], newIdx[a] }, f.ds)
        m.faces[fiNew].pendingUV = true
        m.faces[fiNew].obj = f.obj
      end
    end
  end
  for _, fi in ipairs(list) do
    local f = m.faces[fi]
    for k, vi in ipairs(f.v) do f.v[k] = newIdx[vi] end
  end
  local d = norm(avg)
  for vi in pairs(capSet) do
    local p = m.verts[vi]
    p[1], p[2], p[3] = clean(p[1] + d[1] * dist), clean(p[2] + d[2] * dist), clean(p[3] + d[3] * dist)
  end
  local sides = {}
  for fi, f in ipairs(m.faces) do
    if f.pendingUV then f.pendingUV = nil; sides[#sides + 1] = fi end
  end
  if #sides > 0 then M.autoUV(m, sides, uvScale, tw, th) end
  return capSet
end

function M.duplicate(m, faceSet, offset)
  local list = {}
  for fi in pairs(faceSet) do list[#list + 1] = fi end
  table.sort(list)
  local map, out = {}, {}
  for _, fi in ipairs(list) do
    local f = m.faces[fi]
    local nv, nuv = {}, {}
    for k, vi in ipairs(f.v) do
      if not map[vi] then
        local p = m.verts[vi]
        map[vi] = addVert(m, p[1] + offset[1], p[2] + offset[2], p[3] + offset[3])
      end
      nv[k] = map[vi]
      nuv[k] = { f.uv[k][1], f.uv[k][2] }
    end
    m.faces[#m.faces + 1] = { v = nv, uv = nuv, ds = f.ds, obj = f.obj }
    out[#m.faces] = true
  end
  return out
end

function M.reflect(p, r)
  local q = { p[1], p[2], p[3] }
  for _, pl in ipairs(r) do q[pl[1]] = 2 * pl[2] - q[pl[1]] end
  return q
end

function M.reflectDir(d, r)
  local q = { d[1], d[2], d[3] }
  for _, pl in ipairs(r) do q[pl[1]] = -q[pl[1]] end
  return q
end

function M.mirrorSets(planes)
  local out, n = {}, #planes
  for mask = 1, (1 << n) - 1 do
    local r = {}
    for i = 1, n do if mask & (1 << (i - 1)) ~= 0 then r[#r + 1] = planes[i] end end
    out[#out + 1] = r
  end
  return out
end

local function pkey(p)
  return floor(p[1] * 1e4 + 0.5) .. "," .. floor(p[2] * 1e4 + 0.5) .. "," .. floor(p[3] * 1e4 + 0.5)
end

function M.vertIndex(m, only)
  local idx = {}
  for vi, p in ipairs(m.verts) do
    if not only or only[vi] then
      local k = pkey(p)
      local l = idx[k]
      if not l then l = {}; idx[k] = l end
      l[#l + 1] = vi
    end
  end
  return idx
end
function M.vertsAt(idx, p) return idx[pkey(p)] end

function M.mirrorPairs(m, list, refls, cands)
  local moved = {}
  for _, e in ipairs(list) do moved[e[1]] = true end
  local only = {}
  for vi in ipairs(m.verts) do if not moved[vi] and (not cands or cands[vi]) then only[vi] = true end end
  local idx = M.vertIndex(m, only)
  local vobj = {}
  for _, f in ipairs(m.faces) do for _, vi in ipairs(f.v) do vobj[vi] = f.obj or 0 end end
  local out, taken, across = {}, {}, {}
  for _, r in ipairs(refls) do
    for _, e in ipairs(list) do
      local l = M.vertsAt(idx, M.reflect({ e[2], e[3], e[4] }, r))
      for _, w in ipairs(l or {}) do
        if not taken[w] then
          taken[w] = true
          out[#out + 1] = { e[1], w, r }

          for _, pl in ipairs(r) do
            local key = pl[1] .. ":" .. pl[2]
            across[key] = across[key] or { a = pl[1], c = pl[2], objs = {} }
            across[key].objs[vobj[e[1]] or 0] = true
          end
        end
      end
    end
  end
  local lock = {}
  for _, e in ipairs(list) do
    for _, pl in pairs(across) do
      if pl.objs[vobj[e[1]] or 0] and abs(e[pl.a + 1] - pl.c) < 1e-5 then lock[#lock + 1] = { e[1], pl.a, pl.c } end
    end
  end
  return out, lock
end

function M.applyMirror(m, pairs_, lock)
  local V = m.verts
  for _, k in ipairs(lock or {}) do V[k[1]][k[2]] = k[3] end
  for _, pr in ipairs(pairs_) do
    local p, q = V[pr[1]], V[pr[2]]
    q[1], q[2], q[3] = p[1], p[2], p[3]
    for _, pl in ipairs(pr[3]) do q[pl[1]] = clean(2 * pl[2] - q[pl[1]]) end
  end
end

function M.mirrorFaces(m, fset, refls, ok)
  local idx = M.vertIndex(m)
  local vf = {}
  for fi, f in ipairs(m.faces) do
    if not ok or ok(fi) then
      for _, vi in ipairs(f.v) do
        local l = vf[vi]
        if not l then l = {}; vf[vi] = l end
        l[#l + 1] = fi
      end
    end
  end
  local out = {}
  for _, r in ipairs(refls) do
    for fi in pairs(fset) do
      local f = m.faces[fi]
      if f then
        local want, n = {}, #f.v
        for _, vi in ipairs(f.v) do
          local k = pkey(M.reflect(m.verts[vi], r))
          want[k] = (want[k] or 0) + 1
        end
        local first = M.vertsAt(idx, M.reflect(m.verts[f.v[1]], r))
        for _, w in ipairs(first or {}) do
          for _, g in ipairs(vf[w] or {}) do
            local gf = m.faces[g]
            if not fset[g] and not out[g] and #gf.v == n then
              local have = {}
              for _, vi in ipairs(gf.v) do local k = pkey(m.verts[vi]); have[k] = (have[k] or 0) + 1 end
              local same = true
              for k, c in pairs(want) do if have[k] ~= c then same = false; break end end
              if same then out[g] = true end
            end
          end
        end
      end
    end
  end
  return out
end

function M.pointAtUV(m, f, u, v)
  local n = #f.v
  for k = 2, n - 1 do
    local a, b, c = f.uv[1], f.uv[k], f.uv[k + 1]
    local x1, y1, x2, y2 = b[1] - a[1], b[2] - a[2], c[1] - a[1], c[2] - a[2]
    local den = x1 * y2 - x2 * y1
    if abs(den) > 1e-12 then
      local px, py = u - a[1], v - a[2]
      local s = (px * y2 - x2 * py) / den
      local t = (x1 * py - px * y1) / den
      if s >= -1e-6 and t >= -1e-6 and s + t <= 1 + 1e-6 then
        local A, B, C = m.verts[f.v[1]], m.verts[f.v[k]], m.verts[f.v[k + 1]]
        return { A[1] + (B[1] - A[1]) * s + (C[1] - A[1]) * t, A[2] + (B[2] - A[2]) * s + (C[2] - A[2]) * t,
          A[3] + (B[3] - A[3]) * s + (C[3] - A[3]) * t }
      end
    end
  end
end

local EDGE_K = 16777216
function M.edgeFaces(m)
  local adj = {}
  for fi, f in ipairs(m.faces) do
    local n = #f.v
    for i = 1, n do
      local a, b = f.v[i], f.v[i % n + 1]
      if a > b then a, b = b, a end
      local key = a * EDGE_K + b
      local list = adj[key]
      if list then list[#list + 1] = fi else adj[key] = { fi } end
    end
  end
  return adj
end

local function faceMap(m, fc, fi)
  local c = fc[fi]
  if c ~= nil then return c or nil end
  local f = m.faces[fi]
  local best, bk = 0, nil
  for k = 2, #f.v - 1 do
    local a, b, cc = f.uv[1], f.uv[k], f.uv[k + 1]
    local ar = abs((b[1] - a[1]) * (cc[2] - a[2]) - (cc[1] - a[1]) * (b[2] - a[2]))
    if ar > best then best, bk = ar, k end
  end
  if not bk then fc[fi] = false; return nil end
  local V = m.verts
  local A, B, C = V[f.v[1]], V[f.v[bk]], V[f.v[bk + 1]]
  local ua, ub, uc = f.uv[1], f.uv[bk], f.uv[bk + 1]
  local e1 = { B[1] - A[1], B[2] - A[2], B[3] - A[3] }
  local e2 = { C[1] - A[1], C[2] - A[2], C[3] - A[3] }
  local d00, d01, d11 = dot(e1, e1), dot(e1, e2), dot(e2, e2)
  local den3 = d00 * d11 - d01 * d01
  local x1, y1, x2, y2 = ub[1] - ua[1], ub[2] - ua[2], uc[1] - ua[1], uc[2] - ua[2]
  local den2 = x1 * y2 - x2 * y1
  if abs(den3) < 1e-18 or abs(den2) < 1e-12 then fc[fi] = false; return nil end
  local cx, cy, cz = 0, 0, 0
  for _, vi in ipairs(f.v) do local p = V[vi]; cx, cy, cz = cx + p[1], cy + p[2], cz + p[3] end
  local n = #f.v
  c = { A = A, e1 = e1, e2 = e2, d00 = d00, d01 = d01, d11 = d11, den3 = den3,
    ua = ua, x1 = x1, y1 = y1, x2 = x2, y2 = y2, den2 = den2, cen = { cx / n, cy / n, cz / n } }
  fc[fi] = c
  return c
end

local function mapUV3(c, u, v)
  local px, py = u - c.ua[1], v - c.ua[2]
  local s = (px * c.y2 - c.x2 * py) / c.den2
  local t = (c.x1 * py - px * c.y1) / c.den2
  local A, e1, e2 = c.A, c.e1, c.e2
  return { A[1] + e1[1] * s + e2[1] * t, A[2] + e1[2] * s + e2[2] * t, A[3] + e1[3] * s + e2[3] * t }
end

local function map3UV(c, p)
  local A, e1, e2 = c.A, c.e1, c.e2
  local w = { p[1] - A[1], p[2] - A[2], p[3] - A[3] }
  local d20, d21 = dot(w, e1), dot(w, e2)
  local s = (c.d11 * d20 - c.d01 * d21) / c.den3
  local t = (c.d00 * d21 - c.d01 * d20) / c.den3
  return c.ua[1] + c.x1 * s + c.x2 * t, c.ua[2] + c.y1 * s + c.y2 * t
end

function M.uvAtPoint(m, fi, p, fc)
  local c = faceMap(m, fc or {}, fi)
  if not c then return nil end
  return map3UV(c, p)
end

local function insideUV(f, u, v)
  local uv = f.uv
  local n = #uv
  local inside, j = false, n
  for i = 1, n do
    local xi, yi, xj, yj = uv[i][1], uv[i][2], uv[j][1], uv[j][2]
    if ((yi > v) ~= (yj > v)) and (u < (xj - xi) * (v - yi) / (yj - yi) + xi) then inside = not inside end
    j = i
  end
  return inside
end

local function texelTouches(f, tx, ty)
  return insideUV(f, tx + 0.5, ty + 0.5) or insideUV(f, tx + 0.02, ty + 0.02) or insideUV(f, tx + 0.98, ty + 0.02)
    or insideUV(f, tx + 0.02, ty + 0.98) or insideUV(f, tx + 0.98, ty + 0.98)
end

local function affine3(p1, p2, p3, q1, q2, q3)
  local x1, y1, x2, y2 = p2[1] - p1[1], p2[2] - p1[2], p3[1] - p1[1], p3[2] - p1[2]
  local den = x1 * y2 - x2 * y1
  if abs(den) < 1e-12 then return nil end
  local u1, v1, u2, v2 = q2[1] - q1[1], q2[2] - q1[2], q3[1] - q1[1], q3[2] - q1[2]
  local a = (u1 * y2 - u2 * y1) / den
  local b = (u2 * x1 - u1 * x2) / den
  local d = (v1 * y2 - v2 * y1) / den
  local e = (v2 * x1 - v1 * x2) / den
  return a, b, q1[1] - a * p1[1] - b * p1[2], d, e, q1[2] - d * p1[1] - e * p1[2]
end

local function bestTri(pts)
  local best, bk = 0, nil
  for k = 2, #pts - 1 do
    local a, b, c = pts[1], pts[k], pts[k + 1]
    local ar = abs((b[1] - a[1]) * (c[2] - a[2]) - (c[1] - a[1]) * (b[2] - a[2]))
    if ar > best then best, bk = ar, k end
  end
  return bk
end
local function insidePts(pts, x, y)
  local n = #pts
  local inside, j = false, n
  for i = 1, n do
    local xi, yi, xj, yj = pts[i][1], pts[i][2], pts[j][1], pts[j][2]
    if ((yi > y) ~= (yj > y)) and (x < (xj - xi) * (y - yi) / (yj - yi) + xi) then inside = not inside end
    j = i
  end
  return inside
end

local MAX_WRAP_FACES = 64
function M.wrapPlan(m, adj, fi, reach)
  local V, f0 = m.verts, m.faces[fi]
  local n0 = M.faceNormal(m, f0)
  local A0 = V[f0.v[1]]
  local X = norm({ V[f0.v[2]][1] - A0[1], V[f0.v[2]][2] - A0[2], V[f0.v[2]][3] - A0[3] })
  local Y = cross(n0, X)
  local flat = {}
  local function flatOf0(vi)
    local P = V[vi]
    local d = { P[1] - A0[1], P[2] - A0[2], P[3] - A0[3] }
    return { dot(d, X), dot(d, Y) }
  end
  local plan = { faces = {} }

  local p0 = {}
  for k, vi in ipairs(f0.v) do p0[k] = flatOf0(vi) end
  local tk = bestTri(f0.uv)
  if not tk then return nil end
  local a, b, c, d, e, g = affine3(f0.uv[1], f0.uv[tk], f0.uv[tk + 1], p0[1], p0[tk], p0[tk + 1])
  if not a then return nil end
  plan.toFlat = { a, b, c, d, e, g }
  local x0, x1, y0, y1 = huge, -huge, huge, -huge
  for _, q in ipairs(p0) do x0, x1, y0, y1 = min(x0, q[1]), max(x1, q[1]), min(y0, q[2]), max(y1, q[2]) end
  local rx0, rx1, ry0, ry1 = x0 - reach, x1 + reach, y0 - reach, y1 + reach
  flat[fi] = p0
  local seen = { [fi] = true }
  local queue, qh = { fi }, 1
  while queue[qh] and #plan.faces < MAX_WRAP_FACES do
    local pf = queue[qh]; qh = qh + 1
    local f = m.faces[pf]
    local pp = flat[pf]
    local cx, cy = 0, 0
    for _, q in ipairs(pp) do cx, cy = cx + q[1], cy + q[2] end
    cx, cy = cx / #pp, cy / #pp
    local nv = #f.v
    for k = 1, nv do
      local va, vb = f.v[k], f.v[k % nv + 1]
      local key = va < vb and (va * EDGE_K + vb) or (vb * EDGE_K + va)
      for _, gi in ipairs(adj[key] or {}) do
        if not seen[gi] then
          seen[gi] = true
          local gf = m.faces[gi]

          local a2, b2 = pp[k], pp[k % nv + 1]
          local A3, B3 = V[va], V[vb]
          local ed, el = norm({ B3[1] - A3[1], B3[2] - A3[2], B3[3] - A3[3] })
          local fx, fy = b2[1] - a2[1], b2[2] - a2[2]
          local fl = sqrt(fx * fx + fy * fy)
          if el > 1e-12 and fl > 1e-12 then
            fx, fy = fx / fl, fy / fl
            local wx, wy = -fy, fx
            if (cx - a2[1]) * wx + (cy - a2[2]) * wy > 0 then wx, wy = -wx, -wy end
            local pg = {}
            for kk, vi in ipairs(gf.v) do
              if vi == va then pg[kk] = { a2[1], a2[2] }
              elseif vi == vb then pg[kk] = { b2[1], b2[2] }
              else
                local P = V[vi]
                local dv = { P[1] - A3[1], P[2] - A3[2], P[3] - A3[3] }
                local along = dot(dv, ed)
                local qx, qy, qz = dv[1] - ed[1] * along, dv[2] - ed[2] * along, dv[3] - ed[3] * along
                local across = sqrt(qx * qx + qy * qy + qz * qz)
                pg[kk] = { a2[1] + fx * along + wx * across, a2[2] + fy * along + wy * across }
              end
            end
            local gx0, gx1, gy0, gy1 = huge, -huge, huge, -huge
            for _, q in ipairs(pg) do gx0, gx1, gy0, gy1 = min(gx0, q[1]), max(gx1, q[1]), min(gy0, q[2]), max(gy1, q[2]) end
            if gx1 >= rx0 and gx0 <= rx1 and gy1 >= ry0 and gy0 <= ry1 then
              local tg = bestTri(pg)
              local ga, gb, gc, gd, ge, gg
              if tg then ga, gb, gc, gd, ge, gg = affine3(pg[1], pg[tg], pg[tg + 1], gf.uv[1], gf.uv[tg], gf.uv[tg + 1]) end
              if ga then
                flat[gi] = pg
                plan.faces[#plan.faces + 1] = { fi = gi, pts = pg, x0 = gx0, x1 = gx1, y0 = gy0, y1 = gy1,
                  m = { ga, gb, gc, gd, ge, gg } }
                queue[#queue + 1] = gi
              end
            end
          end
        end
      end
    end
  end
  return plan
end

function M.brushTexels(m, adj, fi, hu, hv, tx, ty, ox, oy, n, tw, th, outIdx, outK, cache, outF)
  local f = m.faces[fi]
  local cnt = 0
  local seen = {}
  local function put(x, y, k, face)
    x, y = x % tw, y % th
    local idx = y * tw + x + 1
    if not seen[idx] then
      seen[idx] = true
      cnt = cnt + 1
      outIdx[cnt], outK[cnt] = idx, k
      if outF then outF[cnt] = face or fi end
    end
  end

  local bx0, bx1, by0, by1 = 0, 0, 0, 0
  for k = 1, n do
    local a, b = ox[k], oy[k]
    if a < bx0 then bx0 = a elseif a > bx1 then bx1 = a end
    if b < by0 then by0 = b elseif b > by1 then by1 = b end
  end

  if #f.v <= 4 and insideUV(f, tx + bx0 + 0.01, ty + by0 + 0.01) and insideUV(f, tx + bx1 + 0.99, ty + by0 + 0.01)
    and insideUV(f, tx + bx0 + 0.01, ty + by1 + 0.99) and insideUV(f, tx + bx1 + 0.99, ty + by1 + 0.99) then
    for k = 1, n do put(tx + ox[k], ty + oy[k], k) end
    return cnt
  end

  local ext = max(bx1 - bx0, by1 - by0) + 2
  local key = fi * 4096 + ext
  local plan = cache and cache[key]
  if plan == nil then
    local c = faceMap(m, {}, fi)
    local reach = 0
    if c then
      local t1 = mapUV3(c, 0, 0); local t2 = mapUV3(c, 1, 0); local t3 = mapUV3(c, 0, 1)
      local s1 = sqrt((t2[1] - t1[1]) ^ 2 + (t2[2] - t1[2]) ^ 2 + (t2[3] - t1[3]) ^ 2)
      local s2 = sqrt((t3[1] - t1[1]) ^ 2 + (t3[2] - t1[2]) ^ 2 + (t3[3] - t1[3]) ^ 2)
      reach = ext * max(s1, s2)
    end
    plan = M.wrapPlan(m, adj, fi, reach) or false
    if cache then cache[key] = plan end
  end
  local T = plan and plan.toFlat
  local faces = plan and plan.faces
  local nf = faces and #faces or 0
  for k = 1, n do
    local x, y = tx + ox[k], ty + oy[k]
    local qu, qv = x + 0.5, y + 0.5
    if insideUV(f, qu, qv) then
      put(x, y, k)
    else
      if texelTouches(f, x, y) then put(x, y, k) end
      if T then
        local fx = T[1] * qu + T[2] * qv + T[3]
        local fy = T[4] * qu + T[5] * qv + T[6]
        for i = 1, nf do
          local g = faces[i]
          if fx >= g.x0 and fx <= g.x1 and fy >= g.y0 and fy <= g.y1 and insidePts(g.pts, fx, fy) then
            local mm = g.m
            put(floor(mm[1] * fx + mm[2] * fy + mm[3]), floor(mm[4] * fx + mm[5] * fy + mm[6]), k, g.fi)
            break
          end
        end
      end
    end
  end
  return cnt
end

local KOX, KOY = { -1, 0, 1, -1, 0, 1, -1, 0, 1 }, { -1, -1, -1, 0, 0, 0, 1, 1, 1 }
function M.blurTexels(m, adj, data, tw, th, idx, face, cnt, cache, out)
  local nIdx, nK = {}, {}
  for i = 1, cnt do
    local t = idx[i] - 1
    local x, y = t % tw, t // tw
    local g = face[i]
    local f = g and m.faces[g]
    local nn
    if not f or (#f.v <= 4 and insideUV(f, x - 0.99, y - 0.99) and insideUV(f, x + 1.99, y - 0.99)
      and insideUV(f, x - 0.99, y + 1.99) and insideUV(f, x + 1.99, y + 1.99)) then
      for k = 1, 9 do nIdx[k] = ((y + KOY[k]) % th) * tw + ((x + KOX[k]) % tw) + 1 end
      nn = 9
    else
      nn = M.brushTexels(m, adj, g, nil, nil, x, y, KOX, KOY, 9, tw, th, nIdx, nK, cache)
    end
    local r, gg, b, a, c = 0, 0, 0, 0, 0
    for k = 1, nn do
      local p = data[nIdx[k]] or 0
      local al = (p >> 24) & 255
      if al > 0 then
        r, gg, b, c = r + (p & 255), gg + ((p >> 8) & 255), b + ((p >> 16) & 255), c + 1
        a = a + al
      end
    end
    if c == 0 then out[i] = data[idx[i]] or 0
    else
      a = floor(a / nn + 0.5)
      out[i] = (a << 24) | (floor(b / c + 0.5) << 16) | (floor(gg / c + 0.5) << 8) | floor(r / c + 0.5)
      if a == 0 then out[i] = 0 end
    end
  end
end

function M.surfaceUV(m, p, nrm, tol, ok)
  local best, bu, bv, bd
  for fi, f in ipairs(m.faces) do
    if not ok or ok(fi) then
      local V, A = m.verts, m.verts[f.v[1]]
      for k = 2, #f.v - 1 do
        local B, C = V[f.v[k]], V[f.v[k + 1]]
        local e1 = { B[1] - A[1], B[2] - A[2], B[3] - A[3] }
        local e2 = { C[1] - A[1], C[2] - A[2], C[3] - A[3] }
        local nn, len = norm(cross(e1, e2))
        if len > 1e-12 and (f.ds or not nrm or dot(nn, nrm) > 0.3) then
          local w = { p[1] - A[1], p[2] - A[2], p[3] - A[3] }
          local dist = abs(dot(w, nn))
          if dist <= tol and (not bd or dist < bd) then
            local d00, d01, d11 = dot(e1, e1), dot(e1, e2), dot(e2, e2)
            local d20, d21 = dot(w, e1), dot(w, e2)
            local den = d00 * d11 - d01 * d01
            local s = (d11 * d20 - d01 * d21) / den
            local t = (d00 * d21 - d01 * d20) / den
            if s >= -1e-4 and t >= -1e-4 and s + t <= 1 + 1e-4 then
              local ua, ub, uc = f.uv[1], f.uv[k], f.uv[k + 1]
              local u = ua[1] + (ub[1] - ua[1]) * s + (uc[1] - ua[1]) * t
              local v = ua[2] + (ub[2] - ua[2]) * s + (uc[2] - ua[2]) * t
              local u0, v0, u1, v1 = huge, huge, -huge, -huge
              for _, q in ipairs(f.uv) do u0, v0, u1, v1 = min(u0, q[1]), min(v0, q[2]), max(u1, q[1]), max(v1, q[2]) end
              best, bd = fi, dist
              bu, bv = max(u0, min(u1 - 1e-6, u)), max(v0, min(v1 - 1e-6, v))
            end
          end
        end
      end
    end
  end
  return best, bu, bv
end

function M.mergeVerts(m, set, pos)
  local keep
  for vi in pairs(set) do if not keep or vi < keep then keep = vi end end
  if not keep then return end
  m.verts[keep] = { pos[1], pos[2], pos[3] }
  for _, f in ipairs(m.faces) do
    for k, vi in ipairs(f.v) do if set[vi] then f.v[k] = keep end end
  end
  for _, e in ipairs(m.edges or {}) do
    if set[e[1]] then e[1] = keep end
    if set[e[2]] then e[2] = keep end
  end
  M.cleanFaces(m)
  local remap = M.compact(m)
  return remap[keep]
end

function M.weld(m, eps, selection)
  eps = eps or 1e-4
  local bucket, map, merged = {}, {}, 0
  local objOf = {}
  for _, f in ipairs(m.faces) do for _, vi in ipairs(f.v) do objOf[vi] = objOf[vi] or f.obj or 0 end end
  for i, p in ipairs(m.verts) do
    local prefix = tostring(objOf[i] or 0) .. ":"
    if not selection then
      local k = prefix .. floor(p[1] / eps + 0.5) .. "," .. floor(p[2] / eps + 0.5) .. "," .. floor(p[3] / eps + 0.5)
      if bucket[k] then map[i] = bucket[k]; merged = merged + 1 else bucket[k] = i end
    elseif selection[i] then
      local x, y, z = floor(p[1]/eps), floor(p[2]/eps), floor(p[3]/eps)
      local nearest, distance = nil, eps*eps
      for dx=-1,1 do for dy=-1,1 do for dz=-1,1 do
        local key = prefix .. (x+dx) .. "," .. (y+dy) .. "," .. (z+dz)
        for _, j in ipairs(bucket[key] or {}) do
          local q=m.verts[j]
          local d=(p[1]-q[1])^2+(p[2]-q[2])^2+(p[3]-q[3])^2
          if d <= distance and (d < distance or not nearest or j < nearest) then
            nearest, distance = j, d
          end
        end
      end end end
      if nearest then
        map[i], merged = nearest, merged+1
      else
        local key = prefix .. x .. "," .. y .. "," .. z
        local cell = bucket[key] or {}
        cell[#cell+1], bucket[key] = i, cell
      end
    end
  end
  if merged == 0 then return 0 end
  for _, f in ipairs(m.faces) do
    for k, vi in ipairs(f.v) do if map[vi] then f.v[k] = map[vi] end end
  end
  for _, e in ipairs(m.edges or {}) do e[1], e[2] = map[e[1]] or e[1], map[e[2]] or e[2] end
  M.cleanFaces(m)
  M.compact(m)
  return merged
end

local function turn2D(a,b,c)
  return (b[1]-a[1])*(c[2]-a[2])-(b[2]-a[2])*(c[1]-a[1])
end

-- Return triangle corner indices for a simple polygon in projected space.
local function polygonTriangles(points, sign)
  local n=#points
  local ring,triangles={},{}
  if not sign then
    local area=0
    for i=2,n-1 do area=area+turn2D(points[1],points[i],points[i+1]) end
    if abs(area)<1e-12 then return nil end
    sign=area>0 and 1 or -1
  end
  for i=1,n do ring[i]=i end
  while #ring>3 do
    local best, shortest
    for j,b in ipairs(ring) do
      local a,c=ring[(j-2)%#ring+1],ring[j%#ring+1]
      local pa,pb,pc=points[a],points[b],points[c]
      if sign*turn2D(pa,pb,pc)>1e-12 then
        local blocked=false
        for _,k in ipairs(ring) do
          if k~=a and k~=b and k~=c then
            local p=points[k]
            if sign*turn2D(pa,pb,p)>=-1e-12 and sign*turn2D(pb,pc,p)>=-1e-12 and sign*turn2D(pc,pa,p)>=-1e-12 then
              blocked=true
              break
            end
          end
        end
        local length=(pa[1]-pc[1])^2+(pa[2]-pc[2])^2
        if not blocked and (not shortest or length<shortest) then best,shortest=j,length end
      end
    end
    if not best then return nil end
    triangles[#triangles+1]={ring[(best-2)%#ring+1],ring[best],ring[best%#ring+1]}
    table.remove(ring,best)
  end
  if #ring~=3 or sign*turn2D(points[ring[1]],points[ring[2]],points[ring[3]])<=1e-12 then return nil end
  triangles[#triangles+1]=ring
  return triangles
end

function M.faceTriangles(m,f)
  local normal,area=M.faceNormal(m,f)
  if area<1e-12 then return nil end
  local axis=1
  for k=2,3 do if abs(normal[k])>abs(normal[axis]) then axis=k end end
  local u,v=axis%3+1,(axis+1)%3+1
  local points={}
  for j,index in ipairs(f.v) do
    local p=m.verts[index]
    points[j]={p[u],p[v]}
  end
  return polygonTriangles(points,normal[axis]>=0 and 1 or -1)
end

-- Keep the face's object, winding and per-corner UV through triangulation.
function M.triangulateFaces(m, selection)
  local created,changed={},0
  for fi=1,#m.faces do
    local f=m.faces[fi]
    if selection[fi] and #f.v>3 then
      local triangles=M.faceTriangles(m,f)
      if triangles then
        changed=changed+1
        for i,corners in ipairs(triangles) do
          local face={v={},uv={},obj=f.obj,ds=f.ds}
          for j,k in ipairs(corners) do face.v[j],face.uv[j]=f.v[k],{f.uv[k][1],f.uv[k][2]} end
          local out=i==#triangles and fi or #m.faces+1
          m.faces[out]=face
          if out~=fi then created[out]=true end
        end
      end
    end
  end
  return changed,created
end

function M.fillFace(m, set, toward)
  local idx = {}
  for vi in pairs(set) do idx[#idx + 1] = vi end
  if #idx < 3 then return nil end
  local c = { 0, 0, 0 }
  for _, vi in ipairs(idx) do local p = m.verts[vi]; c[1], c[2], c[3] = c[1] + p[1], c[2] + p[2], c[3] + p[3] end
  c = { c[1] / #idx, c[2] / #idx, c[3] / #idx }
  local best, bl = nil, 0
  for i = 1, #idx do
    for j = i + 1, #idx do
      local a, b = m.verts[idx[i]], m.verts[idx[j]]
      local n = cross({ a[1] - c[1], a[2] - c[2], a[3] - c[3] }, { b[1] - c[1], b[2] - c[2], b[3] - c[3] })
      local l = dot(n, n)
      if l > bl then bl, best = l, n end
    end
  end
  if not best or bl < 1e-12 then return nil end
  local n = norm(best)
  if toward and dot(n, toward) < 0 then n = { -n[1], -n[2], -n[3] } end
  local a = m.verts[idx[1]]
  local e1 = norm({ a[1] - c[1], a[2] - c[2], a[3] - c[3] })
  local e2 = cross(n, e1)
  local ang = {}
  for _, vi in ipairs(idx) do
    local p = m.verts[vi]
    local d = { p[1] - c[1], p[2] - c[2], p[3] - c[3] }
    ang[vi] = math.atan(dot(d, e2), dot(d, e1))
  end
  table.sort(idx, function(x, y) return ang[x] < ang[y] end)
  return addPoly(m, idx, false)
end

function M.orientLikeNeighbours(m, fi)
  local f = m.faces[fi]
  local dirs = {}
  local n = #f.v
  for k = 1, n do dirs[f.v[k] .. ":" .. f.v[k % n + 1]] = true end
  local same, opp = 0, 0
  for gi, g in ipairs(m.faces) do
    if gi ~= fi then
      local gn = #g.v
      for k = 1, gn do
        local a, b = g.v[k], g.v[k % gn + 1]
        if dirs[a .. ":" .. b] then same = same + 1
        elseif dirs[b .. ":" .. a] then opp = opp + 1 end
      end
    end
  end
  if same > opp then M.flipFace(f); return true end
  return false
end

function M.flipFace(f)
  local n = #f.v
  for i = 1, floor(n / 2) do
    local j = n - i + 1
    f.v[i], f.v[j] = f.v[j], f.v[i]
    f.uv[i], f.uv[j] = f.uv[j], f.uv[i]
  end
end

function M.linkedVerts(m, vset)
  local vf = {}
  for fi, f in ipairs(m.faces) do for _, vi in ipairs(f.v) do vf[vi] = vf[vi] or {}; table.insert(vf[vi], fi) end end
  local out, stack = {}, {}
  for vi in pairs(vset) do out[vi] = true; stack[#stack + 1] = vi end
  local seenF = {}
  while #stack > 0 do
    local vi = table.remove(stack)
    for _, fi in ipairs(vf[vi] or {}) do
      if not seenF[fi] then
        seenF[fi] = true
        for _, w in ipairs(m.faces[fi].v) do
          if not out[w] then out[w] = true; stack[#stack + 1] = w end
        end
      end
    end
  end
  return out, seenF
end

function M.rotatePoint(p, c, a, ang, unrounded)
  local x, y, z = p[1] - c[1], p[2] - c[2], p[3] - c[3]
  local cs, sn = cos(ang), sin(ang)
  local d = a[1] * x + a[2] * y + a[3] * z
  local cx, cy, cz = a[2] * z - a[3] * y, a[3] * x - a[1] * z, a[1] * y - a[2] * x
  local q={c[1]+x*cs+cx*sn+a[1]*d*(1-cs),
           c[2]+y*cs+cy*sn+a[2]*d*(1-cs),
           c[3]+z*cs+cz*sn+a[3]*d*(1-cs)}
  if not unrounded then for i=1,3 do q[i]=clean(q[i]) end end
  return q
end

function M.selectionCenter(m, vset, boundingBox)
  if boundingBox then
    local lo, hi = M.bounds(m, vset)
    if lo then return {(lo[1]+hi[1])/2, (lo[2]+hi[2])/2, (lo[3]+hi[3])/2} end
    return nil
  end
  local center, count = {0, 0, 0}, 0
  for index in pairs(vset) do
    local p = m.verts[index]
    if p then
      for axis = 1, 3 do center[axis] = center[axis] + p[axis] end
      count = count + 1
    end
  end
  if count == 0 then return nil end
  for axis = 1, 3 do center[axis] = center[axis] / count end
  return center
end

function M.bounds(m, vset)
  local lo, hi = { huge, huge, huge }, { -huge, -huge, -huge }
  local any = false
  for i, p in ipairs(m.verts) do
    if not vset or vset[i] then
      any = true
      for k = 1, 3 do lo[k] = min(lo[k], p[k]); hi[k] = max(hi[k], p[k]) end
    end
  end
  if not any then return nil end
  return lo, hi
end

local function fmt(x) return string.format("%.6g", x) end

function M.serialize(m)
  local out = { "polyprite 1" }
  local used = {}
  for _, f in ipairs(m.faces) do if f.obj then used[f.obj] = true end end
  local ids = {}
  for id in pairs(used) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local name = (m.objNames and m.objNames[id] or "Object"):gsub("[\r\n]", " ")
    out[#out + 1] = "o " .. id .. " " .. name
    local p = m.objOrigins and m.objOrigins[id]
    if p then out[#out+1] = "p " .. id .. " " .. fmt(p[1]) .. " " .. fmt(p[2]) .. " " .. fmt(p[3]) end
    local frame = m.objFrames and m.objFrames[id]
    if frame then
      local line={"q",tostring(id)}
      for _,axis in ipairs(frame) do
        for _,value in ipairs(axis) do line[#line+1]=string.format("%.12g",value) end
      end
      out[#out+1]=table.concat(line," ")
    end
  end
  for _, v in ipairs(m.verts) do out[#out + 1] = "v " .. fmt(v[1]) .. " " .. fmt(v[2]) .. " " .. fmt(v[3]) end
  for _, f in ipairs(m.faces) do
    local parts = { "f", f.ds and "1" or "0", tostring(#f.v) }
    for k, vi in ipairs(f.v) do
      parts[#parts + 1] = tostring(vi); parts[#parts + 1] = fmt(f.uv[k][1]); parts[#parts + 1] = fmt(f.uv[k][2])
    end
    if f.obj then parts[#parts + 1] = tostring(f.obj) end
    out[#out + 1] = table.concat(parts, " ")
  end
  for _, e in ipairs(m.edges or {}) do out[#out + 1] = "e " .. e[1] .. " " .. e[2] end
  return table.concat(out, "\n")
end

function M.deserialize(s)
  if type(s) ~= "string" or not s:find("^polyprite") then return nil end
  local m = M.newMesh()
  for line in s:gmatch("[^\n]+") do
    local nums = {}
    for n in line:gmatch("%-?[%d%.eE%+%-]+") do nums[#nums + 1] = tonumber(n) end
    local tag = line:sub(1, 2)
    if tag == "o " then
      local id, name = line:match("^o%s+(%d+)%s*(.*)$")
      if id then m.objNames[tonumber(id)] = (name ~= "" and name) or "Object" end
    elseif tag == "p " and #nums >= 4 then
      local id=math.tointeger(nums[1])
      if id then M.setObjectOrigin(m,id,{nums[2],nums[3],nums[4]}) end
    elseif tag == "q " and #nums == 10 then
      local id=math.tointeger(nums[1])
      if id then M.setObjectFrame(m,id,{{nums[2],nums[3],nums[4]},{nums[5],nums[6],nums[7]},{nums[8],nums[9],nums[10]}}) end
    elseif tag == "v " and #nums >= 3 then
      m.verts[#m.verts + 1] = { nums[1], nums[2], nums[3] }
    elseif tag == "f " and #nums >= 2 then
      local ds, n = nums[1] == 1, math.tointeger(nums[2]) or 0
      local f = { v = {}, uv = {}, ds = ds }
      for k = 1, n do
        local b = 2 + (k - 1) * 3
        f.v[k] = math.tointeger(nums[b + 1]); f.uv[k] = { nums[b + 2] or 0, nums[b + 3] or 0 }
      end
      local obj = nums[2 + 3 * n + 1]
      if obj then f.obj = math.tointeger(obj) end
      if #f.v >= 3 then m.faces[#m.faces + 1] = f end
    elseif tag == "e " and #nums >= 2 then
      local a, b = math.tointeger(nums[1]), math.tointeger(nums[2])
      if a and b then m.edges[#m.edges + 1] = { a, b } end
    end
  end
  for _, f in ipairs(m.faces) do
    for _, vi in ipairs(f.v) do if not vi or not m.verts[vi] then return nil end end
  end
  M.cleanEdges(m)
  return m
end

function M.toOBJ(m, tw, th, mtlName, texName)
  local out = { "# Aseprite Model Maker 3D export", "mtllib " .. mtlName }
  for _, v in ipairs(m.verts) do out[#out + 1] = "v " .. fmt(v[1]) .. " " .. fmt(v[2]) .. " " .. fmt(v[3]) end

  local order = {}
  for fi in ipairs(m.faces) do order[fi] = fi end
  table.sort(order, function(a, b)
    local oa, ob = m.faces[a].obj or 0, m.faces[b].obj or 0
    if oa ~= ob then return oa < ob end
    return a < b
  end)
  for _, fi in ipairs(order) do
    local f = m.faces[fi]
    for k = 1, #f.v do out[#out + 1] = "vt " .. fmt(f.uv[k][1] / tw) .. " " .. fmt(1 - f.uv[k][2] / th) end
  end
  local t = 0
  local function faceLine(f, rev)
    local parts = { "f" }
    local n = #f.v
    for i = 1, n do
      local k = rev and (n - i + 1) or i
      parts[#parts + 1] = f.v[k] .. "/" .. (t + k)
    end
    return table.concat(parts, " ")
  end
  local cur = false
  for _, fi in ipairs(order) do
    local f = m.faces[fi]
    if f.obj ~= cur then
      cur = f.obj
      local name = (cur and m.objNames and m.objNames[cur]) or "model"
      out[#out + 1] = "o " .. name:gsub("%s", "_")
      out[#out + 1] = "usemtl tex"
    end
    out[#out + 1] = faceLine(f, false)
    if f.ds then out[#out + 1] = faceLine(f, true) end
    t = t + #f.v
  end
  if m.edges and #m.edges > 0 then
    out[#out + 1] = "o loose_edges"
    for _, e in ipairs(m.edges) do out[#out + 1] = "l " .. e[1] .. " " .. e[2] end
  end
  local mtl = "newmtl tex\nKa 1 1 1\nKd 1 1 1\nd 1\nillum 1\nmap_Kd " .. texName .. "\n"
  return table.concat(out, "\n") .. "\n", mtl
end

function M.makeCam(view, w, h, pxScale)
  pxScale = pxScale or 1
  local cam = { w = w, h = h, cx = w / 2, cy = h / 2 }
  if view.kind == "persp" then
    local cp = cos(view.pitch)
    local F = { cp * sin(view.yaw), sin(view.pitch), cp * cos(view.yaw) }

    local R = { cos(view.yaw), 0, -sin(view.yaw) }
    local U = cross(F, R)
    cam.R, cam.U, cam.F = R, U, F
    cam.pos = { view.target[1] + F[1] * view.dist, view.target[2] + F[2] * view.dist, view.target[3] + F[3] * view.dist }
    if view.ortho then
      cam.persp = false
      cam.k = h * 1.1 / view.dist
      cam.panX, cam.panY = dot(view.target, R), dot(view.target, U)
    else
      cam.persp = true
      cam.k = h * 1.1
    end
  else
    cam.R, cam.U, cam.F = view.R, view.U, view.F
    cam.k = view.zoom / pxScale
    cam.panX, cam.panY = view.panX, view.panY
  end
  return cam
end

function M.project(cam, p)
  local R, U, F = cam.R, cam.U, cam.F
  if cam.persp then
    local dx, dy, dz = p[1] - cam.pos[1], p[2] - cam.pos[2], p[3] - cam.pos[3]
    local xc = dx * R[1] + dy * R[2] + dz * R[3]
    local yc = dx * U[1] + dy * U[2] + dz * U[3]
    local zc = -(dx * F[1] + dy * F[2] + dz * F[3])
    if zc < 1e-4 then return nil, nil, nil, nil, zc end
    local q = 1 / zc
    return cam.cx + xc * q * cam.k, cam.cy - yc * q * cam.k, q, q, zc
  else
    local u = p[1] * R[1] + p[2] * R[2] + p[3] * R[3]
    local v = p[1] * U[1] + p[2] * U[2] + p[3] * U[3]
    local d = p[1] * F[1] + p[2] * F[2] + p[3] * F[3]
    return cam.cx + (u - cam.panX) * cam.k, cam.cy - (v - cam.panY) * cam.k, d, 1, d
  end
end

local function emptyRect(b)
  b.bx0, b.by0, b.bx1, b.by1 = b.w, b.h, -1, -1
end

local function sourceArray(n, v)
  local src = {}
  for i = 1, n do src[i] = v end
  return src
end

function M.newBuffer(w, h)
  local n = w * h
  local unpack = table.unpack
  local zeros, negs = sourceArray(n, 0), sourceArray(n, -huge)
  local b = { w = w, h = h, col = { unpack(zeros, 1, n) }, cdep = { unpack(negs, 1, n) }, dep = { unpack(negs, 1, n) },
    fid = { unpack(zeros, 1, n) }, cfid = { unpack(zeros, 1, n) }, ti = { unpack(zeros, 1, n) }, cti = { unpack(zeros, 1, n) } }

  b.rcn, b.rcv = {}, {}
  for y = 0, h - 1 do b.rcn[y], b.rcv[y] = 0, {} end
  emptyRect(b)
  b.ry0, b.ry1 = 0, h - 1
  return b
end

function M.clearBuffer(b)
  local col, cdep, dep, fid, cfid = b.col, b.cdep, b.dep, b.fid, b.cfid
  local W = b.w
  local x0, y0, x1, y1 = b.bx0, b.by0, b.bx1, b.by1
  if not x0 then x0, y0, x1, y1 = 0, 0, W - 1, b.h - 1 end
  if x1 >= x0 and y1 >= y0 then
    local zeros, negs = b.zeroRow, b.negRow
    if not zeros then
      zeros, negs = {}, {}
      for i = 1, W do zeros[i] = 0; negs[i] = -huge end
      b.zeroRow, b.negRow = zeros, negs
    end
    local n = x1 - x0 + 1
    local move, rcn = table.move, b.rcn
    for y = y0, y1 do
      local at = y * W + 1 + x0
      move(zeros, 1, n, at, col); move(negs, 1, n, at, cdep); move(negs, 1, n, at, dep)
      move(zeros, 1, n, at, fid); move(zeros, 1, n, at, cfid)
      rcn[y] = 0
    end
    b.ry0, b.ry1 = min(b.ry0 or y0, y0), max(b.ry1 or y1, y1)
  end
  emptyRect(b)
end

local shadeCache = {}
function M.resetShadeCache() shadeCache = {} end
local function shaded(c, level)
  if level >= 16 then return c end
  local t = shadeCache[level]
  if not t then t = {}; shadeCache[level] = t end
  local r = t[c]
  if r then return r end
  local f = level / 16
  local rr = floor((c & 255) * f)
  local gg = floor(((c >> 8) & 255) * f)
  local bb = floor(((c >> 16) & 255) * f)
  r = rr | (gg << 8) | (bb << 16) | (c & 0xff000000)
  t[c] = r
  return r
end

local function floorAt(s0, sd, qs, qdx, cmin, cmax, j)
  local u = (s0 + sd * j) / (qs + qdx * j)
  if u < cmin then u = cmin elseif u > cmax then u = cmax end
  return u // 1
end
local function texelRunEnd(s0, sd, qs, qdx, f, cmin, cmax, k, kmax)
  if k >= kmax then return kmax end
  local slope = sd * qs - s0 * qdx
  local ks
  if slope > 0 then
    local bnd = f + 1
    if bnd > cmax then return kmax end
    local den = sd - bnd * qdx
    if den == 0 then return kmax end
    ks = (bnd * qs - s0) / den
    if ks > kmax + 1 then return kmax end
    if ks < k then ks = k end
    ks = -((-ks) // 1) - 1
  elseif slope < 0 then
    if cmin >= f then return kmax end
    local den = sd - f * qdx
    if den == 0 then return kmax end
    ks = (f * qs - s0) / den
    if ks > kmax then return kmax end
    if ks < k then ks = k end
    ks = ks // 1
  else
    return kmax
  end
  local cand = ks | 0
  if cand < k then cand = k elseif cand > kmax then cand = kmax end
  while cand < kmax and floorAt(s0, sd, qs, qdx, cmin, cmax, cand + 1) == f do cand = cand + 1 end
  while cand > k and floorAt(s0, sd, qs, qdx, cmin, cmax, cand) ~= f do cand = cand - 1 end
  return cand
end

local COVER_MAX = 4

local function faceHidden(b, pts)
  local x0, x1, y0, y1, zmax = huge, -huge, huge, -huge, -huge
  for k = 1, #pts do
    local p = pts[k]
    local x, y, z = p[1], p[2], p[3]
    if x < x0 then x0 = x end
    if x > x1 then x1 = x end
    if y < y0 then y0 = y end
    if y > y1 then y1 = y end
    if z > zmax then zmax = z end
  end
  local W, H = b.w, b.h
  x0, x1 = max(0, floor(x0)), min(W - 1, ceil(x1))
  y0, y1 = max(0, floor(y0)), min(H - 1, ceil(y1))
  if x0 > x1 or y0 > y1 then return true end
  zmax = zmax + 1e-9 * (zmax < 0 and -zmax or zmax)
  local rcn, rcv = b.rcn, b.rcv
  for y = y0, y1 do
    local cv, ok = rcv[y], false
    for i = 1, rcn[y] * 4, 4 do
      local xl = cv[i]
      if xl <= x0 and cv[i + 1] >= x1 then
        local z0, dz = cv[i + 2], cv[i + 3]
        local ca, cb = z0 + dz * (x0 - xl), z0 + dz * (x1 - xl)
        if ca > zmax and cb > zmax then ok = true; break end
      end
    end
    if not ok then return false end
  end
  return true
end
local hid = {}
local function rasterTri(b, A, B, C, fid, tex, tw, th, level, solid, holes, ub)
  local x0, y0, x1, y1, x2, y2 = A[1], A[2], B[1], B[2], C[1], C[2]
  local area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
  if area > -1e-9 and area < 1e-9 then return end
  local W, H = b.w, b.h
  local minx = max(0, floor(min(x0, x1, x2)))
  local maxx = min(W - 1, ceil(max(x0, x1, x2)))
  local miny = max(0, floor(min(y0, y1, y2)))
  local maxy = min(H - 1, ceil(max(y0, y1, y2)))
  if minx > maxx or miny > maxy then return end
  local inv = 1 / area

  local w0dx, w0dy = (y1 - y2) * inv, (x2 - x1) * inv
  local w1dx, w1dy = (y2 - y0) * inv, (x0 - x2) * inv
  local w2dx = -(w0dx + w1dx)
  local px, py = minx + 0.5, miny + 0.5
  local w0r = ((x1 - px) * (y2 - py) - (x2 - px) * (y1 - py)) * inv
  local w1r = ((x2 - px) * (y0 - py) - (x0 - px) * (y2 - py)) * inv

  local z0, z1, z2 = A[3], B[3], C[3]
  local q0, q1, q2 = A[4], B[4], C[4]
  local a0, a1, a2 = A[5] * q0, B[5] * q1, C[5] * q2
  local c0, c1, c2 = A[6] * q0, B[6] * q1, C[6] * q2

  local izdx = w0dx * z0 + w1dx * z1 + w2dx * z2
  local qdx = w0dx * q0 + w1dx * q1 + w2dx * q2
  local udx = w0dx * a0 + w1dx * a1 + w2dx * a2
  local vdx = w0dx * c0 + w1dx * c1 + w2dx * c2
  local col, cdep, dep, fidb, cfid, tib, ctib = b.col, b.cdep, b.dep, b.fid, b.cfid, b.ti, b.cti
  local rcn, rcv = b.rcn, b.rcv
  local eps = -1e-7

  if minx < b.bx0 then b.bx0 = minx end
  if maxx > b.bx1 then b.bx1 = maxx end
  if miny < b.by0 then b.by0 = miny end
  if maxy > b.by1 then b.by1 = maxy end
  if not b.ry0 or miny < b.ry0 then b.ry0 = miny end
  if not b.ry1 or maxy > b.ry1 then b.ry1 = maxy end
  local ubu0, ubu1, ubv0, ubv1
  if ub then ubu0, ubu1, ubv0, ubv1 = ub[1], ub[2], ub[3], ub[4] end

  local full = level >= 16
  local stab = shadeCache[level]
  if not stab then stab = {}; shadeCache[level] = stab end
  local solidC = (not tex) and shaded(solid, level) or nil

  local runs = false
  if tex and ub then
    local uvA = (B[5] - A[5]) * (C[6] - A[6]) - (C[5] - A[5]) * (B[6] - A[6])
    if uvA < 0 then uvA = -uvA end
    local scr = area < 0 and -area or area
    runs = scr >= 16 * uvA
  end
  local span = maxx - minx
  for y = miny, maxy do
    local lo, hi = 0, span
    local w2r = 1 - w0r - w1r
    for e = 1, 3 do
      local wr, d
      if e == 1 then wr, d = w0r, w0dx elseif e == 2 then wr, d = w1r, w1dx else wr, d = w2r, w2dx end
      if d ~= 0 then
        local t = (eps - wr) / d
        if t < -1 then t = -1 elseif t > span + 1 then t = span + 1 end
        if d > 0 then
          t = -((-t) // 1) | 0
          if wr + d * (t - 1) >= eps then t = t - 1 elseif wr + d * t < eps then t = t + 1 end
          if t > lo then lo = t end
        else
          t = t // 1 | 0
          if wr + d * (t + 1) >= eps then t = t + 1 elseif wr + d * t < eps then t = t - 1 end
          if t < hi then hi = t end
        end
      elseif wr < eps then
        hi = -1
      end
    end
    if lo <= hi then
      local w0, w1 = w0r + w0dx * lo, w1r + w1dx * lo
      local w2 = 1 - w0 - w1
      local iz = w0 * z0 + w1 * z1 + w2 * z2
      local qs = w0 * q0 + w1 * q1 + w2 * q2
      local us = w0 * a0 + w1 * a1 + w2 * a2
      local vs = w0 * c0 + w1 * c1 + w2 * c2
      local row = y * W + 1
      local xs = minx + lo
      local xe = minx + hi
      local iz0 = iz

      local nh = 0
      local n, cv = rcn[y], rcv[y]
      for i = 1, n * 4, 4 do
        local xl, xr = cv[i], cv[i + 1]
        if xl <= xe and xr >= xs then
          local a, bb = xl > xs and xl or xs, xr < xe and xr or xe
          local z0, dz = cv[i + 2], cv[i + 3]
          local ca, cb = z0 + dz * (a - xl), z0 + dz * (bb - xl)
          local na, nb = iz0 + izdx * (a - xs), iz0 + izdx * (bb - xs)
          if na < ca - 1e-9 * (ca < 0 and -ca or ca) and nb < cb - 1e-9 * (cb < 0 and -cb or cb) then
            local j = nh
            while j > 0 and hid[2 * j - 1] > a do hid[2 * j + 1], hid[2 * j + 2] = hid[2 * j - 1], hid[2 * j]; j = j - 1 end
            hid[2 * j + 1], hid[2 * j + 2] = a, bb
            nh = nh + 1
          end
        end
      end
      local opaqueRun = true
      local cur = xs
      for piece = 1, nh + 1 do
      local pa, pb
      if piece <= nh then pa, pb = cur, hid[2 * piece - 1] - 1
        local he = hid[2 * piece]
        if he + 1 > cur then cur = he + 1 end
      else pa, pb = cur, xe end
      iz = iz0 + izdx * (pa - xs)
      if runs then
        local x = pa
        while x <= pb do
          while x <= pb and iz <= cdep[row + x] do x = x + 1; iz = iz + izdx end
          if x > pb then break end
          local k = x - xs
          local q = qs + qdx * k
          local uu, vv = (us + udx * k) / q, (vs + vdx * k) / q
          if uu < ubu0 then uu = ubu0 elseif uu > ubu1 then uu = ubu1 end
          if vv < ubv0 then vv = ubv0 elseif vv > ubv1 then vv = ubv1 end
          local fu, fv = uu // 1, vv // 1
          local e = texelRunEnd(us, udx, qs, qdx, fu, ubu0, ubu1, k, pb - xs)
          if e > k then e = texelRunEnd(vs, vdx, qs, qdx, fv, ubv0, ubv1, k, e) end
          local tx, ty = (fu | 0) % tw, (fv | 0) % th
          local ti = ty * tw + tx + 1
          local c = tex[ti]
          local ex = xs + e
          if c >= 0x80000000 then
            c = c | 0xff000000
            if not full then
              local sc = stab[c]
              if not sc then sc = shaded(c, level) end
              c = sc
            end
            for xx = x, ex do
              local idx = row + xx
              if iz > cdep[idx] then
                if iz > dep[idx] then
                  dep[idx] = iz
                  fidb[idx] = fid; tib[idx] = ti
                end
                cdep[idx] = iz
                col[idx] = c
                cfid[idx] = fid; ctib[idx] = ti
              end
              iz = iz + izdx
            end
          else
            if holes then c = shaded((((tx >> 1) + (ty >> 1)) & 1 == 0) and 0xff808080 or 0xffc0c0c0, level) end
            for xx = x, ex do
              local idx = row + xx
              if iz > cdep[idx] then
                if iz > dep[idx] then
                  dep[idx] = iz
                  fidb[idx] = fid; tib[idx] = ti
                end
                if holes then cdep[idx] = iz; col[idx] = c else opaqueRun = false end
              end
              iz = iz + izdx
            end
          end
          x = ex + 1
        end
      else
      for x = pa, pb do
        local idx = row + x
        if iz > cdep[idx] then
          if tex then
            local k = x - xs
            local q = qs + qdx * k
            local uu, vv = (us + udx * k) / q, (vs + vdx * k) / q
            if uu < ubu0 then uu = ubu0 elseif uu > ubu1 then uu = ubu1 end
            if vv < ubv0 then vv = ubv0 elseif vv > ubv1 then vv = ubv1 end
            local tx = (uu // 1 | 0) % tw
            local ty = (vv // 1 | 0) % th
            local ti = ty * tw + tx + 1
            if iz > dep[idx] then
              dep[idx] = iz
              fidb[idx] = fid; tib[idx] = ti
            end
            local c = tex[ti]
            if c >= 0x80000000 then
              cdep[idx] = iz
              c = c | 0xff000000
              if not full then
                local sc = stab[c]
                if not sc then sc = shaded(c, level) end
                c = sc
              end
              col[idx] = c
              cfid[idx] = fid; ctib[idx] = ti
            elseif holes then
              cdep[idx] = iz
              col[idx] = shaded((((tx >> 1) + (ty >> 1)) & 1 == 0) and 0xff808080 or 0xffc0c0c0, level)
            else
              opaqueRun = false
            end
          else
            cdep[idx] = iz
            col[idx] = solidC
            cfid[idx] = fid
            if iz > dep[idx] then dep[idx] = iz; fidb[idx] = fid end
          end
        end
        iz = iz + izdx
      end
      end
      end

      if opaqueRun and n < COVER_MAX and xe - xs >= 7 then
        local i = n * 4 + 1
        cv[i], cv[i + 1], cv[i + 2], cv[i + 3] = xs, xe, iz0, izdx
        rcn[y] = n + 1
      end
    end
    w0r, w1r = w0r + w0dy, w1r + w1dy
  end
end

local LIGHT = norm({ 0.45, 0.8, 0.55 })

local NEAR = 0.02
local function facePoints(cam, f, verts, P)
  local near = NEAR
  local poly = {}
  local clipNeeded = false
  for k, vi in ipairs(f.v) do
    local pp = P[vi]
    if cam.persp and pp[5] < near then clipNeeded = true end
    poly[k] = pp
  end
  local pts
  if clipNeeded then
    local cs = {}
    for k, vi in ipairs(f.v) do
      local p = verts[vi]
      local dx, dy, dz = p[1] - cam.pos[1], p[2] - cam.pos[2], p[3] - cam.pos[3]
      cs[k] = { dot({ dx, dy, dz }, cam.R), dot({ dx, dy, dz }, cam.U), -dot({ dx, dy, dz }, cam.F), f.uv[k][1], f.uv[k][2] }
    end
    local out = {}
    local cnt = #cs
    for k = 1, cnt do
      local a, c = cs[k], cs[k % cnt + 1]
      local ain, cin = a[3] >= near, c[3] >= near
      if ain then out[#out + 1] = a end
      if ain ~= cin then
        local t = (near - a[3]) / (c[3] - a[3])
        out[#out + 1] = { a[1] + (c[1] - a[1]) * t, a[2] + (c[2] - a[2]) * t, near,
          a[4] + (c[4] - a[4]) * t, a[5] + (c[5] - a[5]) * t }
      end
    end
    pts = {}
    for k, c in ipairs(out) do
      local q = 1 / c[3]
      pts[k] = { cam.cx + c[1] * q * cam.k, cam.cy - c[2] * q * cam.k, q, q, c[4], c[5] }
    end
  else
    pts = {}
    for k, pp in ipairs(poly) do
      if not pp[1] then pts = nil; break end
      pts[k] = { pp[1], pp[2], pp[3], pp[4], f.uv[k][1], f.uv[k][2] }
    end
  end
  if not pts or #pts < 3 then return nil end
  local u0, u1, v0, v1 = huge, -huge, huge, -huge
  for _, t in ipairs(f.uv) do
    u0, u1, v0, v1 = min(u0, t[1]), max(u1, t[1]), min(v0, t[2]), max(v1, t[2])
  end

  return pts, { u0, max(u0, u1 - 1e-4), v0, max(v0, v1 - 1e-4) }
end

local TX_CNT, TX_START, TX_PIX = {}, {}, {}
function M.retexture(b, tex, list, n)
  local tdata, tw, th = tex.data, tex.w, tex.h
  local nt = tw * th
  if b.txGen ~= b.gen or b.txN ~= nt then
    local cnt, start, pix = TX_CNT, TX_START, TX_PIX
    for t = 1, nt + 1 do cnt[t] = 0 end
    local W, cfid, cti = b.w, b.cfid, b.cti
    local x0, x1, y0, y1 = b.bx0, b.bx1, b.by0, b.by1
    if x0 and x1 >= x0 then
      for y = y0, y1 do
        local row = y * W + 1
        for i = row + x0, row + x1 do
          if cfid[i] > 0 then local t = cti[i]; cnt[t] = cnt[t] + 1 end
        end
      end
    end
    local acc = 1
    for t = 1, nt + 1 do start[t] = acc; acc = acc + cnt[t]; cnt[t] = start[t] end
    if x0 and x1 >= x0 then
      for y = y0, y1 do
        local row = y * W + 1
        for i = row + x0, row + x1 do
          if cfid[i] > 0 then local t = cti[i]; pix[cnt[t]] = i; cnt[t] = cnt[t] + 1 end
        end
      end
    end
    b.txGen, b.txN = b.gen, nt
  end
  local start, pix = TX_START, TX_PIX
  local col, cfid, flev, W = b.col, b.cfid, b.flev, b.w

  local total = 0
  for k = 1, n do
    local t = list[k]
    if t >= 1 and t <= nt and tdata[t] >= 0x80000000 then total = total + start[t + 1] - start[t] end
  end
  local strips = b.strips
  local direct = strips and total <= 6000 and not (b.ry0 and b.ry1)
  local rowsPer = strips and (strips[1].y1 - strips[1].y0 + 1)
  local ry0, ry1 = b.ry0, b.ry1
  local done = 0
  for k = 1, n do
    local t = list[k]
    if t >= 1 and t <= nt then
      local c = tdata[t]
      if c >= 0x80000000 then
        c = c | 0xff000000
        for j = start[t], start[t + 1] - 1 do
          local i = pix[j]
          local lv = flev[cfid[i]] or 16
          local cc = lv >= 16 and c or shaded(c, lv)
          col[i] = cc
          local y = (i - 1) // W
          if direct then
            local sp = strips[y // rowsPer + 1]
            sp.img:drawPixel(i - 1 - y * W, y - sp.y0, cc)
          else
            if not ry0 or y < ry0 then ry0 = y end
            if not ry1 or y > ry1 then ry1 = y end
          end
          done = done + 1
        end
      end
    end
  end
  b.ry0, b.ry1 = ry0, ry1
  return done
end

function M.render(m, cam, b, tex, opts)
  b.gen = (b.gen or 0) + 1
  local flev = b.flev
  if not flev then flev = {}; b.flev = flev end
  opts = opts or {}
  M.clearBuffer(b)
  local verts = m.verts
  local P = {}
  for i, p in ipairs(verts) do
    local sx, sy, iz, q, zc = M.project(cam, p)
    P[i] = { sx, sy, iz, q, zc }
  end
  local tdata, tw, th = tex and tex.data, tex and tex.w, tex and tex.h
  local solid = opts.solid or 0xffb0b0b0
  b.retexOK = tdata ~= nil and not opts.holes

  local order, faces = {}, m.faces
  for fi, f in ipairs(faces) do
    local n = M.faceNormal(m, f)
    local p0 = verts[f.v[1]]
    local facing
    if cam.persp then
      facing = n[1] * (cam.pos[1] - p0[1]) + n[2] * (cam.pos[2] - p0[2]) + n[3] * (cam.pos[3] - p0[3])
    else
      facing = dot(n, cam.F)
    end
    if facing > 1e-9 or f.ds or opts.backfaces then
      local z = cam.persp and -huge or huge
      for _, vi in ipairs(f.v) do
        local d = P[vi][5]
        if cam.persp then d = -d end
        if d > z or z == huge then z = d end
      end
      order[#order + 1] = { fi, n, facing, (facing > 1e-9) and 1 or 0, z }
    end
  end
  table.sort(order, function(a, c)
    if a[4] ~= c[4] then return a[4] > c[4] end
    if a[5] ~= c[5] then return a[5] > c[5] end
    return a[1] < c[1]
  end)
  for _, rec in ipairs(order) do
    local fi, n, facing = rec[1], rec[2], rec[3]
    local f = faces[fi]
    do
      local inside = facing <= 1e-9 and not f.ds
      if facing <= 1e-9 then n = { -n[1], -n[2], -n[3] } end
      local level = 16
      if opts.shading ~= false then
        local l = dot(n, LIGHT)
        level = floor(16 * (0.62 + 0.38 * max(0, l)) + 0.5)
        if level > 16 then level = 16 end
      end
      if inside then level = floor(level * 0.75 + 0.5) end
      if opts.darken and opts.darken[fi] then level = floor(level * 0.72 + 0.5) end
      flev[fi] = level
      local pts, ub = facePoints(cam, f, verts, P)

      if pts and not faceHidden(b, pts) then
        local triangles
        if #pts>3 then
          local positive,negative=false,false
          for i=1,#pts do
            local turn=turn2D(pts[i],pts[i%#pts+1],pts[(i+1)%#pts+1])
            positive,negative=positive or turn>1e-9,negative or turn< -1e-9
            if positive and negative then triangles=polygonTriangles(pts); break end
          end
        end
        if triangles then
          for _,tri in ipairs(triangles) do
            rasterTri(b,pts[tri[1]],pts[tri[2]],pts[tri[3]],fi,tdata,tw,th,level,solid,opts.holes,ub)
          end
        else
          for k=2,#pts-1 do
            rasterTri(b,pts[1],pts[k],pts[k+1],fi,tdata,tw,th,level,solid,opts.holes,ub)
          end
        end
      end
    end
  end
end

function M.darkenEdges(b, k)
  local x0, y0, x1, y1 = b.bx0, b.by0, b.bx1, b.by1
  if not x0 or x1 < x0 then return end
  local W, H = b.w, b.h
  local fid, col = b.fid, b.col
  for y = y0, y1 do
    local row = y * W
    for x = x0, x1 do
      local i = row + x + 1
      local f = fid[i]
      if f > 0 then
        local edge = (x + 1 < W and fid[i + 1] ~= f) or (y + 1 < H and fid[i + W] ~= f)
          or (x > 0 and fid[i - 1] == 0) or (y > 0 and fid[i - W] == 0)
        local c = col[i]
        if edge and c ~= 0 then
          col[i] = (((c & 255) * k) >> 8) | (((((c >> 8) & 255) * k) >> 8) << 8)
            | (((((c >> 16) & 255) * k) >> 8) << 16) | (c & 0xff000000)
        end
      end
    end
  end
end

function M.drawLooseEdges(m, cam, b, k, bg)
  local edges = m.edges
  if not edges or #edges == 0 then return 0 end
  local W, H = b.w, b.h
  local col, cdep = b.col, b.cdep
  local V = m.verts
  local drawn = 0
  for _, e in ipairs(edges) do
    local A, B = V[e[1]], V[e[2]]
    if A and B then
      if cam.persp then
        local _, _, _, _, za = M.project(cam, A)
        local _, _, _, _, zb = M.project(cam, B)
        local near = 1e-3
        if za < near and zb < near then A = nil
        elseif za < near or zb < near then
          local t = (near - za) / (zb - za)
          local C = { A[1] + (B[1] - A[1]) * t, A[2] + (B[2] - A[2]) * t, A[3] + (B[3] - A[3]) * t }
          if za < near then A = C else B = C end
        end
      end
      if A then
        local x1, y1, iz1 = M.project(cam, A)
        local x2, y2, iz2 = M.project(cam, B)
        if x1 and x2 then
          local steps = max(1, ceil(max(abs(x2 - x1), abs(y2 - y1))))
          for i = 0, steps do
            local t = i / steps
            local x, y = floor(x1 + (x2 - x1) * t), floor(y1 + (y2 - y1) * t)
            if x >= 0 and y >= 0 and x < W and y < H then
              local iz = iz1 + (iz2 - iz1) * t
              local idx = y * W + x + 1
              local d = cdep[idx]
              local tol = cam.persp and iz * 0.01 or 0.01
              if iz + tol >= d then
                local c = col[idx]
                if d == -huge or c == 0 then
                  col[idx] = bg
                else
                  col[idx] = (((c & 255) * k) >> 8) | (((((c >> 8) & 255) * k) >> 8) << 8)
                    | (((((c >> 16) & 255) * k) >> 8) << 16) | (c & 0xff000000)
                end
                drawn = drawn + 1

                if x < b.bx0 then b.bx0 = x end
                if x > b.bx1 then b.bx1 = x end
                if y < b.by0 then b.by0 = y end
                if y > b.by1 then b.by1 = y end
                if not b.ry0 or y < b.ry0 then b.ry0 = y end
                if not b.ry1 or y > b.ry1 then b.ry1 = y end
              end
            end
          end
        end
      end
    end
  end
  return drawn
end

local STRIP_BYTES = 14 * 1024
function M.updateStrips(b)
  local w, h, col = b.w, b.h, b.col
  local strips = b.strips
  if not strips then
    strips = {}
    local rows = max(1, floor(STRIP_BYTES / (w * 4)))
    for y0 = 0, h - 1, rows do
      local y1 = min(h - 1, y0 + rows - 1)
      strips[#strips + 1] = { y0 = y0, y1 = y1, img = Image(w, y1 - y0 + 1, ColorMode.RGB) }
    end
    b.strips, b.stripFmt = strips, {}
    b.ry0, b.ry1 = 0, h - 1
  end
  local d0, d1 = b.ry0, b.ry1
  if not d0 then return strips end
  local unpack, pack = table.unpack, string.pack
  for _, st in ipairs(strips) do
    if st.y1 >= d0 and st.y0 <= d1 then
      local n = (st.y1 - st.y0 + 1) * w
      local fmt = b.stripFmt[n]
      if not fmt then fmt = "<" .. string.rep("I4", n); b.stripFmt[n] = fmt end
      local first = st.y0 * w + 1
      local ok = pcall(function() st.img.bytes = pack(fmt, unpack(col, first, first + n - 1)) end)
      if not ok then
        for y = st.y0, st.y1 do
          for x = 0, w - 1 do st.img:drawPixel(x, y - st.y0, col[y * w + x + 1]) end
        end
      end
    end
  end
  b.ry0, b.ry1 = nil, nil
  return strips
end

function M.bufferToImage(b, img)
  local w, h, col = b.w, b.h, b.col
  local ok = pcall(function()
    local rows = b.rowBytes
    local y0, y1 = b.ry0, b.ry1
    if not rows then rows = {}; b.rowBytes = rows; y0, y1 = 0, h - 1 end
    local fmt = "<" .. string.rep("I4", w)
    local unpack, pack = table.unpack, string.pack
    if y0 and y1 then
      for y = max(0, y0), min(h - 1, y1) do rows[y + 1] = pack(fmt, unpack(col, y * w + 1, y * w + w)) end
    end
    b.ry0, b.ry1 = nil, nil
    img.bytes = table.concat(rows, "", 1, h)
  end)
  if not ok then
    for y = 0, h - 1 do
      for x = 0, w - 1 do img:drawPixel(x, y, col[y * w + x + 1]) end
    end
  end
  return img
end

function M.imageToData(img)
  local w, h = img.width, img.height
  local data = {}
  local ok = pcall(function()
    local s = img.bytes
    local unpack = string.unpack
    local fmt = "<" .. string.rep("I4", w)
    local pos = 1
    for y = 0, h - 1 do
      local row = { unpack(fmt, s, pos) }
      pos = row[w + 1]
      local base = y * w
      for x = 1, w do data[base + x] = row[x] end
    end
  end)
  if not ok then
    for it in img:pixels() do data[it.y * w + it.x + 1] = it() end
  end
  return data
end

function M.checkerTexture(w, h)
  local data = {}
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local c = (((x >> 3) + (y >> 3)) % 2 == 0) and 0xffc8c8c8 or 0xff8a8a8a
      data[y * w + x + 1] = c
    end
  end
  return { w = w, h = h, data = data }
end

return M
