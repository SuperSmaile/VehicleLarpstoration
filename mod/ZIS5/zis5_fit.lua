-- Hands-on work with a ZIS-5 wreck (stage 3).
--   Part in hand (E) and looking at a wreck: a green ghost of the part sits on its mount point, with a hint at the bottom;
--   R installs it (the game drops the part from your hands, the host installs it like Install, same for host and guest).
--   Empty hands and looking at an installed part: hold R to take it off (host, V.act "remove"); it drops nearby
--   keeping its condition (rusty or clean). No removing while something still hangs on it (plugs sit on the head, etc).
-- R is free in both the game and the co-op mod (Default__InputSettings: E/Q/F/C/B/1/2/Tab/LAlt/LCtrl/LShift/Space).
local V = _G.ZWrecks
local F = _G.ZFit or {}
_G.ZFit = F
F.key, F.reach, F.holdTime, F.cone = "R", 320, 1.0, 0.86

local function valid(o) return o ~= nil and o ~= false and o:IsValid() end   -- false sneaks in from "a and b" chains
local COMP, CLS = {}, {}
for k, info in pairs(V.PARTS) do
  for i, c in ipairs(info.comps) do COMP[c] = {k = k, i = i} end
  CLS[info.cls:match("([^%.]+)$")] = k
end

-- ===== ghost: green material on the hidden mount point component =====
local function ghostMat(world)
  if valid(F.mat) then return F.mat end
  local P = "/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"
  local base = StaticFindObject(P)
  if not valid(base) then pcall(function() LoadAsset(P) end); base = StaticFindObject(P) end
  if not valid(base) then return nil end
  local KML = StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary")
  local ok, mi = pcall(function() return KML:CreateDynamicMaterialInstance(world, base, FName("None"), 0) end)
  if not (ok and valid(mi)) then return nil end
  pcall(function() mi:SetVectorParameterValue(FName("Color"), {R = 0.2, G = 0.95, B = 0.3, A = 1}) end)
  F.mat = mi
  return mi
end
local function clearGhost()
  local g = F.ghost; F.ghost = nil
  if not g then return end
  local e, a = V.list[g.id], V.actors[g.id]
  if e and valid(a) and alive(a) then pcall(V.applyLook, e, a) end
end
local function showGhost(id, comp, world)
  if F.ghost and F.ghost.comp == comp then return end
  clearGhost()
  local m = ghostMat(world)
  pcall(function()
    comp:SetVisibility(true, false)
    if m then for i = 0, comp:GetNumMaterials() - 1 do comp:SetMaterial(i, m) end end
  end)
  F.ghost = {id = id, comp = comp}
end

-- ===== hint at the bottom of the screen =====
local function ucls(n) return StaticFindObject("/Script/UMG." .. n) end
local function buildHint(p)
  local WBL = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
  local uw = WBL:Create(p, ucls("UserWidget"), p)
  local tree = uw.WidgetTree
  local canvas = StaticConstructObject(ucls("CanvasPanel"), tree); tree.RootWidget = canvas
  local bg = StaticConstructObject(ucls("Border"), tree)
  bg:SetBrushColor({R = 0, G = 0, B = 0, A = 0.55})
  pcall(function() bg:SetPadding({Left = 18, Top = 8, Right = 18, Bottom = 8}) end)
  local tb = StaticConstructObject(ucls("TextBlock"), tree)
  local f = StaticFindObject("/Game/Fonts/SimplexSans-Regular_Font.SimplexSans-Regular_Font")
  if valid(f) then pcall(function() tb.Font.FontObject = f; tb.Font.Size = 22 end) end
  tb:SetColorAndOpacity({SpecifiedColor = {R = 1, G = 1, B = 1, A = 1}, ColorUseRule = 0})
  pcall(function() tb:SetJustification(1) end)
  bg:SetContent(tb)
  local s = canvas:AddChildToCanvas(bg)
  pcall(function()
    s:SetAnchors({Minimum = {X = 0.5, Y = 1}, Maximum = {X = 0.5, Y = 1}})
    s:SetAlignment({X = 0.5, Y = 1}); s:SetAutoSize(true); s:SetPosition({X = 0, Y = -120})
  end)
  uw:AddToViewport(40)
  F.ui = {w = uw, bg = bg, t = tb, shown = nil}
