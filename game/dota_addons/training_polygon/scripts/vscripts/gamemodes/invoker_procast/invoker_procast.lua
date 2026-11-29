if invoker_procast == nil then
    invoker_procast = class({})
end

LinkLuaModifier("modifier_invoker_procast_status_resistance",
    "gamemodes/invoker_procast/modifier_invoker_procast_status_resistance", LUA_MODIFIER_MOTION_NONE)

local PLAYER_HERO = "npc_dota_hero_invoker"
local TARGET_HERO = "npc_dota_hero_axe"
local STATUS_RESISTANCE_MODIFIER = "modifier_invoker_procast_status_resistance"
local DEFAULT_TRAINING_PLACE = Vector(-5065, 4226, 128)
local TARGET_OFFSET = Vector(500, 0, 0)
local DEFAULT_TOLERANCE = 0.25
local BLAST_IMPACT_DELAY = 0.15

local ORBS = {
    quas = "invoker_quas",
    wex = "invoker_wex",
    exort = "invoker_exort",
}
local ORB_SPELLS = {
    invoker_quas = true,
    invoker_wex = true,
    invoker_exort = true,
}

local SPELL_COLORS = {
    invoker_tornado = "#7f9cff",
    invoker_emp = "#c76cff",
    invoker_sun_strike = "#ffd447",
    invoker_chaos_meteor = "#ff9138",
    invoker_deafening_blast = "#ff70b7",
    item_cyclone = "#5de0d0",
}

local COMBOS = {
    {
        id = "tornado_emp",
        label = "Tornado + EMP",
        setup = "invoker_tornado",
        followups = {"invoker_emp"},
    },
    {
        id = "eul_sun_meteor_blast",
        label = "Eul + Sun Strike + Meteor + Blast",
        setup = "item_cyclone",
        followups = {"invoker_sun_strike", "invoker_chaos_meteor", "invoker_deafening_blast"},
        needsEul = true,
    },
    {
        id = "tornado_meteor_blast",
        label = "Tornado + Meteor + Blast",
        setup = "invoker_tornado",
        followups = {"invoker_chaos_meteor", "invoker_deafening_blast"},
    },
    {
        id = "tornado_emp_meteor_blast",
        label = "Tornado + EMP + Meteor + Blast",
        setup = "invoker_tornado",
        followups = {"invoker_emp", "invoker_chaos_meteor", "invoker_deafening_blast"},
    },
    {
        id = "tornado_sun_meteor_blast",
        label = "Tornado + Sun Strike + Meteor + Blast",
        setup = "invoker_tornado",
        followups = {"invoker_sun_strike", "invoker_chaos_meteor", "invoker_deafening_blast"},
    },
}

local COMBO_BY_ID = {}
for _, combo in ipairs(COMBOS) do
    COMBO_BY_ID[combo.id] = combo
end

local TARGET_MODIFIERS = {
    "modifier_invoker_tornado",
    "modifier_invoker_deafening_blast_knockback",
    "modifier_invoker_deafening_blast_disarm",
    "modifier_invoker_chaos_meteor_burn",
    "modifier_cyclone",
}

local function IsValidUnit(unit)
    return unit ~= nil and not unit:IsNull()
end

local function ClampNumber(value, min, max, default)
    value = tonumber(value)
    if value == nil or value ~= value then return default end
    return math.min(max, math.max(min, value))
end

local function ClampInteger(value, min, max, default)
    return math.floor(ClampNumber(value, min, max, default))
end

local function AbilityValue(name, key, fallback, level)
    return DotaDB:GetAbilityValue(name, {"AbilityValues", key}, fallback, level)
end

local function CastPoint(name)
    return DotaDB:GetAbilityValue(name, {"AbilityCastPoint"}, "0.05")
end

