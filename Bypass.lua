if not (getgc and hookfunction) then return end

local getconstants = getconstants or (debug and debug.getconstants)
local getupvalues = getupvalues or (debug and debug.getupvalues)
local getupvalue = getupvalue or (debug and debug.getupvalue)
local setupvalue = setupvalue or (debug and debug.setupvalue)
if not getconstants then return end

local env = getfenv()
local newcc = rawget(env, "newcclosure") or function(f) return f end

local LP = game:GetService("Players").LocalPlayer
local rawKick = LP.Kick

local hooked = setmetatable({}, { __mode = "k" })
local done = {}

local function getconsts(fn)
    local ok, c = pcall(getconstants, fn)
    if not ok or type(c) ~= "table" then return nil end
    return c
end

local function matchAll(fn, needed, forbidden)
    local c = getconsts(fn)
    if not c then return false end
    local seen = {}
    for i = 1, #c do
        local v = c[i]
        if type(v) == "string" then seen[v] = true end
    end
    for i = 1, #needed do
        if not seen[needed[i]] then return false end
    end
    if forbidden then
        for i = 1, #forbidden do
            if seen[forbidden[i]] then return false end
        end
    end
    return true
end

local function scanGc(needed, forbidden)
    local gc = getgc()
    for i = 1, #gc do
        local fn = gc[i]
        if type(fn) == "function" and not hooked[fn] and matchAll(fn, needed, forbidden) then
            return fn
        end
    end
    return nil
end

local badActions = { kick=true, crash=true, kill=true, log=true, warn=true, notify=true, ban=true, detect=true }

local function stub(name, needed, forbidden, retvals)
    if done[name] then return true end
    local fn = scanGc(needed, forbidden)
    if not fn then return false end
    local repl = newcc(function()
        if not retvals then return end
        return table.unpack(retvals)
    end)
    local ok = pcall(hookfunction, fn, repl)
    if ok then hooked[fn] = true; done[name] = true; return true end
    return false
end

local function gate(name, needed, forbidden)
    if done[name] then return true end
    local fn = scanGc(needed, forbidden)
    if not fn then return false end
    local orig
    local repl = newcc(function(a, b, c, ...)
        if type(a) == "string" and badActions[a] then return end
        if type(b) == "string" and badActions[b] then return end
        if orig then return orig(a, b, c, ...) end
    end)
    local ok, ret = pcall(hookfunction, fn, repl)
    if ok then orig = ret; hooked[fn] = true; done[name] = true; return true end
    return false
end

local function hookKick()
    if done.kick then return true end
    local repl = newcc(function(self, ...)
        if self == LP then return end
        if typeof(self) == "Instance" and self:IsA("Player") then
            error("Cannot kick a non-local Player from a LocalScript", 0)
        end
        error("Expected ':' not '.' calling member function Kick", 0)
    end)
    local ok = pcall(hookfunction, rawKick, repl)
    if ok then done.kick = true; return true end
    return false
end

local xboxTag = " - On Xbox"

local tasks = {
    function() return stub("idxDet",  { "indexInstance", "GetChildren" }, { xboxTag }, { false }) end,
    function() return stub("nidxDet", { "newindexInstance", "AllowThirdPartySales" }, { xboxTag }, { false }) end,
    function() return stub("ncDet",   { "namecallInstance" }, { xboxTag }, { false }) end,
    function() return stub("ieDet",   { "indexEnum", "Name" }, { xboxTag }, { false }) end,
    function() return stub("neDet",   { "namecallEnum" }, { xboxTag }, { false }) end,
    function() return stub("check",   { "failed to load", "meshcontentprovider failed to process" }, { xboxTag }, { false }) end,
    function() return gate("send",    { "LastUpdate", "NewEncrypt", "Key" }, { xboxTag }) end,
    function() return gate("fire",    { "REMOTE_SEND", "RateLimits", "RemoteEvent", "Object" }, { xboxTag }) end,
    hookKick,
}

local function passAll()
    local all = true
    for i = 1, #tasks do
        if not tasks[i]() then all = false end
    end
    return all
end

passAll()

if not (done.send and done.idxDet and done.ncDet and done.kick) then
    task.spawn(function()
        local deadline = os.clock() + 30
        local wait = 0.05
        while os.clock() < deadline do
            if passAll() then break end
            task.wait(wait)
            if wait < 1 then wait = wait * 1.4 end
        end
    end)
end

getgenv().__AdonisBypasset = done

task.wait(3)

warn('Done!')
