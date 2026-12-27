--!strict

local EnemyConfig = {
    MaxHealth = 100,
    WalkSpeed = 12,

    DetectionRange = 60,
    -- Attack starts and damage is dealt only within this distance
    AttackRange = 6,
    -- A target that was in range keeps the enemy in Attack until it has been out of
    -- range for this long without a break, so that small movements around the range
    -- do not alternate between Attack and Chase
    AttackExitGraceSeconds = 0.6,
    -- Beyond this distance the enemy chases at once
    AttackExitRange = 7,

    -- Another target must be at least this much nearer to replace the current one
    TargetSwitchDistance = 3,

    AttackDamage = 10,
    AttackCooldown = 1.5,

    UpdateInterval = 0.1,

    -- How long the last seen position of a lost target is searched
    TargetMemoryDurationSeconds = 5,

    -- Minimum time between new paths for an enemy that arrived out of attack range
    ArrivalRefreshInterval = 0.5,
}

return table.freeze(EnemyConfig)