function invoker_procast:Init()
    self.type = "sandbox"
    self.name = "invoker_procast"
    self.activated = false
    self.deactivateCalled = false
    self.Player = nil
    self.playerHero = nil
    self.target = nil
    self.targetHome = nil
    self.targetStatusResistance = 0
    self.trainingPlaceDefault = DEFAULT_TRAINING_PLACE
    self.trainingPlace = DEFAULT_TRAINING_PLACE
    self.selectedComboId = COMBOS[1].id
    self.orbLevels = {quas = 4, wex = 4, exort = 4}
    self.maxOrbLevel = 8
    self.tolerance = DEFAULT_TOLERANCE
    self.timeline = nil
    self.timelineRevision = 0
    self.attempt = nil
    self.attemptId = 0
    self.sessionId = 0
    self.stats = {attempts = 0, successes = 0, bestMeteor = 0}

    CustomGameEventManager:RegisterListener("invoker_procast_training_end", function()
        invoker_procast:PrepareDeactivate()
    end)
    CustomGameEventManager:RegisterListener("invoker_procast_reset", function()
        invoker_procast:ResetPractice()
    end)
    CustomGameEventManager:RegisterListener("invoker_procast_set_orb", function(_, event)
        invoker_procast:SetOrbLevel(event.orb, event.value, event.delta)
    end)
    CustomGameEventManager:RegisterListener("invoker_procast_level_all_orbs", function()
        invoker_procast:LevelAllOrbs()
    end)
    CustomGameEventManager:RegisterListener("invoker_procast_set_combo", function(_, event)
        invoker_procast:SetCombo(event.combo)
    end)
    CustomGameEventManager:RegisterListener("invoker_procast_next_combo", function()
        invoker_procast:NextCombo()
    end)
    CustomGameEventManager:RegisterListener("invoker_procast_set_status_resistance", function(_, event)
        invoker_procast:SetStatusResistance(event.value, event.delta)
    end)
    CustomGameEventManager:RegisterListener("get_invoker_procast_spell_table", function()
        invoker_procast:SendSpellTable()
    end)
    CustomGameEventManager:RegisterListener("get_invoker_procast_state", function()
        invoker_procast:SendState()
        invoker_procast:SendStats()
    end)

    print("invoker_procast inited")
end

function invoker_procast:Prepare(args)
    print("[invoker_procast] Preparing gamemode")
    precache:clearTable()
    precache:PrecacheAddUnitToList({TARGET_HERO})
    precache:PrecacheAddPlayerUnitToList({PLAYER_HERO})

    self.pendingArgs = args or {}
    precache:doPrecache(function()
        invoker_procast:StartGame(invoker_procast.pendingArgs)
    end)
end

function invoker_procast:ReadSettings(args)
    args = args or {}
    local requestedCombo = tostring(args.combo or args.comboId or self.selectedComboId)
    if COMBO_BY_ID[requestedCombo] ~= nil then self.selectedComboId = requestedCombo end
end

function invoker_procast:StartGame(args)
    self:Clear()
    self:ReadSettings(args)
    self.sessionId = self.sessionId + 1
    self.activated = true
    self.stats = {attempts = 0, successes = 0, bestMeteor = 0}

    local playerID = tonumber(args and args.PlayerID) or 0
    self.Player = PlayerResource:GetPlayer(playerID)
    local hero = replaceHero(self.Player:GetAssignedHero(), PLAYER_HERO)
    removeItems(hero)
    self.playerHero = hero

    hero:SetBaseIntellect(100)
    hero:SetBaseHealthRegen(100)
    hero:SetBaseManaRegen(100)
    hero:SetAttackCapability(DOTA_UNIT_CAP_NO_ATTACK)
    hero:SetMoveCapability(DOTA_UNIT_CAP_MOVE_GROUND)
    hero:SetAbsOrigin(self.trainingPlace)
    FindClearSpaceForUnit(hero, self.trainingPlace, true)
    hero:SetForwardVector(Vector(1, 0, 0))
    GridNav:DestroyTreesAroundPoint(self.trainingPlace, 1500, true)

    for orb, abilityName in pairs(ORBS) do
        local ability = hero:FindAbilityByName(abilityName)
        if ability ~= nil then ability:SetLevel(self.orbLevels[orb]) end
    end
    local invoke = hero:FindAbilityByName("invoker_invoke")
    if invoke ~= nil then invoke:SetLevel(1) end

    self:SetupEquipment()
    self:CreateTarget()

    CustomGameEventManager:Send_ServerToAllClients("load_hud", {name = self.name})
    Timebar:ResetLines()
    Timebar:Show()
    self:RebuildTimeline()
    self:SendStats()
    print("[invoker_procast] Started combo:", self.selectedComboId)
