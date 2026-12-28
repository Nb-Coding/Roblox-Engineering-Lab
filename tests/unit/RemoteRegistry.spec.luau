--!strict

local ServerScriptService = game:GetService("ServerScriptService")

local RemoteRegistry = require(ServerScriptService.EngineeringLab.Network.RemoteRegistry)

local Assert = require(script.Parent.Parent.helpers.Assert)

local function withTestFolder(runTest: (Folder) -> ()): ()
    local folder = Instance.new("Folder")

    local success, testError = pcall(function()
        runTest(folder)
        return nil
    end)

    folder:Destroy()

    if not success then
        error(tostring(testError), 0)
    end
end

return {
    {
        name = "RRG-001: Create remote event",
        run = function()
            withTestFolder(function(folder)
                local registry = RemoteRegistry.new(folder)
                local event = registry.getOrCreateEvent("UseSkill")

                Assert.equal(event:IsA("RemoteEvent"), true, "RemoteEvent must be created")

                Assert.equal(event.Name, "UseSkill", "Remote name")
                Assert.equal(event.Parent, folder, "Remote parent")
            end)
        end,
    },
    {
        name = "RRG-002: Reuse existing remote event",
        run = function()
            withTestFolder(function(folder)
                local registry = RemoteRegistry.new(folder)

                local first = registry.getOrCreateEvent("UseSkill")
                local second = registry.getOrCreateEvent("UseSkill")

                Assert.equal(first, second, "Remote must be reused")
                Assert.equal(#folder:GetChildren(), 1, "No duplicates")
            end)
        end,
    },
    {
        name = "RRG-003: Reject name collision",
        run = function()
            withTestFolder(function(folder)
                local conflictingInstance = Instance.new("Folder")
                conflictingInstance.Name = "UseSkill"
                conflictingInstance.Parent = folder

                local registry = RemoteRegistry.new(folder)

                local success, errorMessage = pcall(function()
                    return registry.getOrCreateEvent("UseSkill")
                end)

                Assert.equal(success, false, "Collision must be rejected")

                Assert.contains(
                    tostring(errorMessage),
                    "Remote name collision",
                    "Error must explain the collision"
                )

                Assert.equal(#folder:GetChildren(), 1, "Existing instance must be preserved")
            end)
        end,
    },
    {
        name = "RRG-004: Invalid remote name",
        run = function()
            withTestFolder(function(folder)
                local registry = RemoteRegistry.new(folder)

                for _, name in
                    {
                        "",
                        " ",
                        "Use Skill",
                        "1Skill",
                        "../Skill",
                        string.rep("A", 65),
                    }
                do
                    local success, errorMessage = pcall(function()
                        return registry.getOrCreateEvent(name)
                    end)

                    Assert.equal(success, false, "Invalid name must be rejected")

                    Assert.contains(
                        tostring(errorMessage),
                        "Invalid remote name",
                        "Error must explain the invalid name"
                    )
                end

                Assert.equal(#folder:GetChildren(), 0, "No remote may be created")
            end)
        end,
    },
    {
        name = "RRG-005: Reject duplicate remote names",
        run = function()
            withTestFolder(function(folder)
                for _ = 1, 2 do
                    local event = Instance.new("RemoteEvent")
                    event.Name = "UseSkill"
                    event.Parent = folder
                end

                local registry = RemoteRegistry.new(folder)

                local success, errorMessage = pcall(function()
                    return registry.getOrCreateEvent("UseSkill")
                end)

                Assert.equal(success, false, "Duplicate names must be rejected")

                Assert.contains(
                    tostring(errorMessage),
                    "Duplicate remote name",
                    "Error must explain the duplicate"
                )

                Assert.equal(#folder:GetChildren(), 2, "Existing remotes must be preserved")
            end)
        end,
    },
    {
        name = "RRG-006: Container independence",
        run = function()
            withTestFolder(function(firstFolder)
                withTestFolder(function(secondFolder)
                    local firstRegistry = RemoteRegistry.new(firstFolder)
                    local secondRegistry = RemoteRegistry.new(secondFolder)

                    local first = firstRegistry.getOrCreateEvent("UseSkill")
                    local second = secondRegistry.getOrCreateEvent("UseSkill")

                    Assert.equal(first == second, false, "Remotes must be independent")
                    Assert.equal(first.Parent, firstFolder, "First container")
                    Assert.equal(second.Parent, secondFolder, "Second container")
                end)
            end)
        end,
    },
}
