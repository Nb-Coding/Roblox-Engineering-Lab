--!strict

-- Server side of the multiplayer validation. It runs only when the launcher calls run()
-- inside a test session with two clients. See tests/multiplayer/README.md.

local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local StudioTestService = game:GetService("StudioTestService") :: any

local lab = ServerScriptService:WaitForChild("EngineeringLab") :: any
local EnemyConfig = require(lab.Enemy.EnemyConfig) :: any
local EnemyController = require(lab.Enemy.EnemyController) :: any
local NavigationSession = require(lab.Navigation.NavigationSession) :: any
local LineOfSight = require(lab.Spatial.LineOfSight) :: any

-- Isolated from the areas used by the specs and the benchmark
local ORIGIN = Vector3.new(3000, 100, 3000)

local Scenarios = {}

local checks: { any } = {}
local currentScenario = ""
local combatLog: { any } = {}
-- Combat lines of the unit tests, which are not part of the scenarios
local ignoredCombatLines = 0
-- The number of tests on main; a different total means that tests were lost or added
local EXPECTED_TESTS = 192
local errorMessages: { string } = {}
local warningMessages: { string } = {}
local remote: RemoteEvent
local template: Model
local folder: Folder

local function check(name: string, passed: boolean, detail: string?): ()
    table.insert(checks, {
        scenario = currentScenario,
        name = name,
        passed = passed,
        detail = detail or "",
    })
end

local function waitUntil(predicate: () -> boolean, timeout: number): boolean
    local deadline = os.clock() + timeout

    while not predicate() do
        if os.clock() > deadline then
            return false
        end

        task.wait(0.05)
    end

    return true
end

local function at(x: number, z: number): Vector3
    return ORIGIN + Vector3.new(x, 3, z)
end

local function newPart(size: Vector3, position: Vector3): Part
    local part = Instance.new("Part")
    part.Anchored = true
    part.Size = size
    part.Position = position
    part.Parent = folder

    return part
end

local function buildArena(): ()
    folder = Instance.new("Folder")
    folder.Name = "MpArena"
    folder.Parent = workspace

    newPart(Vector3.new(220, 2, 220), ORIGIN - Vector3.new(0, 1, 0))
    -- Sight blocker for the search scenario
    newPart(Vector3.new(30, 12, 2), ORIGIN + Vector3.new(0, 6, 35))
    -- Further obstacles for path planning
    newPart(Vector3.new(2, 10, 20), ORIGIN + Vector3.new(-25, 5, -20))
    newPart(Vector3.new(20, 10, 2), ORIGIN + Vector3.new(30, 5, -35))
end

---- Players --------------------------------------------------------------------------

local ready: { [Player]: boolean } = {}
local replies: { [string]: any } = {}

local function characterOf(player: Player): Model
    return player.Character :: Model
end

local function humanoidOf(player: Player): Humanoid
    return characterOf(player):FindFirstChildOfClass("Humanoid") :: Humanoid
end

local function rootOf(model: Model): BasePart
    return model:FindFirstChild("HumanoidRootPart") :: BasePart
end

local function hasLiveCharacter(player: Player): boolean
    local character = player.Character

    if not character or not character:IsDescendantOf(workspace) then
        return false
    end

    local humanoid = character:FindFirstChildOfClass("Humanoid")

    return humanoid ~= nil
        and humanoid.Health > 0
        and character:FindFirstChild("HumanoidRootPart") ~= nil
end

local function removeForceFields(player: Player): ()
    for _, child in ipairs(characterOf(player):GetChildren()) do
        if child:IsA("ForceField") then
            child:Destroy()
        end
    end
end

local function place(player: Player, position: Vector3): ()
    local humanoid = humanoidOf(player)
    humanoid.Health = humanoid.MaxHealth
    remote:FireClient(player, "walk", position)
    characterOf(player):PivotTo(CFrame.new(position))
    rootOf(characterOf(player)).AssemblyLinearVelocity = Vector3.zero
    remote:FireClient(player, "walk", position)
end

local function snapshotOf(player: Player): any
    local id = `{player.Name}_{os.clock()}`
    remote:FireClient(player, "snapshot", id)
    waitUntil(function()
        return replies[id] ~= nil
    end, 5)

    return replies[id]
end

---- Enemies ---------------------------------------------------------------------------

local function spawnModel(name: string, position: Vector3): Model
    local model = template:Clone()
    model.Name = name
    model:PivotTo(CFrame.new(position))
    model.Parent = folder

    return model
end

local function nearestPlayerName(position: Vector3): (string, number)
    local best, bestDistance = "none", math.huge

    for _, player in ipairs(Players:GetPlayers()) do
        if hasLiveCharacter(player) then
            local offset = rootOf(characterOf(player)).Position - position
            local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude

            if distance < bestDistance then
                best, bestDistance = player.Name, distance
            end
        end
    end

    return best, bestDistance
end