end

function invoker_procast:CreateTarget()
    local position = GetGroundPosition(self.trainingPlace + TARGET_OFFSET, nil)
    local target = CreateUnitByName(TARGET_HERO, position, true, nil, nil, DOTA_TEAM_BADGUYS)
    if target == nil then
        print("[invoker_procast] Could not create target")
        return
    end

    self.target = target
    self.targetHome = position
    target:SetIdleAcquire(false)
    target:SetAttackCapability(DOTA_UNIT_CAP_NO_ATTACK)
    --[[ target:SetMoveCapability(DOTA_UNIT_CAP_MOVE_NONE) ]]
    target:SetBaseStrength(0)
    target:SetBaseHealthRegen(500)
    target:SetBaseManaRegen(500)
    target:SetDeathXP(0)
    target:SetMinimumGoldBounty(0)
    target:SetMaximumGoldBounty(0)
    if target.SetCanRespawn ~= nil then target:SetCanRespawn(false) end
    target:SetForwardVector((self.trainingPlace - position):Normalized())

    for _ = 1, 5 do
        local item = CreateItem("item_soul_booster", target, target)
        if item ~= nil then target:AddItem(item) end
    end
    target:SetHealth(target:GetMaxHealth())
    target:SetMana(target:GetMaxMana())
    self:ApplyTargetStatusResistance()
end

function invoker_procast:ApplyTargetStatusResistance()
    if not IsValidUnit(self.target) then return end
    local modifier = self.target:FindModifierByName(STATUS_RESISTANCE_MODIFIER)
    if modifier == nil then
        modifier = self.target:AddNewModifier(self.target, nil, STATUS_RESISTANCE_MODIFIER, {})
    end
    if modifier ~= nil then modifier:SetStackCount(self.targetStatusResistance) end
end

function invoker_procast:SetupEquipment()
    if not IsValidUnit(self.playerHero) then return end
    removeItems(self.playerHero)
    local combo = COMBO_BY_ID[self.selectedComboId]
    if combo ~= nil and combo.needsEul then
        local eul = CreateItem("item_cyclone", self.playerHero, self.playerHero)
        if eul ~= nil then self.playerHero:AddItem(eul) end
    end
end

function invoker_procast:GetStatusResistance()
    if IsValidUnit(self.target) and self.target.GetStatusResistance ~= nil then
        return ClampNumber(self.target:GetStatusResistance(), 0, 0.8, 0)
    end
    return 0
end

function invoker_procast:GetTargetDistance()
    if not IsValidUnit(self.playerHero) or not IsValidUnit(self.target) then return nil end
    return (self.target:GetAbsOrigin() - self.playerHero:GetAbsOrigin()):Length2D()
end

local function EvaluateTimelineValue(base, distanceCoefficient, projectileCoefficient, distance, projectileDistance)
    return base + distanceCoefficient * distance + projectileCoefficient * projectileDistance
end

