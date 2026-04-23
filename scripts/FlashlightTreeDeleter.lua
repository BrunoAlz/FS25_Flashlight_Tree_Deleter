FlashlightTreeDeleter = {}
FlashlightTreeDeleter.MOD_NAME = "FS25_Flashlight_Tree_Deleter"
FlashlightTreeDeleter.VERSION = "1.0.0.0"
FlashlightTreeDeleter.FLICKER_WINDOW_MS = 3000

FlashlightTreeDeleter.isHookInstalled = false
FlashlightTreeDeleter.lastFlashlightState = nil
FlashlightTreeDeleter.recentTransitions = {}

local function log(fmt, ...)
    local msg = select("#", ...) > 0 and string.format(fmt, ...) or fmt
    Logging.info("[FlashlightTreeDeleter] " .. msg)
end

local function logWarn(fmt, ...)
    local msg = select("#", ...) > 0 and string.format(fmt, ...) or fmt
    Logging.warning("[FlashlightTreeDeleter] " .. msg)
end

local function readFlashlightState(player)
    if type(player.isFlashlightActive) == "boolean" then
        return player.isFlashlightActive
    end
    return nil
end

local function findTargetedTree(player)
    if type(player.targeter) ~= "table" then return nil end
    for _, mapName in ipairs({ "closestTargetsByKey", "currentTargetsByKey" }) do
        local map = player.targeter[mapName]
        if type(map) == "table" then
            for _, v in pairs(map) do
                if type(v) == "table" and v.node ~= nil then
                    return v
                end
            end
        end
    end
    return nil
end

local function deleteSplitShape(nodeId)
    if nodeId == nil or not entityExists(nodeId) then return false end
    if g_currentMission == nil or not g_currentMission:getIsServer() then return false end

    if g_currentMission.removeKnownSplitShape ~= nil then
        g_currentMission:removeKnownSplitShape(nodeId)
    end

    if getRigidBodyType(nodeId) == RigidBodyType.STATIC then
        local lodId = nodeId + 2
        if entityExists(lodId) and getName(lodId) == "LOD1" then
            delete(lodId)
        end
    end

    if entityExists(nodeId) then
        delete(nodeId)
        if g_densityMapHeightManager ~= nil and g_densityMapHeightManager.consoleCommandUpdateTipCollisions ~= nil then
            g_densityMapHeightManager:consoleCommandUpdateTipCollisions()
        end
        log("Deleted tree node=%s", tostring(nodeId))
        return true
    end
    return false
end

local function isOffOnOffPattern(transitions, now, windowMs)
    local n = #transitions
    if n < 2 then return false end
    local last = transitions[n]
    local prev = transitions[n-1]
    return prev.from == false and prev.to == true
       and last.from == true and last.to == false
       and (now - prev.at) < windowMs
end

local function handleTransition(player, oldState, newState, now)
    table.insert(FlashlightTreeDeleter.recentTransitions, { from = oldState, to = newState, at = now })

    local trimmed = {}
    for _, t in ipairs(FlashlightTreeDeleter.recentTransitions) do
        if (now - t.at) < (FlashlightTreeDeleter.FLICKER_WINDOW_MS + 500) then
            table.insert(trimmed, t)
        end
    end
    FlashlightTreeDeleter.recentTransitions = trimmed

    if not isOffOnOffPattern(FlashlightTreeDeleter.recentTransitions, now, FlashlightTreeDeleter.FLICKER_WINDOW_MS) then
        return
    end

    FlashlightTreeDeleter.recentTransitions = {}

    local tree = findTargetedTree(player)
    if tree == nil or tree.node == nil then return end

    deleteSplitShape(tree.node)
end

function FlashlightTreeDeleter.afterPlayerUpdate(player, dt)
    if player == nil then return end

    local currentState = readFlashlightState(player)
    if currentState == FlashlightTreeDeleter.lastFlashlightState then return end

    if FlashlightTreeDeleter.lastFlashlightState ~= nil and currentState ~= nil then
        handleTransition(player, FlashlightTreeDeleter.lastFlashlightState, currentState, g_time)
    end
    FlashlightTreeDeleter.lastFlashlightState = currentState
end

function FlashlightTreeDeleter.install()
    if FlashlightTreeDeleter.isHookInstalled then return end
    if Player == nil or type(Player.update) ~= "function" then
        logWarn("Player.update not available at install time")
        return
    end
    Player.update = Utils.appendedFunction(Player.update, FlashlightTreeDeleter.afterPlayerUpdate)
    FlashlightTreeDeleter.isHookInstalled = true
    log("Installed hook on Player.update")
end

log("Loading v%s (flicker window=%dms)", FlashlightTreeDeleter.VERSION, FlashlightTreeDeleter.FLICKER_WINDOW_MS)
FlashlightTreeDeleter.install()
