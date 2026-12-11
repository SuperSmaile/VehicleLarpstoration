-- "Soviet Trucks" field guide (ZIS5Book_C, a child of the game's book BookParent_C).
--   Until a part type is identified it shows up as "Truck part, unknown" and sells for a quarter of the price.
--   Hold the book and the names show up (the guide is open). "Use" the book while looking at a part and the game
--   shows its own identify window (the book's CheckableItems = every part); the mod remembers the type forever (V.known, line k|).
--   Co-op: a guest sends vident|type to the host, the host broadcasts vknown|list.
--   The book is sold in Estonian shops (StoresNew) when there isn't one on the counter already.
local V, N = _G.ZWrecks, _G.ZNet
local B = _G.ZBook or {}
_G.ZBook = B
B.CLS = "/Game/Mods/ZIS5Assets/Items/ZIS5Book.ZIS5Book_C"
B.unknownName, B.unknownPrice = "Truck part, unknown", 0.25
local function valid(o) return o ~= nil and o ~= false and o:IsValid() end
local CLS = {}
for k, info in pairs(V.PARTS) do CLS[info.cls:match("([^%.]+)$")] = k end
V.known = V.known or {}

local function holdingBook(pawn)
  local ok, r = pcall(function()
    for _, it in ipairs({pawn.EquippedItem, pawn.ItemInHand}) do
      if valid(it) and it:GetClass():GetFName():ToString() == "ZIS5Book_C" then return true end
    end
    return false
  end)
  return ok and r
end
B.defaults = B.defaults or {}   -- class -> {name, price} from the CDO
local function defaultsOf(a, k)
  local d = B.defaults[k]
  if d then return d end
  pcall(function() local cdo = a:GetClass():GetCDO(); d = {name = cdo.ItemName:ToString(), price = tonumber(cdo.DefaultPrice) or 0} end)
  if d then B.defaults[k] = d end
  return d
end
-- part names and prices in the world: not identified and no book in hand means "unknown" at a quarter price
B.state = B.state or {}
function B.namePass()
  local p = pc(); local pawn = p and p.Pawn
  local reading = valid(pawn) and holdingBook(pawn)
  for _, info in pairs(V.PARTS) do
    local short = info.cls:match("([^%.]+)$")
    local k = CLS[short]
    for _, a in ipairs(FindAllOf(short) or {}) do
      if valid(a) and alive(a) then
        local show = V.known[k] or reading
        local key = a:GetFullName()
        if B.state[key] ~= show then
          local d = defaultsOf(a, k)
          if d then
            pcall(function()
              a.ItemName = show and d.name or B.unknownName
              a.CrosshairDisplayName = show and d.name or B.unknownName
              if not a.IsForSale then
                a.DefaultPrice = (V.known[k]) and d.price or math.floor(d.price * B.unknownPrice)
                a:SetCurrentPrice(); a:RefreshPriceTag()
              end
            end)
            B.state[key] = show
          end
        end
      end
    end
  end
end

-- identifying: the book was used (BookParent_C:UseEvent, a BP post-hook; the game window is already up)
function B.identify(k, from)
  if not (k and V.PARTS[k]) or V.known[k] then return end
  if N.isHost() then
    V.known[k] = true; V.save(); B.state = {}
    N.broadcast("vknown|" .. B.knownStr())
    log("book: identified " .. k .. (from and (" by " .. from) or ""))
  else
    V.known[k] = true; B.state = {}
    N.send("vident|" .. k)
  end
end
function B.knownStr()
  local t = {}; for _, k in ipairs(V.ALL) do if V.known[k] then t[#t + 1] = k end end
  return table.concat(t, ",")
end
local function lookedAt(p, pawn)
  local KS = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
  local cam = pawn.FirstPersonCamera; local cl, fw = cam:K2_GetComponentLocation(), cam:GetForwardVector()
  local hit, clear = {}, {R = 0, G = 0, B = 0, A = 0}
  pcall(function() KS:LineTraceSingle(p:GetWorld(), cl, {X = cl.X + fw.X * 300, Y = cl.Y + fw.Y * 300, Z = cl.Z + fw.Z * 300}, 0, true, {pawn}, 0, hit, true, clear, clear, 0) end)
  local actor
  if hit.bBlockingHit ~= true then return nil end
  pcall(function() local c = hit.Component; if c and c.Get then c = c:Get() end; actor = c:GetOwner() end)
  if valid(actor) then return CLS[actor:GetClass():GetFName():ToString()] end
end
local function onBookUsed(book)
  if not (valid(book) and book:GetClass():GetFName():ToString() == "ZIS5Book_C") then return end
  local p = pc(); local pawn = p and p.Pawn; if not valid(pawn) then return end
  local k = lookedAt(p, pawn)
  if k then B.identify(k) end
end
N.on("vident", function(m, from) if N.isHost() then B.identify(m[4], tostring(from)) end end)
N.on("vknown", function(m)
  if N.isHost() then return end
  V.known = {}; for k in (m[4] or ""):gmatch("[^,]+") do V.known[k] = true end
  B.state = {}
end)
-- ZNet has one handler per command: run the wrecks vget (zis5_wrecks) first, then send what's identified
local prevVget = N.handlers.vget
if prevVget and not B.vgetWrapped or B.vgetWrapped ~= prevVget then
  local base = prevVget
  local wrapped = function(m, from)
    if base then base(m, from) end
    if N.isHost() then N.sendTo(from, "vknown|" .. B.knownStr()) end
  end
  N.on("vget", wrapped); B.vgetWrapped = wrapped
end

-- Estonian shops (StoresNew): put the book on the counter if there's none on the map
B.shopLevel = "StoresNew"
function B.stockMarket()
  if not N.isHost() then return end
  for _, a in ipairs(FindAllOf("ZIS5Book_C") or {}) do if valid(a) and alive(a) then return end end
  local slot = V.freeSlot and V.freeSlot(); if not slot then return end
  local cls = ZAssets.load(B.CLS); if not valid(cls) then return end
  local l = slot:K2_GetActorLocation()
  local xf = {Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Translation = {X = l.X, Y = l.Y, Z = l.Z + 10}, Scale3D = {X = 1, Y = 1, Z = 1}}
  local a = GS():BeginDeferredActorSpawnFromClass(pc():GetWorld(), cls, xf, 1, nil, 0)
  pcall(function() a.IsForSale = true; a.SellingPrice = 5900 end)
  GS():FinishSpawningActor(a, xf, 0)
  pcall(function() a:SetCurrentPrice(); a:RefreshPriceTag() end)
  log("book: handbook for sale on " .. B.shopLevel)
end

if not B.loop then
  B.loop = LoopInGameThreadWithDelay(1000, function()
    local ok, err = pcall(function()
      if not B.hooked then
        B.hooked = pcall(RegisterHook, "/Game/Items/BookParent.BookParent_C:UseEvent", function(self) pcall(onBookUsed, self:get()) end)
        if B.hooked then log("book: use hook on") end
      end
      local p = pc(); if not (p and p.Pawn and p.Pawn:IsValid()) then return end
      local wk = worldKey(p:GetWorld())
      if B.world ~= wk then B.world = wk; B.state = {}; B.stocked = nil; B.enteredAt = os.clock() end
      B.namePass()
      local lvl = ""; pcall(function() lvl = GS():GetCurrentLevelName(p, true):ToString() end)
      if lvl == B.shopLevel and not B.stocked and os.clock() - (B.enteredAt or 0) > 6 then B.stocked = true; B.stockMarket() end
    end)
    if not ok and not B.errShown then B.errShown = true; log("zis5_book error: " .. tostring(err)) end
  end)
end
log("zis5_book on")
return B