function invoker_procast:BuildTimeline()
    local combo = COMBO_BY_ID[self.selectedComboId] or COMBOS[1]
    local hero = self.playerHero
    local target = self.target
    if not IsValidUnit(hero) or not IsValidUnit(target) then return nil end

    local distance = self:GetTargetDistance()
    local durationMultiplier = 1 - self:GetStatusResistance()
    local setupCastPoint = CastPoint(combo.setup)
    if combo.setup == "item_cyclone" then
        setupCastPoint = DotaDB:GetItemValue(combo.setup, {"AbilityCastPoint"}, "0")
    end

    local landingBase
    local landingProjectile = 0
    local projectileOffset = 0
    if combo.setup == "invoker_tornado" then
        local quas = self.orbLevels.quas
        local liftDuration = AbilityValue("invoker_tornado", "lift_duration",
            "1.2 1.4 1.6 1.8 2.0 2.2 2.4 2.6", quas)
        local tornadoSpeed = AbilityValue("invoker_tornado", "speed", "1000")
        projectileOffset = AbilityValue("invoker_tornado", "radius", "200")
        landingBase = setupCastPoint + liftDuration * durationMultiplier
        landingProjectile = 1 / tornadoSpeed
    else
        local cycloneDuration = DotaDB:GetItemValue("item_cyclone", {"AbilityValues", "cyclone_duration"}, "2.5")
        landingBase = setupCastPoint + cycloneDuration * durationMultiplier
    end

    local steps = {
        {
            name = combo.setup,
            castBase = 0,
            castDistance = 0,
            castProjectile = 0,
            impactBase = landingBase,
            impactDistance = 0,
            impactProjectile = landingProjectile,
            setup = true,
        },
    }

    for _, spellName in ipairs(combo.followups) do
        local effectDelay = 0
        local castDistance = 0
        local impactDelay = 0
        if spellName == "invoker_emp" then
            effectDelay = AbilityValue(spellName, "delay", "2.9")
        elseif spellName == "invoker_sun_strike" then
            effectDelay = AbilityValue(spellName, "delay", "1.7")
        elseif spellName == "invoker_chaos_meteor" then
            effectDelay = AbilityValue(spellName, "land_time", "1.3")
        elseif spellName == "invoker_deafening_blast" then
            local blastSpeed = AbilityValue(spellName, "speed", "1100")
            castDistance = -1 / blastSpeed
            impactDelay = BLAST_IMPACT_DELAY
        end

        table.insert(steps, {
            name = spellName,
            castBase = landingBase + impactDelay - effectDelay - CastPoint(spellName),
            castDistance = castDistance,
            castProjectile = landingProjectile,
            impactBase = landingBase + impactDelay,
            impactDistance = 0,
            impactProjectile = landingProjectile,
            setup = false,
        })
    end

    local projectileDistance = math.max(0, distance - projectileOffset)
    for _, step in ipairs(steps) do
        step.castOffset = EvaluateTimelineValue(step.castBase, step.castDistance,
            step.castProjectile, distance, projectileDistance)
        step.impactOffset = EvaluateTimelineValue(step.impactBase, step.impactDistance,
            step.impactProjectile, distance, projectileDistance)
    end

    local landingFromCast = steps[1].impactOffset
    table.sort(steps, function(a, b) return a.castOffset < b.castOffset end)
    local earliestCast = steps[1].castOffset
    local landingAt = landingFromCast - earliestCast
    local hasMeteor = combo.setup == "invoker_chaos_meteor"
    for _, spellName in ipairs(combo.followups) do
        if spellName == "invoker_chaos_meteor" then hasMeteor = true end
    end
    local tail = hasMeteor and 3.5 or 0.75
    local totalTime = landingAt + tail
    local byName = {}
    local expectedOrder = {}

    for index, step in ipairs(steps) do
        step.castAt = step.castOffset - earliestCast
        step.impactAt = step.impactOffset - earliestCast
        step.color = SPELL_COLORS[step.name] or "#ffffff"
        step.order = index
        byName[step.name] = step
        expectedOrder[index] = step.name
    end

    self.timeline = {
        totalTime = totalTime,
        landingAt = landingAt,
        tail = tail,
        projectileOffset = projectileOffset,
        setupName = combo.setup,
        steps = steps,
        byName = byName,
        expectedOrder = expectedOrder,
    }
    return self.timeline
