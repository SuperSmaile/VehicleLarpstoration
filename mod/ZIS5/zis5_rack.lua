-- Держатель лопаты на ЗИС-5 (все модификации и остов): брошенную рядом настоящую лопату игры (ShovelParent_C)
-- мод кладёт в зажимы на левом борту и крепит к машине. Снять — обычным E (игра сама снимает с машины).
-- Вешает только хост (в кооперативе он владелец предметов), гостю положение приходит синхронизацией предметов
-- кооп-мода. Лопату в руках не трогаем: у своего игрока — pawn.ItemInHand, у гостя кооп-мод держит её на хосте
-- с выключенной физикой (брошенная/лежащая лопата физику симулирует).
local R = _G.ZIS5Rack or {}
_G.ZIS5Rack = R
R.socket = {x = -62.0, y = -114.5, z = 132.0}   -- assets/zis5/sockets.json (см от начала машины, оси UE)
R.radius = 70                                  -- см: лопата ближе — вешаем
R.period = 0.25                                -- с между проверками

local function valid(o) return o ~= nil and o:IsValid() end
local function live(a)
  if not valid(a) then return false end
  local ok, dying = pcall(function() return a:IsActorBeingDestroyed() end)
  if ok and dying then return false end
  local l = a:K2_GetActorLocation()
  return math.abs(l.X) + math.abs(l.Y) > 1      -- удалённые игрой актёры до сборки мусора стоят в (0,0,0)
end
local function isHost() return ZNet.isHost() end
local function KML() return StaticFindObject("/Script/Engine.Default__KismetMathLibrary") end

-- машины с держателем
function R.cars()
  local out = {}
  for _, cls in ipairs({"PlayerCarParent_C", "ZIS5Wreck_C"}) do
    for _, a in ipairs(FindAllOf(cls) or {}) do
      if live(a) and a:GetClass():GetFName():ToString():sub(1, 4) == "ZIS5" then out[#out + 1] = a end
    end
  end
  return out
end

local function socketWorld(car)
  local l = car:K2_GetActorLocation()
  local f, r, u = car:GetActorForwardVector(), car:GetActorRightVector(), car:GetActorUpVector()
  local s = R.socket
  return {X = l.X + f.X * s.x + r.X * s.y + u.X * s.z, Y = l.Y + f.Y * s.x + r.Y * s.y + u.Y * s.z,
          Z = l.Z + f.Z * s.x + r.Z * s.y + u.Z * s.z}, f, r, u
end

local function neg(v) return {X = -v.X, Y = -v.Y, Z = -v.Z} end
local function cross(a, b) return {X = a.Y * b.Z - a.Z * b.Y, Y = a.Z * b.X - a.X * b.Z, Z = a.X * b.Y - a.Y * b.X} end
local function dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end

-- положить лопату в зажимы: длинная ось — вдоль машины, ширина полотна — вертикально, плоской стороной к борту
function R.hang(shovel, car)
  local mesh = shovel.RootMesh
  local b = mesh.StaticMesh:GetBounds()
  local sc = mesh.RelativeScale3D
  local ext = {b.BoxExtent.X * sc.X, b.BoxExtent.Y * sc.Y, b.BoxExtent.Z * sc.Z}
  local org = {b.Origin.X * sc.X, b.Origin.Y * sc.Y, b.Origin.Z * sc.Z}
  local idx = {1, 2, 3}
  table.sort(idx, function(i, j) return ext[i] > ext[j] end)
  local sw, f, r, u = socketWorld(car)
  local dir = {}
  dir[idx[1]] = f; dir[idx[2]] = u; dir[idx[3]] = r
  if dot(cross(dir[1], dir[2]), dir[3]) < 0 then dir[idx[3]] = neg(r) end   -- без зеркала
  local rot = KML():MakeRotationFromAxes(dir[1], dir[2], dir[3])
  local off = {X = 0, Y = 0, Z = 0}
  for i = 1, 3 do off.X = off.X + dir[i].X * org[i]; off.Y = off.Y + dir[i].Y * org[i]; off.Z = off.Z + dir[i].Z * org[i] end
  pcall(function() mesh:SetSimulatePhysics(false) end)
  shovel:K2_SetActorLocationAndRotation({X = sw.X - off.X, Y = sw.Y - off.Y, Z = sw.Z - off.Z}, rot, false, {}, true)
  shovel:K2_AttachToActor(car, FName("None"), 1, 1, 1, false)   -- KeepWorld
  log(string.format("rack: %s hung on %s", shovel:GetClass():GetFName():ToString(), car:GetClass():GetFName():ToString()))
end

-- предметы в руках: у игры — pawn.ItemInHand (на хосте видно у всех пешек)
local function heldSet()
  local held = {}
  for _, pawn in ipairs(FindAllOf("OstaPlayerCharacter_C") or {}) do
    if valid(pawn) then
      local ok, h = pcall(function() return pawn.ItemInHand end)
      if ok and valid(h) then held[h:GetFullName()] = true end
    end
  end
  return held
end

function R.step()
  if not isHost() then return end
  local now = os.clock()
  if R.last and now - R.last < R.period then return end
  R.last = now
  local cars = R.cars(); if #cars == 0 then return end
  local shovels = FindAllOf("ShovelParent_C") or {}
  local held = heldSet()
  for _, car in ipairs(cars) do
    local sw = socketWorld(car)
    local taken = false
    for _, sh in ipairs(shovels) do
      if live(sh) then
        local p = sh:GetAttachParentActor()
        if valid(p) and p:GetFullName() == car:GetFullName() then taken = true end
      end
    end
    if not taken then
      for _, sh in ipairs(shovels) do
        -- на поясе лопата прикреплена к игроку, в руках — на физической ручке (ItemInHand)
        local phys = false   -- IsSimulatingPhysics требует имя кости; запасной путь — флаг тела
        if not pcall(function() phys = sh.RootMesh:IsSimulatingPhysics(FName("None")) end) then
          pcall(function() phys = sh.RootMesh.BodyInstance.bSimulatePhysics end)
        end
        if live(sh) and phys and not valid(sh:GetAttachParentActor()) and not held[sh:GetFullName()] then
          local l = sh:K2_GetActorLocation()
          if (l.X - sw.X) ^ 2 + (l.Y - sw.Y) ^ 2 + (l.Z - sw.Z) ^ 2 < R.radius ^ 2 then
            local ok, err = pcall(R.hang, sh, car)
            if not ok then log("rack: hang failed " .. tostring(err)) end
            break
          end
        end
      end
    end
  end
end

if not R.loop then
  R.loop = LoopInGameThreadAfterFrames(5, function()
    local ok, err = pcall(R.step)
    if not ok and not R.errShown then R.errShown = true; log("zis5_rack error: " .. tostring(err)) end
  end)
end
log("zis5_rack on")
return R
