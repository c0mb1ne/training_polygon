--prepared all generic methods single gamemode needs
--init prepare deactivate are necessary, events and damage filters can be removed if not used
if skillshot_training == nil then
  skillshot_training = class({})
end


function skillshot_training:Init()
    self.type = "sandbox" -- Define the type of mode
    self.name = "skillshot_training" -- Name of the gamemode (must match the key used to register it)
    self.activated = false -- Whether the mode is activated
    self.Player = nil -- Reference to the player
    self.playerHero = nil -- Reference to the player's hero
    self.trainingPlaceDefault = Vector(0, 0, 128) -- TODO: set real training location
    self.trainingPlace = self.trainingPlaceDefault

    -- TODO: define self.spellTable / self.unitTable / self.modifierTable etc. here,
    -- following the pattern used in dodge.lua / timing.lua if this mode needs one

    -- Register listeners here
    --[[ CustomGameEventManager:RegisterListener("get_skillshot_training_respawn_pos", function(_, event)
        skillshot_training:SendRespawnPos()
    end)
    CustomGameEventManager:RegisterListener("skillshot_training_reset_respawn_pos", function(_, event)
        skillshot_training:ResetRespawn()
    end) ]]
    CustomGameEventManager:RegisterListener("skillshot_training_training_end", function(_, event)
        skillshot_training:PrepareDeactivate()
    end)
    -- TODO: add a listener for this mode's own spell table request, e.g.
    -- CustomGameEventManager:RegisterListener("get_skillshot_training_spell_table", function(_, event)
    --     skillshot_training:SendSpellTable()
    -- end)

    self.deactivateCalled = false

    print('skillshot_training inited')
end

--[[ function skillshot_training:SendRespawnPos()
    CustomGameEventManager:Send_ServerToAllClients("skillshot_training_respawn_pos", {pos = {self.trainingPlace.x, self.trainingPlace.y, self.trainingPlace.z}})
end

function skillshot_training:ResetRespawn()
    self.trainingPlace = self.trainingPlaceDefault
    skillshot_training:SendRespawnPos()
end ]]

function skillshot_training:Prepare(args)
    print("[TemplateMode] Preparing gamemode")
    precache:clearTable()

    -- TODO: build the list of units this mode needs precached, based on args,
    -- following the unitsToPrecache/unitsAdded pattern from dodge.lua:Prepare()
    local unitsToPrecache = {}

    if #unitsToPrecache > 0 then
        precache:PrecacheAddUnitToList(unitsToPrecache)
    end
    --To precache player hero use this
    if playerHero then
        precache:PrecacheAddPlayerUnitToList({playerHero})
    end
    -- Store args for use after precaching
    self.pendingArgs = args

    -- Start precaching with callback to start the actual game
    precache:doPrecache(function()
        skillshot_training:StartGame(self.pendingArgs)
    end)
end

function skillshot_training:StartGame(args)
    -- TODO: spawn the player hero, position it at self.trainingPlace, set up the scenario
    CustomGameEventManager:Send_ServerToAllClients("load_hud",{name=self.name})
    self.activated = true
end

function skillshot_training:OnNPCSpawned(keys)
    -- TODO: react to units spawning (e.g. tag the player hero once it exists)
end

function skillshot_training:OrderFilter(event)
    -- TODO: return false to block specific player orders, true to allow
    return true
end

function skillshot_training:ModifierGained(event)
    -- TODO: react to modifiers being applied (e.g. track dodge/invuln windows)
    return true
end

function skillshot_training:DamageFilter(event)
    --return false to prevent specific damage instances, true to allow
    --event.damagetype_const        damage type
    --event.damage      damage (returns full damage even if victim had less hp)
    --event.entindex_victim_const        entindex of victim
    --entindex_attacker_const        entindex of attacker
    return true
end

function skillshot_training:OnAbilityUsed(keys)
    -- TODO: react to abilities being cast
end

function skillshot_training:OnEntityKilled(keys)
    --keys.fires when entity got killed
    --keys.entindex_killed       victim entindex
    --keys.splitscreenplayer      no idea tbh
    --keys.entindex_attacker      attacker entindex
    --keys.game_event_name        event name
    --keys.entindex_inflictor        entindex of ability killed with (not exist if autoattack)
    --keys.damagebits        no idea always 0
    --keys.game_event_listener       never used
end

function skillshot_training:OnEntityHurt(keys)
    --react to entities taking damage
    --keys.entindex_inflictor        entindex of ability if caused by (not exist if autoattack)
    --keys.damagebits         no idea
    --keys.game_event_listener        never needed
    --keys.game_event_name    returns name of event
    --keys.entindex_killed        victim of damage
    --keys.damage     amount of damage taken (actual damage compare to damage filter)
    --keys.entindex_attacker      attacker entindex
    --keys.splitscreenplayer      no idea
end

function skillshot_training:SendSpellTable()
    -- TODO: send this mode's spell table to the client, if it has one, e.g.
    -- CustomGameEventManager:Send_ServerToAllClients("skillshot_training_spell_table", self.spellTable)
end

function skillshot_training:PrepareDeactivate()
    self.deactivateCalled = true
    --[[ announcer:Show({message = "#waitingForCastEnd"}) ]]
    CustomGameEventManager:Send_ServerToAllClients("clear_hud", {})
    self:Deactivate()
end

function skillshot_training:Deactivate()
    self.activated = false
    self.deactivateCalled = false
    Timebar:ResetLines()
    Timebar:Hide()
    CustomGameEventManager:Send_ServerToAllClients("show_main_menu", {})
    -- TODO: clean up any spawned units/timers/helpers specific to this mode,
    -- following the pattern in dodge.lua:Deactivate() / timing.lua:Deactivate()
end

skillshot_training:Init()
GamemodeManager:RegisterMode(skillshot_training.name, skillshot_training, skillshot_training.type)