-- An enemy driven like EnemyController.run, with its navigation calls recorded
local function startEnemy(name: string, position: Vector3, anchored: boolean?)
    local model = spawnModel(name, position)

    if anchored then
        rootOf(model).Anchored = true
    end

    local record: any = {
        model = model,
        states = {},
        destinations = {},
        stops = 0,
        finished = false,
    }

    model:GetAttributeChangedSignal("AIState"):Connect(function()
        table.insert(record.states, model:GetAttribute("AIState"))
    end)

    local controller = EnemyController.new(model, {
        getTargets = function()
            local characters = {}

            for _, player in ipairs(Players:GetPlayers()) do
                if player.Character then
                    table.insert(characters, player.Character)
                end
            end

            return characters
        end,
        getTime = time,
        createNavigation = function(humanoid: Humanoid)
            local session =
                NavigationSession.new(NavigationSession.createHumanoidDependencies(humanoid))

            return {
                setDestination = function(destination: Vector3): boolean
                    local nearest, distance = nearestPlayerName(destination)
                    table.insert(record.destinations, {
                        time = os.clock(),
                        position = destination,
                        player = if distance < 3 then nearest else "none",
                    })

                    return session.setDestination(destination)
                end,
                stop = function()
                    record.stops += 1
                    session.stop()
                end,
                destroy = session.destroy,
                getStatus = session.getStatus,
            }
        end,
    })

    task.spawn(function()
        local succeeded, message = pcall(function()
            while controller.step() ~= "Dead" do
                task.wait(EnemyConfig.UpdateInterval)
            end
        end)

        controller.destroy()
        record.finished = true

        if not succeeded then
            table.insert(errorMessages, tostring(message))
        end
    end)

    function record.state(): string
        return model:GetAttribute("AIState") :: string
    end

    function record.position(): Vector3
        return rootOf(model).Position
    end

    return record
end

local function removeEnemy(record: any): ()
    record.model:Destroy()
    waitUntil(function()
        return record.finished
    end, 3)
end

---- Damage ----------------------------------------------------------------------------

local function hitsOn(player: Player, since: number, enemyName: string?): { any }
    local hits = {}

    for _, hit in ipairs(combatLog) do
        if
            hit.player == player.Name
            and hit.time >= since
            and (not enemyName or hit.enemy == enemyName)
        then
            table.insert(hits, hit)
        end
    end

    return hits
end

-- Whether the attacker could see the player when the hit was logged
local function describeHit(enemyName: string, playerName: string): (boolean?, string)
    local enemy = folder and folder:FindFirstChild(enemyName)
    local player = Players:FindFirstChild(playerName) :: Player?
    local character = player and player.Character

    if not enemy or not enemy:IsA("Model") or not character then
        return nil, "unknown"
    end

    local from = rootOf(enemy).Position
    local to = rootOf(character).Position
    local clear = LineOfSight.hasClearLineOfSight(from, to, { enemy, character })
    local offsetFrom, offsetTo = from - ORIGIN, to - ORIGIN

    return clear,
        string.format(
            "enemy (%.1f, %.1f) player (%.1f, %.1f) distance %.1f",
            offsetFrom.X,
            offsetFrom.Z,
            offsetTo.X,
            offsetTo.Z,
            (to - from).Magnitude
        )
end

---- Scenarios -------------------------------------------------------------------------

