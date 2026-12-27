--!strict

-- Load benchmark of EnemyController. It is a ModuleScript on purpose: nothing runs until
-- it is required and called, so neither the game nor the tests start it.
-- See tests/benchmarks/README.md for the procedure.

local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Stats = game:GetService("Stats")

local lab = ServerScriptService:WaitForChild("EngineeringLab") :: any
local EnemyConfig = require(lab.Enemy.EnemyConfig) :: any
local EnemyController = require(lab.Enemy.EnemyController) :: any
local NavigationSession = require(lab.Navigation.NavigationSession) :: any

local EnemyBenchmark = {}

export type Options = {
    npcCount: number,
    warmupSeconds: number?,
    measureSeconds: number?,
    -- false spawns the same NPCs without controllers, to separate the cost of the rigs
    aiEnabled: boolean?,
    -- true starts every controller in the same frame
    synchronized: boolean?,
}

-- Isolated from the areas used by the specs
local ORIGIN = Vector3.new(-5000, 500, -5000)
local FLOOR_SIZE = 140
local NAVMESH_SETTLE_SECONDS = 3
local NPC_SETTLE_SECONDS = 2
local CLEANUP_SETTLE_SECONDS = 3
local STALL_SAMPLE_SECONDS = 1
local STALL_SAMPLES = 3
local STALL_DISTANCE_STUDS = 1
local TARGET_SPEED = 8
local TARGET_ORBIT_RADIUS = 14
-- Large enough to never die, small enough for float32 to register 10 damage
local TARGET_MAX_HEALTH = 1e6

-- x, z, width, depth
local WALLS = {
    { -40, -20, 24, 2 },
    { 0, -20, 24, 2 },
    { 40, -20, 24, 2 },
    { -20, 8, 2, 24 },
    { 20, 8, 2, 24 },
    { -45, 22, 20, 2 },
    { 45, 22, 20, 2 },
    { 0, 45, 30, 2 },
}

local TARGET_CENTERS = { { -35, 0 }, { 35, 0 }, { 0, 22 }, { -30, 45 }, { 30, 45 } }

local MEMORY_TAGS = { "LuaHeap", "Instances", "PhysicsParts", "Signals", "Navigation" }