end

function invoker_procast:GetDynamicTimelineData()
    if self.timeline == nil or not IsValidUnit(self.playerHero) or not IsValidUnit(self.target) then return nil end
    local steps = {}
    for index, step in ipairs(self.timeline.steps) do
        steps[index] = {
            name = step.name,
            color = step.color,
            setup = step.setup,
            castBase = step.castBase,
            castDistance = step.castDistance,
            castProjectile = step.castProjectile,
            impactBase = step.impactBase,
            impactDistance = step.impactDistance,
            impactProjectile = step.impactProjectile,
        }
    end
    return {
        steps = steps,
        setupName = self.timeline.setupName,
        tail = self.timeline.tail,
        projectileOffset = self.timeline.projectileOffset,
        ent1 = self.playerHero:entindex(),
        ent2 = self.target:entindex(),
    }
end

function invoker_procast:DrawTimeline()
    local data = self:GetDynamicTimelineData()
    if data == nil then return end
    Timebar:ResetLines()
    Timebar:PrepareDynamicTimeline(data)
end

function invoker_procast:RebuildTimeline()
    self.timelineRevision = self.timelineRevision + 1
    self:BuildTimeline()
    self:DrawTimeline()
    self:SendState()
end

function invoker_procast:GetPublicTimeline()
    if self.timeline == nil then return {} end
    local steps = {}
    for index, step in ipairs(self.timeline.steps) do
        steps[index] = {
            name = step.name,
            castAt = step.castAt,
            impactAt = step.impactAt,
            color = step.color,
            setup = step.setup,
        }
    end
    return {
        totalTime = self.timeline.totalTime,
        landingAt = self.timeline.landingAt,
        steps = steps,
    }
end

function invoker_procast:SendState()
    local combo = COMBO_BY_ID[self.selectedComboId]
    CustomGameEventManager:Send_ServerToAllClients("invoker_procast_state", {
        combo = self.selectedComboId,
        comboLabel = combo ~= nil and combo.label or "",
        statusResistance = self.targetStatusResistance,
        quas = self.orbLevels.quas,
        wex = self.orbLevels.wex,
        exort = self.orbLevels.exort,
        tolerance = self.tolerance,
        revision = self.timelineRevision,
        timeline = self:GetPublicTimeline(),
    })
end

function invoker_procast:SendStats()
    CustomGameEventManager:Send_ServerToAllClients("invoker_procast_stats", {
        attempts = self.stats.attempts,
        successes = self.stats.successes,
        bestMeteor = math.floor(self.stats.bestMeteor),
    })
end

function invoker_procast:SendSpellTable()
    local data = {}
    for index, combo in ipairs(COMBOS) do
        local abilities = {combo.setup}
        for _, spellName in ipairs(combo.followups) do table.insert(abilities, spellName) end
        data[index] = {
            id = combo.id,
            label = combo.label,
            abilities = abilities,
        }
    end
    CustomGameEventManager:Send_ServerToAllClients("invoker_procast_spell_table", {data = data})
end

function invoker_procast:StartAttempt(firstSpell)
    self:RebuildTimeline()
    if self.timeline == nil then return end

    self.attemptId = self.attemptId + 1
    local id = self.attemptId
    self.attempt = {
        id = id,
        startTime = Time(),
        casts = {},
        castOrder = {},
        impacts = {},
        damage = {},
        totalDamage = 0,
        meteorDamage = 0,
        burnCount = 0,
        duplicates = {},
        unexpected = {},
        finished = false,
    }

    Timebar:Start()
    CustomGameEventManager:Send_ServerToAllClients("invoker_procast_attempt_start", {
        attempt = id,
        totalTime = self.timeline.totalTime,
    })
    self:RecordCast(firstSpell)

    local session = self.sessionId
    Timers:CreateTimer(self.timeline.totalTime, function()
        if not self.activated or session ~= self.sessionId then return nil end
        if self.attempt ~= nil and self.attempt.id == id then self:FinishAttempt() end
        return nil
    end)
