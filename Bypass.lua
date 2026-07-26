if not (getgc and hookfunction and getconstants) then
    return
end

local env   = getfenv()
local newcc = rawget(env, "newcclosure") or function(f) return f end

local LP = game:GetService("Players").LocalPlayer
local rawKick = LP.Kick

local hooked = {}

local function constsSet(fn)
    local ok, c = pcall(getconstants, fn)
    if not ok or type(c) ~= "table" then return nil end
    local s = {}
    for _, v in c do if type(v) == "string" then s[v] = true end end
    return s
end

local function hasAll(fn, needed)
    local s = constsSet(fn)
    if not s then return false end
    for i = 1, #needed do if not s[needed[i]] then return false end end
    return true
end

local function findByConsts(needed)
    local gc = getgc()
    for i = 1, #gc do
        local fn = gc[i]
        if type(fn) == "function" and not hooked[fn] and hasAll(fn, needed) then
            return fn
        end
    end
    return nil
end

local actionSet = { kick = true, crash = true, kill = true, log = true }

local function hookDetected()
    local fn = findByConsts({ " - On Xbox", " - On mobile" })
    if not fn then return false end
    local ok = pcall(hookfunction, fn, newcc(function() return true end))
    if ok then hooked[fn] = true return true end
    return false
end

local function hookSend()
    local fn = findByConsts({ "LastUpdate", "Fire", "NewEncrypt", "Key" })
    if not fn then return false end
    local orig
    local ok = pcall(function()
        orig = hookfunction(fn, newcc(function(com, action, info, ...)
            if type(action) == "string" and actionSet[action] and type(info) == "string" then
                return
            end
            return orig(com, action, info, ...)
        end))
    end)
    if ok and orig then hooked[fn] = true return true end
    return false
end

local function hookFire()
    local fn = findByConsts({ "REMOTE_SEND", "RateLimits", "RemoteEvent", "Object" })
    if not fn then return false end
    local orig
    local ok = pcall(function()
        orig = hookfunction(fn, newcc(function(encKey, action, info, ...)
            if type(action) == "string" and actionSet[action] and type(info) == "string" then
                return
            end
            return orig(encKey, action, info, ...)
        end))
    end)
    if ok and orig then hooked[fn] = true return true end
    return false
end

local function hookCheck()
    local fn = findByConsts({ "failed to load", "meshcontentprovider failed to process" })
    if not fn then return false end
    local ok = pcall(hookfunction, fn, newcc(function() return false end))
    if ok then hooked[fn] = true return true end
    return false
end

local function hookKick()
    local ok = pcall(hookfunction, rawKick, newcc(function(self, ...)
        if self == LP then
            return
        end
        if typeof(self) == "Instance" and self:IsA("Player") then
            error("Cannot kick a non-local Player from a LocalScript", 0)
        end
        error("Expected ':' not '.' calling member function Kick", 0)
    end))
    return ok
end

local done = { detected = false, send = false, fire = false, check = false, kick = false }
local deadline = os.clock() + 25

while os.clock() < deadline do
    if not done.detected then done.detected = hookDetected() end
    if not done.check    then done.check    = hookCheck()    end
    if not done.send     then done.send     = hookSend()     end
    if not done.fire     then done.fire     = hookFire()     end
    if not done.kick     then done.kick     = hookKick()     end
    if done.detected and done.check and done.send and done.fire and done.kick then break end
    task.wait(0.05)
end

getgenv().__ADONIS_BYPASSED = done
