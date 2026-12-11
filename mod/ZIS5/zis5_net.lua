-- ZIS-5 mod networking. Without co-op it sends nothing: the player is the host and everything runs locally.
-- With LARP-Together, messages go through its bridge (coop_bridge.lua), which is a set of UE4SS shared variables:
--   bridge_ver        the bridge exists (co-op mod is installed)
--   bridge_channels   comma-separated list of mod channels; this mod adds "zis5"
--   zis5_tx           outgoing: lines "<to>\t<message>\n", to = host | all | <player id>; the bridge reads it
--   zis5_rx           incoming: lines "<from>\t<message>\n"; the bridge writes it, this mod reads it
-- Messages look like coop_net ones: "cmd|arg|arg", the handler gets the parts {"zis5","v1",cmd,arg...} and the sender id.
local N = _G.ZNet or {handlers = {}}
_G.ZNet = N
local CH = "zis5"

local function sv(name)
  local ok, v = pcall(function() return ModRef:GetSharedVariable(name) end)
  if ok then return v end
  return nil
end
local function setsv(name, v) pcall(function() ModRef:SetSharedVariable(name, v) end) end

function N.bridge() return sv("bridge_ver") ~= nil end
-- host = server (in single player you're the server too)
function N.isHost()
  local p = pc(); if not p then return true end
  local ok, r = pcall(function() return KSL():IsServer(p) end)
  return (not ok) or r == true
end

local function split(s)
  local t = {}
  for part in (s .. "|"):gmatch("([^|]*)|") do t[#t + 1] = part end
  return t
end
local function dispatch(msg, from)
  local parts = split(msg)
  table.insert(parts, 1, "v1"); table.insert(parts, 1, CH)
  local fn = N.handlers[parts[3]]
  if not fn then log("net: no handler for " .. tostring(parts[3])); return end
  local ok, err = xpcall(fn, debug.traceback, parts, from)
  if not ok then log("net handler " .. parts[3] .. " failed: " .. tostring(err)) end
end
N.dispatch = dispatch

local function push(to, msg)
  if not N.bridge() then return end
  setsv(CH .. "_tx", (sv(CH .. "_tx") or "") .. to .. "\t" .. msg .. "\n")
end

function N.on(cmd, fn) N.handlers[cmd] = fn end
-- player -> host (the host just runs it)
function N.send(msg) if N.isHost() then dispatch(msg, "host") else push("host", msg) end end
-- host -> one player (id from the handler)
function N.sendTo(to, msg) if to == nil or to == "host" then dispatch(msg, "host") else push(to, msg) end end
-- host -> every guest (not to itself)
function N.broadcast(msg) if N.isHost() then push("all", msg) end end

local function register()
  local ch = sv("bridge_channels") or ""
  if not ("," .. ch .. ","):find("," .. CH .. ",", 1, true) then
    setsv("bridge_channels", ch == "" and CH or (ch .. "," .. CH))
  end
end
function N.poll()
  register()
  local rx = sv(CH .. "_rx")
  if rx and rx ~= "" then
    setsv(CH .. "_rx", "")
    for line in rx:gmatch("[^\n]+") do
      local from, msg = line:match("^(.-)\t(.*)$")
      if msg then dispatch(msg, from) end
    end
  end
end
if not N.loop then
  N.loop = LoopInGameThreadWithDelay(50, function()
    local ok, err = pcall(N.poll)
    if not ok and not N.errShown then N.errShown = true; log("zis5_net error: " .. tostring(err)) end
  end)
end
log("zis5_net on, bridge " .. tostring(N.bridge()))
return N