end

function invoker_procast:RecordCast(spellName)
    local attempt = self.attempt
    if attempt == nil or attempt.finished or self.timeline == nil then return end
    local step = self.timeline.byName[spellName]
    local elapsed = math.max(0, Time() - attempt.startTime)

    if step == nil then
        attempt.unexpected[spellName] = true
    else
        if attempt.casts[spellName] ~= nil then
            attempt.duplicates[spellName] = true
        else
            attempt.casts[spellName] = elapsed
            table.insert(attempt.castOrder, spellName)
        end
    end
end

function invoker_procast:RecordImpact(spellName)
    local attempt = self.attempt
    if attempt == nil or attempt.finished or self.timeline == nil then return end
    if self.timeline.byName[spellName] == nil or attempt.impacts[spellName] ~= nil then return end

    local elapsed = math.max(0, Time() - attempt.startTime)
    attempt.impacts[spellName] = elapsed
end

function invoker_procast:FindAbilityOrItem(spellName)
    if not IsValidUnit(self.playerHero) then return nil end
    local ability = self.playerHero:FindAbilityByName(spellName)
    if ability ~= nil then return ability end
    for slot = 0, 14 do
        local item = self.playerHero:GetItemInSlot(slot)
        if item ~= nil and item:GetAbilityName() == spellName then return item end
    end
    return nil
end

function invoker_procast:RefreshUsedAbility(spellName)
    local ability = self:FindAbilityOrItem(spellName)
    if ability == nil then return end
    local session = self.sessionId
    Timers:CreateTimer(0.15, function()
        if not self.activated or session ~= self.sessionId or not IsValidUnit(self.playerHero) then return nil end
        ability:EndCooldown()
        ability:RefundManaCost()
        return nil
    end)
end

function invoker_procast:OrderFilter(event)
    if not self.activated or not IsValidUnit(self.playerHero) then return true end
    if event.issuer_player_id_const == -1 then return true end
    if event.units == nil or event.units["0"] ~= self.playerHero:entindex() then return true end

    local abilityIndex = event.entindex_ability
    if abilityIndex == nil or abilityIndex == 0 then return true end
    local ability = EntIndexToHScript(abilityIndex)
    if ability == nil or ability:IsNull() then return true end

    local spellName = ability:GetAbilityName()
    if ORB_SPELLS[spellName] ~= nil or spellName == "invoker_invoke" then return true end
    if self.timeline == nil then return true end
    if self.attempt == nil then
        if self.timeline.byName[spellName] ~= nil then self:StartAttempt(spellName) end
        return true
    end
    self:RecordCast(spellName)
    return true
end

function invoker_procast:OnAbilityUsed(keys)
    if not self.activated or not IsValidUnit(self.playerHero) then return end
    local spellName = keys.abilityname
    if spellName ~= nil then self:RefreshUsedAbility(spellName) end
end

function invoker_procast:ModifierGained(event)
    if not self.activated or not IsValidUnit(self.target) then return true end
    local parent = EntIndexToHScript(event.entindex_parent_const)
    if parent ~= self.target then return true end

    if event.name_const == "modifier_invoker_deafening_blast_knockback" then
        self:RecordImpact("invoker_deafening_blast")
    elseif event.name_const == "modifier_invoker_chaos_meteor_burn" and self.attempt ~= nil then
        self.attempt.burnCount = self.attempt.burnCount + 1
    end
    return true
end

