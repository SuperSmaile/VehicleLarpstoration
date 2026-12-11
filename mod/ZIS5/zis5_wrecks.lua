-- ZIS-5 and BTR-152 wrecks (Vehicle Larpstoration): wrecks lie on the maps (ZIS5Wreck_C, BTR152Wreck_C; model is e.model,
-- V.MODELS) with body and engine broken down into parts (the engine is shared between models), spare parts
-- buried nearby. E/F on a wreck opens the menu: install parts, tow, call a tow truck, make it your car, exhibit,
-- sell. The registry lives with the host in vehicles_slot<N>.txt (mod folder). In co-op (LARP-Together) the host broadcasts
-- the state and guests send requests, all through zis5_net (the co-op mod bridge).
-- The host is the authority: registry in vehicles_slot<N>.txt, broadcasts state; guests send requests.
--   vset|id|level|x|y|z|yaw|buried|<parts in model order, comma-separated>|towed|state|flags   state (host -> all); flags: z = needs ground height, l = bury the parts, B = BTR-152
--   vdel|id                                                                   wreck gone (assembled or sold)
--   vget                                                                      guest: send me everything
--   vreq|id|action                                                            guest: install/tow/evac/car/exhibit/sell
--   vok|delta|text   vfail|text                                               host's answer to whoever asked
-- A wreck is a StaticInteractable_C child: E on it calls Interacted (hooked below) -> menu.
-- Installing parts: drop them next to the wreck (within 4 m) and press Install, same for host and guest.
local N = _G.ZNet
local V = _G.ZWrecks or {}
_G.ZWrecks = V

local MODS = "/Game/Mods/ZIS5Assets/"
V.WRECK = MODS .. "Vehicles/ZIS5Wreck.ZIS5Wreck_C"
V.PARTS = {
  engine   = {cls = MODS .. "Items/ZIS5Engine.ZIS5Engine_C", n = 1, label = "Engine block", comps = {"Part_engine"}},
  radiator = {cls = MODS .. "Items/ZIS5Radiator.ZIS5Radiator_C", n = 1, label = "Radiator", comps = {"Part_radiator"}},
  hood_L   = {cls = MODS .. "Items/ZIS5HoodL.ZIS5HoodL_C", n = 1, label = "Hood half, left", comps = {"Part_hood_L"}},
  hood_R   = {cls = MODS .. "Items/ZIS5HoodR.ZIS5HoodR_C", n = 1, label = "Hood half, right", comps = {"Part_hood_R"}},
  headlamp = {cls = MODS .. "Items/ZIS5Headlamp.ZIS5Headlamp_C", n = 2, label = "Headlamps", comps = {"Part_headlamp_L", "Part_headlamp_R"}},
  fender_L = {cls = MODS .. "Items/ZIS5FenderL.ZIS5FenderL_C", n = 1, label = "Fender, left", comps = {"Part_fender_L"}},
  fender_R = {cls = MODS .. "Items/ZIS5FenderR.ZIS5FenderR_C", n = 1, label = "Fender, right", comps = {"Part_fender_R"}},
  bumper   = {cls = MODS .. "Items/ZIS5Bumper.ZIS5Bumper_C", n = 1, label = "Bumper", comps = {"Part_bumper"}},
  wheel    = {cls = MODS .. "Items/ZIS5Wheel.ZIS5Wheel_C", n = 6, label = "Wheels",
              comps = {"Part_wheel_FL", "Part_wheel_FR", "Part_wheel_RLo", "Part_wheel_RRo", "Part_wheel_RLi", "Part_wheel_RRi"}},
}
local function ep(cls, label, n, comps, needs)
  return {cls = MODS .. "Items/" .. cls .. "." .. cls .. "_C", n = n, label = label, comps = comps, needs = needs, engine = true}
end
V.PARTS.eng_head        = ep("ZIS5Head", "Cylinder head", 1, {"Part_eng_head"}, "engine")
V.PARTS.eng_plug        = ep("ZIS5SparkPlug", "Spark plugs", 6, {"Part_eng_plug_1", "Part_eng_plug_2", "Part_eng_plug_3",
                            "Part_eng_plug_4", "Part_eng_plug_5", "Part_eng_plug_6"}, "eng_head")
V.PARTS.eng_manifold    = ep("ZIS5Manifold", "Manifold", 1, {"Part_eng_manifold"}, "engine")
V.PARTS.eng_carb        = ep("ZIS5Carburetor", "Carburetor", 1, {"Part_eng_carb"}, "eng_manifold")
V.PARTS.eng_fuelpump    = ep("ZIS5FuelPump", "Fuel pump", 1, {"Part_eng_fuelpump"}, "engine")
V.PARTS.eng_distributor = ep("ZIS5Distributor", "Distributor", 1, {"Part_eng_distributor"}, "engine")
V.PARTS.eng_generator   = ep("ZIS5Generator", "Generator", 1, {"Part_eng_generator"}, "engine")
V.PARTS.eng_starter     = ep("ZIS5Starter", "Starter", 1, {"Part_eng_starter"}, "engine")
V.PARTS.eng_fan         = ep("ZIS5Fan", "Fan and water pump", 1, {"Part_eng_fan"}, "engine")
V.PARTS.eng_oilfilter   = ep("ZIS5OilFilter", "Oil filter", 1, {"Part_eng_oilfilter"}, "engine")
V.PARTS.eng_gearbox     = ep("ZIS5Gearbox", "Gearbox", 1, {"Part_eng_gearbox"}, "engine")
V.ORDER = {"engine", "radiator", "hood_L", "hood_R", "headlamp", "fender_L", "fender_R", "bumper", "wheel",
  "eng_head", "eng_plug", "eng_manifold", "eng_carb", "eng_fuelpump", "eng_distributor", "eng_generator", "eng_starter",
  "eng_fan", "eng_oilfilter", "eng_gearbox"}
-- BTR-152: its own body parts (Part_b_*); the engine with its add-ons and the radiator are shared with the ZIS-5 (same items)
local function bp(cls, label, n, comps, needs)
  return {cls = MODS .. "Items/" .. cls .. "." .. cls .. "_C", n = n, label = label, comps = comps, needs = needs}
end
V.PARTS.b_hood   = bp("BTR152Hood", "Armored hood", 1, {"Part_b_hood"})
V.PARTS.b_grille = bp("BTR152Grille", "Radiator armor", 1, {"Part_b_grille"}, "radiator")
V.PARTS.b_bumper = bp("BTR152Bumper", "Bumper", 1, {"Part_b_bumper"})
V.PARTS.b_lamp   = bp("BTR152Headlamp", "Headlamps", 4, {"Part_b_lamp_1", "Part_b_lamp_2", "Part_b_lamp_3", "Part_b_lamp_4"})
V.PARTS.b_wheel  = bp("BTR152Wheel", "Wheels", 6, {"Part_b_wheel_1", "Part_b_wheel_2", "Part_b_wheel_3", "Part_b_wheel_4",
  "Part_b_wheel_5", "Part_b_wheel_6"})
V.ORDER_BTR = {"engine", "radiator", "b_hood", "b_grille", "b_bumper", "b_lamp", "b_wheel",
  "eng_head", "eng_plug", "eng_manifold", "eng_carb", "eng_fuelpump", "eng_distributor", "eng_generator", "eng_starter",
  "eng_fan", "eng_oilfilter", "eng_gearbox"}
