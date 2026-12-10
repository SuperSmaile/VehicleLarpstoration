-- Книга-справочник «Грузовики СССР» (ZIS5Book_C, наследник книги игры BookParent_C).
--   Пока вид запчасти не опознан — в мире она «Truck part, unknown» и продаётся за четверть цены.
--   С книгой в руках названия видны (справочник открыт). «Использовать» книгу, глядя на запчасть, — игра сама
--   показывает окно опознания (CheckableItems книги = все запчасти), мод запоминает вид навсегда (V.known, строка k|).
--   Кооп: гость шлёт vident|вид хосту, хост рассылает vknown|список.
--   Книга продаётся в магазинах Эстонии (StoresNew), если её там нет на прилавке.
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
B.defaults = B.defaults or {}   -- класс -> {name, price} из CDO
local function defaultsOf(a, k)
  local d = B.defaults[k]
  if d then return d end
  pcall(function() local cdo = a:GetClass():GetCDO(); d = {name = cdo.ItemName:ToString(), price = tonumber(cdo.DefaultPrice) or 0} end)
  if d then B.defaults[k] = d end
  return d
end
-- имена и цены запчастей в мире: не опознан и книга не в руках — «неизвестная», четверть цены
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

-- опознание: книгу использовали (BookParent_C:UseEvent — BP, хук после; окно игры уже показано)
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
-- у ZNet один обработчик на команду: vget остовов (zis5_wrecks) вызываем, затем шлём опознанное
local prevVget = N.handlers.vget
if prevVget and not B.vgetWrapped or B.vgetWrapped ~= prevVget then
  local base = prevVget
  local wrapped = function(m, from)
    if base then base(m, from) end
    if N.isHost() then N.sendTo(from, "vknown|" .. B.knownStr()) end
  end
  N.on("vget", wrapped); B.vgetWrapped = wrapped
end

-- магазины Эстонии (StoresNew): книга на прилавке, если её на карте нет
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
