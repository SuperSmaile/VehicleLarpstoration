-- Mod assets from the LogicMods/ZIS5Assets pak (/Game/Mods/ZIS5Assets), save ids and vehicles.
-- 1) Loading: UE4SS LoadAsset can't see them (it asks the game's Asset Registry), so we do what BPModLoaderMod does:
--    AssetRegistryHelpers.GetAsset({PackageName, AssetName}).
-- 2) Saving: the game stores an item as a class number (OstaFunctionLibrary.ItemToID / IDToItem) and the player car
--    as a number too (GetVehicles). Our classes get our own numbers; post-hooks only rewrite the answer for those
--    numbers, so they get along with the same hooks in other mods (LARP-Together: headset 990001).
-- 3) Classes stay loaded (GameInstance.ReferencedObjects): otherwise GC drops them on a map change, and a
--    synchronous load inside the IDToItem hook in the middle of a level load freezes the game.
-- Never change these numbers after release, they end up in save files.
local A = _G.ZAssets or {}
_G.ZAssets = A
local R = "/Game/Mods/ZIS5Assets/"
local function item(cls) return R .. "Items/" .. cls .. "." .. cls .. "_C" end
A.items = {
  [990011] = item("ZIS5Engine"), [990012] = item("ZIS5Radiator"), [990013] = item("ZIS5HoodL"), [990014] = item("ZIS5Wheel"),
  [990015] = item("ZIS5HoodR"), [990016] = item("ZIS5Headlamp"), [990017] = item("ZIS5FenderL"), [990018] = item("ZIS5FenderR"),
  [990019] = item("ZIS5Bumper"),
  -- the engine, piece by piece (the block is 990011)
  [990020] = item("ZIS5Head"), [990021] = item("ZIS5Manifold"), [990022] = item("ZIS5Carburetor"), [990023] = item("ZIS5FuelPump"),
  [990024] = item("ZIS5Distributor"), [990025] = item("ZIS5SparkPlug"), [990026] = item("ZIS5Generator"), [990027] = item("ZIS5Starter"),
  [990028] = item("ZIS5Fan"), [990029] = item("ZIS5OilFilter"), [990030] = item("ZIS5Gearbox"),
  [990031] = item("ZIS5Book"),
  -- BTR-152: its own body parts (the engine is shared with the ZIS-5)
  [990032] = item("BTR152Wheel"), [990033] = item("BTR152Hood"), [990034] = item("BTR152Grille"), [990035] = item("BTR152Bumper"),
  [990036] = item("BTR152Headlamp"),   -- "Soviet Trucks" field guide (identifies spare parts, zis5_book.lua)
}
local V = R .. "Vehicles/"
A.vehicles = {   -- number (GameInstance.CurrentCar / OwnedCars) -> class
  [990101] = V .. "ZIS5.ZIS5_C",                       -- flatbed
  [990102] = V .. "ZIS5Tanker.ZIS5Tanker_C",           -- fuel tanker
  [990103] = V .. "ZIS5Fire.ZIS5Fire_C",               -- PMZ fire engine
  [990104] = V .. "ZIS5AA.ZIS5AA_C",                   -- with an AA gun
  [990105] = V .. "ZIS5Searchlight.ZIS5Searchlight_C", -- searchlight truck
  [990106] = V .. "ZIS5Kitchen.ZIS5Kitchen_C",         -- with a field kitchen
  [990111] = V .. "BTR152.BTR152_C",                   -- BTR-152 (open top)
  [990112] = V .. "BTR152A.BTR152A_C",                 -- BTR-152A (anti-aircraft, ZPTU-2)
}
A.vehAlias = {[990113] = 990111}   -- retired variants -> stand-in (see the GetVehicles hook)
A.extra = {V .. "ZIS5Wreck.ZIS5Wreck_C", V .. "BTR152Wreck.BTR152Wreck_C"}
-- cargo bed for hauling stuff on trips (co-op mod): cm from the car origin in its own axes, x0,x1,y,z0,z1.
-- Handed to the co-op mod via the shared variable carbox:<class path>; the tanker and the fire engine have no open bed.
A.carBox = {
  [V .. "ZIS5.ZIS5_C"] = "-355,-17,105,105,200", [V .. "ZIS5AA.ZIS5AA_C"] = "-355,-17,105,105,200",
  [V .. "ZIS5Searchlight.ZIS5Searchlight_C"] = "-355,-17,105,105,200", [V .. "ZIS5Kitchen.ZIS5Kitchen_C"] = "-355,-17,105,105,200",
  [V .. "ZIS5Tanker.ZIS5Tanker_C"] = "0,0,0,0,0", [V .. "ZIS5Fire.ZIS5Fire_C"] = "0,0,0,0,0",
  [V .. "BTR152.BTR152_C"] = "-295,40,105,120,200", [V .. "BTR152A.BTR152A_C"] = "-295,40,105,120,200",   -- troop compartment
}
A.byPath, A.vehByPath = {}, {}
for id, p in pairs(A.items) do A.byPath[p] = id end
for id, p in pairs(A.vehicles) do A.vehByPath[p] = id end
for p, b in pairs(A.carBox) do pcall(function() ModRef:SetSharedVariable("carbox:" .. p, b) end) end