-- every part type (order of menu rows, registry counters and the book)
V.ALL = {}
do local seen = {}; for _, o in ipairs({V.ORDER, V.ORDER_BTR}) do for _, k in ipairs(o) do if not seen[k] then seen[k] = true; V.ALL[#V.ALL + 1] = k end end end end
-- value of an installed part when selling the wreck (cents)
V.PART_VALUE = {engine = 100000, radiator = 40000, hood_L = 15000, hood_R = 15000, headlamp = 5000, fender_L = 15000,
  fender_R = 15000, bumper = 6000, wheel = 12000, eng_head = 20000, eng_plug = 500, eng_manifold = 10000, eng_carb = 8000,
  eng_fuelpump = 4000, eng_distributor = 5000, eng_generator = 10000, eng_starter = 10000, eng_fan = 5000,
  eng_oilfilter = 3000, eng_gearbox = 40000,
  b_hood = 40000, b_grille = 25000, b_bumper = 8000, b_lamp = 4000, b_wheel = 15000}
-- a part is only present if whatever it mounts on is present too
local function mounted(e, k)
  local need = V.PARTS[k].needs
  if not need then return true end
  return (e.have[need] or 0) >= V.PARTS[need].n and mounted(e, need)
end
V.mounted = mounted
V.CAR_ID = 990101                                   -- assembled ZIS-5 (flatbed), ZAssets.vehicles
V.CAR_MESH = MODS .. "Meshes/SM_ZIS5.SM_ZIS5"       -- what the exhibit looks like
V.evacPrice = 25000                                 -- tow truck, cents (250 EUR)
V.sellWreck = 150000                                -- sell the wreck as is (each part adds a bonus)
V.sellDone = 900000                                 -- sell an assembled one
V.reach = 650                                       -- cm: any further and the menu closes
V.partRadius = 400                                  -- parts "next to the wreck"
V.towRadius = 2500                                  -- your own car this close can tow it
V.dropZ = -21                                       -- a wreck without wheels sits down on its brake drums
V.home = {level = "Home", x = 4120, y = 3380, yaw = -90}   -- spot in the yard (next to the player car lot)
V.spots = {Pine = {{x = -4300, y = -3900, yaw = 35}}}      -- where the first wrecks lay (before 1.1; new ones are random)

-- ===== work stand and bodies =====
-- work stand at home: an assembled ZIS-5 goes here (hold R while looking at your car at home) to strip it, swap parts
-- and the body; "Make it my car" gives you the car with the chosen body. The spot is flat, 8 m from the wreck spot (stand_probe)
V.standSpot = {level = "Home", x = 4120, y = 2580, yaw = -90}
V.BODIES = {   -- order = menu order; id is the car number (ZAssets.vehicles), price is the body price (cents), mats are the differences
  {k = "cargo", cls = "ZIS5", id = 990101, label = "Cargo bed", price = 0},
  {k = "tanker", cls = "ZIS5Tanker", id = 990102, label = "Fuel tanker", price = 180000},
  {k = "fire", cls = "ZIS5Fire", id = 990103, label = "Fire engine", price = 220000,
   mats = {Body = "RedPaint", Trim = "Black", Rim = "RedPaint", Wood = "FurnitureWood2", Shell = "LightMetal"},
   -- parts on the stand (slot names can't be read from Lua, so we go by the source material): body parts get paint, wheels get rims too
   partMats = {OliveGreen = "RedPaint"}, wheelMats = {OliveGreen = "RedPaint", DarkGrayPaint = "RedPaint"}},
  {k = "aa", cls = "ZIS5AA", id = 990104, label = "AA gun 72-K", price = 350000},
  {k = "searchlight", cls = "ZIS5Searchlight", id = 990105, label = "Searchlight", price = 250000},
  {k = "kitchen", cls = "ZIS5Kitchen", id = 990106, label = "Field kitchen", price = 150000},
  -- BTR-152: open top with a removable tarp, plus the anti-aircraft BTR-152A (ZPTU-2)
  {k = "btr", model = "btr", cls = "BTR152", id = 990111, label = "Open, with tarp", price = 0},
  {k = "btra", model = "btr", cls = "BTR152A", id = 990112, label = "AA mount ZPTU-2", price = 450000},
}
V.BODY, V.BODY_BY_ID = {}, {}
for i, b in ipairs(V.BODIES) do b.i = i; b.model = b.model or "zis5"; V.BODY[b.k] = b; V.BODY_BY_ID[b.id] = b end
local BODY_FLAG = {tanker = "T", fire = "F", aa = "A", searchlight = "L", kitchen = "K", btra = "Y"}
V.OWNED0 = {cargo = true, btr = true}   -- each model's first body is free
V.owned = V.owned or {cargo = true, btr = true}   -- bought bodies (line b| in the registry)

-- ===== vehicle models =====
-- order is the model's parts; wheel is the wheel type (without wheels the wreck sits on its drums: dropZ); def is the default body;
-- doors are the wreck's door components (they rust along with it)
V.MODELS = {
  zis5 = {k = "zis5", name = "ZIS-5", wreck = V.WRECK, order = V.ORDER, wheel = "wheel", dropZ = -21, def = "cargo",
          sellWreck = 150000, sellDone = 900000, flag = ""},
  btr = {k = "btr", name = "BTR-152", wreck = MODS .. "Vehicles/BTR152Wreck.BTR152Wreck_C", order = V.ORDER_BTR, wheel = "b_wheel",
         dropZ = -31, def = "btr", sellWreck = 250000, sellDone = 1500000, flag = "B",
         doors = {"RearDoor", "RearDoorL", "CabDoorL", "CabDoorR"}},
}
V.WRECK_CLASS = {ZIS5Wreck_C = "zis5", BTR152Wreck_C = "btr"}
for _, m in pairs(V.MODELS) do
  m.has = {}; for _, k in ipairs(m.order) do m.has[k] = true end
  m.bodies = {}; for _, b in ipairs(V.BODIES) do if b.model == m.k then m.bodies[#m.bodies + 1] = b end end
end
local function MD(e) return V.MODELS[e and e.model or "zis5"] or V.MODELS.zis5 end
local function has(e, k) return MD(e).has[k] == true end
local function bodyOf(e) return V.BODY[e.body or ""] or V.BODY[MD(e).def] end
V.MD, V.has, V.bodyOf = MD, has, bodyOf

-- ===== balance =====
V.wreckLevel = "Pine"           -- where wrecks turn up (a random spot in the map's dig field)
V.chance, V.pityStep = 0.30, 0.20   -- after sleep: chance of a new wreck; every sleep without one adds pityStep
V.expire = 5                    -- an unfound wreck vanishes after this many sleeps
V.findRadius = 2500             -- get closer than this and the wreck counts as found (it won't vanish anymore)
-- chance that a part (each copy) is still on the wreck
V.ON = {engine = 0.75, radiator = 0.45, hood_L = 0.4, hood_R = 0.4, headlamp = 0.3, fender_L = 0.5, fender_R = 0.5,
  bumper = 0.4, wheel = 0.55, eng_head = 0.5, eng_plug = 0.3, eng_manifold = 0.5, eng_carb = 0.3, eng_fuelpump = 0.3,
  eng_distributor = 0.3, eng_generator = 0.35, eng_starter = 0.4, eng_fan = 0.4, eng_oilfilter = 0.35, eng_gearbox = 0.55,
  b_hood = 0.6, b_grille = 0.5, b_bumper = 0.45, b_lamp = 0.3, b_wheel = 0.5}
V.btrChance = 0.35              -- a new wreck is a BTR-152 (otherwise a ZIS-5)
V.TIER = {near = 0.50, far = 0.30}  -- missing parts: near / far and deep; the rest is not on this field at all (away)
V.NEAR = {r0 = 600, r1 = 2000, depth = 30}      -- near: 6-20 m, 30 cm deep (3 digs)
V.FAR = {r0 = 2000, r1 = 4500, depth = 55}      -- far: 20-45 m, 55 cm deep (6 digs, harder for the detector to hear)
V.awayChance = 0.35             -- after sleep every "missing" part may turn up: on another field or at the market
V.awayLevels = {"Aspen", "Fair", "Birch", "Market"}
V.salePrice = 1.6               -- at the market it costs more than the part price, but it's clean and whole
V.BROKEN = 0.25                 -- a dug-up part is broken (BeyondRepair: fix it on the game's workbench); otherwise rusty
V.RUSTY = 0.6                   -- a rusty part's share of the car condition (clean is 1)

V.list = V.list or {}      -- id -> entry
V.actors = V.actors or {}  -- id -> actor (on this side)
V.lootDone = V.lootDone or {}   -- id -> parts already buried on this visit to the field (reset on map change)

local function valid(o) return o ~= nil and o ~= false and o:IsValid() end
local function gi() return FindFirstOf("OstaGameInstance_C") end
local function eur(c) c = math.floor(c + 0.5); return string.format("%d,%02d EUR", c // 100, c % 100) end
local function level()
  local p = pc(); if not p then return "" end
  local ok, s = pcall(function() return GS():GetCurrentLevelName(p, true):ToString() end)
  return ok and s or ""
end
local function classPath(a) return (a:GetClass():GetFullName():gsub("^%S+%s+", "")) end
-- the player car: the one closest to PlayerCarSpawn_C (maps can hold other cars, say ones for sale);
-- "ghosts" at (0,0) are how the game parks spare actors
local function carOf()
  local sp = FindFirstOf("PlayerCarSpawn_C")
  local p = pc()
  local ref = (sp and sp:IsValid()) and sp:K2_GetActorLocation() or (p and p.Pawn and p.Pawn:IsValid() and p.Pawn:K2_GetActorLocation())
  local best, bd
  for _, c in ipairs(FindAllOf("PlayerCarParent_C") or {}) do
    if alive(c) then
      local l = c:K2_GetActorLocation()
      if math.abs(l.X) + math.abs(l.Y) > 100 then
        local d = ref and ((l.X - ref.X) ^ 2 + (l.Y - ref.Y) ^ 2) or 0
        if not bd or d < bd then best, bd = c, d end
      end
    end
  end
  return best
end
V.carOf = carOf

-- ===== state =====
-- condition of installed parts: one char per copy, r = rusty, g = clean (e.have[k] = string length)
local function condOf(e, k)
  local c, n = (e.cond and e.cond[k]) or "", e.have[k] or 0
  if #c < n then c = c .. string.rep("r", n - #c) elseif #c > n then c = c:sub(1, n) end
  return c
end
local function putPart(e, k, ch)
  e.cond = e.cond or {}; e.cond[k] = condOf(e, k) .. ch; e.have[k] = #e.cond[k]
end
local function takePart(e, k)
  local c = condOf(e, k); if c == "" then return nil end
  e.cond = e.cond or {}; e.cond[k] = c:sub(1, -2); e.have[k] = #e.cond[k]
  return c:sub(-1)
end
V.condOf, V.putPart, V.takePart = condOf, putPart, takePart
-- car condition 0..1: clean part is 1, rusty is V.RUSTY, missing is 0
function V.condition(e)
  local s, n = 0, 0
  for _, k in ipairs(MD(e).order) do
    local c = condOf(e, k)
    for i = 1, V.PARTS[k].n do
      local ch = c:sub(i, i); n = n + 1
      s = s + ((ch == "g") and 1 or (ch == "r") and V.RUSTY or 0)
    end
  end
  return n > 0 and s / n or 0
end
-- in the registry: "0" means none, otherwise a condition string ("rrg"); old records hold a number (all rusty)
local function partsStr(e)
  local t = {}
  for _, k in ipairs(MD(e).order) do local c = condOf(e, k); t[#t + 1] = (c == "") and "0" or c end
  return table.concat(t, ",")
end
-- part counters by type: "engine:1;wheel:3"
local function countsStr(t)
  local o = {}
  for _, k in ipairs(V.ALL) do if t and (t[k] or 0) > 0 then o[#o + 1] = k .. ":" .. t[k] end end
  return table.concat(o, ";")
end
local function countsOf(s)
  if not s or s == "" then return nil end
  local t = {}
  for k, n in s:gmatch("([%w_]+):(%d+)") do t[k] = tonumber(n) end
  return t
end
-- full is for the file: also the find spot (the field where the parts are buried) and the "on field" / "rebury" counters;
-- the network version (vset) skips them, guests don't need them
local function encode(e, full)
  local t = {e.id, e.level, math.floor(e.x), math.floor(e.y), math.floor(e.z), math.floor(e.yaw), math.floor(e.buried or 0),
    partsStr(e), e.towed and 1 or 0, e.state or "wreck",
    (e.needZ and "z" or "") .. (e.needLoot and "l" or "") .. (e.hidden and "u" or "") .. (e.needSpot and "s" or "") .. (e.stand and "S" or "") .. (BODY_FLAG[e.body or ""] or "") .. MD(e).flag}
  if full then
    t[#t + 1] = e.lootLevel or ""
    t[#t + 1] = e.lootLevel and math.floor(e.lootX or e.x) or ""; t[#t + 1] = e.lootLevel and math.floor(e.lootY or e.y) or ""
    t[#t + 1] = countsStr(e.field); t[#t + 1] = countsStr(e.rebury)
    t[#t + 1] = e.age or 0; t[#t + 1] = countsStr(e.far); t[#t + 1] = countsStr(e.away)
  end
  return table.concat(t, "|")
end
local function decode(f, i)   -- f is the fields, i is the id index
  local e = {id = tonumber(f[i]), level = f[i + 1], x = tonumber(f[i + 2]), y = tonumber(f[i + 3]), z = tonumber(f[i + 4]),
    yaw = tonumber(f[i + 5]), buried = tonumber(f[i + 6]) or 0, have = {}, towed = f[i + 8] == "1", state = f[i + 9] or "wreck"}
  local fl = f[i + 10] or ""
  e.model = fl:find("B", 1, true) and "btr" or "zis5"
  if fl:find("z", 1, true) then e.needZ = true end
  if fl:find("l", 1, true) then e.needLoot = true end
  if fl:find("u", 1, true) then e.hidden = true end
  if fl:find("s", 1, true) then e.needSpot = true end
  if fl:find("S", 1, true) then e.stand = true end
  for bk, ch in pairs(BODY_FLAG) do if fl:find(ch, 1, true) then e.body = bk end end
  local k = 1
  e.cond = {}
  for v in (f[i + 7] or ""):gmatch("[^,]+") do
    local key = MD(e).order[k]
    if key then
      if v:match("^%d+$") then e.have[key] = tonumber(v); e.cond[key] = string.rep("r", e.have[key])
      else e.cond[key] = v; e.have[key] = #v end
    end
    k = k + 1
  end
  if (f[i + 11] or "") ~= "" then e.lootLevel = f[i + 11]; e.lootX = tonumber(f[i + 12]); e.lootY = tonumber(f[i + 13]) end
  e.field, e.rebury = countsOf(f[i + 14]), countsOf(f[i + 15])
  e.age, e.far, e.away = tonumber(f[i + 16] or "") or 0, countsOf(f[i + 17]), countsOf(f[i + 18])
  return e
end
-- find field: where this wreck's parts are buried (old records use the find spot, and a wreck towed home uses Pine)
local function lootOrigin(e)
  if e.lootLevel then return e.lootLevel, e.lootX or e.x, e.lootY or e.y end
  if e.level ~= "Home" then return e.level, e.x, e.y end
  local s = V.spots.Pine[1]; return "Pine", s.x, s.y           -- in 1.0 wrecks only turned up there
end
V.lootOrigin = lootOrigin
local function file()
  local slot = 1; local g = gi(); if g and g.CurrentSave and g.CurrentSave > 0 then slot = g.CurrentSave end
  return MODDIR .. "vehicles_slot" .. slot .. ".txt", slot
end
function V.save()
  local f = io.open(file(), "w"); if not f then return end
  f:write("next|" .. (V.nextId or 1) .. "\n")
  f:write("g|" .. (V.pity or 0) .. "\n")
  for _, e in pairs(V.list) do f:write(encode(e, true) .. "\n") end
  -- "missing" parts that turned up elsewhere: x|wreck|part|map|bury/sale|wait/placed|x|y
  for _, x in ipairs(V.elsewhere or {}) do
    f:write(table.concat({"x", x.wid, x.k, x.level, x.mode, x.state, math.floor(x.x or 0), math.floor(x.y or 0)}, "|") .. "\n")
  end
  if V.carCond then f:write("c|" .. V.carCond .. "\n") end   -- assembled ZIS-5: parts and their condition
  for m, c in pairs(V.carConds or {}) do f:write("cm|" .. m .. "|" .. c .. "\n") end   -- same thing for the other models
  local ob = {}; for _, b in ipairs(V.BODIES) do if V.owned[b.k] then ob[#ob + 1] = b.k end end
  f:write("b|" .. table.concat(ob, ",") .. "\n")   -- bought bodies
  local kn = {}; for _, k in ipairs(V.ALL) do if (V.known or {})[k] then kn[#kn + 1] = k end end
  f:write("k|" .. table.concat(kn, ",") .. "\n")   -- part types identified with the book (zis5_book)
  f:close()
end
function V.load()
  V.list = {}; V.nextId = 1; V.pity = 0; V.elsewhere = {}; V.carCond = nil; V.carConds = {}; V.owned = {cargo = true, btr = true}; V.known = {}
  local path = file()
  local f = io.open(path, "r")
  if not f then return false end
  for line in f:lines() do
    local t = {}; for part in (line .. "|"):gmatch("([^|]*)|") do t[#t + 1] = part end
    if t[1] == "next" then V.nextId = tonumber(t[2]) or 1
    elseif t[1] == "g" then V.pity = tonumber(t[2]) or 0
    elseif t[1] == "x" then
      V.elsewhere[#V.elsewhere + 1] = {wid = tonumber(t[2]), k = t[3], level = t[4], mode = t[5], state = t[6],
        x = tonumber(t[7]), y = tonumber(t[8])}
    elseif t[1] == "c" then V.carCond = t[2]
    elseif t[1] == "cm" then V.carConds[t[2]] = t[3]
    elseif t[1] == "b" then V.owned = {cargo = true, btr = true}; for k in (t[2] or ""):gmatch("[^,]+") do V.owned[k] = true end
    elseif t[1] == "k" then V.known = {}; for k in (t[2] or ""):gmatch("[^,]+") do V.known[k] = true end
    elseif tonumber(t[1]) then local e = decode(t, 1); V.list[e.id] = e end
  end
  f:close()
  return true
end
-- parts of the player's assembled car (for the stand): ZIS-5 uses line c| (as before the BTR), other models use cm|model|...
function V.getCarCond(m) if m == "zis5" then return V.carCond end; return (V.carConds or {})[m] end
function V.setCarCond(m, s)
  if m == "zis5" then V.carCond = s else V.carConds = V.carConds or {}; V.carConds[m] = s end
end
local function complete(e)
  for _, k in ipairs(MD(e).order) do if (e.have[k] or 0) < V.PARTS[k].n then return false end end
  return true
end

-- ===== world =====
-- first hit of a ray cast straight down: height and physical material name
local function groundHit(x, y, zHint)
  local KS = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
  local hit = {}
  local clear = {R = 0, G = 0, B = 0, A = 0}
  local ok = pcall(function()
    KS:LineTraceSingle(pc():GetWorld(), {X = x, Y = y, Z = (zHint or 0) + 20000}, {X = x, Y = y, Z = (zHint or 0) - 20000}, 0, false, {}, 0, hit, true, clear, clear, 0)
  end)
  -- the out struct comes back as plain fields (hit.bBlockingHit, hit.ImpactPoint), no OutHit wrapper
  if not (ok and hit.bBlockingHit) then return nil end
  local pm
  pcall(function() local m = hit.PhysMaterial; if m and m.Get then m = m:Get() end; if m and m:IsValid() then pm = m:GetFName():ToString() end end)
  return hit.ImpactPoint.Z, pm
end
local function groundZ(x, y, zHint) return (groundHit(x, y, zHint)) end
V.groundZ = groundZ

-- a spot for a buried part: the game's shovel only digs on the Terrain physical material (ItemParent_C:
-- LineTraceForTerrainFunction compares PhysMat). Under a tree or in rock (Foliage, ~7% of spots on Pine) the part
-- would hang in the canopy or sit in stone with no physics and the wreck could never be finished, so we skip those spots.
-- the map's dig field: the game's BuriedItemSpawner_C boxes (scaled by the actor); nothing gets buried outside them
function V.fieldBoxes()
  local out = {}
  for _, a in ipairs(FindAllOf("BuriedItemSpawner_C") or {}) do
    if valid(a) and alive(a) then
      local l = a:K2_GetActorLocation(); local ext, sc = {X = 0, Y = 0}, {X = 1, Y = 1}
      pcall(function() ext = a.Box.BoxExtent end); pcall(function() sc = a:GetActorScale3D() end)
      local hx, hy = ext.X * sc.X, ext.Y * sc.Y
      if hx > 500 and hy > 500 then out[#out + 1] = {x = l.X, y = l.Y, z = l.Z, hx = hx, hy = hy} end
    end
  end
  return out
end
local function inBoxes(boxes, x, y)
  if #boxes == 0 then return true end
  for _, b in ipairs(boxes) do if math.abs(x - b.x) <= b.hx and math.abs(y - b.y) <= b.hy then return true end end
  return false
end
-- player start and the car lot: keep wrecks and parts at least r away
local function nearStart(x, y, r)
  for _, cn in ipairs({"PlayerStart", "PlayerCarSpawn_C"}) do
    for _, a in ipairs(FindAllOf(cn) or {}) do
      if valid(a) then
        local l = a:K2_GetActorLocation()
        if math.abs(l.X) + math.abs(l.Y) > 100 and (l.X - x) ^ 2 + (l.Y - y) ^ 2 < r ^ 2 then return true end
      end
    end
  end
  return false
end
-- a random spot in the dig field where the game's shovel can dig (Terrain)
function V.fieldPoint(margin)
  local boxes = V.fieldBoxes(); if #boxes == 0 then return nil end
  for _ = 1, 60 do
    local b = boxes[math.random(#boxes)]
    local x, y = b.x + (math.random() * 2 - 1) * b.hx * (margin or 0.9), b.y + (math.random() * 2 - 1) * b.hy * (margin or 0.9)
    if not nearStart(x, y, 2500) then
      local gz, pm = groundHit(x, y, b.z)
      if gz and pm == "Terrain" then return x, y, gz end
    end
  end
end
-- a spot for a wreck: middle of the field, flat (body corners on Terrain, under 70 cm of drop), away from other wrecks
function V.wreckSpot(lvl)
  for _ = 1, 80 do
    local x, y, gz = V.fieldPoint(0.6)
    if not x then return nil end
    local yaw = math.random(0, 359); local f, r = math.rad(yaw), math.rad(yaw + 90)
    local zmin, zmax, ok = gz, gz, true
    -- a 5x3 grid over the body with ~1 m of margin: the first thing from above must be ground everywhere (no canopy, trunk or rock)
    for _, a1 in ipairs({-420, -210, 0, 210, 420}) do
      for _, a2 in ipairs({-180, 0, 180}) do
        if ok then
          local cx, cy = x + math.cos(f) * a1 + math.cos(r) * a2, y + math.sin(f) * a1 + math.sin(r) * a2
          local z, pm = groundHit(cx, cy, gz)
          if not z or pm ~= "Terrain" then ok = false
          else zmin, zmax = math.min(zmin, z), math.max(zmax, z) end
        end
      end
    end
    for _, o in pairs(V.list) do
      if o.level == lvl and not o.needSpot and (o.x - x) ^ 2 + (o.y - y) ^ 2 < 3000 ^ 2 then ok = false end
    end
    if ok and zmax - zmin < 70 then return x, y, gz, yaw end
  end
end

function V.lootSpot(e, tier)
  local t = tier or V.NEAR
  local boxes = V.fieldBoxes()
  for _ = 1, 40 do
    local ang = math.random() * 2 * math.pi; local d = t.r0 + math.random() * (t.r1 - t.r0)
    local x, y = e.x + math.cos(ang) * d, e.y + math.sin(ang) * d
    if inBoxes(boxes, x, y) and not nearStart(x, y, 1500) then
      local gz, pm = groundHit(x, y, e.z)
      if gz and pm == "Terrain" then return x, y, gz, true end
    end
  end
  -- nowhere to dig: put it beside the wreck (2.5 m across the body) without burying it (physics will settle it)
  local a = math.rad((e.yaw or 0) + 90)
  local x, y = e.x + math.cos(a) * 250, e.y + math.sin(a) * 250
  return x, y, (groundZ(x, y, e.z) or e.z) + 40, false
end

local function quat(yaw, pitch, roll)
  -- Z(yaw) * Y(pitch) * X(roll), degrees
  local cy, sy = math.cos(math.rad(yaw) / 2), math.sin(math.rad(yaw) / 2)
  local cp, sp = math.cos(math.rad(pitch) / 2), math.sin(math.rad(pitch) / 2)
  local cr, sr = math.cos(math.rad(roll) / 2), math.sin(math.rad(roll) / 2)
  return {W = cr * cp * cy + sr * sp * sy, X = sr * cp * cy - cr * sp * sy, Y = cr * sp * cy + sr * cp * sy, Z = cr * cp * sy - sr * sp * cy}
end

local function despawn(id)
  local a = V.actors[id]; V.actors[id] = nil
  if valid(a) and alive(a) then pcall(function() a:K2_DestroyActor() end) end
end

local KEEP = {Glass = true, DarkRubber = true, Black = true, Rubber = true}
local function corroded()
  local P = "/Game/Materials/MetalCorroded.MetalCorroded"
  local m = StaticFindObject(P)
  if not valid(m) then pcall(function() LoadAsset(P) end); m = StaticFindObject(P) end
  return valid(m) and m or nil
end
local function gameMat(n)
  local P = "/Game/Materials/" .. n .. "." .. n
  local m = StaticFindObject(P); if not valid(m) then pcall(function() LoadAsset(P) end); m = StaticFindObject(P) end
  return valid(m) and m or nil
end
-- comp is the mesh component; rusty means paint it with rust; mesh is where the source materials come from;
-- over swaps materials on clean parts by source material name (fire engine: OliveGreen -> RedPaint)
local function paintRust(comp, rusty, mesh, over)
  local m = rusty and corroded()
  pcall(function()
    local n = comp:GetNumMaterials()
    for i = 0, n - 1 do
      local orig = mesh and mesh:GetMaterial(i)
      local nm = valid(orig) and orig:GetFName():ToString() or ""
      if not KEEP[nm] then
        local om = over and not rusty and over[nm] and gameMat(over[nm])
        if rusty and m then comp:SetMaterial(i, m) elseif om then comp:SetMaterial(i, om) elseif valid(orig) then comp:SetMaterial(i, orig) end
      end
    end
  end)
end
V.paintRust = paintRust
-- parts in the world: rusty ones (MetalsRestored=false) get painted; ones the game cleaned get their materials back
V.rusted = V.rusted or {}
function V.rustPass()
  for _, info in pairs(V.PARTS) do
    for _, a in ipairs(FindAllOf(info.cls:match("([^%.]+)$")) or {}) do
      if valid(a) and alive(a) then
        local key = a:GetFullName()
        local rusty = a.MetalsRestored == false
        if rusty ~= (V.rusted[key] or false) then
          local mesh; pcall(function() mesh = a.RootMesh.StaticMesh end)
          paintRust(a.RootMesh, rusty, mesh); V.rusted[key] = rusty
        end
      end
    end
  end
end

local function whole(e) return e.state == "exhibit" or (e.stand and complete(e)) end
local function applyLook(e, a)
  if not valid(a) then return end
  -- BTR wreck doors: rusty along with it, painted on the stand and once assembled
  for _, d in ipairs(MD(e).doors or {}) do
    pcall(function() local c = a[d]; if valid(c) then paintRust(c, not (whole(e) or e.stand), c.StaticMesh) end end)
  end
  if whole(e) then
    local b = bodyOf(e)
    local m = ZAssets.load(MODS .. "Meshes/SM_" .. b.cls .. ".SM_" .. b.cls)
    pcall(function()
      a.RootMesh:SetStaticMesh(m)
      local names = {}; pcall(function() names = a.RootMesh:GetMaterialSlotNames() end)
      for i = 0, a.RootMesh:GetNumMaterials() - 1 do
        local mi = m:GetMaterial(i)
        local sn; pcall(function() sn = names[i + 1]:ToString() end)
        local over = b.mats and sn and b.mats[sn]
        if over then
          local P = "/Game/Materials/" .. over .. "." .. over
          local om = StaticFindObject(P); if not valid(om) then pcall(function() LoadAsset(P) end); om = StaticFindObject(P) end
          if valid(om) then mi = om end
        end
        if valid(mi) then a.RootMesh:SetMaterial(i, mi) end
      end
    end)
    for _, k in ipairs(MD(e).order) do for _, c in ipairs(V.PARTS[k].comps) do pcall(function() a[c]:SetVisibility(false, false) end) end end
    return
  end
  local over
  if e.stand then   -- on the stand, not assembled: the chosen body base in clean paint (no removable parts)
    local b = bodyOf(e)
    over = b
    local m = ZAssets.load(MODS .. "Meshes/SM_" .. b.cls .. "Stand.SM_" .. b.cls .. "Stand")
    if valid(m) then
      pcall(function()
        a.RootMesh:SetStaticMesh(m)
        for i = 0, a.RootMesh:GetNumMaterials() - 1 do local mi = m:GetMaterial(i); if valid(mi) then a.RootMesh:SetMaterial(i, mi) end end
      end)
    end
  end
  for _, k in ipairs(MD(e).order) do
    local have = mounted(e, k) and (e.have[k] or 0) or 0
    local cs = condOf(e, k)
    for i, c in ipairs(V.PARTS[k].comps) do
      pcall(function()
        local comp = a[c]; comp:SetVisibility(i <= have, false)
        local pm = over and not V.PARTS[k].engine and ((k == MD(e).wheel) and over.wheelMats or over.partMats) or nil
        if i <= have then paintRust(comp, cs:sub(i, i) ~= "g", comp.StaticMesh, pm) end
      end)
    end
  end
end

V.applyLook = applyLook
-- height: on the stand and as an exhibit it sits level (on its drums without wheels), a wreck in the field tilts
local function wantZ(e)
  if whole(e) then return e.z end
  local m = MD(e)
  if e.stand then return e.z + (((e.have[m.wheel] or 0) >= V.PARTS[m.wheel].n) and 0 or m.dropZ) end
  return e.z + m.dropZ - (e.buried or 0)
end
function V.spawn(e)
  despawn(e.id)
  local cls = ZAssets.load(MD(e).wreck)
  if not valid(cls) then log("vehicles: no wreck class"); return end
  local z = wantZ(e)
  local level0 = e.state == "exhibit" or e.stand
  local pitch, roll = level0 and 0 or 1.5, level0 and 0 or -2.5
  local xf = {Rotation = quat(e.yaw, pitch, roll), Translation = {X = e.x, Y = e.y, Z = z}, Scale3D = {X = 1, Y = 1, Z = 1}}
  local a = GS():BeginDeferredActorSpawnFromClass(pc():GetWorld(), cls, xf, 1, nil, 0)
  GS():FinishSpawningActor(a, xf, 0)
  V.actors[e.id] = a
  V.spawnedAt = V.spawnedAt or {}; V.spawnedAt[e.id] = os.clock()
  applyLook(e, a)
end

-- what should be standing on this map
function V.sync()
  local lvl = level()
  for id, a in pairs(V.actors) do
    local e = V.list[id]
    if not e or e.level ~= lvl then despawn(id) end
  end
  for id, e in pairs(V.list) do
    if e.level == lvl and not e.needSpot and not (valid(V.actors[id]) and alive(V.actors[id])) then V.spawn(e) end
  end
end

local function broadcast(e) if N.isHost() then N.broadcast("vset|" .. encode(e)) end end
local function changed(e)
  if not N.isHost() then return end
  V.save(); broadcast(e)
  if e.level == level() then
    local a = V.actors[e.id]
    if valid(a) and alive(a) then
      applyLook(e, a)
      local l = a:K2_GetActorLocation()
      local want = wantZ(e)
      if math.abs(l.X - e.x) > 1 or math.abs(l.Y - e.y) > 1 or math.abs(l.Z - want) > 1 or (V.whole0 or {})[e.id] ~= whole(e) then V.spawn(e) end
      V.whole0 = V.whole0 or {}; V.whole0[e.id] = whole(e)
    else V.spawn(e) end
  else despawn(e.id) end
end

-- ===== generation (host) =====
local function newWreck(lvl, spot, have, buried)
  local e = {id = V.nextId or 1, level = lvl, x = spot.x, y = spot.y, z = spot.z or 0, yaw = spot.yaw or 0, buried = buried or 0,
    have = have, towed = false, state = "wreck", needZ = spot.z == nil, needLoot = true,
    lootLevel = lvl, lootX = spot.x, lootY = spot.y}
  V.nextId = e.id + 1
  V.list[e.id] = e
  return e
end
-- a new wreck: what's still on it (V.ON, per copy; a part only sits on what it mounts to), the missing ones go
-- near / far and deep / off this field (V.TIER). The spot is picked when you enter the map (needSpot), until then
-- the wreck is "not found" (hidden): miss it for V.expire sleeps and it's gone.
function V.newRandomWreck(lvl, model)
  model = V.MODELS[model or ""] and model or "zis5"
  local order = V.MODELS[model].order
  local have, far, away = {}, {}, {}
  for _, k in ipairs(order) do
    local n = 0
    for _ = 1, V.PARTS[k].n do if math.random() < (V.ON[k] or 0.4) then n = n + 1 end end
    have[k] = n
  end
  local probe = {have = have}
  for _, k in ipairs(order) do if not mounted(probe, k) then have[k] = 0 end end
  for _, k in ipairs(order) do
    for _ = 1, V.PARTS[k].n - have[k] do
      local r = math.random()
      if r >= V.TIER.near + V.TIER.far then away[k] = (away[k] or 0) + 1
      elseif r >= V.TIER.near then far[k] = (far[k] or 0) + 1 end
    end
  end
  local e = newWreck(lvl, {x = 0, y = 0, yaw = 0}, have, 0)
  e.model = model
  e.needSpot, e.hidden, e.age, e.far, e.away, e.lootLevel = true, true, 0, far, away, lvl
  e.cond = {}; for _, k in ipairs(order) do e.cond[k] = string.rep("r", have[k]) end   -- everything on a wreck is rusty
  log("vehicles: new " .. model .. " wreck #" .. e.id .. " on " .. lvl .. ": on it " .. partsStr(e) .. "; far " .. countsStr(far) .. "; away " .. countsStr(away))
  return e
end
-- first run on this slot: no wreck yet, one shows up after sleeping (V.roll)
function V.generateInitial()
  math.randomseed(os.time())
  V.list, V.nextId, V.pity, V.elsewhere = {}, 1, 0, {}
  V.save()
  log("vehicles: new registry, first wreck may appear after sleeping")
end
-- after sleep: a wreck may appear (if there isn't an unfound or lying one on the field already)
function V.roll()
  for _, e in pairs(V.list) do if e.state == "wreck" and e.level == V.wreckLevel and not e.towed then return end end
  local ch = math.min(1, V.chance + V.pityStep * (V.pity or 0))
  if math.random() < ch then V.pity = 0; V.newRandomWreck(V.wreckLevel, (math.random() < V.btrChance) and "btr" or "zis5")
  else V.pity = (V.pity or 0) + 1; log(string.format("vehicles: no new wreck this time (chance %.0f%%)", ch * 100)) end
end

-- a part into the world: cond is "r" rusty, "b" broken (and rusty), "g" clean; buried is the depth (cm) or nil;
-- sale is a price in cents (market goods). Condition uses the game's own tools: CorrodeMetals / BeyondRepair (the game saves them).
function V.spawnPart(k, x, y, z, cond, buried, sale)
  local cls = ZAssets.load(V.PARTS[k].cls); if not valid(cls) then return nil end
  local xf = {Rotation = quat(math.random(0, 359), 0, 0), Translation = {X = x, Y = y, Z = buried and z - buried or z},
    Scale3D = {X = 1, Y = 1, Z = 1}}
  local world = pc():GetWorld()
  local a = GS():BeginDeferredActorSpawnFromClass(world, cls, xf, 1, nil, 0)
  if sale then pcall(function() a.IsForSale = true; a.SellingPrice = sale end) end
  GS():FinishSpawningActor(a, xf, 0)
  if cond == "r" or cond == "b" then pcall(function() a:CorrodeMetals() end) end
  if cond == "b" then pcall(function() a.BeyondRepair = true end) end
  pcall(function() a:SetCurrentPrice() end); pcall(function() a:RefreshPriceTag() end)
  -- underground it has no physics, like the game's buried items; the shovel lifts it ~10 cm per dig
  if buried then pcall(function() a.RootMesh:SetSimulatePhysics(false) end) end
  return a
end
local function dugCond() return (math.random() < V.BROKEN) and "b" or "r" end

-- bury the missing parts on the find field (metal detector and shovel will find them). The first time it's every
-- missing part except the "off this field" ones (away); after sleep refills the fields (V.onRefresh) only the ones that
-- lay on the field and vanished with its save. needLoot is cleared not by burying but by the game saving the field (V.onSaveItems).
local function onField(e, k)
  if not has(e, k) then return 0 end   -- a part from another model
  return V.PARTS[k].n - (e.have[k] or 0) - ((e.away or {})[k] or 0)
end
local function spawnLoot(e)
  local _, lx, ly = lootOrigin(e)
  local c = {x = lx, y = ly, z = (e.level == level()) and e.z or 0, yaw = e.yaw}
  local n, top, nf = 0, 0, 0
  for _, k in ipairs(MD(e).order) do
    local miss = onField(e, k)
    if e.rebury then miss = math.min(miss, e.rebury[k] or 0) end
    local farN = math.min((e.far or {})[k] or 0, miss)
    for i = 1, miss do
      local tier = (i <= farN) and V.FAR or V.NEAR
      local x, y, gz, buried = V.lootSpot(c, tier)
      if V.spawnPart(k, x, y, gz, dugCond(), buried and tier.depth or nil) then
        n = n + 1; if not buried then top = top + 1 elseif tier == V.FAR then nf = nf + 1 end
      end
    end
  end
  V.lootDone[e.id] = true
  log("vehicles: " .. n .. " missing part(s) buried around wreck #" .. e.id .. " (" .. nf .. " far and deep)" ..
    (top > 0 and (", " .. top .. " on the surface") or ""))
end

-- the game saves the map's items (post-hook on SaveItems: the object is already filled): how many ZIS-5 parts are left on the field
local function id2k()
  if not V.ID2K then
    V.ID2K = {}
    for k, info in pairs(V.PARTS) do local id = ZAssets.byPath[info.cls]; if id then V.ID2K[id] = k end end
  end
  return V.ID2K
end
-- "elsewhere" parts on this map: the ones placed this visit are in the save now (placed); ones a player picked up
-- (no such item near the spot in the map save) aren't ours anymore
local function saveElsewhere(obj, lvl)
  local mine = {}
  for i, x in ipairs(V.elsewhere or {}) do if x.level == lvl then mine[#mine + 1] = x end end
  if #mine == 0 then return false end
  local rows = {}
  obj.Items:ForEach(function(i, it)
    local d = it:get(); local k = id2k()[d.ID_41_B2F941EB4E2EF9EA8F63B69FDC8E26C0]
    if k then local t = d.Transform_2_0FBDAF5B4BD0269AEB2716A1E779901F.Translation; rows[#rows + 1] = {k = k, x = t.X, y = t.Y} end
  end)
  local keep = {}
  for _, x in ipairs(V.elsewhere) do
    local drop = false
    if x.level == lvl then
      if x.state == "wait" and x.done then x.state = "placed"; x.done = nil
      elseif x.state == "placed" then
        local found = false
        for _, r in ipairs(rows) do if r.k == x.k and (r.x - x.x) ^ 2 + (r.y - x.y) ^ 2 < 400 ^ 2 then found = true end end
        if not found then drop = true; log("vehicles: " .. x.k .. " from " .. lvl .. " taken by the player") end
      end
    end
    if not drop then keep[#keep + 1] = x end
  end
  V.elsewhere = keep
  return true
end
function V.onSaveItems(obj)
  if not N.isHost() then return end
  local lvl = level()
  local changedX = saveElsewhere(obj, lvl)
  local mine = {}
  for _, e in pairs(V.list) do if e.state == "wreck" and lootOrigin(e) == lvl then mine[#mine + 1] = e end end
  if #mine == 0 then if changedX then V.save() end; return end
  id2k()
  -- every saved part goes to the nearest wreck on this field that still needs one (no doubling up)
  for _, e in ipairs(mine) do e.field = {} end
  local total = {}
  obj.Items:ForEach(function(i, it)
    local d = it:get()
    local k = V.ID2K[d.ID_41_B2F941EB4E2EF9EA8F63B69FDC8E26C0]
    if not k then return end
    total[k] = (total[k] or 0) + 1
    local t = d.Transform_2_0FBDAF5B4BD0269AEB2716A1E779901F.Translation
    local best, bd
    for _, e in ipairs(mine) do
      if (e.field[k] or 0) < onField(e, k) then
        local _, ox, oy = lootOrigin(e)
        local dd = (t.X - ox) ^ 2 + (t.Y - oy) ^ 2
        if not bd or dd < bd then best, bd = e, dd end
      end
    end
    if best then best.field[k] = (best.field[k] or 0) + 1 end
  end)
  local per = {}
  for _, e in ipairs(mine) do
    -- what got buried this visit is now in the field save (leave without saving and we bury the same again)
    if e.needLoot and V.lootDone[e.id] then e.needLoot = nil; e.rebury = nil end
    local n = 0; for _, c in pairs(e.field) do n = n + c end
    per[#per + 1] = "#" .. e.id .. "=" .. n
  end
  V.save()
  log("vehicles: " .. lvl .. " saved with wreck parts " .. (countsStr(total) ~= "" and countsStr(total) or "none") ..
    " (wrecks " .. table.concat(per, " ") .. ")")
end

-- sleep refills the fields: the game wipes the saves of "refreshable" maps (Pine and friends) and the parts lying there go with them.
-- Bury exactly those again (per the last field save): parts carried home never get doubled.
function V.onRefresh()
  if not N.isHost() then return end
  local g = gi(); local slot = (g and g.CurrentSave and g.CurrentSave > 0) and g.CurrentSave or 1
  local here = level()
  local function wipedLevel(L)
    local w = false; pcall(function() w = not GS():DoesSaveGameExist("Save" .. slot .. L, 0) end); return w
  end
  -- an unfound wreck ages and vanishes
  for id, e in pairs(V.list) do
    if e.hidden then
      e.age = (e.age or 0) + 1
      if e.age >= V.expire then V.list[id] = nil; log("vehicles: wreck #" .. id .. " was never found and is gone") end
    end
  end
  -- parts placed on another field or the market but never picked up vanished with sleep, so they're "missing" again
  local keep = {}
  for _, x in ipairs(V.elsewhere or {}) do
    local e = V.list[x.wid]
    if not e then -- the wreck is gone already
    elseif x.state == "placed" and x.level ~= here and wipedLevel(x.level) then
      e.away = e.away or {}; e.away[x.k] = (e.away[x.k] or 0) + 1
    else keep[#keep + 1] = x end
  end
  V.elsewhere = keep
  -- "missing" parts of found wrecks may turn up: buried on another field or lying at the market
  for _, e in pairs(V.list) do
    if e.state == "wreck" and not e.hidden and e.away then
      for _, k in ipairs(MD(e).order) do
        for _ = 1, e.away[k] or 0 do
          if math.random() < V.awayChance then
            local L = V.awayLevels[math.random(#V.awayLevels)]
            e.away[k] = e.away[k] - 1
            table.insert(V.elsewhere, {wid = e.id, k = k, level = L, mode = (L == "Market") and "sale" or "bury", state = "wait"})
            log("vehicles: missing " .. k .. " of wreck #" .. e.id .. " turned up on " .. L)
          end
        end
      end
    end
  end
  for _, e in pairs(V.list) do
    local L = lootOrigin(e)
    local wiped = false
    pcall(function() wiped = not GS():DoesSaveGameExist("Save" .. slot .. L, 0) end)
    -- hands off the field itself: this map's items are still in the world and the game will save them again when you leave
    if e.state == "wreck" and L ~= "Home" and L ~= here and wiped and not e.needLoot then
      local rb, n = {}, 0
      for _, k in ipairs(MD(e).order) do
        local c = math.min((e.field or {})[k] or 0, onField(e, k))
        if c > 0 then rb[k] = c; n = n + c end
      end
      e.field = nil
      if n > 0 then e.rebury = rb; e.needLoot = true end
      log("vehicles: fields refreshed, wreck #" .. e.id .. ": " .. n .. " part(s) to re-bury on " .. L)
    end
  end
  V.roll()
  V.save()
end

-- place "elsewhere" parts on this map: bury them in the dig field or put them on a market counter
function V.placeElsewhere(lvl)
  for _, x in ipairs(V.elsewhere or {}) do
    if x.level == lvl and x.state == "wait" and not x.done then
      local ok = false
      if x.mode == "sale" then
        local slot = V.freeSlot()
        if slot then
          local cdo = 0; pcall(function() cdo = ZAssets.load(V.PARTS[x.k].cls):GetCDO().DefaultPrice end)
          local price = math.floor((tonumber(cdo) or 20000) * V.salePrice)
          local l = slot:K2_GetActorLocation()
          local a = V.spawnPart(x.k, l.X, l.Y, l.Z + 15, "g", nil, price)
          if a then x.x, x.y, ok = l.X, l.Y, true; log("vehicles: " .. x.k .. " for sale on " .. lvl .. " for " .. eur(price)) end
        end
      else
        local px, py, gz = V.fieldPoint(0.9)
        if px and V.spawnPart(x.k, px, py, gz, dugCond(), V.NEAR.depth) then x.x, x.y, ok = px, py, true; log("vehicles: " .. x.k .. " buried on " .. lvl) end
      end
      if ok then x.done = true
      elseif x.mode == "sale" then x.level, x.mode = V.wreckLevel, "bury"   -- nowhere to display it, so bury it in the field
      end
    end
  end
end
-- a free market counter: a SellingSlot_C with no item next to it
function V.freeSlot()
  local items = FindAllOf("ItemParent_C") or {}
  local pts = {}
  for _, it in ipairs(items) do if valid(it) then local l = it:K2_GetActorLocation(); pts[#pts + 1] = l end end
  local slots = {}
  for _, s in ipairs(FindAllOf("SellingSlot_C") or {}) do
    if valid(s) then
      local l = s:K2_GetActorLocation(); local busy = false
      for _, q in ipairs(pts) do if (q.X - l.X) ^ 2 + (q.Y - l.Y) ^ 2 + (q.Z - l.Z) ^ 2 < 80 ^ 2 then busy = true; break end end
      if not busy then slots[#slots + 1] = s end
    end
  end
  if #slots == 0 then return nil end
  return slots[math.random(#slots)]
end

-- ===== actions (the host runs them) =====
local function partsNear(e, a)
  local l = a:K2_GetActorLocation(); local out = {}
  for k, info in pairs(V.PARTS) do
    for _, it in ipairs(FindAllOf(info.cls:match("([^%.]+)$")) or {}) do
      if alive(it) and not it:GetAttachParentActor():IsValid() then
        local p = it:K2_GetActorLocation()
        if (p.X - l.X) ^ 2 + (p.Y - l.Y) ^ 2 < V.partRadius ^ 2 and math.abs(p.Z - l.Z) < 400 then out[#out + 1] = {k = k, a = it} end
      end
    end
  end
  return out
end
local function playerCarNear(e, a)
  local car = carOf()
  if not alive(car) then return false end
  local l, c = a:K2_GetActorLocation(), car:K2_GetActorLocation()
  return (l.X - c.X) ^ 2 + (l.Y - c.Y) ^ 2 < V.towRadius ^ 2
end
local function sellValue(e)
  local m = MD(e)
  if e.state == "exhibit" or complete(e) then return math.floor(m.sellDone * (0.4 + 0.6 * V.condition(e))) end
  local v = m.sellWreck
  for _, k in ipairs(m.order) do
    local c = condOf(e, k)
    for i = 1, #c do v = v + (V.PART_VALUE[k] or 0) * ((c:sub(i, i) == "g") and 1 or V.RUSTY) end
  end
  return math.floor(v)
end
V.sellValue = sellValue

-- run an action; wallet is the requester's money (cents); returns ok, delta (change to their wallet), text
function V.act(id, action, wallet, arg)
  if action == "tostand" then return V.toStand() end
  local e = V.list[id]; if not e then return false, 0, "Gone" end
  local a = V.actors[id]
  if action == "install" then
    if not valid(a) then return false, 0, "Not here" end
    local list = partsNear(e, a); local put, blocked, broken = 0, nil, nil
    local used = {}
    for pass = 1, 4 do
      for i, p in ipairs(list) do
        if not used[i] and has(e, p.k) and (e.have[p.k] or 0) < V.PARTS[p.k].n then
          if p.a.BeyondRepair == true then broken = V.PARTS[p.k].label
          elseif mounted(e, p.k) then
            putPart(e, p.k, (p.a.MetalsRestored == false) and "r" or "g")
            pcall(function() p.a:K2_DestroyActor() end); put = put + 1; used[i] = true
          else blocked = V.PARTS[V.PARTS[p.k].needs].label end
        end
      end
    end
    if put == 0 then
      if broken then return false, 0, broken .. ": broken - repair it at the repair table first" end
      if blocked then return false, 0, "Install the " .. blocked:lower() .. " first" end
      return false, 0, "Drop the needed parts next to the wreck first"
    end
    changed(e); return true, 0, put .. " part(s) installed"
  elseif action == "tow" then
    if e.state ~= "wreck" then return false, 0, "Nothing to tow" end
    if e.level == "Home" then return false, 0, "Already at home" end
    if (e.buried or 0) > 0 then return false, 0, "Dig it out first" end
    if not (valid(a) and playerCarNear(e, a)) then return false, 0, "Bring your car closer" end
    e.towed = true; changed(e); return true, 0, "Hitched. Drive home - it goes with you"
  elseif action == "evac" then
    if e.level == "Home" then return false, 0, "Already at home" end
    if (e.buried or 0) > 0 then return false, 0, "Dig it out first" end
    if wallet < V.evacPrice then return false, 0, "Not enough money (" .. eur(V.evacPrice) .. ")" end
    V.moveHome(e); return true, -V.evacPrice, "Evacuated to your yard"
  elseif action == "car" then
    if not complete(e) then return false, 0, "Not all parts installed" end
    if e.level ~= "Home" then return false, 0, "Bring it home first" end
    V.setCarCond(MD(e).k, partsStr(e))
    local pct = math.floor(V.condition(e) * 100 + 0.5)
    local b = bodyOf(e)
    V.list[id] = nil; despawn(id); V.save(); N.broadcast("vdel|" .. id)
    V.makeCar(b.id); return true, 0, string.format("%s (%s) is your car now - condition %d%%", MD(e).name, b.label:lower(), pct)
  elseif action == "body" then   -- swap the body on the stand (arg is the body); buy it the first time
    local b = arg and V.BODY[arg]
    if not (b and e.stand and b.model == MD(e).k) then return false, 0, "Only on the stand" end
    local cost = V.owned[b.k] and 0 or b.price
    if wallet < cost then return false, 0, "Not enough money (" .. eur(cost) .. ")" end
    V.owned[b.k] = true; e.body = b.k; changed(e)
    return true, -cost, b.label .. (cost > 0 and (" bought for " .. eur(cost)) or " fitted")
  elseif action == "exhibit" then
    if not complete(e) then return false, 0, "Not all parts installed" end
    if e.level ~= "Home" then return false, 0, "Bring it home first" end
    e.state = "exhibit"; changed(e); return true, 0, "Restored and on display"
  elseif action == "remove" then   -- take a part off (arg is the type); it goes back on by bringing it over (zis5_fit)
    local k = arg; local info = k and V.PARTS[k]
    if not info then return false, 0, "?" end
    if e.state ~= "wreck" then return false, 0, "Put it on the stand first" end
    if (e.have[k] or 0) < 1 then return false, 0, "Nothing to remove" end
    for j, o in pairs(V.PARTS) do
      if o.needs == k and (e.have[j] or 0) > 0 then return false, 0, "Remove the " .. o.label:lower() .. " first" end
    end
    local comp = info.comps[e.have[k]]
    local ch = takePart(e, k)
    local x, y, z = e.x, e.y, e.z + 120
    if valid(a) then
      pcall(function()
        local l = a[comp]:K2_GetComponentLocation(); local r = a:GetActorRightVector()
        local side = ((l.X - e.x) * r.X + (l.Y - e.y) * r.Y) >= 0 and 1 or -1   -- toward the side the part is on
        x, y, z = l.X + r.X * 90 * side, l.Y + r.Y * 90 * side, l.Z + 20
      end)
    end
    V.spawnPart(k, x, y, z, ch == "g" and "g" or "r", nil)
    changed(e); return true, 0, info.label .. " removed"
  elseif action == "sell" then
    local v = sellValue(e)
    V.list[id] = nil; despawn(id); V.save(); N.broadcast("vdel|" .. id)
    return true, v, "Sold for " .. eur(v)
  end
  return false, 0, "?"
end

function V.moveHome(e)
  local h = V.home
  e.level = h.level; e.x = h.x; e.y = h.y; e.yaw = h.yaw; e.towed = false; e.buried = 0
  e.needZ = true; e.z = 100
  changed(e)
end
-- the yard spot is taken by another wreck (or the stand): find the nearest free flat one. The host searches once home
-- (the Home ground must be loaded). Cars line up along Y (yaw -90): side by side is 3.8 m on X, nose to tail is 7.6 m on Y.
local function homeBusy(e, x, y)
  for _, o in pairs(V.list) do
    if o ~= e and o.level == "Home" and math.abs(o.x - x) < 380 and math.abs(o.y - y) < 760 then return true end
  end
  local s = V.standSpot
  return math.abs(s.x - x) < 380 and math.abs(s.y - y) < 760
end
function V.freeHomeSpot(e)
  local c = {}
  for dx = -1600, 1600, 400 do for dy = -1600, 1600, 400 do c[#c + 1] = {dx, dy} end end
  table.sort(c, function(a, b) return a[1] ^ 2 + a[2] ^ 2 < b[1] ^ 2 + b[2] ^ 2 end)
  for _, d in ipairs(c) do
    local x, y = V.home.x + d[1], V.home.y + d[2]
    if not homeBusy(e, x, y) and not nearStart(x, y, 900) then
      local zmin, zmax, ok = 1e9, -1e9, true
      for _, a1 in ipairs({-350, -175, 0, 175, 350}) do
        for _, a2 in ipairs({-130, 0, 130}) do
          local z = ok and groundZ(x + a2, y + a1, 100)
          if not z then ok = false else zmin, zmax = math.min(zmin, z), math.max(zmax, z) end
        end
      end
      if ok and zmax - zmin < 60 then return x, y end
    end
  end
end
V.homeBusy = homeBusy

-- put another player car into the home lot (after CurrentCar changes)
local function respawnCar()
  if level() ~= "Home" then return end
  local car = carOf()
  if alive(car) then pcall(function() car:K2_DestroyActor() end) end
  local sp = FindFirstOf("PlayerCarSpawn_C"); if valid(sp) then pcall(function() sp:Refresh() end) end
end
-- your own assembled car (a ZIS-5 with any body) -> onto the stand
function V.toStand()
  local g = gi(); if not g then return false, 0, "?" end
  local b = V.BODY_BY_ID[g.CurrentCar]
  if not b then return false, 0, "Your current car is not a ZIS-5 or a BTR-152" end
  local m = V.MODELS[b.model]
  if level() ~= "Home" then return false, 0, "Only at home" end
  for _, o in pairs(V.list) do if o.stand then return false, 0, "The stand is busy" end end
  local other
  -- drive another car for now: not this model
  pcall(function()
    local owned = g.OwnedCars
    for i = 1, #owned do local ob = V.BODY_BY_ID[owned[i]]; if not (ob and ob.model == m.k) and not other then other = owned[i] end end
  end)
  if not other then return false, 0, "You need another car to drive while the " .. m.name .. " is on the stand" end
  -- parts and their condition as assembled (V.carCond); if unknown, everything is rusty
  local have, cond = {}, {}
  local k0 = 1
  for v in (V.getCarCond(m.k) or ""):gmatch("[^,]+") do
    local key = m.order[k0]
    if key then if v:match("^%d+$") then cond[key] = string.rep("r", tonumber(v)) else cond[key] = (v == "0") and "" or v end end
    k0 = k0 + 1
  end
  for _, k in ipairs(m.order) do if not cond[k] then cond[k] = string.rep("r", V.PARTS[k].n) end; have[k] = #cond[k] end
  local e = newWreck("Home", V.standSpot, have, 0)
  e.model = m.k
  e.cond, e.stand, e.body, e.needLoot, e.lootLevel = cond, true, b.k, nil, "Home"
  local gz = groundZ(e.x, e.y, 100); if gz then e.z, e.needZ = gz, nil end   -- straight onto the ground, no waiting for a map change
  V.owned[b.k] = true; V.setCarCond(m.k, nil)
  pcall(function()   -- the car is on the stand: drop it from the player's cars and drive another one
    local owned, keep = g.OwnedCars, {}
    for i = 1, #owned do if owned[i] ~= b.id then keep[#keep + 1] = owned[i] end end
    owned:Empty()
    for i, v in ipairs(keep) do owned[i] = v end
  end)
  g.CurrentCar = other
  pcall(function() g:SaveStats() end)
  respawnCar()
  changed(e)
  log("vehicles: " .. m.name .. " (" .. b.k .. ") put on the stand as #" .. e.id .. ", driving car " .. tostring(other))
  return true, 0, m.name .. " is on the stand"
end

function V.makeCar(carId)
  carId = carId or V.CAR_ID
  local g = gi(); if not g then return end
  pcall(function()
    local owned = g.OwnedCars; local has = false
    for i = 1, #owned do if owned[i] == carId then has = true end end
    if not has then owned[#owned + 1] = carId end
  end)
  g.CurrentCar = carId
  pcall(function() g:SaveStats() end)
  -- put the new car into the lot right away
  if level() == "Home" then
    local car = carOf()
    if alive(car) then pcall(function() car:K2_DestroyActor() end) end
    local sp = FindFirstOf("PlayerCarSpawn_C"); if valid(sp) then pcall(function() sp:Refresh() end) end
  end
  log("vehicles: assembled car -> CurrentCar " .. carId)
end

-- ===== network =====
N.on("vset", function(m)
  if N.isHost() then return end
  local e = decode(m, 4); V.list[e.id] = e; V.sync()
  local a = V.actors[e.id]; if valid(a) then applyLook(e, a) end
  if V.ui and V.ui.id == e.id then V.refresh() end
end)
N.on("vdel", function(m)
  if N.isHost() then return end
  local id = tonumber(m[4]); V.list[id] = nil; despawn(id)
  if V.ui and V.ui.id == id then V.setOpen(false) end
end)
N.on("vget", function(m, from)
  if not N.isHost() then return end
  for _, e in pairs(V.list) do N.sendTo(from, "vset|" .. encode(e)) end
end)
N.on("vreq", function(m, from)
  if not N.isHost() then return end
  local id, action, wallet, arg = tonumber(m[4]), m[5], tonumber(m[6]) or 0, m[7]
  local ok, delta, text = V.act(id, action, wallet, arg)
  N.sendTo(from, (ok and "vok|" or "vfail|") .. delta .. "|" .. text)
  log("vehicles: guest " .. action .. " #" .. tostring(id) .. " -> " .. text)
end)
N.on("vok", function(m)
  local d = tonumber(m[4]) or 0
  if d ~= 0 then local p = pc(); p.Balance = p.Balance + d; pcall(function() p:StatsChange() end) end
  V.msg = m[5]; V.lastResult = m[5]; V.refresh()
end)
N.on("vfail", function(m) V.msg = m[5]; V.lastResult = m[5]; V.refresh() end)

function V.request(action, id, arg)
  id = id or (V.ui and V.ui.id); if not id then return end
  local p = pc()
  if N.isHost() then
    local ok, delta, text = V.act(id, action, p.Balance or 0, arg)
    V.lastResult = text
    if ok and delta ~= 0 then p.Balance = p.Balance + delta; pcall(function() p:StatsChange() end) end
    V.msg = text
    if V.list[id] then V.refresh() else V.setOpen(false) end
    log("vehicles: " .. action .. " #" .. id .. " -> " .. text)
  else
    N.send(table.concat({"vreq", id, action, p.Balance or 0, arg or ""}, "|"))
  end
end

-- host travels: towed wrecks on this map ride home (OpenLevel pre-hook, same as coop_travel)
local function onOpenLevel(dest)
  if not N.isHost() then return end
  local lvl = level()
  for _, e in pairs(V.list) do
    if e.towed and e.level == lvl then
      if dest == "Home" then V.moveHome(e); log("vehicles: wreck #" .. e.id .. " towed home")
      else log("vehicles: wreck #" .. e.id .. " stays hitched (only towing home is supported)") end
    end
  end
end

-- digging: a shovel hit next to a buried wreck raises it (ShovelParent_C:Dig, a BP post-hook)
local function onDig(shovel)
  if not N.isHost() then return end
  local s = shovel:K2_GetActorLocation()
  for _, e in pairs(V.list) do
    if e.level == level() and (e.buried or 0) > 0 and (s.X - e.x) ^ 2 + (s.Y - e.y) ^ 2 < 450 ^ 2 then
      e.buried = math.max(0, e.buried - 35); changed(e)
      log("vehicles: dug wreck #" .. e.id .. ", " .. e.buried .. " cm left")
    end
  end
end

-- ===== menu (UMG, styled like the game's bank and pause screens) =====
local function ucls(n) return StaticFindObject("/Script/UMG." .. n) end
local function WBL() return StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary") end
local C = {btn = {R = 0.015, G = 0.015, B = 0.015, A = 0.86}, btnHover = {R = 0.11, G = 0.11, B = 0.11, A = 0.92},
  shade = {R = 0, G = 0, B = 0, A = 0.45}, text = {R = 1, G = 1, B = 1, A = 1}, dim = {R = 1, G = 1, B = 1, A = 0.72},
  bad = {R = 1.0, G = 0.55, B = 0.5, A = 1}, good = {R = 0.6, G = 1, B = 0.6, A = 1}}
local function fontOf(kind)
  return StaticFindObject((kind == "display" or kind == "title") and "/Game/Fonts/ZTNature-Regular_Font.ZTNature-Regular_Font"
    or "/Game/Fonts/SimplexSans-Regular_Font.SimplexSans-Regular_Font")
end
local function text(tree, s, kind, size, color)
  local tb = StaticConstructObject(ucls("TextBlock"), tree)
  local f = fontOf(kind)
  if valid(f) then pcall(function() tb.Font.FontObject = f; tb.Font.TypefaceFontName = FName(kind == "display" and "Bold" or "Default"); tb.Font.Size = size end) end
  tb:SetColorAndOpacity({SpecifiedColor = color or C.text, ColorUseRule = 0})
  tb:SetShadowOffset({X = 1, Y = 1}); tb:SetShadowColorAndOpacity({R = 0, G = 0, B = 0, A = 0.6})
  pcall(function() tb:SetJustification(1) end)
  tb:SetText(FText(s))
  return tb
end
local function button(tree, label, size, width)
  local b = StaticConstructObject(ucls("Button"), tree)
  pcall(function()
    local st = b.WidgetStyle
    for _, k in ipairs({"Normal", "Hovered", "Pressed"}) do st[k].DrawAs = 3; st[k].TintColor = {SpecifiedColor = (k == "Normal") and C.btn or C.btnHover, ColorUseRule = 0} end
    b:SetStyle(st)
  end)
  b:SetBackgroundColor({R = 1, G = 1, B = 1, A = 1})
  local sz = StaticConstructObject(ucls("SizeBox"), tree)
  pcall(function() sz:SetMinDesiredWidth(width or 420); sz:SetMinDesiredHeight((size or 30) + 18) end)
  local tb = text(tree, label, "display", size or 30)
  sz:AddChild(tb)
  local s = b:AddChild(sz)
  pcall(function() s:SetPadding({Left = 18, Top = 3, Right = 18, Bottom = 3}); s:SetHorizontalAlignment(2); s:SetVerticalAlignment(2) end)
  return b, tb
end
local function vadd(vb, w, top)
  local s = vb:AddChildToVerticalBox(w)
  pcall(function() s:SetPadding({Left = 0, Top = top or 0, Right = 0, Bottom = 0}); s:SetHorizontalAlignment(2) end)
end
V.btnState = V.btnState or {}
local function clicked(name, b)
  if not valid(b) then return false end
  local pressed = b:IsPressed(); local was = V.btnState[name]; V.btnState[name] = pressed
  return was and not pressed and b:IsHovered()
end

local ACTIONS = {"install", "body", "tow", "evac", "car", "exhibit", "sell"}
-- menu palette: dark panel over a blurred scene (like the game's pause and bank), part condition shown as a colored square
local M = {panel = {R = 0.01, G = 0.01, B = 0.01, A = 0.62}, rule = {R = 1, G = 1, B = 1, A = 0.12},
  ok = {R = 0.47, G = 0.78, B = 0.40, A = 1}, rust = {R = 0.86, G = 0.52, B = 0.22, A = 1}, none = {R = 1, G = 1, B = 1, A = 0.16},
  textMissing = {R = 1, G = 1, B = 1, A = 0.62}, textBlocked = {R = 1, G = 1, B = 1, A = 0.40}, warm = {R = 1, G = 0.93, B = 0.82, A = 1},
  sell = {R = 1, G = 1, B = 1, A = 0.55}, btnPrimary = {R = 0.20, G = 0.24, B = 0.15, A = 0.95}, btnPrimaryHover = {R = 0.30, G = 0.36, B = 0.22, A = 0.98}}
local function left(tb) pcall(function() tb:SetJustification(0) end); return tb end
local function block(tree, w, h, color)   -- a colored rectangle: condition square, bar, divider
  local sz = StaticConstructObject(ucls("SizeBox"), tree)
  pcall(function() sz:SetWidthOverride(w); sz:SetHeightOverride(h) end)
  local b = StaticConstructObject(ucls("Border"), tree); b:SetBrushColor(color)
  sz:AddChild(b)
  return sz, b
end
local function hadd(hb, w, fill, padL, valign)
  local s = hb:AddChildToHorizontalBox(w)
  pcall(function()
    if fill then s:SetSize({SizeRule = 1, Value = fill}) end
    s:SetPadding({Left = padL or 0, Top = 0, Right = 0, Bottom = 0}); s:SetVerticalAlignment(valign or 2)
  end)
  return s
end
local function vaddL(vb, w, top)
  local s = vb:AddChildToVerticalBox(w)
  pcall(function() s:SetPadding({Left = 0, Top = top or 0, Right = 0, Bottom = 0}); s:SetHorizontalAlignment(0) end)
  return s
end
local function styleButton(b, normal, hover)
  pcall(function()
    local st = b.WidgetStyle
    for _, k in ipairs({"Normal", "Hovered", "Pressed"}) do st[k].DrawAs = 3; st[k].TintColor = {SpecifiedColor = (k == "Normal") and normal or hover, ColorUseRule = 0} end
    b:SetStyle(st)
  end)
end

function V.buildUI()
  local p = pc(); if not p then return end
  local uw = WBL():Create(p, ucls("UserWidget"), p)
  local tree = uw.WidgetTree
  local canvas = StaticConstructObject(ucls("CanvasPanel"), tree); tree.RootWidget = canvas
  local root = StaticConstructObject(ucls("Overlay"), tree)
  local rs = canvas:AddChildToCanvas(root)
  rs:SetAnchors({Minimum = {X = 0, Y = 0}, Maximum = {X = 1, Y = 1}}); rs:SetOffsets({Left = 0, Top = 0, Right = 0, Bottom = 0})
  local blur = StaticConstructObject(ucls("BackgroundBlur"), tree); pcall(function() blur:SetBlurStrength(6) end)
  local bs = root:AddChildToOverlay(blur); pcall(function() bs:SetHorizontalAlignment(0); bs:SetVerticalAlignment(0) end)
  local shade = StaticConstructObject(ucls("Border"), tree); shade:SetBrushColor(C.shade)
  local ss = root:AddChildToOverlay(shade); pcall(function() ss:SetHorizontalAlignment(0); ss:SetVerticalAlignment(0) end)
  -- panel in the center; everything inside is left-aligned (reads top to bottom: what it is -> what to do -> parts -> actions)
  local panel = StaticConstructObject(ucls("Border"), tree); panel:SetBrushColor(M.panel)
  pcall(function() panel:SetPadding({Left = 40, Top = 30, Right = 40, Bottom = 26}) end)
  local ps = root:AddChildToOverlay(panel); pcall(function() ps:SetHorizontalAlignment(2); ps:SetVerticalAlignment(2) end)
  local vb = StaticConstructObject(ucls("VerticalBox"), tree); panel:SetContent(vb)
  local W = 860
  local width = StaticConstructObject(ucls("SizeBox"), tree); pcall(function() width:SetWidthOverride(W) end)
  vaddL(vb, width, 0)
  -- header: name and where it stands; condition and bar on the right
  local head = StaticConstructObject(ucls("HorizontalBox"), tree); width:AddChild(head)
  local hl = StaticConstructObject(ucls("VerticalBox"), tree); hadd(head, hl, 1, 0, 0)
  local title = left(text(tree, "ZIS-5", "title", 54, C.text)); vaddL(hl, title, 0)
  local stateT = left(text(tree, "", "body", 19, C.dim)); vaddL(hl, stateT, 2)
  local hr = StaticConstructObject(ucls("VerticalBox"), tree); hadd(head, hr, nil, 24, 2)
  local condT = left(text(tree, "", "body", 19, C.dim)); vaddL(hr, condT, 0)
  local barBox = StaticConstructObject(ucls("SizeBox"), tree); pcall(function() barBox:SetWidthOverride(220); barBox:SetHeightOverride(6) end)
  vaddL(hr, barBox, 8)
  local bar = StaticConstructObject(ucls("HorizontalBox"), tree); barBox:AddChild(bar)
  local fillB = StaticConstructObject(ucls("Border"), tree); fillB:SetBrushColor(M.ok)
  local restB = StaticConstructObject(ucls("Border"), tree); restB:SetBrushColor(M.none)
  local fillS = hadd(bar, fillB, 0.5); local restS = hadd(bar, restB, 0.5)
  -- next step
  local nextT = left(text(tree, "", "body", 23, M.warm)); vaddL(vb, nextT, 20)
  pcall(function() nextT:SetAutoWrapText(true); nextT:SetWrapTextAt(W) end)
  local msgT = left(text(tree, "", "body", 19, C.bad)); vaddL(vb, msgT, 6)
  pcall(function() msgT:SetAutoWrapText(true); msgT:SetWrapTextAt(W) end)
  vaddL(vb, (block(tree, W, 1, M.rule)), 18)
  -- parts: two columns, a row = condition square, name, detail on the right
  local cols = StaticConstructObject(ucls("HorizontalBox"), tree); vaddL(vb, cols, 16)
  local colBox, hdr, rows = {}, {}, {}
  for i, side in ipairs({"body", "engine"}) do
    local sz = StaticConstructObject(ucls("SizeBox"), tree); pcall(function() sz:SetWidthOverride((W - 48) / 2) end)
    hadd(cols, sz, nil, i == 2 and 48 or 0, 0)
    local c = StaticConstructObject(ucls("VerticalBox"), tree); sz:AddChild(c); colBox[side] = c
    local hb = StaticConstructObject(ucls("HorizontalBox"), tree)
    local hs = c:AddChildToVerticalBox(hb); pcall(function() hs:SetHorizontalAlignment(0) end)   -- 0 = Fill: full column width
    local name = left(text(tree, side == "body" and "Body" or "Engine", "body", 17, C.dim)); hadd(hb, name, 1)
    local cnt = left(text(tree, "", "body", 17, C.dim)); hadd(hb, cnt, nil)
    hdr[side] = cnt
  end
  for _, k in ipairs(V.ALL) do
    local c = colBox[V.PARTS[k].engine and "engine" or "body"]
    local hb = StaticConstructObject(ucls("HorizontalBox"), tree)
    local s = c:AddChildToVerticalBox(hb); pcall(function() s:SetPadding({Left = 0, Top = 7, Right = 0, Bottom = 0}); s:SetHorizontalAlignment(0) end)
    local chipBox, chip = block(tree, 10, 10, M.none); hadd(hb, chipBox, nil, 0, 2)
    local lt = left(text(tree, V.PARTS[k].label, "body", 19, C.text)); hadd(hb, lt, 1, 12)
    local qt = left(text(tree, "", "body", 17, C.dim)); hadd(hb, qt, nil, 8)
    rows[k] = {chip = chip, label = lt, q = qt, line = hb}
  end
  -- actions: the main one big, the rest in a row; "Sell" on its own and muted
  local prim, primT = button(tree, "", 26, 380); styleButton(prim, M.btnPrimary, M.btnPrimaryHover)
  vaddL(vb, prim, 22)
  local row = StaticConstructObject(ucls("HorizontalBox"), tree); vaddL(vb, row, 10)
  local btns = {}
  for _, a in ipairs(ACTIONS) do
    local b, tb = button(tree, a, 19, 150)
    if a == "sell" then tb:SetColorAndOpacity({SpecifiedColor = M.sell, ColorUseRule = 0}) end
    hadd(row, b, nil, (a == ACTIONS[1]) and 0 or 10)
    btns[a] = {b = b, t = tb}
  end
  -- footer: keys and "Back"
  local foot = StaticConstructObject(ucls("HorizontalBox"), tree); vaddL(vb, foot, 22)
  local keys = left(text(tree, "R  install the part in your hands       Hold R  remove a part       Esc  close", "body", 16, C.dim))
  hadd(foot, keys, 1, 0, 2)
  local closeB = button(tree, "Back", 20, 130); hadd(foot, closeB, nil, 16)
  root:SetVisibility(1)
  uw:AddToViewport(46)
  V.ui = {w = uw, panel = root, title = title, stateT = stateT, condT = condT, fillS = fillS, restS = restS, fillB = fillB,
    nextT = nextT, msgT = msgT, rows = rows, hdr = hdr, prim = prim, primT = primT, btns = btns, closeB = closeB, id = V.ui and V.ui.id}
end

local function nextBody(e)
  local b, list = bodyOf(e), MD(e).bodies
  for i, x in ipairs(list) do if x == b then return list[i % #list + 1] end end
  return list[1]
end
V.nextBody = nextBody
local LABEL = {install = "Install parts lying nearby", body = "Body", tow = "Hitch to your car", evac = "Call a tow truck",
  car = "Make it my car", exhibit = "Restore as exhibit", sell = "Sell"}
local SHORT = {install = "Install nearby", tow = "Hitch to car", evac = "Tow truck", car = "Make it my car", exhibit = "Exhibit", sell = "Sell"}
local function shown(e, a)
  if (e.buried or 0) > 0 then return a == "sell" end
  if a == "install" then return e.state == "wreck" and not complete(e) end
  if a == "tow" then return e.state == "wreck" and e.level ~= "Home" and not e.towed end
  if a == "evac" then return e.state == "wreck" and e.level ~= "Home" end
  if a == "exhibit" then return e.state == "wreck" and complete(e) and not e.stand end   -- the stand is a workshop
  if a == "car" then return ((e.state == "wreck" and complete(e)) or e.state == "exhibit") and e.level == "Home" end
  if a == "body" then return e.stand == true end
  if a == "sell" then return not e.stand end
end
-- which nearby parts can be installed right now (same rules as Install)
local function nearbyInstallable(e)
  local a = V.actors[e.id]; if not valid(a) then return {} end
  local ok, list = pcall(partsNear, e, a); if not ok then return {} end
  local need, out, seen = {}, {}, {}
  for _, k in ipairs(V.ALL) do need[k] = has(e, k) and (V.PARTS[k].n - (e.have[k] or 0)) or 0 end
  for _, p in ipairs(list) do
    if need[p.k] > 0 and mounted(e, p.k) and p.a.BeyondRepair ~= true then
      need[p.k] = need[p.k] - 1
      if not seen[p.k] then seen[p.k] = true; out[#out + 1] = V.PARTS[p.k].label:lower() end
    end
  end
  return out
end
-- the main action and the "what's next" line
local function plan(e)
  local missing, firstK = 0, nil
  for _, k in ipairs(MD(e).order) do
    local m = V.PARTS[k].n - (e.have[k] or 0)
    missing = missing + m
    if m > 0 and not firstK and mounted(e, k) then firstK = k end
  end
  if (e.buried or 0) > 0 then return nil, string.format("Buried. Dig it out with a shovel: %d cm to go.", e.buried) end
  if e.state == "exhibit" then return "car", "Restored and on display in your yard." end
  if missing == 0 then
    if e.level ~= "Home" then return e.towed and nil or "tow", e.towed and "Hitched to your car. Drive home and it comes along." or "Every part is in place. Bring it home: hitch it to your car or call a tow truck." end
    if e.stand then return "car", "Assembled. Drive it out as your car, or change the body first." end
    return "car", "Every part is in place. Make it your car or put it on display."
  end
  local near = nearbyInstallable(e)
  local parts = missing == 1 and "1 part" or (missing .. " parts")
  if #near > 0 then return "install", "Missing " .. parts .. ". Ready to go on now: " .. table.concat(near, ", ") .. "." end
  local tip = e.stand and "Hold a part and press R at its place." or "Look for it around the find spot with the metal detector, then dig."
  if firstK then return nil, "Missing " .. parts .. ". Next: the " .. V.PARTS[firstK].label:lower() .. ". " .. tip end
  return nil, "Missing " .. parts .. ". " .. tip
end
function V.refresh()
  local u = V.ui; if not (u and valid(u.w)) then return end
  local e = V.list[u.id]; if not e then return end
  pcall(function()
    local b, nm = bodyOf(e), MD(e).name
    u.title:SetText(FText(e.state == "exhibit" and (nm .. ", restored") or e.stand and (nm .. " on the stand") or (nm .. " wreck")))
    local where = e.stand and (b.label .. " body") or (e.towed and "Hitched to your car") or (e.level == "Home" and "In your yard") or ("Found at " .. e.level)
    u.stateT:SetText(FText(where))
    local c = V.condition(e)
    u.condT:SetText(FText(string.format("Condition %d%%", math.floor(c * 100 + 0.5))))
    pcall(function() u.fillS:SetSize({SizeRule = 1, Value = math.max(c, 0.001)}); u.restS:SetSize({SizeRule = 1, Value = math.max(1 - c, 0.001)}) end)
    u.fillB:SetBrushColor(c >= 0.9 and M.ok or M.rust)
    local primary, line = plan(e)
    u.nextT:SetText(FText(line or ""))
    u.msgT:SetText(FText(V.msg or ""))
    u.msgT:SetVisibility((V.msg and V.msg ~= "") and 4 or 1)
    -- parts
    local cnt = {body = {0, 0}, engine = {0, 0}}
    for _, k in ipairs(V.ALL) do u.rows[k].line:SetVisibility(1) end   -- rows for other models are hidden
    for _, k in ipairs(MD(e).order) do
      local r, info = u.rows[k], V.PARTS[k]
      local have, n = e.have[k] or 0, info.n
      local side = info.engine and "engine" or "body"
      cnt[side][1] = cnt[side][1] + have; cnt[side][2] = cnt[side][2] + n
      local cs = condOf(e, k)
      local rusty = cs:find("r", 1, true) ~= nil
      local q, chip, tcol = "", M.none, M.textMissing
      if not mounted(e, k) and have < n then
        q, tcol = "needs " .. V.PARTS[info.needs].label:lower(), M.textBlocked
      elseif have >= n then
        chip, tcol = rusty and M.rust or M.ok, C.text
        q = rusty and "rusty" or "good"
      elseif have > 0 then
        chip, tcol, q = M.rust, C.text, have .. " / " .. n
      else
        q = n > 1 and ("0 / " .. n) or "missing"
      end
      r.chip:SetBrushColor(chip)
      r.label:SetColorAndOpacity({SpecifiedColor = tcol, ColorUseRule = 0})
      r.q:SetText(FText(q))
      r.line:SetVisibility(e.state == "exhibit" and 1 or 4)
    end
    for side, v in pairs(cnt) do u.hdr[side]:SetText(FText(v[1] .. " / " .. v[2])) end
    -- actions
    local function labelOf(a, short)
      if a == "evac" then return (short and SHORT.evac or LABEL.evac) .. "  " .. eur(V.evacPrice) end
      if a == "sell" then return "Sell  " .. eur(sellValue(e)) end
      if a == "body" then
        local nb = nextBody(e)
        return "Switch to " .. nb.label .. (V.owned[nb.k] and "" or ("  " .. eur(nb.price)))
      end
      return short and SHORT[a] or LABEL[a]
    end
    u.primaryAction = primary and shown(e, primary) and primary or nil
    u.primT:SetText(FText(u.primaryAction and labelOf(u.primaryAction, false) or ""))
    u.prim:SetVisibility(u.primaryAction and 0 or 1)
    for _, a in ipairs(ACTIONS) do
      u.btns[a].t:SetText(FText(labelOf(a, true)))
      u.btns[a].b:SetVisibility((shown(e, a) and a ~= u.primaryAction) and 0 or 1)
    end
  end)
end
function V.setOpen(open, id)
  local p = pc()
  if open then
    if not (V.ui and valid(V.ui.w)) then V.buildUI() end
    V.ui.id = id; V.msg = nil; V.refresh()
  end
  V.open = open
  if V.ui and valid(V.ui.panel) then V.ui.panel:SetVisibility(open and 0 or 1) end
  pcall(function()
    p.bShowMouseCursor = open
    if open then WBL():SetInputMode_GameAndUIEx(p, nil, 0, false, false) else WBL():SetInputMode_GameOnly(p, false) end
    p:SetIgnoreLookInput(open)
    p.UIOpen = open
  end)
end

-- E on a wreck (StaticInteractable_C:Interacted, a BP post-hook)
local function onInteracted(ctx)
  local a = ctx:get()
  if not (valid(a) and V.WRECK_CLASS[a:GetClass():GetFName():ToString()]) then return end
  for id, act in pairs(V.actors) do
    if valid(act) and act:GetFullName() == a:GetFullName() then
      -- the game calls Interacted itself when the object spawns (state restore), that's not an E press
      if os.clock() - ((V.spawnedAt or {})[id] or 0) < 2 then return end
      local p = pc(); local l, m = act:K2_GetActorLocation(), p.Pawn:K2_GetActorLocation()
      if (l.X - m.X) ^ 2 + (l.Y - m.Y) ^ 2 > V.reach ^ 2 then return end
      log("vehicles: interacted with wreck #" .. id); V.setOpen(true, id)
      local e = V.list[id]; if e and e.hidden and N.isHost() then e.hidden = nil; changed(e) end
      return
    end
  end
end

-- ===== loop =====
function V.step()
  local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
  -- hooks (game classes don't load right away)
  if not V.hooked then
    local ok1 = pcall(RegisterHook, "/Game/StaticInteractable.StaticInteractable_C:Interacted", function(ctx) pcall(onInteracted, ctx) end)
    local ok2 = pcall(RegisterHook, "/Script/Engine.GameplayStatics:OpenLevel", function(ctx, world, name)
      pcall(function() onOpenLevel(name:get():ToString()) end)
    end)
    local ok3 = pcall(RegisterHook, "/Game/Items/Tools/Shovels/ShovelParent.ShovelParent_C:Dig", function(ctx) pcall(onDig, ctx:get()) end)
    local GI = "/Game/Saving/OstaGameInstance.OstaGameInstance_C:"
    local ok4 = pcall(RegisterHook, GI .. "SaveItems", function(self, obj)
      local ok, err = pcall(function() V.onSaveItems(obj:get()) end)
      if not ok then log("vehicles: save hook failed " .. tostring(err)) end
    end)
    local ok5 = pcall(RegisterHook, GI .. "DeleteRefreshableLevels", function()
      local ok, err = pcall(V.onRefresh)
      if not ok then log("vehicles: refresh hook failed " .. tostring(err)) end
    end)
    if ok1 then
      V.hooked = true
      log("vehicles: hooks interact/openlevel/dig/save/refresh " .. tostring(ok1) .. "/" .. tostring(ok2) .. "/" .. tostring(ok3) ..
        "/" .. tostring(ok4) .. "/" .. tostring(ok5))
    end
  end
  local wk = worldKey(p:GetWorld())
  if V.world ~= wk then
    V.world = wk; V.actors = {}; V.ui = nil; V.open = false; V.ready = nil; V.lootDone = {}; V.rusted = {}
    for _, x in ipairs(V.elsewhere or {}) do x.done = nil end
    V.enteredAt = os.clock()
  end
  if not V.ready then
    if os.clock() - (V.enteredAt or 0) < 3 then return end   -- let the map and the save finish loading
    if not ZAssets.ready then return end
    V.ready = true
    if N.isHost() then
      if not V.load() then V.generateInitial() end
      -- heights of the find spots (from the ground), buried parts on the first visit to the map
      local lvl = level()
      for _, e in pairs(V.list) do
        if e.level == lvl and e.needSpot then
          local x, y, z, yaw = V.wreckSpot(lvl)
          if x then
            e.x, e.y, e.z, e.yaw, e.lootX, e.lootY, e.lootLevel = x, y, z, yaw, x, y, lvl
            e.needSpot, e.needZ = nil, nil; V.save(); broadcast(e)
            log(string.format("vehicles: wreck #%d placed on %s at %.0f,%.0f", e.id, lvl, x, y))
          else log("vehicles: no spot for wreck #" .. e.id .. " on " .. lvl) end
        end
      end
      V.placeElsewhere(lvl)
      -- a wreck brought home onto a taken spot moves to a free one nearby
      for _, e in pairs(V.list) do
        if lvl == "Home" and e.level == lvl and e.needZ and not e.stand and homeBusy(e, e.x, e.y) then
          local x, y = V.freeHomeSpot(e)
          if x then e.x, e.y = x, y; log(string.format("vehicles: wreck #%d moved to a free spot in the yard %.0f,%.0f", e.id, x, y))
          else log("vehicles: no free spot in the yard for wreck #" .. e.id) end
        end
      end
      for _, e in pairs(V.list) do
        if e.level == lvl and e.needZ then local z = groundZ(e.x, e.y, e.z); if z then e.z = z; e.needZ = nil; V.save() end end
      end
      for _, e in pairs(V.list) do   -- a find field can exist without its wreck (it was towed home)
        if e.state == "wreck" and e.needLoot and not e.needSpot and lootOrigin(e) == lvl and not (e.level == lvl and e.needZ) then spawnLoot(e); V.save() end
      end
    else
      N.send("vget")
    end
    V.sync()
  end
  if os.clock() - (V.slowAt or 0) > 1 then
    V.slowAt = os.clock()
    pcall(V.rustPass)
    if N.isHost() then
      local lvl = level()
      for _, e in pairs(V.list) do
        if e.hidden and e.level == lvl and not e.needSpot then
          for _, pw in ipairs(FindAllOf("OstaPlayerCharacter_C") or {}) do
            if valid(pw) and alive(pw) then
              local l = pw:K2_GetActorLocation()
              if (l.X - e.x) ^ 2 + (l.Y - e.y) ^ 2 < V.findRadius ^ 2 then e.hidden = nil; changed(e); log("vehicles: wreck #" .. e.id .. " found"); break end
            end
          end
        end
      end
    end
  end
  if V.open then
    local u = V.ui
    local function go(a) V.request(a, nil, (a == "body") and V.list[u.id] and nextBody(V.list[u.id]).k or nil) end
    if u.primaryAction and clicked("primary", u.prim) then go(u.primaryAction) end
    for _, a in ipairs(ACTIONS) do if clicked(a, u.btns[a].b) then go(a) end end
    if clicked("close", u.closeB) then V.setOpen(false) end
    local esc = false; pcall(function() esc = p:IsInputKeyDown({KeyName = FName("Escape")}) end)
    if esc then V.setOpen(false) end
    local act = V.actors[u.id]
    if valid(act) then
      local l, m = act:K2_GetActorLocation(), p.Pawn:K2_GetActorLocation()
      if (l.X - m.X) ^ 2 + (l.Y - m.Y) ^ 2 > V.reach ^ 2 then V.setOpen(false) end
    end
  end
end

if not V.loop then
  V.loop = LoopInGameThreadAfterFrames(3, function()
    local ok, err = xpcall(V.step, debug.traceback)
    if not ok and not V.errShown then V.errShown = true; log("zis5_wrecks error: " .. tostring(err)) end
  end)
end
log("zis5_wrecks on")
return V
