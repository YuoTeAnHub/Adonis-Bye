if not (getgc and hookfunction and getconstants) then return end

local env = getfenv()
local newcc = rawget(env, "newcclosure") or function(f) return f end

local LP = game:GetService("Players").LocalPlayer
local rawKick = LP.Kick

local hooked = {}
local done = {}

local function getconsts(fn)
    local ok, c = pcall(getconstants, fn)
    if not ok or type(c) ~= "table" then return nil end
    return c
end

local function matchAll(fn, needed)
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
    return true
end

local function scanGc(needed)
    local gc = getgc()
    for i = 1, #gc do
        local fn = gc[i]
        if type(fn) == "function" and not hooked[fn] and matchAll(fn, needed) then
            return fn
        end
    end
    return nil
end

local badActions = { kick=true, crash=true, kill=true, log=true, warn=true, notify=true, ban=true, detect=true }

local function hookGateFn(name, needed)
    if done[name] then return true end
    local fn = scanGc(needed)
    if not fn then return false end
    local orig
    local ok = pcall(function()
        orig = hookfunction(fn, newcc(function(a, action, info, ...)
            if type(action) == "string" and badActions[action] then return end
            return orig(a, action, info, ...)
        end))
    end)
    if ok and orig then hooked[fn] = true; done[name] = true; return true end
    return false
end

local function hookStubFn(name, needed, retvals)
    if done[name] then return true end
    local fn = scanGc(needed)
    if not fn then return false end
    local ok = pcall(hookfunction, fn, newcc(function()
        if not retvals then return end
        return table.unpack(retvals)
    end))
    if ok then hooked[fn] = true; done[name] = true; return true end
    return false
end

local function hookKick()
    if done.kick then return true end
    local ok = pcall(hookfunction, rawKick, newcc(function(self, ...)
        if self == LP then return end
        if typeof(self) == "Instance" and self:IsA("Player") then
            error("Cannot kick a non-local Player from a LocalScript", 0)
        end
        error("Expected ':' not '.' calling member function Kick", 0)
    end))
    if ok then done.kick = true; return true end
    return false
end

local tasks = {
    function() return hookStubFn("mobile",     { " - On Xbox", " - On mobile" }, { true }) end,
    function() return hookStubFn("check",      { "failed to load", "meshcontentprovider failed to process" }, { false }) end,
    function() return hookStubFn("idxDet",     { "indexInstance" }) end,
    function() return hookStubFn("ncDet",      { "namecallInstance" }) end,
    function() return hookStubFn("hookDet",    { "hookedFunction" }) end,
    function() return hookStubFn("mmDet",      { "hookedMetamethod" }) end,
    function() return hookStubFn("cclDet",     { "cclosure" }) end,
    function() return hookStubFn("envDet",     { "hookedEnvironment" }) end,
    function() return hookGateFn("send",       { "LastUpdate", "Fire", "NewEncrypt", "Key" }) end,
    function() return hookGateFn("fire",       { "REMOTE_SEND", "RateLimits", "RemoteEvent", "Object" }) end,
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

if not (done.idxDet and done.ncDet and done.send and done.fire and done.kick) then
    task.spawn(function()
        local deadline = os.clock() + 25
        local wait = 0.1
        while os.clock() < deadline do
            if passAll() then break end
            task.wait(wait)
            if wait < 1 then wait = wait * 1.5 end
        end
    end)
end

getgenv().__ADONIS_BYPASSED = done