end
local function hint(p, s)
  if not (F.ui and valid(F.ui.w)) then if not s then return end; buildHint(p) end
  if F.ui.shown == s then return end
  F.ui.shown = s
  pcall(function()
    if s then F.ui.t:SetText(FText(s)); F.ui.bg:SetVisibility(4) else F.ui.bg:SetVisibility(1) end
  end)
end

-- ===== what we're looking at =====
local KS = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
-- part center by its bounds (a part mesh origin isn't always in the middle)
local function compCenter(comp)
  local o, ex = {}, {}
  pcall(function() KS:GetComponentBounds(comp, o, ex, {}) end)
  if type(o.X) == "number" and (o.X ~= 0 or o.Y ~= 0) then return {X = o.X, Y = o.Y, Z = o.Z} end
  return comp:K2_GetComponentLocation()
end
F.compCenter = compCenter
-- part in hand: mount point of the next copy on the nearest wreck we're looking at
local function fitTarget(k, cl, fw)
  local best, bs
  for id, a in pairs(V.actors) do
    local e = V.list[id]
    if e and e.state == "wreck" and valid(a) and alive(a) and V.has(e, k) and (e.have[k] or 0) < V.PARTS[k].n then
      local comp = a[V.PARTS[k].comps[(e.have[k] or 0) + 1]]
      if valid(comp) then
        local l = compCenter(comp)
        local dx, dy, dz = l.X - cl.X, l.Y - cl.Y, l.Z - cl.Z
        local d = math.sqrt(dx * dx + dy * dy + dz * dz)
        local c = (dx * fw.X + dy * fw.Y + dz * fw.Z) / math.max(d, 1)
        if d < F.reach and c > F.cone and (not bs or c > bs) then best, bs = {id = id, e = e, comp = comp}, c end
      end
    end
  end
  return best
end
-- empty hands: the installed part we're looking at. Part_* components have no collision (the ray hits the wreck
-- body), so we pick by geometry: the part center closest to the line of sight, within its bounds
local function lookPart(p, pawn, cl, fw)
  local best, bs
  for id, a in pairs(V.actors) do
    local e = V.list[id]
    if e and e.state == "wreck" and valid(a) and alive(a) then
      local al = a:K2_GetActorLocation()
      if (al.X - cl.X) ^ 2 + (al.Y - cl.Y) ^ 2 < (F.reach + 450) ^ 2 then
        for k, info in pairs(V.PARTS) do
          for i = 1, (V.has(e, k) and e.have[k] or 0) do
            local comp = a[info.comps[i]]
            if valid(comp) and comp:IsVisible() then
              local o, ex = {}, {}
              pcall(function() KS:GetComponentBounds(comp, o, ex, {}) end)
              if type(o.X) == "number" then
                local dx, dy, dz = o.X - cl.X, o.Y - cl.Y, o.Z - cl.Z
                local t = dx * fw.X + dy * fw.Y + dz * fw.Z
                if t > 0 and t < F.reach then
                  local px, py, pz = dx - fw.X * t, dy - fw.Y * t, dz - fw.Z * t
                  local r = math.max(12, math.min(ex.X, ex.Y, ex.Z) * 0.5 + math.max(ex.X, ex.Y, ex.Z) * 0.5)
                  local score = math.sqrt(px * px + py * py + pz * pz) / r
                  -- the "last" part of a type comes off first: we aim at copy i and remove the top one
                  if score < 1 and (not bs or score < bs) then best, bs = {id = id, e = e, k = k}, score end
                end
              end
            end
          end
        end
      end
    end
  end
  return best