local function percentile(sorted: { number }, fraction: number): number
    if #sorted == 0 then
        return 0
    end

    return sorted[math.clamp(math.ceil(#sorted * fraction), 1, #sorted)]
end

local function summarize(samples: { number })
    local sorted = table.clone(samples)
    table.sort(sorted)
    local total = 0

    for _, value in ipairs(sorted) do
        total += value
    end

    return {
        count = #sorted,
        total = total,
        mean = if #sorted > 0 then total / #sorted else 0,
        p50 = percentile(sorted, 0.5),
        p95 = percentile(sorted, 0.95),
        p99 = percentile(sorted, 0.99),
        max = sorted[#sorted] or 0,
    }
end

local function readMemory(): { [string]: number }
    local memory = {
        totalMb = Stats:GetTotalMemoryUsageMb(),
        -- Heap of the Luau VM that runs the benchmark and the required modules
        vmHeapMb = gcinfo() / 1024,
    }

    for _, tag in ipairs(MEMORY_TAGS) do
        local succeeded, value = pcall(function()
            return Stats:GetMemoryUsageMbForTag((Enum.DeveloperMemoryTag :: any)[tag])
        end)

        if succeeded then
            memory[tag] = value
        end
    end

    return memory
end

local function newPart(parent: Instance, size: Vector3, position: Vector3): Part
    local part = Instance.new("Part")
    part.Anchored = true
    part.Size = size
    part.Position = position
    part.Parent = parent

    return part
end

local function buildArena(parent: Instance): ()
    -- The top of the floor is at ORIGIN.Y
    newPart(parent, Vector3.new(FLOOR_SIZE, 2, FLOOR_SIZE), ORIGIN - Vector3.new(0, 1, 0))

    for _, wall in ipairs(WALLS) do
        newPart(
            parent,
            Vector3.new(wall[3], 10, wall[4]),
            ORIGIN + Vector3.new(wall[1], 5, wall[2])
        )
    end
end

local function newTarget(parent: Instance): Model
    local model = Instance.new("Model")
    model.Name = "BenchmarkTarget"

    local root = newPart(model, Vector3.new(2, 2, 1), ORIGIN)
    root.Name = "HumanoidRootPart"
    root.CanCollide = false

    local humanoid = Instance.new("Humanoid")
    humanoid.RequiresNeck = false
    humanoid.BreakJointsOnDeath = false
    humanoid.MaxHealth = TARGET_MAX_HEALTH
    humanoid.Health = TARGET_MAX_HEALTH
    humanoid.Parent = model

    model.PrimaryPart = root
    model.Parent = parent

    return model
end

-- The same position for the same time in every run
local function placeTargets(targets: { Model }, elapsed: number): ()
    for index, target in ipairs(targets) do
        local center = TARGET_CENTERS[index]
        local angle = elapsed * TARGET_SPEED / TARGET_ORBIT_RADIUS + index * 1.3
        local offset = Vector3.new(
            center[1] + math.cos(angle) * TARGET_ORBIT_RADIUS,
            3,
            center[2] + math.sin(angle) * TARGET_ORBIT_RADIUS
        )

        target:PivotTo(CFrame.new(ORIGIN + offset))
    end
end

-- Yields for about the warm-up and measurement time plus the settle times
function EnemyBenchmark.run(options: Options)
    assert(RunService:IsStudio() and RunService:IsServer(), "Run on the Studio server only")
    assert(RunService:IsRunning(), "Start a play test first")

    local warmupSeconds = options.warmupSeconds or 5
    local measureSeconds = options.measureSeconds or 30
    local aiEnabled = options.aiEnabled ~= false

    local folder = Instance.new("Folder")
    folder.Name = "EnemyBenchmarkArena"
    folder.Parent = workspace

    local instancesBeforeArena = #workspace:GetDescendants() - 1
    buildArena(folder)

    local targets: { Model } = {}

    for _ = 1, #TARGET_CENTERS do
        table.insert(targets, newTarget(folder))
    end

    placeTargets(targets, 0)

    local template = Players:CreateHumanoidModelFromDescription(
        Instance.new("HumanoidDescription"),
        Enum.HumanoidRigType.R15
    )
    template.Name = "BenchmarkNpc"
    task.wait(NAVMESH_SETTLE_SECONDS)

    local memoryBefore = readMemory()

    local npcs: { Model } = {}

    for index = 1, options.npcCount do
        local npc = template:Clone()
        local column = (index - 1) % 10
        local row = (index - 1) // 10
        npc:PivotTo(CFrame.new(ORIGIN + Vector3.new(-27 + column * 6, 3, -62 + row * 6)))
        npc.Parent = folder
        table.insert(npcs, npc)
    end

    template:Destroy()
    task.wait(NPC_SETTLE_SECONDS)

    local isMeasuring = false
    local isStopping = false

    local frameIntervals: { number } = {}
    local heartbeatTimes: { number } = {}
    local physicsTimes: { number } = {}
    local aiPerFrame: { number } = {}
    local stepTimes: { number } = {}
    local pathTimes: { number } = {}
    local pathFailures: { [string]: number } = {}
    local transitions: { [string]: number } = {}
    local aiInFrame = 0
    local pathFailureCount = 0
    local pathsInFlight = 0
    local quickReversals = 0
    local invalidTransitions = 0
    local activeLoops = 0
    local errorCount = 0
    local warningCount = 0
    local firstProblems: { string } = {}
    local damage = 0

    local logConnection = LogService.MessageOut:Connect(function(message, messageType)
        if messageType == Enum.MessageType.MessageError then
            errorCount += 1
        elseif messageType == Enum.MessageType.MessageWarning then
            warningCount += 1
        else
            return
        end

        if #firstProblems < 5 then
            table.insert(firstProblems, message)
        end
    end)

    local function createNavigation(humanoid: Humanoid)
        local dependencies = NavigationSession.createHumanoidDependencies(humanoid)
        local compute = dependencies.computeWaypoints

        dependencies.computeWaypoints = function(start: Vector3, destination: Vector3)
            pathsInFlight += 1
            local began = os.clock()
            local waypoints, reason = compute(start, destination)
            pathsInFlight -= 1

            -- Elapsed time including the yield, not CPU time
            if isMeasuring then
                table.insert(pathTimes, (os.clock() - began) * 1000)

                if not waypoints then
                    local key = tostring(reason)
                    pathFailures[key] = (pathFailures[key] or 0) + 1
                    pathFailureCount += 1
                end
            end

            return waypoints, reason
        end

        return NavigationSession.new(dependencies)
    end

    local services = {
        getTargets = function()
            return targets
        end,
        getTime = time,
        createNavigation = createNavigation,
    }

    local began = time()

    local targetConnection = RunService.Heartbeat:Connect(function(deltaTime: number)
        placeTargets(targets, time() - began)

        if isMeasuring then
            table.insert(frameIntervals, deltaTime * 1000)
            table.insert(heartbeatTimes, Stats.HeartbeatTimeMs)
            table.insert(physicsTimes, Stats.PhysicsStepTimeMs)
            table.insert(aiPerFrame, aiInFrame)
        end

        aiInFrame = 0
    end)

    local controllers: { any } = {}

    if aiEnabled then
        for index, npc in ipairs(npcs) do
            local controller = EnemyController.new(npc, services)
            table.insert(controllers, controller)

            local previous: string? = nil
            local beforePrevious: string? = nil
            local changedAt = 0

            npc:GetAttributeChangedSignal("AIState"):Connect(function()
                local state = npc:GetAttribute("AIState") :: string
                local now = time()

                if isMeasuring and previous then
                    local key = `{previous}>{state}`
                    transitions[key] = (transitions[key] or 0) + 1

                    if previous == "Dead" then
                        invalidTransitions += 1
                    end

                    -- Back to the former state within two update intervals
                    if
                        state == beforePrevious
                        and now - changedAt <= EnemyConfig.UpdateInterval * 2
                    then
                        quickReversals += 1
                    end
                end

                beforePrevious = previous
                previous = state
                changedAt = now
            end)

            -- Spread over one update interval, as enemies spawned at different times
            local delayFrames = if options.synchronized then 0 else (index - 1) % 6

            activeLoops += 1
            task.spawn(function()
                for _ = 1, delayFrames do
                    RunService.Heartbeat:Wait()
                end

                -- The same loop as EnemyController.run, with the step timed
                while not isStopping do
                    debug.profilebegin("EnemyAI.step")
                    local stepBegan = os.clock()
                    local state = controller.step()
                    local elapsed = (os.clock() - stepBegan) * 1000
                    debug.profileend()

                    aiInFrame += elapsed

                    if isMeasuring then
                        table.insert(stepTimes, elapsed)
                    end

                    if state == "Dead" then
                        break
                    end

                    task.wait(EnemyConfig.UpdateInterval)
                end

                activeLoops -= 1
            end)
        end
    end

    task.wait(warmupSeconds)

    local startedAt = DateTime.now():ToIsoDate()
    local memoryStart = readMemory()
    local targetHealth = 0

    for _, target in ipairs(targets) do
        targetHealth += (target:FindFirstChildOfClass("Humanoid") :: Humanoid).Health
    end

    isMeasuring = true

    -- A chasing enemy that stays in place out of attack range is stalled
    local lastPositions: { [Model]: Vector3 } = {}
    local stillSamples: { [Model]: number } = {}
    local stalls = 0
    local fallen = 0
    local longestStillSeconds = 0
    local measureBegan = time()

    while time() - measureBegan < measureSeconds do
        task.wait(STALL_SAMPLE_SECONDS)

        for _, npc in ipairs(npcs) do
            local root = npc:FindFirstChild("HumanoidRootPart") :: BasePart
            local position = root.Position
            local last = lastPositions[npc]

            if
                last
                and npc:GetAttribute("AIState") == "Chase"
                and (position - last).Magnitude < STALL_DISTANCE_STUDS
            then
                local still = (stillSamples[npc] or 0) + 1
                stillSamples[npc] = still
                longestStillSeconds = math.max(longestStillSeconds, still * STALL_SAMPLE_SECONDS)

                if still == STALL_SAMPLES then
                    stalls += 1
                end
            else
                stillSamples[npc] = 0
            end

            lastPositions[npc] = position
        end
    end

    isMeasuring = false
    local measuredSeconds = time() - measureBegan

    for _, npc in ipairs(npcs) do
        local root = npc:FindFirstChild("HumanoidRootPart") :: BasePart

        if root.Position.Y < ORIGIN.Y - 5 then
            fallen += 1
        end
    end

    local memoryEnd = readMemory()

    for _, target in ipairs(targets) do
        targetHealth -= (target:FindFirstChildOfClass("Humanoid") :: Humanoid).Health
    end

    damage = targetHealth

    -- Destroying the NPCs must be enough to release the controllers
    for _, npc in ipairs(npcs) do
        npc:Destroy()
    end

    task.wait(CLEANUP_SETTLE_SECONDS)

    local loopsAfterDestroy = activeLoops
    local pathsAfterDestroy = pathsInFlight
    local unfinished = 0

    for _, controller in ipairs(controllers) do
        if controller.step() ~= "Dead" then
            unfinished += 1
        end
    end

    isStopping = true
    targetConnection:Disconnect()
    folder:Destroy()
    task.wait(CLEANUP_SETTLE_SECONDS)
    logConnection:Disconnect()

    local transitionCount = 0

    for _, count in pairs(transitions) do
        transitionCount += count
    end

    return {
        npcCount = options.npcCount,
        aiEnabled = aiEnabled,
        synchronized = options.synchronized == true,
        startedAt = startedAt,
        targetMaxHealth = TARGET_MAX_HEALTH,
        measuredSeconds = measuredSeconds,
        frame = summarize(frameIntervals),
        heartbeat = summarize(heartbeatTimes),
        physics = summarize(physicsTimes),
        aiFrame = summarize(aiPerFrame),
        step = summarize(stepTimes),
        path = summarize(pathTimes),
        pathFailureCount = pathFailureCount,
        pathFailures = pathFailures,
        transitionCount = transitionCount,
        transitions = transitions,
        quickReversals = quickReversals,
        invalidTransitions = invalidTransitions,
        stalls = stalls,
        longestStillSeconds = longestStillSeconds,
        fallen = fallen,
        damage = damage,
        errorCount = errorCount,
        warningCount = warningCount,
        firstProblems = firstProblems,
        memoryBefore = memoryBefore,
        memoryStart = memoryStart,
        memoryEnd = memoryEnd,
        memoryAfter = readMemory(),
        loopsAfterDestroy = loopsAfterDestroy,
        pathsAfterDestroy = pathsAfterDestroy,
        unfinishedControllers = unfinished,
        leftoverInstances = #workspace:GetDescendants() - instancesBeforeArena,
    }
end

return EnemyBenchmark
