if not (getgc and hookfunction) then return end

local getconstants = getconstants or (debug and debug.getconstants)
if not getconstants then return end

local iscclosure = iscclosure or is_c_closure
local islclosure = islclosure or is_l_closure
   or (iscclosure and function(f) return not iscclosure(f) end)
   or function() return true end

local newcc = newcclosure or function(f) return f end

local type, pcall = type, pcall
local task_wait, task_spawn = task.wait, task.spawn
local os_clock = os.clock
local getgc, hookfunction, getconstants = getgc, hookfunction, getconstants

local LP      = game:GetService("Players").LocalPlayer
local rawKick = LP.Kick

local hooked = setmetatable({}, { __mode = "k" })
local done   = {}

local XBOX = " - On Xbox"

local badActions = {
    kick=true, crash=true, kill=true, log=true,
    warn=true, notify=true, ban=true, detect=true,
}

local function makeStubRepl(retvals)
    local n = retvals and #retvals or 0
    if n == 0 then return newcc(function() end) end
    if n == 1 then
        local a = retvals[1]
        return newcc(function() return a end)
    end
    if n == 2 then
        local a, b = retvals[1], retvals[2]
        return newcc(function() return a, b end)
    end
    local frozen = { table.unpack(retvals, 1, n) }
    return newcc(function() return table.unpack(frozen, 1, n) end)
end

local T = {
    { name="idxDet",  kind="stub", needed={ "indexInstance", "GetChildren" },                                 retvals={ false } },
    { name="nidxDet", kind="stub", needed={ "newindexInstance", "AllowThirdPartySales" },                     retvals={ false } },
    { name="ncDet",   kind="stub", needed={ "namecallInstance" },                                             retvals={ false } },
    { name="ieDet",   kind="stub", needed={ "indexEnum", "Name" },                                            retvals={ false } },
    { name="neDet",   kind="stub", needed={ "namecallEnum" },                                                 retvals={ false } },
    { name="check",   kind="stub", needed={ "failed to load", "meshcontentprovider failed to process" },      retvals={ false } },
    { name="send",    kind="gate", needed={ "LastUpdate", "NewEncrypt", "Key" } },
    { name="fire",    kind="gate", needed={ "REMOTE_SEND", "RateLimits", "RemoteEvent", "Object" } },
}

for _, t in ipairs(T) do
    if t.kind == "stub" then t._repl = makeStubRepl(t.retvals) end
end

local function applyStub(fn, t)
    if done[t.name] then return end
    if pcall(hookfunction, fn, t._repl) then
        hooked[fn] = true
        done[t.name] = true
    end
end

local function applyGate(fn, t)
    if done[t.name] then return end
    local orig
    local repl = newcc(function(a, b, c, ...)
        if type(a) == "string" and badActions[a] then return end
        if type(b) == "string" and badActions[b] then return end
        if orig then return orig(a, b, c, ...) end
    end)
    local ok, ret = pcall(hookfunction, fn, repl)
    if ok then
        orig = ret
        hooked[fn] = true
        done[t.name] = true
    end
end

local function hookKick()
    if done.kick then return true end
    local repl = newcc(function(self)
        if self == LP then return end
        if typeof(self) == "Instance" and self:IsA("Player") then
            error("Cannot kick a non-local Player from a LocalScript", 0)
        end
        error("Expected ':' not '.' calling member function Kick", 0)
    end)
    if pcall(hookfunction, rawKick, repl) then
        done.kick = true
        return true
    end
    return false
end

local function scanOnce()
    local pending, np = {}, 0
    for i = 1, #T do
        local t = T[i]
        if not done[t.name] then
            np = np + 1
            pending[np] = t
        end
    end
    if np == 0 then return end

    local gc = getgc()
    for i = 1, #gc do
        local fn = gc[i]
        if type(fn) == "function" and not hooked[fn] and islclosure(fn) then
            local ok, c = pcall(getconstants, fn)
            if ok and type(c) == "table" then
                local seen, hasStr
                for j = 1, #c do
                    local v = c[j]
                    if type(v) == "string" then
                        if not seen then seen = {} end
                        seen[v] = true
                        hasStr = true
                    end
                end
                if hasStr and not seen[XBOX] then
                    for k = 1, np do
                        local t = pending[k]
                        if t and not done[t.name] then
                            local needed = t.needed
                            local match = true
                            for m = 1, #needed do
                                if not seen[needed[m]] then match = false; break end
                            end
                            if match then
                                if t.kind == "stub" then applyStub(fn, t) else applyGate(fn, t) end
                                if hooked[fn] then
                                    pending[k] = nil
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

local function allCriticalDone()
    return done.send and done.idxDet and done.ncDet and done.kick
end

local function pass()
    scanOnce()
    hookKick()
    return allCriticalDone()
end

pass()

if not allCriticalDone() then
    task_spawn(function()
        local deadline = os_clock() + 30
        local w = 0.05
        while os_clock() < deadline do
            if pass() then break end
            task_wait(w)
            if w < 1 then w = w * 1.4 end
        end
    end)
end

getgenv().__AdonisBypasset = done

warn('Done!')