end

-- ===== BTR-152 doors and tarp (components RearDoor, CabDoorL/R, Tarp, TarpRolled) =====
-- We don't poll the car (see above about cars being respawned): just a view ray every 200 ms; on the hit component
-- we read the name and RelativeRotation (a memory read). The ray only hits things with collision: Tarp is
-- the stretched tarp, TarpRolled the rolled one (the hidden one has collision off). State isn't saved: after a map
-- change doors are shut and the tarp is up. Co-op: vdoor|class|x|y|1/0|door and vtarp|class|x|y|1/0, the host applies and
-- broadcasts, the car is found by class and position. Cab doors hang on CabDoorLHinge/RHinge (the hinge axis leans
-- with the side), the leaf itself turns on Yaw; the open angle comes from assets/btr152/cab_doors.json (make_btr152.py).
F.doorReach = 260
F.DOORS = {RearDoor = {yaw = -100, txt = "the rear door"}, RearDoorL = {yaw = 100, txt = "the rear door"}, CabDoorL = {yaw = -75, txt = "the door"},
           CabDoorR = {yaw = 75, txt = "the door"}}
local LOOK = {Tarp = true, TarpRolled = true}
for n in pairs(F.DOORS) do LOOK[n] = true end
local function doorOpen(comp) local ok, y = pcall(function() return comp.RelativeRotation.Yaw end); return ok and math.abs(y or 0) > 30 end
local function swingDoor(comp, name, open)
  local from = 0; pcall(function() from = comp.RelativeRotation.Yaw end)
  local to = open and F.DOORS[name].yaw or 0
  for i = 1, 6 do
    ExecuteInGameThreadWithDelay(i * 50, function()
      if not (valid(comp) and alive(comp)) then return end
      pcall(function() comp:K2_SetRelativeRotation({Pitch = 0, Yaw = from + (to - from) * i / 6, Roll = 0}, false, {}, false) end)
    end)
  end
