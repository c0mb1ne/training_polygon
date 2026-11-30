--i'm making this to parse dota_abilities.txt KV file
--i wish it could be useful for getting spell values for dodge gamemode, because right now castpoints, projectile speed and other stuff are hardcoded and should be changed with patch changes
--in other hand abilities kv structure can be changed in any patch so idk what is more convenient
if DotaDB == nil then
  DotaDB = class({})
end

function DotaDB:Init()
  self.abilities_KV=LoadKeyValues("scripts/npc/npc_abilities.txt")
  --[[ self.abilities_KV={} ]]
  self.heroes_KV=LoadKeyValues("scripts/npc/npc_heroes.txt")
  local allHeroesTable=DotaDB:GetAllHeroes()
  --[[ DeepPrintTable(self.heroes_KV) ]]
  for hero_id,hero_name in pairs(allHeroesTable) do
    --[[ print('hero_id,hero_name',hero_id,hero_name) ]]
    for ability_name,ability_values in pairs(self.heroes_KV[hero_name]['AbilityDefinitions']) do
      self.abilities_KV[ability_name]=ability_values
    end
  end
  self.units_KV=LoadKeyValues("scripts/npc/npc_units.txt")
  self.items_KV=LoadKeyValues("scripts/npc/items.txt")

  CustomGameEventManager:RegisterListener("dotadb_get_hero_list", function(_, event)
    DotaDB:HeroListForPanorama()
  end)
  CustomGameEventManager:RegisterListener("dotadb_get_hero_list_by_hull", function(_, event)
    DotaDB:HeroListByHullForPanorama()
  end)
  print("DotaDB inited")
end

function DotaDB:HeroListForPanorama(args)
  local heroList=self:GetAllHeroes()
  CustomGameEventManager:Send_ServerToAllClients("dotadb_get_hero_list_answer",{hero_list=heroList})
end

function DotaDB:HeroListByHullForPanorama()
  local heroList=self:GetHeroListSortedByHull()
  CustomGameEventManager:Send_ServerToAllClients("dotadb_get_hero_list_by_hull_answer",{hero_list=heroList})
end

-- Compact pickers can group by collision hull first, then by turning speed.
-- BoundsHullName is a KV string, not a Lua global. These are the hull sizes
-- used by heroes; unknown/missing values use the standard hero hull.
-- MovementTurnRate is omitted for many heroes; Dota's default for them is 0.6.
function DotaDB:GetHeroListSortedByHull()
  local hullSizes={
    DOTA_HULL_SIZE_SMALL=18,
    DOTA_HULL_SIZE_HERO=27
  }

  local heroList={}
  for _,heroName in ipairs(self:GetAllHeroes()) do
    local heroKV=self:GetHeroKV(heroName)
    local hullName=heroKV["BoundsHullName"] or "DOTA_HULL_SIZE_HERO"
    local hullSize=hullSizes[hullName] or hullSizes.DOTA_HULL_SIZE_HERO
    local turnRate=tonumber(heroKV["MovementTurnRate"]) or 0.6
    table.insert(heroList,{
      hero_name=heroName,
      hull_name=hullName,
      hull_size=hullSize,
      turn_rate=turnRate
    })
  end

  table.sort(heroList,function(a,b)
    if a.hull_size~=b.hull_size then
      return a.hull_size<b.hull_size
    end
    if a.turn_rate~=b.turn_rate then
      return a.turn_rate<b.turn_rate
    end
    return a.hero_name<b.hero_name
  end)
  return heroList
end

function DotaDB:GetAbilityKV(abilityName)
  return self.abilities_KV[abilityName]

end

function DotaDB:GetItemKV(abilityName)
  return self.items_KV[abilityName]
end
function DotaDB:GetHeroKV(heroName)
  return self.heroes_KV[heroName]
end

function DotaDB:GetAllHeroes()
  local heroTable={}
  
  for k,v in pairs(self.heroes_KV) do
    --[[ print(k,v) ]]
    if k~="Version" and k~="npc_dota_hero_base" and k~="npc_dota_hero_target_dummy" then
      table.insert(heroTable,k)
    end
  end
  return heroTable
end

function DotaDB:GetAllAbilities()
  local output={}
  for k,v in pairs(self.abilities_KV) do
    if k~="Version" and
    not string.find(k, "halloween") and
    not string.find(k, "seasonal") and
    not string.find(k, "greevil") and
    not string.find(k, "empty") and
    not string.find(k, "cny") and
    not string.find(k, "plus") then
      if v["AbilityType"]~="DOTA_ABILITY_TYPE_ATTRIBUTES" then
        if v["AbilityBehavior"]~=nil then
          

        end
        --output[k]=v
        table.insert(output,k)
      end
    end
  end
  return output
