-- Vehicle Larpstoration, a standalone Osta mod: six ZIS-5 variants you can own and drive, wrecks on the maps with spare parts
-- (body and engine come apart piece by piece), and a shovel rack. Assets live in the LogicMods/ZIS5Assets pak.
-- Runs fine on its own. Plays nice with LARP-Together (co-op): every UE4SS mod has its own Lua state,
-- so networking goes through its bridge of shared variables (zis5_net.lua). Everyone in the session needs this mod.
local MODDIR = debug.getinfo(1, "S").source:match("^@(.*)Scripts") or ""
local DEV = os.getenv("COOP_TAG")          -- test runs (session.sh / launch.sh); nil for players
local logFile
local function log(msg)
  local line = os.date("%H:%M:%S ") .. msg
  print("[ZIS5] " .. line .. "\n")
  if DEV then
    if not logFile then logFile = io.open(MODDIR .. "zis5_" .. DEV .. "_" .. os.date("%H%M%S") .. ".log", "a") end
    if logFile then logFile:write(line .. "\n"); logFile:flush() end
  end
end
local function KSL() return StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end
local function GS() return StaticFindObject("/Script/Engine.Default__GameplayStatics") end
-- the local controller that has a pawn (stale ones linger in memory after a map change)
local function pc()
  local best
  for _, p in ipairs(FindAllOf("PlayerController") or {}) do
    if p:IsValid() and p:IsLocalController() then
      local pawn = p.Pawn
      if pawn and pawn:IsValid() then return p end
      best = best or p
    end
  end
  return best
end
-- a living actor: valid, not being destroyed, and not "parked" by the game at (0,0,0)
local function alive(a)
  if not (a and a:IsValid()) then return false end
  local ok, dying = pcall(function() return a:IsActorBeingDestroyed() end)
  return not (ok and dying)
end
local function worldKey(w)
  if not (w and w:IsValid()) then return "none" end
  local ok, addr = pcall(function() return w:GetAddress() end)
  return w:GetFullName() .. "@" .. tostring(ok and addr or "?")
end
_G.log, _G.pc, _G.GS, _G.KSL, _G.MODDIR, _G.alive, _G.worldKey = log, pc, GS, KSL, MODDIR, alive, worldKey

for _, f in ipairs({"zis5_net.lua", "zis5_assets.lua", "zis5_wrecks.lua", "zis5_rack.lua", "zis5_fit.lua", "zis5_book.lua"}) do
  local ok, err = xpcall(function() dofile(MODDIR .. f) end, debug.traceback)
  if not ok then log("load " .. f .. " failed: " .. tostring(err)) end
end

-- test command channel (COOP_TAG only): ZIS5/cmd.txt, lines "<TAG>:lua <code>", "<TAG>:luafile <file>",
-- "<TAG>:exec <console command>"; no tag means every copy runs it
if DEV then
  local seen = 0
  local function handle(cmd)
    if cmd:sub(1, 4) == "lua " then
      local f, e = load(cmd:sub(5), "cmd", "t", _ENV)
      if not f then log("lua compile: " .. e) else local r = f(); if r ~= nil then log("lua -> " .. tostring(r)) end end
    elseif cmd:sub(1, 8) == "luafile " then
      local f, e = loadfile(MODDIR .. cmd:sub(9), "t", _ENV)
      if not f then log("luafile compile: " .. tostring(e)) else local r = f(); if r ~= nil then log("luafile -> " .. tostring(r)) end end
    elseif cmd:sub(1, 5) == "exec " then
      local p = pc(); if p then KSL():ExecuteConsoleCommand(p, cmd:sub(6), p) end
    else log("unknown cmd: " .. cmd) end
  end
  LoopInGameThreadWithDelay(500, function()
    local ok, err = xpcall(function()
      local f = io.open(MODDIR .. "cmd.txt", "r"); if not f then return end
      local lines = {}
      for l in f:lines() do lines[#lines + 1] = l end
      f:close()
      if #lines < seen then seen = 0 end
      for i = seen + 1, #lines do
        local tag, rest = lines[i]:match("^(%w+):(.*)$")
        if not tag then rest = lines[i] end
        if (not tag or tag == DEV) and rest ~= "" then
          local ok2, err2 = xpcall(handle, debug.traceback, rest)
          if not ok2 then log("cmd failed: " .. tostring(err2)) end
        end
      end
      seen = #lines
    end, debug.traceback)
    if not ok then log("cmd poll failed: " .. tostring(err)) end
  end)
end
log("ZIS5 mod loaded" .. (DEV and (" tag=" .. DEV) or ""))