end
local function setTarp(car, on)
  for name, show in pairs({Tarp = on, TarpRolled = not on}) do
    local c = car[name]
    if valid(c) then
      pcall(function() c:SetVisibility(show, false) end)
      -- fabric: holds items and the view ray but not the player (the tarp's convex collision is a solid block over the compartment)
      pcall(function() c:SetCollisionProfileName(FName(show and "IgnoreOnlyPawn" or "NoCollision"), true) end)
    end
  end
end
local function carByPlace(cls, x, y)
  local best, bd
  for _, a in ipairs(FindAllOf(cls) or {}) do
    if valid(a) and alive(a) then
      local l = a:K2_GetActorLocation(); local d = (l.X - x) ^ 2 + (l.Y - y) ^ 2
      if d < 300 ^ 2 and (not bd or d < bd) then best, bd = a, d end
    end
  end
  return best
end
ZNet.on("vdoor", function(m)
  local car = carByPlace(m[4], tonumber(m[5]) or 0, tonumber(m[6]) or 0)
  local dn = F.DOORS[m[8] or ""] and m[8] or "RearDoor"      -- no name (older version) means the rear one
  local comp = car and car[dn]
  if valid(comp) and doorOpen(comp) ~= (m[7] == "1") then swingDoor(comp, dn, m[7] == "1") end
  if ZNet.isHost() then ZNet.broadcast(table.concat({"vdoor", m[4], m[5], m[6], m[7], dn}, "|")) end
end)
ZNet.on("vtarp", function(m)
  local car = carByPlace(m[4], tonumber(m[5]) or 0, tonumber(m[6]) or 0)
  if valid(car) then setTarp(car, m[7] == "1") end
  if ZNet.isHost() then ZNet.broadcast(table.concat({"vtarp", m[4], m[5], m[6], m[7]}, "|")) end
end)
local function lookComp(p, pawn, cl, fw)
  local hit, clear = {}, {R = 0, G = 0, B = 0, A = 0}
  local e = {X = cl.X + fw.X * F.doorReach, Y = cl.Y + fw.Y * F.doorReach, Z = cl.Z + fw.Z * F.doorReach}
  pcall(function() KS:LineTraceSingle(p:GetWorld(), cl, e, 0, true, {pawn}, 0, hit, true, clear, clear, 0) end)
  local comp, name
  if hit.bBlockingHit ~= true then return nil end        -- a miss: leave the empty weak component pointer alone
  pcall(function()
    local c = hit.Component; if c and c.Get then c = c:Get() end
    if valid(c) then local n = c:GetFName():ToString(); if LOOK[n] then comp, name = c, n end end
  end)
  return comp, name
end
function F.doorStep(p, pawn, cl, fw, pressed)
  local now = os.clock()
  if pressed or not F.doorAt or now - F.doorAt > 0.2 then F.doorAt = now; F.door, F.doorName = lookComp(p, pawn, cl, fw) end
  local comp, name = F.door, F.doorName
  if not (valid(comp) and alive(comp)) then F.door = nil; return false end
  local door = F.DOORS[name]
  local open = door and doorOpen(comp)
  if door then hint(p, (open and "[R]  Close " or "[R]  Open ") .. door.txt)
  elseif name == "Tarp" then hint(p, "[R]  Take off the tarp")
  else hint(p, "[R]  Put on the tarp") end
  if pressed then
    local car = comp:GetOwner()
    if valid(car) then
      local l = car:K2_GetActorLocation()
      local head = {car:GetClass():GetFName():ToString(), math.floor(l.X), math.floor(l.Y)}
      if door then
        swingDoor(comp, name, not open)             -- ours right away; the host applies it (already open means nothing to do) and broadcasts
        ZNet.send(table.concat({"vdoor", head[1], head[2], head[3], open and "0" or "1", name}, "|"))
      else
        local on = name == "TarpRolled"
        setTarp(car, on); F.door = nil
        ZNet.send(table.concat({"vtarp", head[1], head[2], head[3], on and "1" or "0"}, "|"))
      end
    end
  end
  return true
end

-- ===== loop =====
function F.step()
  local p = pc(); local pawn = p and p.Pawn
  if not (valid(pawn) and alive(pawn)) then return end
  local wk = worldKey(p:GetWorld())
  if F.world ~= wk then F.world = wk; F.ui = nil; F.mat = nil; F.ghost = nil; F.hold = nil end
  if V.open then clearGhost(); hint(p, nil); return end
  local down = false; pcall(function() down = p:IsInputKeyDown({KeyName = FName(F.key)}) end)
  local pressed = down and not F.wasDown; F.wasDown = down
  -- the host's answer to the last action, for a couple of seconds
  if F.waitResult and V.lastResult and V.lastResult ~= F.waitResult.before then F.msg, F.msgAt, F.waitResult = V.lastResult, os.clock(), nil end
  local cam = pawn.FirstPersonCamera
  if not valid(cam) then return end   -- in the main menu the pawn isn't a game character
  local cl, fw = cam:K2_GetComponentLocation(), cam:GetForwardVector()
  local held = pawn.ItemInHand
  local k = valid(held) and alive(held) and CLS[held:GetClass():GetFName():ToString()]
  if k then
    F.hold = nil
    local t = fitTarget(k, cl, fw)
    if not t then clearGhost(); hint(p, F.msg and os.clock() - F.msgAt < 3 and F.msg or nil); return end
    local label = V.PARTS[k].label
    if not V.mounted(t.e, k) then
      clearGhost(); hint(p, label .. ": install the " .. V.PARTS[V.PARTS[k].needs].label:lower() .. " first"); return
    end
    showGhost(t.id, t.comp, p:GetWorld())
    if held.BeyondRepair == true then hint(p, label .. " is broken - repair it at the repair table first"); return end
    hint(p, "[R]  Install: " .. label .. ((held.MetalsRestored == false) and "  (rusty)" or ""))
    if pressed then
      pcall(function() pawn:DropItemInHand() end)
      local id = t.id
      F.waitResult = {before = V.lastResult}
      ExecuteInGameThreadWithDelay(350, function() pcall(V.request, "install", id) end)
      clearGhost()
    end
    return
  end
  clearGhost()
  local t = (not valid(held)) and lookPart(p, pawn, cl, fw)
  -- your own ZIS-5 at home -> onto the stand. We never touch the cars themselves (the game and the co-op mod respawn them in the lot,
  -- and calling a method on a car being deleted froze the game): which ZIS-5 comes from GameInstance.CurrentCar, where it stands from
  -- PlayerCarSpawn_C (a static level actor; the car sits exactly on it)
  -- BTR rear door: the view ray hit the RearDoor component, R opens or closes it
  if not t and not valid(held) and F.doorStep(p, pawn, cl, fw, pressed) then return end
  if not t and not valid(held) and not _G.ZFIT_NOCAR and ZNet.isHost() then
    local g = FindFirstOf("OstaGameInstance_C")
    local home = false; pcall(function() home = GS():GetCurrentLevelName(p, true):ToString() == "Home" end)
    local mb = home and valid(g) and V.BODY_BY_ID[g.CurrentCar]
    local sp = mb and FindFirstOf("PlayerCarSpawn_C")
    local carName = mb and V.MODELS[mb.model].name or ""
    if valid(sp) then
      local l = sp:K2_GetActorLocation(); l = {X = l.X, Y = l.Y, Z = l.Z + 120}
      local dx, dy, dz = l.X - cl.X, l.Y - cl.Y, l.Z - cl.Z
      local d = math.sqrt(dx * dx + dy * dy + dz * dz)
      if d < 600 and (dx * fw.X + dy * fw.Y + dz * fw.Z) / d > 0.6 then
        if down then
          F.hold = (F.hold and F.hold.car) and F.hold or {car = true, t0 = os.clock()}
          local f = (os.clock() - F.hold.t0) / (F.holdTime * 1.5)
          if f >= 1 then
            F.hold = nil; F.waitResult = {before = V.lastResult}; pcall(V.request, "tostand", 0)
          else hint(p, string.format("Putting the %s on the stand  %d%%", carName, math.floor(f * 100))) end
        else F.hold = nil; hint(p, "[Hold R]  Put the " .. carName .. " on the stand") end
        return
      end
    end
  end
  if not t then F.hold = nil; hint(p, F.msg and os.clock() - F.msgAt < 3 and F.msg or nil); return end
  local label = V.PARTS[t.k].label
  if down then
    F.hold = (F.hold and F.hold.id == t.id and F.hold.k == t.k) and F.hold or {id = t.id, k = t.k, t0 = os.clock()}
    local f = (os.clock() - F.hold.t0) / F.holdTime
    if f >= 1 then
      F.hold = nil; F.wasDown = true
      F.waitResult = {before = V.lastResult}
      pcall(V.request, "remove", t.id, t.k)
      hint(p, "Removing " .. label .. "...")
    else
      hint(p, string.format("Removing %s  %d%%", label, math.floor(f * 100)))
    end
  else
    F.hold = nil
    hint(p, "[Hold R]  Remove: " .. label .. ((V.condOf(t.e, t.k):sub(-1) == "r") and "  (rusty)" or ""))
  end
end

if not F.loop then
  F.loop = LoopInGameThreadWithDelay(50, function()
    local ok, err = pcall(F.step)
    if not ok and not F.errShown then F.errShown = true; log("zis5_fit error: " .. tostring(err)) end
  end)
end
log("zis5_fit on")
return F