local function detectionAndChase(first: Player, second: Player, park: { Vector3 }): ()
    currentScenario = "1 detection and chase"
    place(first, park[1])
    place(second, park[2])
    task.wait(1)

    local enemy = startEnemy("MpEnemy_detect", at(0, 0))
    task.wait(2)
    check("no player in range: Idle", enemy.state() == "Idle", enemy.state())
    check("no player in range: no destination", #enemy.destinations == 0)

    for index, pair in ipairs({ { first, second }, { second, first } }) do
        local target, other = pair[1], pair[2]
        place(other, park[index])
        local since = os.clock()
        place(target, at(30, 0))
        local attacked = waitUntil(function()
            return #hitsOn(target, since) > 0
        end, 8)
        check(`{target.Name}: chased and attacked`, attacked, table.concat(enemy.states, ">"))
        check(`{target.Name}: other player not damaged`, #hitsOn(other, since) == 0)
        place(target, park[index])
        place(other, park[if index == 1 then 2 else 1])
        task.wait(7)
    end

    removeEnemy(enemy)
end

local function targetStability(first: Player, second: Player): ()
    currentScenario = "2 target selection stability"
    -- Anchored so that only the players' movement changes the distances
    place(first, at(20, 0))
    place(second, at(-20.5, 0))
    task.wait(1)
    local enemy = startEnemy("MpEnemy_select", at(0, 0), true)
    task.wait(1)

    local began = os.clock()
    local switches, previous, alternations, previousNearer = 0, nil, 0, nil
    local seen = #enemy.destinations

    for index = 1, 20 do
        local inward = index % 2 == 0
        remote:FireClient(first, "walk", at(if inward then 18.8 else 21.2, 0))
        remote:FireClient(second, "walk", at(if inward then -21.2 else -18.8, 0))
        task.wait(0.5)
        local nearer = (nearestPlayerName(enemy.position()))

        if previousNearer and nearer ~= previousNearer then
            alternations += 1
        end

        previousNearer = nearer
    end

    for index = seen + 1, #enemy.destinations do
        local name = enemy.destinations[index].player

        if name ~= "none" then
            if previous and name ~= previous then
                switches += 1
            end

            previous = name
        end
    end

    check("players took turns being nearest", alternations >= 5, `{alternations} times`)
    check(
        "no target switch within 3 studs",
        switches == 0 and previous ~= nil,
        `{switches} switches in {string.format("%.0f", os.clock() - began)}s, target {tostring(
            previous
        )}`
    )

    local other = if previous == first.Name then second else first
    local side = if other == first then 1 else -1
    place(other, at(side * 10, 0))
    task.wait(1.5)
    local latest = enemy.destinations[#enemy.destinations]
    check("switches to a player 3+ studs nearer", latest.player == other.Name, latest.player)
    removeEnemy(enemy)
end

local function cancelOnTargetChange(first: Player, second: Player, park: { Vector3 }): ()
    currentScenario = "3 cancel old movement"
    place(second, park[2])
    place(first, at(45, 0))
    task.wait(1)
    local enemy = startEnemy("MpEnemy_cancel", at(0, 0))
    waitUntil(function()
        return enemy.position().X - ORIGIN.X > 6
    end, 5)

    local x = enemy.position().X
    local stops = enemy.stops
    local seen = #enemy.destinations
    local changedAt = os.clock()
    -- Visible and much nearer than the first player
    place(second, at(x - ORIGIN.X - 18, 0))

    local turned = waitUntil(function()
        return rootOf(enemy.model).AssemblyLinearVelocity.X < -4
    end, 3)
    local turnSeconds = os.clock() - changedAt
    local maxX = enemy.position().X

    for _ = 1, 15 do
        task.wait(0.1)
        maxX = math.max(maxX, enemy.position().X)
    end

    local oldDestinations = 0

    for index = seen + 2, #enemy.destinations do
        if enemy.destinations[index].player == first.Name then
            oldDestinations += 1
        end
    end

    check("old navigation stopped", enemy.stops > stops, `{enemy.stops - stops} stop calls`)
    check("turns to the new target", turned, string.format("%.2fs", turnSeconds))
    check(
        "does not resume the old path",
        maxX - x < 3 and oldDestinations == 0,
        string.format("overshoot %.1f studs, %d old destinations", maxX - x, oldDestinations)
    )
    removeEnemy(enemy)
end

local function occlusionAndSearch(first: Player, second: Player, park: { Vector3 }): ()
    currentScenario = "4 occlusion and search"
    place(second, park[2])
    place(first, at(26, 45))
    task.wait(1)
    local enemy = startEnemy("MpEnemy_search", at(0, 0))
    check(
        "sees the player beside the wall",
        waitUntil(function()
            return enemy.state() == "Chase"
        end, 3),
        enemy.state()
    )

    local since = os.clock()
    -- Walked by the client until the wall hides the player
    remote:FireClient(first, "walk", at(0, 47))
    local searching = waitUntil(function()
        return enemy.state() == "Search"
    end, 8)
    check("Search after losing sight", searching, table.concat(enemy.states, ">"))
    task.wait(6)

    -- The enemy may walk round the wall and see the player again, which is allowed
    local hits = hitsOn(first, since)
    local details = {}
    local allClear = true

    for _, hit in ipairs(hits) do
        allClear = allClear and hit.clear == true
        table.insert(details, `clear={hit.clear} {hit.where}`)
    end

    check(
        "walking behind the wall: every hit had a clear line of sight",
        allClear,
        `{table.concat(enemy.states, ">")}; {#hits} hits; {details[1] or "none"}`
    )
    removeEnemy(enemy)

    -- Hidden at once, out of sight from the last seen position as well
    place(first, at(0, 25))
    task.wait(0.5)
    local seeker = startEnemy("MpEnemy_hidden", at(0, 0))
    check(
        "sees the player in front of the wall",
        waitUntil(function()
            return seeker.state() == "Chase"
        end, 3),
        seeker.state()
    )
    local hiddenAt = os.clock()
    place(first, at(0, 62))
    local seeking = waitUntil(function()
        return seeker.state() == "Search"
    end, 3)
    check("hidden player: Search", seeking, table.concat(seeker.states, ">"))

    if seeking then
        task.wait(0.2)
        local from = #seeker.destinations
        local lastSeen = seeker.destinations[from].position
        local hidden = rootOf(characterOf(first)).Position
        task.wait(1)
        local drift = 0

        for index = from, #seeker.destinations do
            drift = math.max(drift, (seeker.destinations[index].position - lastSeen).Magnitude)
        end

        check(
            "searches the last seen position only",
            drift < 0.5 and (lastSeen - hidden).Magnitude > 20,
            string.format(
                "drift %.2f, %.1f studs from the hidden player",
                drift,
                (lastSeen - hidden).Magnitude
            )
        )
        check(
            "returns to Idle without seeing the player",
            waitUntil(function()
                return seeker.state() == "Idle"
            end, 8),
            table.concat(seeker.states, ">")
        )
    end

    check("no damage to the hidden player", #hitsOn(first, hiddenAt + 0.2) == 0)
    removeEnemy(seeker)

    -- Within attack range but behind the wall
    place(first, at(0, 37.5))
    task.wait(0.5)
    local blocked = startEnemy("MpEnemy_blocked", at(0, 32.5), true)
    local started = os.clock()
    task.wait(3)
    check(
        "5 studs away behind the wall: no attack",
        #hitsOn(first, started) == 0 and blocked.state() == "Idle",
        blocked.state()
    )
    removeEnemy(blocked)
end

local function serverDamage(first: Player, second: Player, park: { Vector3 }): ()
    currentScenario = "5 server damage"
    place(second, park[2])
    place(first, at(5, 0))
    task.wait(0.5)
    local since = os.clock()
    local enemy = startEnemy("MpEnemy_damage", at(0, 0), true)
    task.wait(5)
    local hits = hitsOn(first, since)
    local shortest, allTen = math.huge, true

    for index, hit in ipairs(hits) do
        allTen = allTen and hit.damage == 10

        if index > 1 then
            shortest = math.min(shortest, hit.time - hits[index - 1].time)
        end
    end

    check("10 damage per hit", #hits >= 3 and allTen, `{#hits} hits`)
    check("cooldown respected", shortest >= 1.4, string.format("shortest %.2fs", shortest))

    local serverHealth = humanoidOf(first).Health
    local clientView = snapshotOf(first)
    check(
        "client shows the server's health",
        clientView ~= nil and math.abs(clientView.health - humanoidOf(first).Health) <= 10,
        `server {serverHealth}, client {clientView and clientView.health}`
    )

    remote:FireClient(first, "setLocalHealth", 100)
    task.wait(0.5)
    check(
        "a client-side health change does not reach the server",
        humanoidOf(first).Health < 100,
        `server {humanoidOf(first).Health}`
    )

    place(first, at(8, 0))
    task.wait(1)
    local outside = os.clock()
    task.wait(3)
    check("8 studs away: no damage", #hitsOn(first, outside) == 0, enemy.state())
    removeEnemy(enemy)
end

local function forceFieldProtection(first: Player, second: Player, park: { Vector3 }): ()
    currentScenario = "6 ForceField"
    place(second, park[2])
    place(first, at(5, 0))
    local field = Instance.new("ForceField")
    field.Parent = characterOf(first)
    task.wait(0.5)
    local since = os.clock()
    local enemy = startEnemy("MpEnemy_field", at(0, 0), true)
    task.wait(4)
    check(
        "no damage with a ForceField",
        #hitsOn(first, since) == 0 and enemy.state() == "Attack",
        `{enemy.state()}, HP {humanoidOf(first).Health}`
    )
    field:Destroy()
    local removed = os.clock()
    check(
        "damage resumes without it",
        waitUntil(function()
            return #hitsOn(first, removed) > 0
        end, 3)
    )
    removeEnemy(enemy)
end

local function playerDeathAndRespawn(first: Player, second: Player, park: { Vector3 }): ()
    currentScenario = "7 death and respawn"
    place(second, park[2])
    place(first, at(5, 0))
    task.wait(0.5)
    removeForceFields(first)
    local enemy = startEnemy("MpEnemy_death", at(0, 0), true)
    waitUntil(function()
        return enemy.state() == "Attack"
    end, 3)
    local old = characterOf(first)
    humanoidOf(first).Health = 10
    check(
        "attack kills the player",
        waitUntil(function()
            return not old:FindFirstChildOfClass("Humanoid")
                or (old:FindFirstChildOfClass("Humanoid") :: Humanoid).Health <= 0
        end, 4)
    )
    local diedAt = os.clock()
    task.wait(1)
    check("dead player: Idle, not Search", enemy.state() == "Idle", enemy.state())
    check("dead player: no more damage", #hitsOn(first, diedAt + 0.2) == 0)

    local respawned = waitUntil(function()
        return first.Character ~= old and hasLiveCharacter(first)
    end, 15)
    check("player respawns", respawned)

    if respawned then
        local field = characterOf(first):FindFirstChildOfClass("ForceField")
        check("spawn ForceField present after respawn", field ~= nil)
        -- The client takes over the new character shortly after it spawns
        task.wait(1)
        place(first, at(5, 0))
        local since = os.clock()
        check(
            "new character is detected",
            waitUntil(function()
                return enemy.state() == "Attack"
            end, 3),
            enemy.state()
        )

        if characterOf(first):FindFirstChildOfClass("ForceField") then
            task.wait(1.6)
            check("spawn ForceField protects", #hitsOn(first, since) == 0)
        end

        check(
            "new character is damaged after protection ends",
            waitUntil(function()
                return #hitsOn(first, since) > 0
            end, 15)
        )
    end

    removeEnemy(enemy)
end

local function enemyDeathAndRemoval(first: Player, second: Player, park: { Vector3 }): ()
    currentScenario = "8 enemy death and removal"
    place(second, park[2])

    for _, mode in ipairs({ "death", "removal" }) do
        place(first, at(45, 0))
        task.wait(0.5)
        local enemy = startEnemy(`MpEnemy_{mode}`, at(0, 0))
        waitUntil(function()
            return enemy.position().X - ORIGIN.X > 4
        end, 5)
        local endedAt = os.clock()

        if mode == "death" then
            (enemy.model:FindFirstChildOfClass("Humanoid") :: Humanoid).Health = 0
        else
            enemy.model:Destroy()
        end

        check(
            `{mode} while moving: update loop ends`,
            waitUntil(function()
                return enemy.finished
            end, 2)
        )
        local destinations = #enemy.destinations
        place(first, at(if mode == "death" then enemy.position().X - ORIGIN.X + 4 else 5, 0))
        task.wait(2)
        check(`{mode}: no further destinations`, #enemy.destinations == destinations)
        check(`{mode}: no damage afterwards`, #hitsOn(first, endedAt, `MpEnemy_{mode}`) == 0)

        if mode == "death" then
            check("state is Dead", enemy.state() == "Dead", enemy.state())
            enemy.model:Destroy()
        end
    end
end

local function multipleEnemiesAndSync(first: Player, second: Player): ()
    currentScenario = "9 multiple enemies"
    place(first, at(35, 0))
    place(second, at(-60, -60))
    task.wait(1)

    local setup = {
        { name = "MpEnemy_multiA", position = at(15, 0) },
        { name = "MpEnemy_multiB", position = at(-60, -40) },
        { name = "MpEnemy_multiC", position = at(70, 90) },
    }
    local enemies: { Model } = {}
    local finished: { [string]: boolean } = {}
    local serverLog: { [string]: { string } } = {}
    local since = os.clock()

    for _, entry in ipairs(setup) do
        local model = spawnModel(entry.name, entry.position)
        local log: { string } = {}
        serverLog[entry.name] = log
        model:GetAttributeChangedSignal("AIState"):Connect(function()
            table.insert(log, model:GetAttribute("AIState") :: string)
        end)
        table.insert(enemies, model)
        -- The production entry point with its default dependencies
        task.spawn(function()
            local succeeded, message = pcall(EnemyController.run, model)
            finished[entry.name] = true

            if not succeeded then
                table.insert(errorMessages, tostring(message))
            end
        end)
    end

    local both = waitUntil(function()
        return #hitsOn(first, since, "MpEnemy_multiA") > 0
            and #hitsOn(second, since, "MpEnemy_multiB") > 0
    end, 10)
    check("each enemy attacks its own player", both)
    check(
        "enemy without a target stays Idle",
        enemies[3]:GetAttribute("AIState") == "Idle",
        tostring(enemies[3]:GetAttribute("AIState"))
    )

    currentScenario = "10 client state sync"

    local function compare(label: string): ()
        for _, player in ipairs({ first, second }) do
            local view = snapshotOf(player)

            if not view then
                check(`{label}: {player.Name} replied`, false)
                continue
            end

            local stateMatches, worst = true, 0
            local offsets = {}

            for _, model in ipairs(enemies) do
                if not model:IsDescendantOf(workspace) then
                    continue
                end

                local seen = view.enemies[model.Name]

                if not seen or seen.state ~= model:GetAttribute("AIState") then
                    stateMatches = false
                else
                    local position =
                        Vector3.new(seen.position[1], seen.position[2], seen.position[3])
                    local offset = (position - rootOf(model).Position).Magnitude
                    local speed = rootOf(model).AssemblyLinearVelocity.Magnitude
                    worst = math.max(worst, offset)
                    table.insert(
                        offsets,
                        string.format("%s %.2f at %.1f studs/s", model.Name, offset, speed)
                    )
                end
            end

            check(
                `{label}: {player.Name} sees states and positions`,
                stateMatches and worst < 3,
                `states match={stateMatches}; {table.concat(offsets, ", ")}`
            )
        end
    end

    compare("attacking")
    place(first, at(50, -15))
    task.wait(0.8)
    compare("moving")

    currentScenario = "9 multiple enemies"
    local humanoidA = enemies[1]:FindFirstChildOfClass("Humanoid") :: Humanoid
    humanoidA.Health = 0
    local killed = os.clock()
    check(
        "killed enemy's loop ends",
        waitUntil(function()
            return finished.MpEnemy_multiA == true
        end, 2)
    )
    check(
        "the other enemy keeps attacking",
        waitUntil(function()
            return #hitsOn(second, killed + 0.5, "MpEnemy_multiB") > 0
        end, 4)
    )
    check(
        "the others are still running",
        not finished.MpEnemy_multiB and not finished.MpEnemy_multiC
    )

    currentScenario = "10 client state sync"
    task.wait(1)

    for _, player in ipairs({ first, second }) do
        local view = snapshotOf(player)
        local mismatches = {}

        for name, log in pairs(serverLog) do
            local received = if view then view.stateLog[name] else nil
            local expected = table.concat(log, ">")
            local actual = if received then table.concat(received, ">") else "nothing"

            if expected ~= actual then
                table.insert(mismatches, `{name}: server {expected}, client {actual}`)
            end
        end

        check(
            `{player.Name} received every state change`,
            view ~= nil and #mismatches == 0,
            table.concat(mismatches, "; ")
        )
        check(
            `{player.Name} has no client errors`,
            view ~= nil and #view.errors == 0,
            if view then table.concat(view.errors, "; ") else "no reply"
        )
    end

    for _, model in ipairs(enemies) do
        model:Destroy()
    end

    currentScenario = "9 multiple enemies"
    check(
        "removing the enemies ends every loop",
        waitUntil(function()
            return finished.MpEnemy_multiA and finished.MpEnemy_multiB and finished.MpEnemy_multiC
        end, 3)
    )
end

local function playerLeaves(first: Player, second: Player, park: { Vector3 }): ()
    currentScenario = "7 player leaves"
    place(first, park[1])
    place(second, at(45, 0))
    task.wait(1)
    local enemy = startEnemy("MpEnemy_leave", at(0, 0))
    waitUntil(function()
        return enemy.position().X - ORIGIN.X > 4
    end, 5)
    local name = second.Name
    local character = characterOf(second)
    remote:FireClient(second, "leave")
    local left = waitUntil(function()
        return #Players:GetPlayers() == 1
    end, 10)
    check(`{name} leaves while being chased`, left, `{#Players:GetPlayers()} players`)
    task.wait(1)
    check("the character is removed", not character:IsDescendantOf(workspace))
    check("enemy returns to Idle", enemy.state() == "Idle", table.concat(enemy.states, ">"))
    local position = enemy.position()
    task.wait(2)
    check(
        "enemy stops moving",
        (enemy.position() - position).Magnitude < 1.5,
        string.format("%.2f studs in 2s", (enemy.position() - position).Magnitude)
    )

    local since = os.clock()
    place(first, at(enemy.position().X - ORIGIN.X + 20, 0))
    check(
        "the remaining player is still tracked",
        waitUntil(function()
            return #hitsOn(first, since) > 0
        end, 8),
        table.concat(enemy.states, ">")
    )
    removeEnemy(enemy)
end

---- Final check ------------------------------------------------------------------------

local STOPPED_TOLERANCE = 0.5
local PATH_TOLERANCE = 1
local MAX_DELAY = 0.5

-- Position of the server at a server time, interpolated from the recorded trajectory
local function positionAt(history: { any }, time: number): Vector3
    for index = #history, 2, -1 do
        local before, after = history[index - 1], history[index]

        if before.time <= time then
            local alpha = math.clamp((time - before.time) / (after.time - before.time), 0, 1)

            return before.position:Lerp(after.position, alpha)
        end
    end

    return history[1].position
end

-- How far the client position is from the recent server trajectory, and how old the
-- closest server position is
local function matchTrajectory(history: { any }, position: Vector3, time: number): (number, number)
    local best, delay = math.huge, 0

    for step = 0, 100 do
        local offset = step * 0.01
        local distance = (positionAt(history, time - offset) - position).Magnitude

        if distance < best then
            best, delay = distance, offset
        end
    end

    return best, delay
end

local function finalCheck(first: Player, second: Player, park: { Vector3 }): ()
    currentScenario = "sync"
    local players = { first, second }
    local healthDrops = 0
    local connections: { RBXScriptConnection } = {}

    for _, player in ipairs(players) do
        local humanoid = humanoidOf(player)
        local previous = humanoid.Health
        table.insert(
            connections,
            humanoid.HealthChanged:Connect(function(health)
                -- Regeneration raises the health; only a hit lowers it by this much
                if previous - health > 5 and previous - health <= 10.01 then
                    healthDrops += 1
                end

                previous = health
            end)
        )
    end

    place(first, at(35, 0))
    place(second, at(-60, -60))
    task.wait(1)
    local hitsBefore, dropsBefore = #combatLog, healthDrops

    local enemies: { Model } = {}
    local histories: { [string]: { any } } = {}

    for name, position in pairs({ MpEnemy_syncA = at(0, 0), MpEnemy_syncB = at(-60, -20) }) do
        local model = spawnModel(name, position)
        table.insert(enemies, model)
        histories[name] = {}
    end

    table.insert(
        connections,
        RunService.Heartbeat:Connect(function()
            for _, model in ipairs(enemies) do
                table.insert(histories[model.Name], {
                    time = workspace:GetServerTimeNow(),
                    position = rootOf(model).Position,
                })
            end
        end)
    )

    for _, model in ipairs(enemies) do
        task.spawn(function()
            local succeeded, message = pcall(EnemyController.run, model)

            if not succeeded then
                table.insert(errorMessages, tostring(message))
            end
        end)
    end

    local moving: { any } = {}
    local stopped: { any } = {}

    local function sample(into: { any }, label: string): ()
        for _, player in ipairs(players) do
            local view = snapshotOf(player)

            if not view then
                check(`{label}: {player.Name} replied`, false)
                continue
            end

            -- The server must have recorded past the client's time before comparing
            task.wait(0.1)

            for _, model in ipairs(enemies) do
                local seen = view.enemies[model.Name]
                local position = Vector3.new(seen.position[1], seen.position[2], seen.position[3])
                local history = histories[model.Name]
                local atSameTime = positionAt(history, view.serverTime)
                local before = positionAt(history, view.serverTime - 0.2)
                local offPath, delay = matchTrajectory(history, position, view.serverTime)

                table.insert(into, {
                    label = label,
                    player = player.Name,
                    enemy = model.Name,
                    speed = (atSameTime - before).Magnitude / 0.2,
                    offset = (position - atSameTime).Magnitude,
                    offPath = offPath,
                    delay = delay,
                })
            end
        end
    end

    local function allStopped(state: string): boolean
        for _, model in ipairs(enemies) do
            if
                model:GetAttribute("AIState") ~= state
                or rootOf(model).AssemblyLinearVelocity.Magnitude > 0.1
            then
                return false
            end
        end

        return true
    end

    local function stoppedCheck(state: string, label: string): ()
        local reached = waitUntil(function()
            return allStopped(state)
        end, 15)
        check(`{label}: both enemies stopped in {state}`, reached)
        task.wait(2)
        check(`{label}: still stopped after 2s`, allStopped(state))
        sample(stopped, label)
    end

    local trials = {
        { at(35, 0), at(-60, -60) },
        { at(45, 20), at(-20, -60) },
        { at(5, -5), at(-65, -65) },
    }

    for index, trial in ipairs(trials) do
        if index > 1 then
            place(first, trial[1])
            place(second, trial[2])
        end

        for _ = 1, 3 do
            task.wait(0.35)
            sample(moving, `trial {index} moving`)
        end

        stoppedCheck("Attack", `trial {index}`)
    end

    place(first, park[1])
    place(second, park[2])
    stoppedCheck("Idle", "after search")

    local function report(list: { any }, field: string): number
        local worst = 0

        for _, entry in ipairs(list) do
            worst = math.max(worst, entry[field])
        end

        return worst
    end

    for _, player in ipairs(players) do
        local mine, movingOnes = {}, {}

        for _, entry in ipairs(stopped) do
            if entry.player == player.Name then
                table.insert(mine, entry)
            end
        end

        for _, entry in ipairs(moving) do
            if entry.player == player.Name and entry.speed > 6 then
                table.insert(movingOnes, entry)
            end
        end

        check(
            `{player.Name}: 2s after stopping, offset within {STOPPED_TOLERANCE}`,
            #mine == 8 and report(mine, "offset") <= STOPPED_TOLERANCE,
            string.format("%d samples, worst %.3f studs", #mine, report(mine, "offset"))
        )

        local over = 0

        for _, entry in ipairs(movingOnes) do
            if entry.offset > 3 then
                over += 1
            end
        end

        check(
            `{player.Name}: moving, on the server path within {PATH_TOLERANCE} and {MAX_DELAY}s`,
            #movingOnes >= 5
                and report(movingOnes, "offPath") <= PATH_TOLERANCE
                and report(movingOnes, "delay") <= MAX_DELAY,
            string.format(
                "%d samples, off path %.2f, delay %.2fs, same-time offset %.2f (%d over 3 studs)",
                #movingOnes,
                report(movingOnes, "offPath"),
                report(movingOnes, "delay"),
                report(movingOnes, "offset"),
                over
            )
        )
    end

    currentScenario = "combat log"
    task.wait(0.5)
    local counted, drops = #combatLog - hitsBefore, healthDrops - dropsBefore
    local clear = 0

    for _, hit in ipairs(combatLog) do
        if hit.clear == true and string.find(hit.enemy, "^MpEnemy") then
            clear += 1
        end
    end

    check("unit test lines are ignored", ignoredCombatLines > 0, `{ignoredCombatLines} lines`)
    check(
        "counted hits equal the players' health drops",
        counted > 0 and counted == drops,
        `{counted} counted, {drops} drops`
    )
    check(
        "every counted hit had a clear line of sight",
        clear == #combatLog,
        `{clear}/{#combatLog}`
    )

    for _, connection in ipairs(connections) do
        connection:Disconnect()
    end

    for _, model in ipairs(enemies) do
        model:Destroy()
    end
end

local function setUp(): ()
    LogService.MessageOut:Connect(function(message, messageType)
        local enemy, target, damage =
            string.match(message, "^%[Combat%] (%S+) %-> (%S+) | Damage: ([%d%.]+)")

        -- Unit tests in the same server log hits of their own simulated enemies
        if enemy and string.find(enemy, "^MpEnemy") then
            local clear, where = describeHit(enemy, target or "")
            table.insert(combatLog, {
                clear = clear,
                where = where,
                time = os.clock(),
                enemy = enemy,
                player = target,
                damage = tonumber(damage),
            })
        elseif enemy then
            ignoredCombatLines += 1
        elseif messageType == Enum.MessageType.MessageError then
            table.insert(errorMessages, message)
        elseif messageType == Enum.MessageType.MessageWarning then
            table.insert(warningMessages, message)
        end
    end)

    remote = Instance.new("RemoteEvent")
    remote.Name = "MpValidation"
    remote.OnServerEvent:Connect(function(player, kind: string, id: string?, payload: any)
        if kind == "ready" then
            ready[player] = true
        elseif kind == "snapshot" and id then
            replies[id] = payload
        end
    end)
    remote.Parent = ReplicatedStorage
end

function Scenarios.run()
    assert(RunService:IsStudio() and RunService:IsServer(), "Run on the Studio server only")
    setUp()

    local testSummary: string? = nil
    local testsDone = waitUntil(function()
        for _, entry in ipairs(LogService:GetLogHistory()) do
            if string.find(entry.message, "[TestRunner] Total", 1, true) then
                testSummary = entry.message
            end
        end

        return testSummary ~= nil
    end, 180)
    local joined = waitUntil(function()
        local players = Players:GetPlayers()

        return #players == 2
            and ready[players[1]]
            and ready[players[2]]
            and hasLiveCharacter(players[1])
            and hasLiveCharacter(players[2])
    end, 90)

    currentScenario = "0 setup"
    local total, passed, failed, loadFailed = string.match(
        testSummary or "",
        "Total: (%d+) | Passed: (%d+) | Failed: (%d+) | Load failed: (%d+)"
    )
    check("unit tests finished", testsDone, tostring(testSummary))
    check("tests total", tonumber(total) == EXPECTED_TESTS, `{total}`)
    check("tests passed", tonumber(passed) == EXPECTED_TESTS, `{passed}`)
    check("tests failed", tonumber(failed) == 0, `{failed}`)
    check("test modules that failed to load", tonumber(loadFailed) == 0, `{loadFailed}`)
    check("two clients with characters", joined, `{#Players:GetPlayers()} players`)

    if joined then
        local players = Players:GetPlayers()
        table.sort(players, function(a, b)
            return a.Name < b.Name
        end)
        local first, second = players[1], players[2]

        buildArena()
        template = Players:CreateHumanoidModelFromDescription(
            Instance.new("HumanoidDescription"),
            Enum.HumanoidRigType.R15
        ) :: Model
        -- Out of detection range of every enemy spawned near the centre
        local park = { at(-95, 95), at(95, -95) }

        for _, player in ipairs(players) do
            removeForceFields(player)
        end

        task.wait(2)

        local steps: { any } = {
            detectionAndChase,
            targetStability,
            cancelOnTargetChange,
            occlusionAndSearch,
            serverDamage,
            forceFieldProtection,
            playerDeathAndRespawn,
            enemyDeathAndRemoval,
            multipleEnemiesAndSync,
            playerLeaves,
        }

        if StudioTestService:GetTestArgs() == "final-check" then
            steps = { finalCheck }
        end

        for index, scenario in ipairs(steps) do
            local succeeded, message = pcall(scenario :: any, first, second, park)

            if not succeeded then
                check(`scenario {index} ran to the end`, false, tostring(message))
            end
        end

        folder:Destroy()
    end

    local blind = 0

    for _, hit in ipairs(combatLog) do
        if hit.clear ~= true then
            blind += 1
        end
    end

    currentScenario = "combat log"
    check("every hit of the run had a clear line of sight", blind == 0, `{blind}/{#combatLog}`)

    currentScenario = "0 setup"
    check("no server errors", #errorMessages == 0, table.concat(errorMessages, "; "))

    return {
        finishedAt = DateTime.now():ToIsoDate(),
        checks = checks,
        hits = #combatLog,
        errors = errorMessages,
        warnings = warningMessages,
    }
end

return Scenarios