local ARH
function A.load(path)   -- "/Game/X/Y.Y_C" -> UObject or nil
  local o = StaticFindObject(path)
  if o and o:IsValid() then return o end
  ARH = ARH or StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers")
  local pkg, name = path:match("^(.-)%.([^%.]+)$")
  if not (ARH and pkg) then return nil end
  local ok, r = pcall(function() return ARH:GetAsset({PackageName = FName(pkg), AssetName = FName(name)}) end)
  if ok and r and r:IsValid() then return r end
  return nil
end

local function classPath(c) return (c:GetFullName():gsub("^%S+%s+", "")) end
function A.idOf(cls)
  if not (cls and cls.IsValid and cls:IsValid()) then return nil end
  local ok, p = pcall(classPath, cls)
  return ok and A.byPath[p] or nil
end

local LIB = "/Game/OstaFunctionLibrary.OstaFunctionLibrary_C"
local function hook()
  if A.hooked then return true end
  if not (StaticFindObject(LIB) and StaticFindObject(LIB):IsValid()) then return false end
  local ok1 = pcall(RegisterHook, LIB .. ":ItemToID", function(ctx, item, wc, wc2, out)
    local id = A.idOf(item:get())
    if id then out:set(id) end
  end)
  -- load NOTHING inside the hook (see point 3): the classes are already loaded
  local ok2 = pcall(RegisterHook, LIB .. ":IDToItem", function(ctx, idp, wc, wc2, out)
    local p = A.items[idp:get()]
    if p then
      local c = StaticFindObject(p)
      if c and c:IsValid() then out:set(c) else log("assets: class not loaded for save id " .. tostring(idp:get())) end
    end
  end)
  local ok3 = pcall(RegisterHook, LIB .. ":GetVehicles", function(ctx, idp, vp, wc, vout, idout)
    -- a mod car number that no longer exists (retired variant, save from another version): the game crashes without a class,
    -- so we hand it a stand-in: 990113 (BTR-152K) -> BTR-152, any other 9901xx -> ZIS-5
    local id = idp:get()
    local p = A.vehicles[id] or A.vehicles[A.vehAlias[id] or 0]
    if not p and type(id) == "number" and id >= 990100 and id < 990200 then p = A.vehicles[990101] end
    if p then
      local c = StaticFindObject(p)
      if c and c:IsValid() then vout:set(c) else log("assets: vehicle class not loaded for id " .. tostring(idp:get())) end
    end
    local v = vp:get()
    if v and v.IsValid and v:IsValid() then
      local ok, cp = pcall(classPath, v)
      local vid = ok and A.vehByPath[cp]
      if vid then idout:set(vid) end
    end
  end)
  A.hooked = ok1 and ok2 and ok3
  log("assets: save id hooks " .. tostring(ok1) .. "/" .. tostring(ok2) .. "/" .. tostring(ok3))
  return true
end

local function keepAlive(o)
  local gi = FindFirstOf("GameInstance")
  if not (gi and gi:IsValid()) then return false end
  local arr = gi.ReferencedObjects
  for i = 1, #arr do local e = arr[i]; if e and e:IsValid() and e:GetFullName() == o:GetFullName() then return true end end
  arr[#arr + 1] = o
  return true
end
function A.preload()
  local n, miss = 0, 0
  local all = {}
  for _, p in pairs(A.items) do all[#all + 1] = p end
  for _, p in pairs(A.vehicles) do all[#all + 1] = p end
  for _, p in ipairs(A.extra) do all[#all + 1] = p end
  for _, p in ipairs(all) do
    local c = A.load(p)
    if c then n = n + 1; pcall(keepAlive, c) else miss = miss + 1 end
  end
  if miss > 0 then log("assets: " .. miss .. " class(es) not found - is LogicMods/ZIS5Assets.pak installed?") end
  return n
end

if not A.loop then
  A.loop = LoopInGameThreadWithDelay(1000, function()
    if A.ready then return end
    local ok, done = pcall(hook)
    if ok and done then
      A.ready = true
      log("assets: " .. A.preload() .. " class(es) loaded from ZIS5Assets pak")
    end
  end)
end
log("zis5_assets on")
return A