function invoker_procast:OnEntityHurt(keys)
    if not self.activated or not IsValidUnit(self.target) then return end
    local victim = EntIndexToHScript(keys.entindex_killed)
    local attacker = EntIndexToHScript(keys.entindex_attacker)
    if victim ~= self.target or attacker ~= self.playerHero then return end

    local inflictor = keys.entindex_inflictor ~= nil and EntIndexToHScript(keys.entindex_inflictor) or nil
    if inflictor == nil or inflictor:IsNull() then return end
    local spellName = inflictor:GetAbilityName()
    local damage = tonumber(keys.damage) or 0

    if self.attempt ~= nil and not self.attempt.finished and self.timeline.byName[spellName] ~= nil then
        local attempt = self.attempt
        attempt.totalDamage = attempt.totalDamage + damage
        attempt.damage[spellName] = (attempt.damage[spellName] or 0) + damage
        self:RecordImpact(spellName)
        if spellName == "invoker_chaos_meteor" then
            attempt.meteorDamage = attempt.meteorDamage + damage
        end
    end

    if damage > 0 then victim:Heal(damage, nil) end
end

function invoker_procast:FinishAttempt()
    local attempt = self.attempt
    if attempt == nil or attempt.finished or self.timeline == nil then return end
    attempt.finished = true

    local expectedOrder = self.timeline.expectedOrder
    local orderGood = #attempt.castOrder == #expectedOrder
    if orderGood then
        for index, spellName in ipairs(expectedOrder) do
            if attempt.castOrder[index] ~= spellName then
                orderGood = false
                break
            end
        end
    end

    local success = orderGood and next(attempt.duplicates) == nil and next(attempt.unexpected) == nil
    local stepResults = {}
    for index, step in ipairs(self.timeline.steps) do
        local castAt = attempt.casts[step.name]
        local impactAt = attempt.impacts[step.name]
        local castDelta = castAt ~= nil and castAt - step.castAt or 0
        local impactDelta = impactAt ~= nil and impactAt - step.impactAt or 0
        local castGood = castAt ~= nil and math.abs(castDelta) <= self.tolerance
        local impactGood = impactAt ~= nil and math.abs(impactDelta) <= self.tolerance
        if not castGood or not impactGood or attempt.duplicates[step.name] then success = false end

        stepResults[index] = {
            name = step.name,
            cast = castAt ~= nil,
            hit = impactAt ~= nil,
            castDelta = castDelta,
            impactDelta = impactDelta,
            castGood = castGood,
            impactGood = impactGood,
            damage = math.floor(attempt.damage[step.name] or 0),
        }
    end

    local setupImpact = attempt.impacts[self.timeline.setupName]
    local landingGaps = {}
    for _, step in ipairs(self.timeline.steps) do
        if not step.setup then
            local impactAt = attempt.impacts[step.name]
            local hasGap = setupImpact ~= nil and impactAt ~= nil
            table.insert(landingGaps, {
                name = step.name,
                available = hasGap,
                gap = hasGap and impactAt - setupImpact or 0,
                expected = step.impactAt - self.timeline.byName[self.timeline.setupName].impactAt,
            })
        end
    end

    self.stats.attempts = self.stats.attempts + 1
    if success then self.stats.successes = self.stats.successes + 1 end
    self.stats.bestMeteor = math.max(self.stats.bestMeteor, attempt.meteorDamage)

    CustomGameEventManager:Send_ServerToAllClients("invoker_procast_result", {
        success = success,
        orderGood = orderGood,
        totalDamage = math.floor(attempt.totalDamage),
        meteorDamage = math.floor(attempt.meteorDamage),
        burnCount = attempt.burnCount,
        tolerance = self.tolerance,
        steps = stepResults,
        landingGaps = landingGaps,
    })
    self:SendStats()
    Notifications:SoundOnly(success and "good" or "bad")

    self.attempt = nil
    self:ResetTarget()
end

function invoker_procast:ResetTarget()
    if not IsValidUnit(self.target) then return end
    self.target:Stop()
    for _, modifierName in ipairs(TARGET_MODIFIERS) do
        self.target:RemoveModifierByName(modifierName)
    end
    self.target:SetAbsOrigin(self.targetHome)
    FindClearSpaceForUnit(self.target, self.targetHome, true)
    self.target:SetHealth(self.target:GetMaxHealth())
    self.target:SetMana(self.target:GetMaxMana())
