-- The legacy trainer owns the global function named skillshot_training.
-- Keep the new class under a unique global and use a local upvalue everywhere,
-- so the legacy definition cannot replace our callback receiver.
if skillshot_training_mode == nil then
    skillshot_training_mode = class({})
end
local skillshot_training = skillshot_training_mode

local function ToBool(value)
    return value == true or value == 1 or value == "1"
end

local function Clamp(value, minValue, maxValue)
    return math.max(minValue, math.min(maxValue, value))
end

local function DistanceToSegment2D(point, segmentStart, segmentEnd)
    local abX = segmentEnd.x - segmentStart.x
    local abY = segmentEnd.y - segmentStart.y
    local lengthSquared = abX * abX + abY * abY
    if lengthSquared < 1 then
        return (point - segmentStart):Length2D(), segmentStart
    end

    local apX = point.x - segmentStart.x
    local apY = point.y - segmentStart.y
    local fraction = Clamp((apX * abX + apY * abY) / lengthSquared, 0, 1)
    local closest = segmentStart + Vector(abX * fraction, abY * fraction, 0)
    return (point - closest):Length2D(), closest
end

function skillshot_training:Init()
    self.type = "sandbox"
    self.name = "skillshot_training"
    self.sessionId = 0

    -- Spawning and AI defaults. These are deliberately kept here for easy tuning.
    self.trainingPlaceDefault = Vector(0, 0, 128)
    self.maxBots = 12
    self.defaultBotCount = 1
    self.spawnRadiusMin = 550
    self.spawnRadiusMax = 900
    self.recycleDistance = 2400
    self.baseArrivalDistance = 450
    self.distanceSettingMin = 0
    self.distanceSettingMax = 16000
    self.randomDestinationMin = Vector(-6500, -6500, 0)
    self.randomDestinationMax = Vector(6500, 6500, 0)
    self.randomDestinationAttempts = 16
    self.moveSpeedMin = -300
    self.moveSpeedMax = 1000
    self.reactionTimeMin = 0
    self.reactionTimeMax = 0.5
    self.defaultReactionTime = 0.1
    self.dodgePadding = 35
    self.dodgeCandidateAngles = 16
    self.dodgeMoveDistances = {180, 300, 420}
    self.maxCastOrderWait = 5
    self.debugDodge = false -- Temporary: one diagnostic block per cast, not per frame.
    self.debugDrawDodge = false
    self.debugDrawDuration = 2.5
    self.maxStoneRemnants = 30

    self.defaultEnemyPool = {
        "npc_dota_hero_nevermore",
        "npc_dota_hero_earthshaker",
        "npc_dota_hero_windrunner",
        "npc_dota_hero_tusk",
        "npc_dota_hero_meepo",
        "npc_dota_hero_riki"
    }

    -- The key is the ability whose cast phase the bots should watch. Additional
    -- abilities are only setup helpers. Multi-stage spells watch the aimed stage.
    -- Set manual_dodge_trigger=true to disable every default trigger and call
    -- ActivateDodgeFromPoint/ActivateDodgeFromLine from custom logic instead.
    --some spells to do:
    --rattletrap_power_cogs catch escape vector on attack landed i guess
    --hoodwink_sharpshooter
    --
    self.spellTable = {
        rattletrap_hookshot = {
            hero_name = "npc_dota_hero_rattletrap", level = 1, shape = "line",
            range_keys = {"hook_distance"}, speed_keys = {"hook_speed"}, width_keys = {"hook_width"}
        },
        --todo: control amount of cogs, like destroy old ones on new summoned
        rattletrap_power_cogs={
            hero_name = "npc_dota_hero_rattletrap", level = 4,
            manual_dodge_trigger = true
        },
        hoodwink_sharpshooter={
            hero_name = "npc_dota_hero_hoodwink", level = 3,
            manual_dodge_trigger = true
        },
        snapfire_mortimer_kisses={
            hero_name = "npc_dota_hero_snapfire", level = 3,
            shape = "area", radius_keys = {"impact_radius"},
            --[[ manual_dodge_trigger = true ]]
        },
        muerta_dead_shot={
            hero_name = "npc_dota_hero_muerta", level = 1,
            manual_dodge_trigger = true
        },
        earth_spirit_boulder_smash = {
            hero_name = "npc_dota_hero_earth_spirit", level = 1, shape = "line",
            extra_abilities = {
                earth_spirit_rolling_boulder = 1,
                earth_spirit_geomagnetic_grip = 4,
                earth_spirit_stone_caller = 1,
                earth_spirit_petrify = 1
            },
            watch_abilities = {
                earth_spirit_rolling_boulder = {shape = "line",
                                                cast_distance=1600},
                earth_spirit_geomagnetic_grip = {shape = "line",
                                                cast_distance=1300}
            },
            unhide_extra_abilities = true,
            speed_keys = {"speed"}, width_keys = {"radius"}
        },
        invoker_sun_strike = {
            hero_name = "npc_dota_hero_invoker", level = 1, shape = "area",
            extra_abilities = {invoker_invoke = 1, invoker_exort = 7},
            radius_keys = {"radius"}, delay_keys = {"delay"}
        },
        meepo_earthbind = {
            hero_name = "npc_dota_hero_meepo", level = 1, shape = "area",
            radius_keys = {"radius"}, speed_keys = {"speed"}
        },
        mars_spear = {
            hero_name = "npc_dota_hero_mars", level = 4, shape = "line",
            range_keys = {"spear_range"}, radius_keys = {"spear_width"}, speed_keys = {"spear_speed"}, ignore_damage=true, hit_modifier="modifier_mars_spear_stun"
        },
        mirana_arrow = {
            hero_name = "npc_dota_hero_mirana", level = 1, shape = "line",
            range_keys = {"arrow_range"}, speed_keys = {"arrow_speed"}, width_keys = {"arrow_width"}
        },
        nyx_assassin_impale = {
            hero_name = "npc_dota_hero_nyx_assassin", level = 1, shape = "line",
            range_keys = {"length"}, speed_keys = {"speed"}, width_keys = {"width"}
        },
        pudge_meat_hook = {
            hero_name = "npc_dota_hero_pudge", level = 1, shape = "line",
            range_keys = {"hook_distance"}, speed_keys = {"hook_speed"}, width_keys = {"hook_width"}
        },
        puck_illusory_orb = {
            hero_name = "npc_dota_hero_puck", level = 1, shape = "line",
            range_keys = {"max_distance"}, speed_keys = {"orb_speed"}, width_keys = {"radius"},
            manual_dodge_trigger = true
        },
        phoenix_launch_fire_spirit = {
            hero_name = "npc_dota_hero_phoenix", level = 1, shape = "line",
            extra_abilities = {phoenix_fire_spirits = 1},
            speed_keys = {"spirit_speed"}, width_keys = {"radius"}
        },
        nevermore_shadowraze1 = {
            hero_name = "npc_dota_hero_nevermore", level = 1, shape = "area", cast_distance = 200,
            extra_abilities = {nevermore_shadowraze2 = 1, nevermore_shadowraze3 = 1},
            radius_keys = {"shadowraze_radius"},
            watch_abilities = {
                nevermore_shadowraze2 = {cast_distance = 450},
                nevermore_shadowraze3 = {cast_distance = 700}
            }
        },
        windrunner_powershot = {
            hero_name = "npc_dota_hero_windrunner", level = 1, shape = "line",
            range_keys = {"range"}, speed_keys = {"speed"}, width_keys = {"arrow_width"}
        },
        ancient_apparition_ice_blast_release = {
            hero_name = "npc_dota_hero_ancient_apparition", level = 1, shape = "line",
            extra_abilities = {ancient_apparition_ice_blast = 1},
            radius_keys = {"radius"}, speed_keys = {"speed"},
            cast_distance = 15000
        },
        leshrac_split_earth = {
            hero_name = "npc_dota_hero_leshrac", level = 1, shape = "area",
            radius_keys = {"radius"}, delay_keys = {"delay"}
        },
        kunkka_torrent = {
            hero_name = "npc_dota_hero_kunkka", level = 1, shape = "area",
            radius_keys = {"radius"}, delay_keys = {"delay"}
        }
    }

    CustomGameEventManager:RegisterListener("skillshot_training_training_end", function()
        skillshot_training:PrepareDeactivate()
    end)
    CustomGameEventManager:RegisterListener("get_skillshot_training_spell_table", function()
        skillshot_training:SendSpellTable()
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_hud_ready", function()
        skillshot_training:SendSettings()
        skillshot_training:SendHeroPoolState()
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_hero_pool_toggle", function(_, args)
        skillshot_training:ToggleHeroPool(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_bot_count_change", function(_, args)
        skillshot_training:BotCountChange(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_ms_change", function(_, args)
        skillshot_training:MoveSpeedChange(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_reaction_time_change", function(_, args)
        skillshot_training:ReactionTimeChange(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_run_mode_change", function(_, args)
        skillshot_training:RunModeChange(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_spawn_min_change", function(_, args)
        skillshot_training:SpawnMinChange(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_spawn_max_change", function(_, args)
        skillshot_training:SpawnMaxChange(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_despawn_distance_change", function(_, args)
        skillshot_training:DespawnDistanceChange(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_destination_despawn_toggle", function(_, args)
        skillshot_training:DestinationDespawnToggle(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_distance_despawn_toggle", function(_, args)
        skillshot_training:DistanceDespawnToggle(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_dodge_toggle", function(_, args)
        skillshot_training:DodgeToggle(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_yasha_kaya_toggle", function(_, args)
        skillshot_training:YashaKayaToggle(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_aether_lens_toggle", function(_, args)
        skillshot_training:AetherLensToggle(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_aoe_item_change", function(_, args)
        skillshot_training:AoeItemChange(args)
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_switch_teams", function()
        skillshot_training:SwitchTeams()
    end)

    self:ResetSession()
    print("skillshot_training inited")
end

function skillshot_training:ResetSession()
    for _, data in pairs(self.stoneRemnants or {}) do
        if IsValidEntity(data.unit) then
            UTIL_Remove(data.unit)
        end
    end
    self.stoneRemnants = {}
    self.activated = false
    self.deactivateCalled = false
    self.Player = nil
    self.playerHero = nil
    self.selectedSpell = "mirana_arrow"
    self.selectedEntry = nil
    self.watchedAbilities = {}
    self.hitInflictors = {}
    self.castWatch = nil
    self.thinkTimer = nil
    self.nextBotThink = 0
    self.nextSpawnThink = 0
    self.bots = {}
    self.pendingSpawns = 0
    self.desiredBotCount = self.defaultBotCount
    self.botMoveSpeedBonus = 0
    self.botReactionTime = self.defaultReactionTime
    self.runMode = "base"
    self.spawnDistanceMin = self.spawnRadiusMin
    self.spawnDistanceMax = self.spawnRadiusMax
    self.despawnDistance = self.recycleDistance
    self.despawnOnDestination = true
    self.despawnOnMaxDistance = true
    self.dodgeEnabled = true
    self.yashaKayaEnabled = false
    self.aetherLensEnabled = false
    self.aoeItem = "none"
    self.enabledPool = {}
    self.requestedPool = {}
    self.loadingHeroes = {}
    self.precachedHeroes = {}
    self.precacheQueue = {}
    self.precacheBusy = false
    self.basePositions = {}
    for _, heroName in ipairs(self.defaultEnemyPool) do
        self.requestedPool[heroName] = true
    end
    self.muertaVectorPos=nil
end

function skillshot_training:Prepare(args)
    args = args or {}
    local spellName = tostring(args.spellName or "mirana_arrow")
    if self.spellTable[spellName] == nil then
        spellName = "mirana_arrow"
    end
    self.pendingArgs = {spellName = spellName}

    precache:clearTable()
    precache:PrecacheAddPlayerUnitToList({self.spellTable[spellName].hero_name})
    precache:PrecacheAddPlayerUnitToList({"npc_dota_hero_bounty_hunter"})
    precache:PrecacheAddUnitToList(self.defaultEnemyPool)
    precache:PrecaheAddItemToList({
        "item_blink",
        "item_yasha_and_kaya",
        "item_aether_lens",
        "item_shivas_guard",
        "item_chasm_stone"
    })

    precache:doPrecache(function()
        skillshot_training:StartGame(skillshot_training.pendingArgs)
    end)
end

function skillshot_training:StartGame(args)
    self.sessionId = self.sessionId + 1
    self:ResetSession()
    self.activated = true
    self.selectedSpell = args.spellName
    self.selectedEntry = self.spellTable[self.selectedSpell]

    self.Player = PlayerResource:GetPlayer(0)
    self.playerHero = replaceHero(self.Player:GetAssignedHero(), self.selectedEntry.hero_name)
    removeItems(self.playerHero)
    self.playerHero:SetBaseHealthRegen(300)
    self.playerHero:SetBaseManaRegen(300)
    self.playerHero:SetAbsOrigin(GetGroundPosition(self.trainingPlaceDefault, self.playerHero))
    FindClearSpaceForUnit(self.playerHero, self.playerHero:GetAbsOrigin(), true)
    self.playerHero:SetTeam(DOTA_TEAM_GOODGUYS)
    self.Player:SetTeam(DOTA_TEAM_GOODGUYS)
    --[[ for _ = 1, 25 do
        self.playerHero:HeroLevelUp(false)
    end ]]

    self:SetupPlayerAbilities()
    self:GivePlayerItem("item_blink")

    for _, heroName in ipairs(self.defaultEnemyPool) do
        self.precachedHeroes[heroName] = true
        self.enabledPool[heroName] = true
    end

    self.thinkTimer = Timers:CreateTimer(0, function()
        if not self.activated then
            return nil
        end
        self:UpdateCastPhaseWatch()
        self:UpdateBots()
        self:RefreshPlayer()
        return FrameTime()
    end)

    CustomGameEventManager:Send_ServerToAllClients("load_hud", {name = self.name})
    self:MaintainBotCount()
end

function skillshot_training:SetupPlayerAbilities()
    local mainAbility = self.playerHero:FindAbilityByName(self.selectedSpell)
    if mainAbility ~= nil then
        mainAbility:SetLevel(self.selectedEntry.level or 1)
    else
        print("[Skillshot] Missing selected ability: " .. self.selectedSpell)
    end

    for abilityName, level in pairs(self.selectedEntry.extra_abilities or {}) do
        local ability = self.playerHero:FindAbilityByName(abilityName)
        if ability == nil then
            ability = self.playerHero:AddAbility(abilityName)
        end
        if ability ~= nil then
            ability:SetLevel(level)
            if self.selectedEntry.unhide_extra_abilities then
                ability:SetHidden(false)
                ability:SetActivated(true)
            end
        else
            print("[Skillshot] Missing helper ability: " .. abilityName)
        end
    end

    self.watchedAbilities[self.selectedSpell] = {
        entry = self.selectedEntry,
        overrides = {}
    }
    for abilityName, overrides in pairs(self.selectedEntry.watch_abilities or {}) do
        self.watchedAbilities[abilityName] = {
            entry = self.selectedEntry,
            overrides = overrides
        }
    end

    -- Some two-stage spells report their main ability as the damage/modifier
    -- inflictor. Accept setup abilities too, while still requiring our player caster.
    self.hitInflictors[self.selectedSpell] = true
    for abilityName in pairs(self.watchedAbilities) do
        self.hitInflictors[abilityName] = true
    end
    for abilityName in pairs(self.selectedEntry.extra_abilities or {}) do
        self.hitInflictors[abilityName] = true
    end
end

function skillshot_training:RefreshPlayer()
    if not IsValidEntity(self.playerHero) then
        return
    end
    local now = GameRules:GetGameTime()
    if now < (self.nextPlayerRefresh or 0) then
        return
    end
    self.nextPlayerRefresh = now + 0.25
    self.playerHero:SetMana(self.playerHero:GetMaxMana())
    for index = 0, self.playerHero:GetAbilityCount() - 1 do
        local ability = self.playerHero:GetAbilityByIndex(index)
        if ability ~= nil then
            ability:EndCooldown()
            if ability.RefreshCharges ~= nil then
                ability:RefreshCharges()
            end
        end
    end
    self:MaintainStoneRemnants()
    for index = 0, 15 do
        local item = self.playerHero:GetItemInSlot(index)
        if item ~= nil then
            item:EndCooldown()
        end
    end
end

function skillshot_training:FindPlayerItem(itemName)
    if not IsValidEntity(self.playerHero) then
        return nil
    end
    for index = 0, 15 do
        local item = self.playerHero:GetItemInSlot(index)
        if item ~= nil and item:GetAbilityName() == itemName then
            return item
        end
    end
    return nil
end

function skillshot_training:GivePlayerItem(itemName)
    if self:FindPlayerItem(itemName) ~= nil then
        return
    end
    local item = CreateItem(itemName, self.playerHero, self.playerHero)
    if item ~= nil then
        self.playerHero:AddItem(item)
    end
end

function skillshot_training:RemovePlayerItem(itemName)
    local item = self:FindPlayerItem(itemName)
    if item ~= nil then
        self.playerHero:RemoveItem(item)
    end
end

function skillshot_training:SendSpellTable()
    CustomGameEventManager:Send_ServerToAllClients("skillshot_training_spell_table", {data = self.spellTable})
end

function skillshot_training:SendSettings()
    if not self.activated then
        return
    end
    CustomGameEventManager:Send_ServerToAllClients("skillshot_training_settings", {
        max_bots = self.maxBots,
        bot_count = self.desiredBotCount,
        move_speed = self.botMoveSpeedBonus,
        move_speed_min = self.moveSpeedMin,
        move_speed_max = self.moveSpeedMax,
        reaction_time = self.botReactionTime,
        reaction_time_min = self.reactionTimeMin,
        reaction_time_max = self.reactionTimeMax,
        run_mode = self.runMode,
        spawn_min = self.spawnDistanceMin,
        spawn_max = self.spawnDistanceMax,
        despawn_distance = self.despawnDistance,
        distance_min = self.distanceSettingMin,
        distance_max = self.distanceSettingMax,
        despawn_on_destination = self.despawnOnDestination,
        despawn_on_max_distance = self.despawnOnMaxDistance,
        dodge_enabled = self.dodgeEnabled,
        yasha_kaya = self.yashaKayaEnabled,
        aether_lens = self.aetherLensEnabled,
        aoe_item = self.aoeItem,
        player_team = IsValidEntity(self.playerHero) and self.playerHero:GetTeamNumber() or DOTA_TEAM_GOODGUYS
    })
end

function skillshot_training:SendHeroPoolState()
    if not self.activated then
        return
    end
    CustomGameEventManager:Send_ServerToAllClients("skillshot_training_hero_pool_state", {
        requested = self.requestedPool,
        enabled = self.enabledPool,
        loading = self.loadingHeroes
    })
end

function skillshot_training:ToggleHeroPool(args)
    if not self.activated then
        return
    end
    local heroName = tostring(args.hero_name or "")
    if DotaDB:GetHeroKV(heroName) == nil then
        return
    end

    local requested = ToBool(args.value)
    self.requestedPool[heroName] = requested or nil
    if not requested then
        self.enabledPool[heroName] = nil
        self:RemoveBotsByHero(heroName)
    elseif self.precachedHeroes[heroName] then
        self.enabledPool[heroName] = true
    else
        self:QueueHeroPrecache(heroName)
    end

    self:SendHeroPoolState()
    self:MaintainBotCount()
end

function skillshot_training:QueueHeroPrecache(heroName)
    if self.loadingHeroes[heroName] then
        return
    end
    self.loadingHeroes[heroName] = true
    table.insert(self.precacheQueue, heroName)
    self:ProcessPrecacheQueue()
end

function skillshot_training:ProcessPrecacheQueue()
    if self.precacheBusy or not self.activated then
        return
    end
    local heroName = table.remove(self.precacheQueue, 1)
    if heroName == nil then
        return
    end
    if self.precachedHeroes[heroName] or not self.requestedPool[heroName] then
        self.loadingHeroes[heroName] = nil
        self:SendHeroPoolState()
        self:ProcessPrecacheQueue()
        return
    end

    self.precacheBusy = true
    local session = self.sessionId
    precache:clearTable()
    precache:PrecacheAddUnitToList({heroName})
    precache:doPrecache(function()
        if session ~= skillshot_training.sessionId or not skillshot_training.activated then
            return
        end
        skillshot_training.precachedHeroes[heroName] = true
        skillshot_training.loadingHeroes[heroName] = nil
        skillshot_training.precacheBusy = false
        if skillshot_training.requestedPool[heroName] then
            skillshot_training.enabledPool[heroName] = true
        end
        skillshot_training:SendHeroPoolState()
        skillshot_training:MaintainBotCount()
        skillshot_training:ProcessPrecacheQueue()
    end)
end

function skillshot_training:BotCountChange(args)
    if not self.activated then
        return
    end
    self.desiredBotCount = math.floor(Clamp(tonumber(args.value) or self.defaultBotCount, 0, self.maxBots))
    self:SendSettings()
    self:MaintainBotCount()
end

function skillshot_training:MoveSpeedChange(args)
    if not self.activated then
        return
    end
    self.botMoveSpeedBonus = Clamp(tonumber(args.value) or 0, self.moveSpeedMin, self.moveSpeedMax)
    for _, data in pairs(self.bots) do
        if IsValidEntity(data.unit) and data.speedModifier ~= nil then
            data.speedModifier:SetStackCount(self.botMoveSpeedBonus)
        end
    end
    self:SendSettings()
end

function skillshot_training:ReactionTimeChange(args)
    if not self.activated then
        return
    end
    self.botReactionTime = Clamp(tonumber(args.value) or self.defaultReactionTime,
        self.reactionTimeMin, self.reactionTimeMax)
    self:SendSettings()
end

function skillshot_training:RunModeChange(args)
    if not self.activated then
        return
    end
    local runMode = tostring(args.value or "base")
    if runMode ~= "stay" and runMode ~= "base" and runMode ~= "random" then
        runMode = "base"
    end
    self.runMode = runMode

    local now = GameRules:GetGameTime()
    for _, data in pairs(self.bots) do
        data.runDestination = nil
        data.nextOrder = 0
        if runMode == "stay" and IsValidEntity(data.unit) and now >= (data.dodgeUntil or 0) then
            data.unit:Stop()
        end
    end
    self:SendSettings()
end

function skillshot_training:SpawnMinChange(args)
    if not self.activated then
        return
    end
    self.spawnDistanceMin = Clamp(tonumber(args.value) or self.spawnDistanceMin,
        self.distanceSettingMin, self.spawnDistanceMax)
    self:SendSettings()
end

function skillshot_training:SpawnMaxChange(args)
    if not self.activated then
        return
    end
    self.spawnDistanceMax = Clamp(tonumber(args.value) or self.spawnDistanceMax,
        self.spawnDistanceMin, self.distanceSettingMax)
    self:SendSettings()
end

function skillshot_training:DespawnDistanceChange(args)
    if not self.activated then
        return
    end
    self.despawnDistance = Clamp(tonumber(args.value) or self.despawnDistance,
        self.distanceSettingMin, self.distanceSettingMax)
    self:SendSettings()
end

function skillshot_training:DestinationDespawnToggle(args)
    if not self.activated then
        return
    end
    self.despawnOnDestination = ToBool(args.value)
    self:SendSettings()
end

function skillshot_training:DistanceDespawnToggle(args)
    if not self.activated then
        return
    end
    self.despawnOnMaxDistance = ToBool(args.value)
    self:SendSettings()
end

function skillshot_training:DodgeToggle(args)
    if not self.activated then
        return
    end
    self.dodgeEnabled = ToBool(args.value)
    if not self.dodgeEnabled then
        for _, data in pairs(self.bots) do
            data.reactionToken = (data.reactionToken or 0) + 1
            data.dodgeUntil = 0
            data.nextOrder = 0
            if self.runMode == "stay" and IsValidEntity(data.unit) then
                data.unit:Stop()
            end
        end
    end
    self:SendSettings()
end

function skillshot_training:YashaKayaToggle(args)
    if not self.activated or not IsValidEntity(self.playerHero) then
        return
    end
    self.yashaKayaEnabled = ToBool(args.value)
    if self.yashaKayaEnabled then
        self:GivePlayerItem("item_yasha_and_kaya")
    else
        self:RemovePlayerItem("item_yasha_and_kaya")
    end
    self:SendSettings()
end

function skillshot_training:AetherLensToggle(args)
    if not self.activated or not IsValidEntity(self.playerHero) then
        return
    end
    self.aetherLensEnabled = ToBool(args.value)
    if self.aetherLensEnabled then
        self:GivePlayerItem("item_aether_lens")
    else
        self:RemovePlayerItem("item_aether_lens")
    end
    self:SendSettings()
end

function skillshot_training:AoeItemChange(args)
    if not self.activated or not IsValidEntity(self.playerHero) then
        return
    end
    local itemName = tostring(args.value or "none")
    if itemName ~= "none" and itemName ~= "item_shivas_guard" and itemName ~= "item_chasm_stone" then
        itemName = "none"
    end
    self:RemovePlayerItem("item_shivas_guard")
    self:RemovePlayerItem("item_chasm_stone")
    self.aoeItem = itemName
    if itemName ~= "none" then
        self:GivePlayerItem(itemName)
    end
    self:SendSettings()
end

function skillshot_training:SwitchTeams()
    if not self.activated or not IsValidEntity(self.playerHero) then
        return
    end
    local newTeam = self.playerHero:GetTeamNumber() == DOTA_TEAM_GOODGUYS and DOTA_TEAM_BADGUYS or DOTA_TEAM_GOODGUYS
    local enemyTeam = newTeam == DOTA_TEAM_GOODGUYS and DOTA_TEAM_BADGUYS or DOTA_TEAM_GOODGUYS
    self.playerHero:SetTeam(newTeam)
    self.Player:SetTeam(newTeam)
    for _, data in pairs(self.bots) do
        if IsValidEntity(data.unit) then
            data.unit:SetTeam(enemyTeam)
            data.runDestination = nil
            data.nextOrder = 0
            if not data.unit:HasModifier("modifier_bounty_hunter_track") then
                data.unit:AddNewModifier(self.playerHero, nil, "modifier_bounty_hunter_track", {duration = -1})
            end
        end
    end
    self:SendSettings()
end

function skillshot_training:GetEnemyTeam()
    if IsValidEntity(self.playerHero) and self.playerHero:GetTeamNumber() == DOTA_TEAM_BADGUYS then
        return DOTA_TEAM_GOODGUYS
    end
    return DOTA_TEAM_BADGUYS
end

function skillshot_training:GetBasePosition(team)
    if self.basePositions[team] ~= nil then
        return self.basePositions[team]
    end

    for _, fort in ipairs(Entities:FindAllByClassname("npc_dota_fort")) do
        if fort:GetTeamNumber() == team then
            self.basePositions[team] = fort:GetAbsOrigin()
            return self.basePositions[team]
        end
    end
    for _, fountain in ipairs(Entities:FindAllByClassname("ent_dota_fountain")) do
        if fountain:GetTeamNumber() == team then
            self.basePositions[team] = fountain:GetAbsOrigin()
            return self.basePositions[team]
        end
    end

    if team == DOTA_TEAM_GOODGUYS then
        self.basePositions[team] = Vector(-5400, -5000, 384)
    else
        self.basePositions[team] = Vector(5323, 4788, 384)
    end
    return self.basePositions[team]
end

function skillshot_training:GetSpawnPosition()
    local center = self.playerHero:GetAbsOrigin()
    for _ = 1, 20 do
        local angle = RandomFloat(0, math.pi * 2)
        local radius = RandomFloat(self.spawnDistanceMin, self.spawnDistanceMax)
        local position = center + Vector(math.cos(angle) * radius, math.sin(angle) * radius, 0)
        position = GetGroundPosition(position, self.playerHero)
        if GridNav:IsTraversable(position) then
            return position
        end
    end
    return GetGroundPosition(center + Vector(self.spawnDistanceMin, 0, 0), self.playerHero)
end

-- Kept as a separate method so spawning and recycling use the same appearance.
function skillshot_training:SetPositionNicely(npcEnt, posVec)
    if not npcEnt or npcEnt:IsNull() then
        return
    end
    --idk effects not working, im tired of fixing this
    --[[ local startPos = npcEnt:GetAbsOrigin()
    local startFx = ParticleManager:CreateParticle("particles/econ/events/ti4/blink_dagger_start_ti4.vpcf", PATTACH_ABSORIGIN, npcEnt)
    ParticleManager:SetParticleControl(startFx, 0, startPos)
    ParticleManager:ReleaseParticleIndex(startFx)
    EmitSoundOnLocationWithCaster(startPos, "DOTA_Item.BlinkDagger.Activate", npcEnt)
 ]]
    npcEnt:SetAbsOrigin(GetGroundPosition(posVec, npcEnt))
    FindClearSpaceForUnit(npcEnt, npcEnt:GetAbsOrigin(), true)

    --[[ local endPos = npcEnt:GetAbsOrigin()
    local endFx = ParticleManager:CreateParticle("particles/econ/events/ti4/blink_dagger_end_ti4.vpcf", PATTACH_ABSORIGIN, npcEnt)
    ParticleManager:SetParticleControl(endFx, 0, endPos)
    ParticleManager:ReleaseParticleIndex(endFx)
    EmitSoundOnLocationWithCaster(endPos, "DOTA_Item.BlinkDagger.NailedIt", npcEnt) ]]
end

function skillshot_training:CountBots()
    local count = 0
    for index, data in pairs(self.bots) do
        if not IsValidEntity(data.unit) or not data.unit:IsAlive() then
            self.bots[index] = nil
        else
            count = count + 1
        end
    end
    return count
end

function skillshot_training:GetEnabledHeroes()
    local heroes = {}
    for heroName in pairs(self.enabledPool) do
        if self.requestedPool[heroName] and self.precachedHeroes[heroName] then
            table.insert(heroes, heroName)
        end
    end
    return heroes
end

function skillshot_training:MaintainBotCount()
    if not self.activated or not IsValidEntity(self.playerHero) then
        return
    end
    local count = self:CountBots()
    while count > self.desiredBotCount do
        for index in pairs(self.bots) do
            self:RemoveBot(index)
            break
        end
        count = count - 1
    end

    local heroes = self:GetEnabledHeroes()
    if #heroes == 0 then
        return
    end
    while count + self.pendingSpawns < self.desiredBotCount do
        self:SpawnBot(heroes[RandomInt(1, #heroes)])
    end
end

function skillshot_training:SpawnBot(heroName)
    local session = self.sessionId
    local spawnPosition = self:GetSpawnPosition()
    local enemyTeam = self:GetEnemyTeam()
    local basePosition = self:GetBasePosition(enemyTeam)
    self.pendingSpawns = self.pendingSpawns + 1

    CreateUnitByNameAsync(heroName, basePosition, true, nil, nil, enemyTeam, function(unit)
        if session ~= self.sessionId then
            if IsValidEntity(unit) then
                unit:RemoveSelf()
            end
            return
        end
        self.pendingSpawns = math.max(0, self.pendingSpawns - 1)
        if not IsValidEntity(unit) then
            return
        end
        if not self.activated or not self.enabledPool[heroName] or not self.requestedPool[heroName]
            or self:CountBots() >= self.desiredBotCount then
            unit:RemoveSelf()
            return
        end

        unit:SetTeam(self:GetEnemyTeam())
        unit:SetAttackCapability(DOTA_UNIT_CAP_NO_ATTACK)
        unit:SetAcquisitionRange(0)
        unit:SetBaseHealthRegen(100)
        unit:SetBaseStrength(100)
        self:SetPositionNicely(unit, spawnPosition)
        unit:AddNewModifier(self.playerHero, nil, "modifier_bounty_hunter_track", {duration = -1})
        local speedModifier = unit:AddNewModifier(unit, nil, "modifier_custom_speed_boost_flat", {})
        if speedModifier ~= nil then
            speedModifier:SetStackCount(self.botMoveSpeedBonus)
        end

        self.bots[unit:entindex()] = {
            unit = unit,
            heroName = heroName,
            speedModifier = speedModifier,
            nextOrder = 0,
            dodgeUntil = 0
        }
    end)
end

function skillshot_training:RemoveBot(index)
    local data = self.bots[index]
    if data ~= nil and IsValidEntity(data.unit) then
        data.unit:RemoveSelf()
    end
    self.bots[index] = nil
end

function skillshot_training:RemoveBotsByHero(heroName)
    for index, data in pairs(self.bots) do
        if data.heroName == heroName then
            self:RemoveBot(index)
        end
    end
end

function skillshot_training:GetRandomRunDestination(team)
    for _ = 1, self.randomDestinationAttempts do
        local position = Vector(
            RandomFloat(self.randomDestinationMin.x, self.randomDestinationMax.x),
            RandomFloat(self.randomDestinationMin.y, self.randomDestinationMax.y),
            0
        )
        position = GetGroundPosition(position, self.playerHero)
        if GridNav:IsTraversable(position) then
            return position
        end
    end
    return self:GetBasePosition(team)
end

function skillshot_training:GetBotRunDestination(data)
    if self.runMode == "base" then
        return self:GetBasePosition(data.unit:GetTeamNumber())
    end
    if self.runMode == "random" then
        if data.runDestination == nil then
            data.runDestination = self:GetRandomRunDestination(data.unit:GetTeamNumber())
        end
        return data.runDestination
    end
    return nil
end

function skillshot_training:MoveBotToDestination(data)
    if not IsValidEntity(data.unit) then
        return
    end
    local destination = self:GetBotRunDestination(data)
    if destination == nil then
        return
    end
    ExecuteOrderFromTable({
        UnitIndex = data.unit:entindex(),
        OrderType = DOTA_UNIT_ORDER_MOVE_TO_POSITION,
        Position = destination,
        Queue = false
    })
    data.nextOrder = GameRules:GetGameTime() + 0.75
end

function skillshot_training:UpdateBots()
    local now = GameRules:GetGameTime()
    if now < self.nextBotThink then
        return
    end
    self.nextBotThink = now + 0.1

    for index, data in pairs(self.bots) do
        if not IsValidEntity(data.unit) or not data.unit:IsAlive() then
            self.bots[index] = nil
        else
            local unit = data.unit
            local distanceToPlayer = (unit:GetAbsOrigin() - self.playerHero:GetAbsOrigin()):Length2D()
            if self.despawnOnMaxDistance and distanceToPlayer > self.despawnDistance then
                self:RemoveBot(index)
            elseif self.runMode ~= "stay" then
                local destination = self:GetBotRunDestination(data)
                local distanceToDestination = (unit:GetAbsOrigin() - destination):Length2D()
                if distanceToDestination < self.baseArrivalDistance then
                    if self.despawnOnDestination then
                        self:RemoveBot(index)
                    elseif self.runMode == "random" then
                        -- Keep roaming instead of idling at the destination.
                        data.runDestination = nil
                        data.nextOrder = 0
                    end
                end

                local waitingAtBase = self.runMode == "base" and distanceToDestination < self.baseArrivalDistance
                if self.bots[index] ~= nil and not waitingAtBase
                    and now >= (data.dodgeUntil or 0) and now >= (data.nextOrder or 0) then
                    self:MoveBotToDestination(data)
                end
            end
        end
    end

    if now >= self.nextSpawnThink then
        self.nextSpawnThink = now + 0.25
        self:MaintainBotCount()
    end
end

function skillshot_training:TrackStoneRemnant(unit)
    if not IsValidEntity(unit) or unit:GetUnitName() ~= "npc_dota_earth_spirit_stone"
        or not IsValidEntity(self.playerHero) then
        return
    end
    if unit:GetOwner() ~= self.playerHero
        and unit:GetPlayerOwnerID() ~= self.playerHero:GetPlayerOwnerID() then
        return
    end
    local index = unit:entindex()
    if self.stoneRemnants[index] == nil then
        self.stoneRemnants[index] = {
            unit = unit,
            index = index,
            spawnedAt = GameRules:GetGameTime()
        }
    end
end

function skillshot_training:MaintainStoneRemnants()
    -- The scan also adopts remnants whose spawn event arrived before ownership
    -- was assigned. Only this player's stones are ever tracked or removed.
    for _, unit in ipairs(Entities:FindAllByName("npc_dota_earth_spirit_stone")) do
        self:TrackStoneRemnant(unit)
    end

    local remnants = {}
    for index, data in pairs(self.stoneRemnants) do
        if IsValidEntity(data.unit) then
            table.insert(remnants, data)
        else
            self.stoneRemnants[index] = nil
        end
    end
    table.sort(remnants, function(a, b)
        if a.spawnedAt == b.spawnedAt then
            return a.index < b.index
        end
        return a.spawnedAt < b.spawnedAt
    end)

    for index = 1, math.max(0, #remnants - self.maxStoneRemnants) do
        local data = remnants[index]
        if IsValidEntity(data.unit) then
            UTIL_Remove(data.unit)
        end
        self.stoneRemnants[data.index] = nil
    end
end

function skillshot_training:OnNPCSpawned(keys)
    local unit = EntIndexToHScript(keys.entindex or 0)
    if self.selectedSpell=="puck_illusory_orb" then
        if IsValidEntity(unit) then
            --orb has name "" and npc_dota_base class, so idk lets catch it by empty name
            if unit:GetUnitName()=="" then
                print("orb spawned")
                local oldPos=unit:GetAbsOrigin()
                Timers:CreateTimer(0.1,function()
                    if IsValidEntity(unit) then
                        local unitPos=unit:GetAbsOrigin()
                        local direction=(unitPos-oldPos):Normalized()
                        local newVec=unitPos+direction*1350
                        skillshot_training:ActivateDodgeFromLine(unitPos,newVec, {width=100, duration=0.2, source="puck_illusory_orb"})
                        oldPos=unitPos
                        return 0.1
                    else
                        return nil
                    end
                end)
            end
        end
    end
    self:TrackStoneRemnant(unit)
    if IsValidEntity(unit) and unit:GetUnitName() == "npc_dota_earth_spirit_stone" then
        self:MaintainStoneRemnants()
    end
end

-- Cast-phase trigger: OrderFilter records the order, but bots do not react yet.
-- UpdateCastPhaseWatch fires only when turning is over and the animation starts.
function skillshot_training:OrderFilter(event)
    if not self.activated or not IsValidEntity(self.playerHero) then
        return true
    end
    if self.selectedSpell=="snapfire_mortimer_kisses" then
        if self.playerHero:HasModifier("modifier_snapfire_mortimer_kisses") then
            if event.order_type==1 and event.issuer_player_id_const~=-1 then
                local targetVec=Vector(event.position_x,event.position_y,event.position_z)
                self:ActivateDodgeFromPoint(targetVec, {radius=300, duration=1.2, source="snapfire_mortimer_kisses"})
            end
        end
    end
    if self.selectedSpell=="muerta_dead_shot" then
        local ability = EntIndexToHScript(event.entindex_ability or 0)
        if IsValidEntity(ability) then
            if ability:GetAbilityName()==self.selectedSpell then
                if event.order_type==30 then
                    --vector targeting order
                    self.muertaVectorPos=Vector(event.position_x,event.position_y,event.position_z)
                end
                if event.order_type==7 or event.order_type==6 then
                    local targetIndex = event.entindex_target
                    if event.order_type == DOTA_UNIT_ORDER_CAST_TARGET_TREE then
                        targetIndex = GetEntityIndexForTreeId(targetIndex) -- tree ID -> entindex
                    end

                    local targetEnt = EntIndexToHScript(targetIndex)
                    if targetEnt and self.muertaVectorPos then
                        local targetPos = targetEnt:GetAbsOrigin()
                        local dir = self.muertaVectorPos-targetPos
                        dir.z = 0 -- keep the line flat on uneven terrain
                        local dirVec = dir:Normalized() * 2000
                        skillshot_training:ActivateDodgeFromLine(targetPos, targetPos + dirVec,
                            {width=100, duration=2, source="muerta_dead_shot"})
                    end
                end
            end
        end
    end
    local ability = EntIndexToHScript(event.entindex_ability or 0)
    if IsValidEntity(ability) and ability.GetAbilityName ~= nil
        and self.watchedAbilities[ability:GetAbilityName()] ~= nil
        and ability:GetCaster() == self.playerHero then
        local watchEntry = self.watchedAbilities[ability:GetAbilityName()]
        if watchEntry.entry.manual_dodge_trigger ~= true then
            self:QueueCastPhaseWatch(ability, event, watchEntry)
        end
        return true
    end

    local unitIndex = event.units and (event.units["0"] or event.units[0])
    if tonumber(unitIndex) == self.playerHero:entindex()
        and self.castWatch ~= nil and not self.castWatch.triggered then
        self.castWatch = nil
    end
    return true
end

function skillshot_training:QueueCastPhaseWatch(ability, event, watchEntry)
    self.castWatch = {
        ability = ability,
        abilityName = ability:GetAbilityName(),
        entry = watchEntry.entry,
        overrides = watchEntry.overrides,
        targetPos = Vector(event.position_x or 0, event.position_y or 0, event.position_z or 0),
        targetUnit = EntIndexToHScript(event.entindex_target or 0),
        issuedAt = GameRules:GetGameTime(),
        triggered = false
    }
    if self.debugDodge then
        print("[Skillshot DEBUG] order captured: " .. ability:GetAbilityName())
    end
end

function skillshot_training:RecoverActiveCastPhase()
    for index = 0, self.playerHero:GetAbilityCount() - 1 do
        local ability = self.playerHero:GetAbilityByIndex(index)
        if ability ~= nil and self.watchedAbilities[ability:GetAbilityName()] ~= nil
            and self.watchedAbilities[ability:GetAbilityName()].entry.manual_dodge_trigger ~= true
            and ability:IsInAbilityPhase() then
            local watchEntry = self.watchedAbilities[ability:GetAbilityName()]
            self.castWatch = {
                ability = ability,
                abilityName = ability:GetAbilityName(),
                entry = watchEntry.entry,
                overrides = watchEntry.overrides,
                targetPos = Vector(0, 0, 0),
                targetUnit = nil,
                issuedAt = GameRules:GetGameTime(),
                triggered = true
            }
            if self.debugDodge then
                print("[Skillshot DEBUG] recovered active phase: " .. ability:GetAbilityName())
            end
            self:OnSkillshotCastPhaseStarted(self.castWatch)
            return true
        end
    end
    return false
end

function skillshot_training:UpdateCastPhaseWatch()
    local watch = self.castWatch
    if watch == nil then
        self:RecoverActiveCastPhase()
        return
    end
    if not IsValidEntity(watch.ability) then
        self.castWatch = nil
        return
    end

    if watch.ability:IsInAbilityPhase() then
        if not watch.triggered then
            watch.triggered = true
            self:OnSkillshotCastPhaseStarted(watch)
        end
        return
    end

    if watch.triggered or GameRules:GetGameTime() - watch.issuedAt > self.maxCastOrderWait then
        self.castWatch = nil
    end
end

-- Zero-cast-point abilities can start and finish between two thinker ticks.
-- OnAbilityUsed is their actual cast-start fallback; normal phase casts are
-- already marked triggered and therefore cannot produce a second reaction.
function skillshot_training:OnAbilityUsed(keys)
    --[[ DeepPrintTable(keys) ]]
    if not self.activated or not IsValidEntity(self.playerHero) then
        return
    end
    local watchEntry = abilityName and self.watchedAbilities[abilityName]
    if watchEntry == nil or watchEntry.entry.manual_dodge_trigger == true then
        return
    end
    if keys.caster_entindex ~= nil
        and EntIndexToHScript(keys.caster_entindex) ~= self.playerHero then
        return
    end

    local ability = self.playerHero:FindAbilityByName(abilityName)
    if ability == nil or ability:GetCaster() ~= self.playerHero then
        return
    end
    local watch = self.castWatch
    if watch == nil or watch.ability ~= ability then
        watch = {
            ability = ability,
            abilityName = abilityName,
            entry = watchEntry.entry,
            overrides = watchEntry.overrides,
            targetPos = Vector(0, 0, 0),
            targetUnit = nil,
            issuedAt = GameRules:GetGameTime(),
            triggered = false
        }
        self.castWatch = watch
    end
    if watch.triggered then
        return
    end

    watch.triggered = true
    if self.debugDodge then
        print("[Skillshot DEBUG] ability-used cast trigger: " .. abilityName)
    end
    self:OnSkillshotCastPhaseStarted(watch)
end

function skillshot_training:GetThreatValue(watch, key)
    if watch.overrides[key] ~= nil then
        return watch.overrides[key]
    end
    return watch.entry[key]
end

function skillshot_training:GetAbilityNumber(ability, keys, default)
    for _, key in ipairs(keys or {}) do
        local abilityKV = DotaDB:GetAbilityKV(ability:GetAbilityName())
        local values = abilityKV and abilityKV.AbilityValues
        if values ~= nil and values[key] ~= nil then
            local value = DotaDB:ParseKVValue(values[key], math.max(1, ability:GetLevel()))
            if value ~= nil then
                return value
            end
        end
    end
    return default
end

function skillshot_training:BuildCastData(watch)
    local ability = watch.ability
    local origin = self.playerHero:GetAbsOrigin()
    local targetPos = watch.targetPos
    if IsValidEntity(watch.targetUnit) then
        targetPos = watch.targetUnit:GetAbsOrigin()
    end

    local targetFrom = self:GetThreatValue(watch, "target_from")
    local castDistance = self:GetThreatValue(watch, "cast_distance")
    if targetFrom == "caster" then
        targetPos = origin
    elseif castDistance ~= nil then
        targetPos = origin + self.playerHero:GetForwardVector() * castDistance
    elseif (targetPos - origin):Length2D() < 1 then
        local fallbackRange = math.max(600, ability:GetCastRange())
        targetPos = origin + self.playerHero:GetForwardVector() * fallbackRange
    end

    local direction = targetPos - origin
    direction.z = 0
    if direction:Length2D() < 1 then
        direction = self.playerHero:GetForwardVector()
    else
        direction = direction:Normalized()
    end

    local range = self:GetAbilityNumber(ability, self:GetThreatValue(watch, "range_keys"), 0)
    if range <= 0 then
        range = ability:GetCastRange()
    end
    if range <= 0 then
        range = castDistance or 1000
    end

    local shape = self:GetThreatValue(watch, "shape") or "line"
    local speed = self:GetAbilityNumber(ability, self:GetThreatValue(watch, "speed_keys"), 1000)
    local width = self:GetThreatValue(watch, "radius")
        or self:GetAbilityNumber(ability, self:GetThreatValue(watch, "radius_keys"), 0)
    if width <= 0 then
        width = self:GetAbilityNumber(ability, self:GetThreatValue(watch, "width_keys"), 100)
    end
    local delay = self:GetAbilityNumber(ability, self:GetThreatValue(watch, "delay_keys"), 0.75)
    local duration = range / math.max(1, speed)
    if shape == "area" then
        duration = delay
        if self:GetThreatValue(watch, "speed_keys") ~= nil then
            duration = math.max(duration, range / math.max(1, speed))
        end
    end

    return {
        abilityName = watch.abilityName,
        shape = shape,
        origin = origin,
        direction = direction,
        endPos = origin + direction * range,
        targetPos = targetPos,
        width = width,
        duration = Clamp(duration + 0.3, 0.65, 2.4)
    }
end

function skillshot_training:CaptureCursorTarget(watch)
    local ability = watch.ability
    if not IsValidEntity(ability) then
        return
    end

    -- Order filters can contain a zero position for some point-target casts.
    -- At ability-phase start the ability itself still exposes the real cursor.
    if ability.GetCursorTarget ~= nil then
        local cursorTarget = ability:GetCursorTarget()
        if IsValidEntity(cursorTarget) then
            watch.targetUnit = cursorTarget
            watch.targetPos = cursorTarget:GetAbsOrigin()
            return
        end
    end
    if ability.GetCursorPosition ~= nil then
        local cursorPosition = ability:GetCursorPosition()
        if cursorPosition ~= nil then
            watch.targetUnit = nil
            watch.targetPos = cursorPosition
        end
    end
end

-- Public dodge API. Custom spell handlers can call these directly without
-- changing the cast watcher or the KV-driven spell table.
-- self:ActivateDodgeFromPoint(point, {radius=300, duration=1.2, source="spell"})
-- self:ActivateDodgeFromLine(startPos, endPos, {width=100, duration=1.2, source="spell"})
function skillshot_training:ActivateDodgeFromPoint(point, options)
    if point == nil then
        return
    end
    options = options or {}
    self:ActivateDodgeReaction({
        sourceName = options.source or options.abilityName or "custom",
        shape = "area",
        origin = point,
        targetPos = point,
        endPos = point,
        direction = Vector(1, 0, 0),
        width = math.max(0, tonumber(options.radius or options.width) or 100),
        duration = tonumber(options.duration) or 1.0
    })
end

function skillshot_training:ActivateDodgeFromLine(startPos, endPos, options)
    if startPos == nil or endPos == nil then
        return
    end
    options = options or {}
    local direction = endPos - startPos
    direction.z = 0
    if direction:Length2D() < 1 then
        direction = Vector(1, 0, 0)
    else
        direction = direction:Normalized()
    end
    self:ActivateDodgeReaction({
        sourceName = options.source or options.abilityName or "custom",
        shape = "line",
        origin = startPos,
        targetPos = endPos,
        endPos = endPos,
        direction = direction,
        width = math.max(0, tonumber(options.width or options.radius) or 100),
        duration = tonumber(options.duration) or 1.0
    })
end

function skillshot_training:ActivateDodgeReaction(castData)
    if not self.activated then
        return
    end
    if self.debugDodge then
        print(string.format(
            "[Skillshot DEBUG] dodge input=%s shape=%s start=(%.0f, %.0f) end=(%.0f, %.0f) width=%.0f bots=%d delay=%.2f enabled=%s",
            castData.sourceName, castData.shape, castData.origin.x, castData.origin.y,
            castData.endPos.x, castData.endPos.y, castData.width, self:CountBots(),
            self.botReactionTime, tostring(self.dodgeEnabled)))
    end
    self:DrawThreatDebug(castData)
    if not self.dodgeEnabled then
        return
    end

    local reactionDelay = self.botReactionTime
    for _, data in pairs(self.bots) do
        if IsValidEntity(data.unit) and data.unit:IsAlive() then
            data.reactionToken = (data.reactionToken or 0) + 1
            local reactionToken = data.reactionToken
            if reactionDelay <= 0 then
                self:DodgeBotFromThreat(data, castData)
            else
                Timers:CreateTimer(reactionDelay, function()
                    if self.activated and self.dodgeEnabled and data.reactionToken == reactionToken
                        and IsValidEntity(data.unit) and data.unit:IsAlive() then
                        self:DodgeBotFromThreat(data, castData)
                    end
                    return nil
                end)
            end
        end
    end
end

-- Standard spells translate their parsed cast data into the public dodge API.
function skillshot_training:OnSkillshotCastPhaseStarted(watch)
    self:CaptureCursorTarget(watch)
    local castData = self:BuildCastData(watch)
    local options = {
        width = castData.width,
        duration = castData.duration,
        source = watch.abilityName
    }
    if castData.shape == "area" then
        self:ActivateDodgeFromPoint(castData.targetPos, options)
    else
        self:ActivateDodgeFromLine(castData.origin, castData.endPos, options)
    end
end

-- This Dota build expects a color Vector and a segment count for circles.
local NativeDebugDrawCircle = DebugDrawCircle
local function DrawSkillshotCircle(position, r, g, b, radius, duration)
    NativeDebugDrawCircle(position, Vector(r, g, b), 16, radius, false, duration)
end

-- Debug geometry is cast-driven, so normal bot thinking does not redraw every frame.
function skillshot_training:DrawThreatDebug(castData)
    if not self.debugDrawDodge then
        return
    end
    local duration = self.debugDrawDuration
    local lift = Vector(0, 0, 12)
    if castData.shape == "area" then
        DrawSkillshotCircle(castData.targetPos + lift, 255, 64, 64,
            math.max(10, castData.width), duration)
        DebugDrawText(castData.targetPos + Vector(0, 0, 110),
            "POINT INPUT: " .. castData.sourceName, false, duration)
        return
    end

    local origin = castData.origin + lift
    local endPos = castData.endPos + lift
    local side = Vector(-castData.direction.y, castData.direction.x, 0) * castData.width
    DebugDrawLine(origin, endPos, 255, 64, 64, true, duration)
    DebugDrawLine(origin + side, endPos + side, 255, 160, 0, true, duration)
    DebugDrawLine(origin - side, endPos - side, 255, 160, 0, true, duration)
    DebugDrawLine(origin + side, origin - side, 255, 160, 0, true, duration)
    DebugDrawLine(endPos + side, endPos - side, 255, 160, 0, true, duration)
    DebugDrawText(origin + Vector(0, 0, 110),
        "LINE INPUT: " .. castData.sourceName, false, duration)
end

function skillshot_training:DrawDodgeDecisionDebug(data, castData, botPosition, basePosition,
    requiredMargin, candidates, blockedCandidates, bestCandidate)
    if not self.debugDrawDodge then
        return
    end
    local duration = self.debugDrawDuration
    local lift = Vector(0, 0, 16)

    DrawSkillshotCircle(botPosition + lift, 255, 255, 255, requiredMargin, duration)
    DebugDrawText(botPosition + Vector(0, 0, 125), string.format("%s margin %.0f / need %.0f",
        data.heroName, self:GetThreatMargin(botPosition, castData), requiredMargin), false, duration)

    local baseDirection = basePosition - botPosition
    baseDirection.z = 0
    if baseDirection:Length2D() > 1 then
        local baseMarker = botPosition + baseDirection:Normalized() * 250 + lift
        DebugDrawLine(botPosition + lift, baseMarker, 180, 80, 255, true, duration)
        DebugDrawText(baseMarker + Vector(0, 0, 35), "BASE", false, duration)
    end

    for _, position in ipairs(blockedCandidates) do
        DebugDrawLine(position + Vector(-10, -10, 10), position + Vector(10, 10, 10),
            255, 40, 40, true, duration)
        DebugDrawLine(position + Vector(-10, 10, 10), position + Vector(10, -10, 10),
            255, 40, 40, true, duration)
    end

    for _, candidate in ipairs(candidates) do
        if candidate.safe then
            DrawSkillshotCircle(candidate.position + lift, 60, 160, 255, 11, duration)
        else
            DrawSkillshotCircle(candidate.position + lift, 255, 200, 0, 9, duration)
        end
    end

    table.sort(candidates, function(a, b)
        return a.score > b.score
    end)
    for rank = 1, math.min(3, #candidates) do
        local candidate = candidates[rank]
        DebugDrawText(candidate.position + Vector(0, 0, 55 + rank * 15),
            string.format("#%d score %.0f margin %.0f", rank, candidate.score, candidate.margin),
            false, duration)
    end

    if bestCandidate ~= nil then
        DebugDrawLine(botPosition + lift, bestCandidate.position + lift, 0, 255, 80, true, duration)
        DrawSkillshotCircle(bestCandidate.position + lift, 0, 255, 80, 30, duration)
        DebugDrawText(bestCandidate.position + Vector(0, 0, 120),
            string.format("CHOSEN score %.0f", bestCandidate.score), false, duration)
    end
end

function skillshot_training:GetThreatMargin(position, castData)
    if castData.shape == "area" then
        return (position - castData.targetPos):Length2D() - castData.width
    end
    local distance = DistanceToSegment2D(position, castData.origin, castData.endPos)
    return distance - castData.width
end

function skillshot_training:GetHullRadius(unit)
    local success, radius = pcall(function()
        return unit:GetHullRadius()
    end)
    if success and radius ~= nil then
        return radius
    end
    return 24
end

function skillshot_training:DodgeBotFromThreat(data, castData)
    local unit = data.unit
    local botPosition = unit:GetAbsOrigin()
    local currentMargin = self:GetThreatMargin(botPosition, castData)
    local requiredMargin = self:GetHullRadius(unit) + self.dodgePadding
    if self.debugDodge then
        print(string.format("[Skillshot DEBUG] %s margin=%.0f required=%.0f pos=(%.0f, %.0f)",
            data.heroName, currentMargin, requiredMargin, botPosition.x, botPosition.y))
    end
    -- Always attempt a sidestep in this training mode. Threat geometry controls
    -- destination scoring rather than suppressing movement for bots outside it.

    local basePosition = self:GetBasePosition(unit:GetTeamNumber())
    local baseDirection = basePosition - botPosition
    baseDirection.z = 0
    if baseDirection:Length2D() > 1 then
        baseDirection = baseDirection:Normalized()
    end

    local bestScore = -math.huge
    local bestCandidate = nil
    local candidates = {}
    local blockedCandidates = {}
    local angleOffset = RandomFloat(0, math.pi * 2 / self.dodgeCandidateAngles)
    for angleIndex = 0, self.dodgeCandidateAngles - 1 do
        local angle = angleOffset + angleIndex * math.pi * 2 / self.dodgeCandidateAngles
        local direction = Vector(math.cos(angle), math.sin(angle), 0)
        for _, distance in ipairs(self.dodgeMoveDistances) do
            local candidate = GetGroundPosition(botPosition + direction * distance, unit)
            local pathLength = -1
            if GridNav:IsTraversable(candidate) then
                pathLength = GridNav:FindPathLength(botPosition, candidate)
            end
            if pathLength >= 0 then
                local candidateMargin = self:GetThreatMargin(candidate, castData)
                local safeBonus = candidateMargin > requiredMargin and 1000 or 0
                local improvement = candidateMargin - currentMargin
                local baseAlignment = direction.x * baseDirection.x + direction.y * baseDirection.y
                local separationPenalty = 0
                for _, otherData in pairs(self.bots) do
                    if otherData.unit ~= unit and IsValidEntity(otherData.unit)
                        and (otherData.unit:GetAbsOrigin() - candidate):Length2D() < 100 then
                        separationPenalty = separationPenalty + 80
                    end
                end
                local jitter = RandomFloat(0, 8)
                local score = safeBonus + candidateMargin * 5 + improvement * 3
                    - distance * 1.5 - pathLength * 0.1 + baseAlignment * 15
                    - separationPenalty + jitter
                local candidateData = {
                    position = candidate,
                    margin = candidateMargin,
                    safe = safeBonus > 0,
                    score = score,
                    pathLength = pathLength,
                    distance = distance,
                    baseAlignment = baseAlignment,
                    separationPenalty = separationPenalty
                }
                table.insert(candidates, candidateData)
                if score > bestScore then
                    bestScore = score
                    bestCandidate = candidateData
                end
            else
                table.insert(blockedCandidates, candidate)
            end
        end
    end

    self:DrawDodgeDecisionDebug(data, castData, botPosition, basePosition,
        requiredMargin, candidates, blockedCandidates, bestCandidate)

    if bestCandidate ~= nil then
        local bestPosition = bestCandidate.position
        data.dodgeUntil = GameRules:GetGameTime() + castData.duration
        ExecuteOrderFromTable({
            UnitIndex = unit:entindex(),
            OrderType = DOTA_UNIT_ORDER_MOVE_TO_POSITION,
            Position = bestPosition,
            Queue = false
        })
        if self.debugDodge then
            print(string.format(
                "[Skillshot DEBUG] dodge order: (%.0f, %.0f) score=%.0f margin=%.0f path=%.0f base=%.2f separation=%.0f",
                bestPosition.x, bestPosition.y, bestCandidate.score, bestCandidate.margin,
                bestCandidate.pathLength, bestCandidate.baseAlignment, bestCandidate.separationPenalty))
        end
    elseif self.debugDodge then
        print("[Skillshot DEBUG] threatened, but no traversable dodge destination found")
    end
end

function skillshot_training:TryRecycleBotFromHit(victim, ability)
    if not self.activated or not IsValidEntity(victim) then
        return
    end
    local index = victim:entindex()
    local data = self.bots[index]
    if data == nil or data.hitRegistered then
        return
    end
    -- Modifier events often have no ability index. EntIndexToHScript(0) can
    -- still return another valid entity, so verify the ability interface too.
    if not IsValidEntity(ability) or ability.GetAbilityName == nil then
        return
    end
    if not self.hitInflictors[ability:GetAbilityName()] or ability:GetCaster() ~= self.playerHero then
        return
    end

    data.hitRegistered = true
    data.reactionToken = (data.reactionToken or 0) + 1
    Notifications:Show("green", "good", self.selectedSpell)
    ParticleMessage:ShowGoodSign(victim,Vector(0,0,50),Vector(0,255,0))
    if self.debugDodge then
        print("[Skillshot DEBUG] hit confirmed: " .. data.heroName .. " by " .. ability:GetAbilityName())
    end
    Timers:CreateTimer(0, function()
        if self.activated and self.bots[index] == data then
            self:RemoveBot(index)
        end
        if self.activated then
            self:MaintainBotCount()
        end
        return nil
    end)
end

function skillshot_training:ModifierGained(event)
    debugModifier(event)
    --modifier_snapfire_mortimer_kisses
    if self.selectedSpell=="hoodwink_sharpshooter" then
        if event.name_const=="modifier_hoodwink_sharpshooter_windup" then
            Timers:CreateTimer(0,function()
                if IsValidEntity(self.playerHero) then
                    if self.playerHero:HasModifier("modifier_hoodwink_sharpshooter_windup") then
                        local heroPos=self.playerHero:GetAbsOrigin()
                        local heroDir=self.playerHero:GetForwardVector()
                        skillshot_training:ActivateDodgeFromLine(heroPos,heroPos+heroDir*3000, {width=100, duration=0.2, source="hoodwink_sharpshooter"})
                        return 0.1
                    else
                        print('windup gone')
                        return nil
                    end
                else
                    return nil
                end
            
            end)
        end
    end
    local victim = EntIndexToHScript(event.entindex_parent_const or 0)
    local ability = EntIndexToHScript(event.entindex_ability_const or 0)
    if self.selectedEntry.hit_modifier~=nil then
        if event.name_const==self.selectedEntry.hit_modifier then
            self:TryRecycleBotFromHit(victim, ability)
        end
    else
        self:TryRecycleBotFromHit(victim, ability)
    end
    return true
end

function skillshot_training:OnEntityHurt(keys)
    local victim = EntIndexToHScript(keys.entindex_killed or 0)
    if self.selectedSpell=="rattletrap_power_cogs" then
        if victim:GetUnitName()=="npc_dota_rattletrap_cog" then
            local heroPos=self.playerHero:GetAbsOrigin()
            local targetPos = victim:GetAbsOrigin()
            local dir = targetPos-heroPos
            local dirVec = dir:Normalized() * 1000
            skillshot_training:ActivateDodgeFromLine(heroPos, heroPos + dirVec,
                            {width=100, duration=2, source="rattletrap_power_cogs"})
        end
    end
    --[[ print("victim:",victim:GetUnitName()) ]]
    local ability = EntIndexToHScript(keys.entindex_inflictor or 0)
    if self.selectedEntry.ignore_damage then
        return
    end
    self:TryRecycleBotFromHit(victim, ability)
end

function skillshot_training:DamageFilter(event)
    if event.entindex_victim_const ~= nil and IsValidEntity(self.playerHero)
        and EntIndexToHScript(event.entindex_victim_const) == self.playerHero then
        return false
    end
    return true
end

function skillshot_training:OnEntityKilled(keys)
    if self.bots[keys.entindex_killed] ~= nil then
        self.bots[keys.entindex_killed] = nil
        self:MaintainBotCount()
    end
end

function skillshot_training:PrepareDeactivate()
    self.deactivateCalled = true
    CustomGameEventManager:Send_ServerToAllClients("clear_hud", {})
    self:Deactivate()
end

function skillshot_training:Deactivate()
    self.activated = false
    self.sessionId = self.sessionId + 1
    if self.thinkTimer ~= nil then
        Timers:RemoveTimer(self.thinkTimer)
    end
    for index in pairs(self.bots) do
        self:RemoveBot(index)
    end
    if IsValidEntity(self.playerHero) then
        self.playerHero:SetTeam(DOTA_TEAM_GOODGUYS)
    end
    if self.Player ~= nil then
        self.Player:SetTeam(DOTA_TEAM_GOODGUYS)
    end
    self:ResetSession()
    CustomGameEventManager:Send_ServerToAllClients("show_main_menu", {})
end

skillshot_training:Init()
GamemodeManager:RegisterMode(skillshot_training.name, skillshot_training, skillshot_training.type)