end

function DotaDB:GetHeroByAbility(ability_name)
  local hero = ""
  local heroTable = DotaDB:GetAllHeroes()

  for k, v in pairs(heroTable) do
      for kk, vv in pairs(self.heroes_KV[v]) do
          if kk:match("^Ability%d*$") and vv == ability_name then
              return v  -- Return the hero name if the ability is found
          end
      end
  end

  return hero
end


-- Safely walks a chain of keys in a KV table.
-- Usage: DotaDB:SafeGet(self.abilities_KV, {"kez_raptor_dance","AbilityValues","invuln_period"}, default)
function DotaDB:SafeGet(rootTable, pathKeys, default)
  local current = rootTable
  local pathSoFar = ""

  if current == nil then
    print("[DotaDB WARNING] SafeGet called with nil root table")
    return default
  end

  for i, key in ipairs(pathKeys) do
    pathSoFar = pathSoFar .. (i > 1 and "." or "") .. tostring(key)
    if current == nil then
      print(string.format("[DotaDB WARNING] KV path broken at '%s' (full path: %s) - Valve likely changed this KV. Using default: %s",
        pathSoFar, table.concat(pathKeys, "."), tostring(default)))
      return default
    end
    current = current[key]
  end

  if current == nil then
    print(string.format("[DotaDB WARNING] KV path '%s' resolved to nil - Valve likely changed this KV. Using default: %s",
      table.concat(pathKeys, "."), tostring(default)))
    return default
  end

  return current
end

function DotaDB:ParseKVValue(data, level)
  if data == nil then
    print("[DotaDB ParseKVValue WARNING] received nil data, returning nil")
    return nil
  end

  -- Valve sometimes wraps values: { value = "1 2 3", special_bonus_xxx = "+5" }
  if type(data) == "table" then
    if data["value"] ~= nil then
      data = data["value"]
    else
      print("[DotaDB ParseKVValue WARNING] got table without 'value' key, returning nil")
      return nil
    end
  end

  -- Already a number (LoadKeyValues converts some values)
  if type(data) == "number" then
    if level == 'all' then return {data} end
    return data
  end

  if type(data) ~= "string" then
    print("[DotaDB ParseKVValue WARNING] unsupported type: " .. type(data))
    return nil
  end

  local value_count = level == nil and 1 or level
  local res_table = {}

  for token in string.gmatch(data, "%S+") do
    table.insert(res_table, tonumber(token))
  end

  if value_count == 'all' then
    return res_table
  end

  -- Fall back to the last value if the requested level exceeds the list
  -- (Valve often gives a single value for all levels)
  return res_table[value_count] or res_table[#res_table]
end

function DotaDB:GetParsedValue(rootTable, pathKeys, default, level)
  

  local raw = self:SafeGet(rootTable, pathKeys, default)
  if default == nil then
    local pathStr = table.concat(pathKeys, ".")
    print(string.format("[DotaDB MISSING DEFAULT] No default set for path '%s' - fix this!", pathStr),raw)
  end
  return self:ParseKVValue(raw, level)
end
-- Thin wrappers so callers don't repeat the entity name in the path

function DotaDB:GetAbilityValue(abilityName, subPathKeys, default, level)
  local pathKeys = {abilityName}
  for _, key in ipairs(subPathKeys) do
    table.insert(pathKeys, key)
  end
  return self:GetParsedValue(self.abilities_KV, pathKeys, default, level)
end

function DotaDB:GetItemValue(itemName, subPathKeys, default, level)
  local pathKeys = {itemName}
  for _, key in ipairs(subPathKeys) do
    table.insert(pathKeys, key)
  end
  return self:GetParsedValue(self.items_KV, pathKeys, default, level)
end
function DotaDB:GetHeroValue(heroName, subPathKeys, default, level)
    local pathKeys = {heroName}
    for _, key in ipairs(subPathKeys) do
        table.insert(pathKeys, key)
    end
    return self:GetParsedValue(self.heroes_KV, pathKeys, default, level)
end
function DotaDB:GetUnitValue(unitName, subPathKeys, default, level)
  local pathKeys = {unitName}
  for _, key in ipairs(subPathKeys) do
    table.insert(pathKeys, key)
  end
  return self:GetParsedValue(self.units_KV, pathKeys, default, level)
end
-- Convenience wrapper specifically for ability values
function DotaDB:GetAbilityValueSafe(abilityName, pathKeys, default)
  return self:SafeGet(self.abilities_KV, pathKeys, default)
end

DotaDB:Init()