end

function invoker_procast:ResetHeroResources()
    if not IsValidUnit(self.playerHero) then return end
    self.playerHero:SetHealth(self.playerHero:GetMaxHealth())
    self.playerHero:SetMana(self.playerHero:GetMaxMana())
    for index = 0, 15 do
        local ability = self.playerHero:GetAbilityByIndex(index)
        if ability ~= nil then ability:EndCooldown() end
    end
    for slot = 0, 14 do
        local item = self.playerHero:GetItemInSlot(slot)
        if item ~= nil then item:EndCooldown() end
    end
end

function invoker_procast:ResetPractice()
    if not self.activated then return end
    self.attemptId = self.attemptId + 1
    self.attempt = nil
    self:ResetTarget()
    self:ResetHeroResources()
    self:RebuildTimeline()
end

function invoker_procast:SetOrbLevel(orb, value, delta)
    if not self.activated or ORBS[orb] == nil or not IsValidUnit(self.playerHero) then return end
    local current = self.orbLevels[orb]
    local desired = value ~= nil and value or current + (tonumber(delta) or 0)
    desired = ClampInteger(desired, 1, self.maxOrbLevel, current)
    if desired == current then return end

    self.orbLevels[orb] = desired
    local ability = self.playerHero:FindAbilityByName(ORBS[orb])
    if ability ~= nil then ability:SetLevel(desired) end
    self:ResetPractice()
end

function invoker_procast:LevelAllOrbs()
    if not self.activated or not IsValidUnit(self.playerHero) then return end
    local changed = false
    for orb, abilityName in pairs(ORBS) do
        local desired = self.maxOrbLevel
        if desired ~= self.orbLevels[orb] then
            self.orbLevels[orb] = desired
            local ability = self.playerHero:FindAbilityByName(abilityName)
            if ability ~= nil then ability:SetLevel(desired) end
            changed = true
        end
    end
    if changed then self:ResetPractice() end
end

function invoker_procast:SetCombo(comboId)
    if not self.activated or COMBO_BY_ID[comboId] == nil or comboId == self.selectedComboId then return end
    self.selectedComboId = comboId
    self:SetupEquipment()
    self:ResetPractice()
end

function invoker_procast:NextCombo()
    if not self.activated then return end
    for index, combo in ipairs(COMBOS) do
        if combo.id == self.selectedComboId then
            self:SetCombo(COMBOS[index % #COMBOS + 1].id)
            return
        end
    end
end

function invoker_procast:SetStatusResistance(value, delta)
    if not self.activated then return end
    local current = self.targetStatusResistance
    local desired = value ~= nil and value or current + (tonumber(delta) or 0)
    desired = ClampInteger(desired, 0, 80, current)
    if desired == current then return end

    self.targetStatusResistance = desired
    self:ApplyTargetStatusResistance()
    self:ResetPractice()
end

function invoker_procast:Clear()
    self.activated = false
    self.sessionId = self.sessionId + 1
    self.attemptId = self.attemptId + 1
    self.attempt = nil
    if IsValidUnit(self.target) then self.target:RemoveSelf() end
    self.target = nil
    self.targetHome = nil
    Timebar:ResetLines()
    Timebar:Hide()
end

function invoker_procast:PrepareDeactivate()
    self.deactivateCalled = true
    CustomGameEventManager:Send_ServerToAllClients("clear_hud", {})
    self:Deactivate()
end

function invoker_procast:Deactivate()
    self:Clear()
    self.deactivateCalled = false
    CustomGameEventManager:Send_ServerToAllClients("show_main_menu", {})
end

invoker_procast:Init()
GamemodeManager:RegisterMode(invoker_procast.name, invoker_procast, invoker_procast.type)
