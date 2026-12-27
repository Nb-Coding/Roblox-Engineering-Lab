--!strict

local EnemyConfig = {
    MaxHealth = 100,
    WalkSpeed = 12,

    DetectionRange = 60,
    AttackRange = 6,

    AttackDamage = 10,
    AttackCooldown = 1.5,

    UpdateInterval = 0.1,

    -- How long the last seen position of a lost target is searched
    TargetMemoryDurationSeconds = 5,

    -- Minimum time between new paths for an enemy that arrived out of attack range
    ArrivalRefreshInterval = 0.5,
}

return table.freeze(EnemyConfig)
