--!strict

local EnemyConfig = {
    MaxHealth = 100,
    WalkSpeed = 12,

    DetectionRange = 60,
    AttackRange = 6,

    AttackDamage = 10,
    AttackCooldown = 1.5,

    UpdateInterval = 0.1,
}

return table.freeze(EnemyConfig)
