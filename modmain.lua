-- AI Companion Mod for Don't Starve Together
-- This mod adds an AI-controlled companion to help with survival tasks

local AI_COMPANION = {}
AI_COMPANION.companions = {}

-- Configuration options
local AUTO_SPAWN = GetModConfigData("ai_spawn") or true
local AI_CHARACTER = GetModConfigData("ai_character") or "wilson"
local AI_INTELLIGENCE = GetModConfigData("ai_intelligence") or 2

-- AI States
local AI_STATE = {
    IDLE = "idle",
    GATHERING = "gathering", 
    BUILDING = "building",
    FIGHTING = "fighting",
    FOLLOWING = "following",
    FLEEING = "fleeing",
    CRAFTING = "crafting",
    COOKING = "cooking",
    EATING = "eating"
}

-- AI Companion Component
local function AddAICompanionComponent()
    local AICompanion = Class(function(self, inst)
        self.inst = inst
        self.state = AI_STATE.IDLE
        self.target = nil
        self.home_pos = nil
        self.owner = nil
        self.last_action_time = 0
        self.intelligence_level = AI_INTELLIGENCE
        
        -- Behavior timers
        self.gather_timer = 0
        self.build_timer = 0
        self.follow_timer = 0
        self.craft_timer = 0
        self.cook_timer = 0
        self.equip_timer = 0
        
        -- Survival needs tracking
        self.last_hunger_check = 0
        self.last_health_check = 0
        self.last_sanity_check = 0
        self.last_season_check = 0
        
        -- Equipment tracking
        self.current_weapon = nil
        self.current_armor = nil
        self.seasonal_items = {}
        
        -- Ghost state for revival
        self.is_ghost = false
        self.death_pos = nil
    end)
    
    function AICompanion:SetOwner(owner)
        self.owner = owner
        if owner and owner:IsValid() then
            self.home_pos = owner:GetPosition()
        end
    end
    
    function AICompanion:GetOwner()
        return self.owner
    end
    
    function AICompanion:SetState(state)
        self.state = state
        self.last_action_time = GetTime()
    end
    
    function AICompanion:GetState()
        return self.state
    end
    
    function AICompanion:IsNearOwner(range)
        if not self.owner or not self.owner:IsValid() then
            return false
        end
        local owner_pos = self.owner:GetPosition()
        local my_pos = self.inst:GetPosition()
        return owner_pos:Dist(my_pos) <= (range or 10)
    end
    
    function AICompanion:FindNearestResource(resource_type, range)
        local x, y, z = self.inst.Transform:GetWorldPosition()
        local entities = TheSim:FindEntities(x, y, z, range or 15, nil, {"INLIMBO"}, {resource_type})
        
        local nearest = nil
        local nearest_dist = math.huge
        
        for _, ent in ipairs(entities) do
            if ent and ent:IsValid() then
                local dist = self.inst:GetDistanceSqToInst(ent)
                if dist < nearest_dist then
                    nearest = ent
                    nearest_dist = dist
                end
            end
        end
        
        return nearest
    end
    
    function AICompanion:CanGather(target)
        if not target or not target:IsValid() then
            return false
        end
        
        -- Check if target can be worked (chopped, mined, picked, etc.)
        return target.components.workable ~= nil or 
               target.components.pickable ~= nil
    end
    
    function AICompanion:GatherResource(target)
        if not target or not target:IsValid() or not self:CanGather(target) then
            return false
        end
        
        -- Move to target and perform action
        self.inst.components.locomotor:GoToEntity(target)
        
        -- Check if we're close enough to work
        if self.inst:GetDistanceSqToInst(target) < 4 then
            if target.components.workable then
                target.components.workable:WorkedBy(self.inst)
            elseif target.components.pickable and target.components.pickable:CanBePicked() then
                target.components.pickable:Pick(self.inst)
            end
            return true
        end
        
        return false
    end
    
    function AICompanion:Think(dt)
        if not self.inst or not self.inst:IsValid() then
            return
        end
        
        -- Check if we're a ghost and need revival
        if self.inst:HasTag("playerghost") then
            self:HandleGhostState()
            return
        end
        
        -- Update timers
        self.gather_timer = self.gather_timer + dt
        self.build_timer = self.build_timer + dt
        self.follow_timer = self.follow_timer + dt
        self.craft_timer = self.craft_timer + dt
        self.cook_timer = self.cook_timer + dt
        self.equip_timer = self.equip_timer + dt
        self.last_hunger_check = self.last_hunger_check + dt
        self.last_health_check = self.last_health_check + dt
        self.last_sanity_check = self.last_sanity_check + dt
        self.last_season_check = self.last_season_check + dt
        
        -- Priority checks (highest to lowest)
        if self:CheckSurvivalNeeds() then
            return
        end
        
        if self:CheckLightingNeeds() then
            return
        end
        
        if self:CheckEquipmentNeeds() then
            return
        end
        
        if self:CheckSeasonalNeeds() then
            return
        end
        
        -- State machine logic
        if self.state == AI_STATE.IDLE then
            self:ThinkIdle()
        elseif self.state == AI_STATE.GATHERING then
            self:ThinkGathering()
        elseif self.state == AI_STATE.FOLLOWING then
            self:ThinkFollowing()
        elseif self.state == AI_STATE.FIGHTING then
            self:ThinkFighting()
        elseif self.state == AI_STATE.CRAFTING then
            self:ThinkCrafting()
        elseif self.state == AI_STATE.COOKING then
            self:ThinkCooking()
        elseif self.state == AI_STATE.EATING then
            self:ThinkEating()
        end
    end
    
    function AICompanion:ThinkIdle()
        -- Check if owner needs help or is far away
        if not self:IsNearOwner(15) then
            self:SetState(AI_STATE.FOLLOWING)
            return
        end
        
        -- Look for nearby threats
        local threat = self:FindNearestResource("monster", 10)
        if threat and self.intelligence_level >= 2 then
            self.target = threat
            self:SetState(AI_STATE.FIGHTING)
            return
        end
        
        -- Look for resources to gather
        if self.gather_timer > 5 then
            local resource = self:FindNearestResource("tree", 20) or 
                           self:FindNearestResource("rock", 20) or
                           self:FindNearestResource("pickable", 20)
            
            if resource then
                self.target = resource
                self:SetState(AI_STATE.GATHERING)
                self.gather_timer = 0
                return
            end
        end
    end
    
    function AICompanion:ThinkGathering()
        if not self.target or not self.target:IsValid() then
            self:SetState(AI_STATE.IDLE)
            return
        end
        
        if self:GatherResource(self.target) then
            self.target = nil
            self:SetState(AI_STATE.IDLE)
        end
    end
    
    function AICompanion:ThinkFollowing()
        if not self.owner or not self.owner:IsValid() then
            self:SetState(AI_STATE.IDLE)
            return
        end
        
        if self:IsNearOwner(8) then
            self:SetState(AI_STATE.IDLE)
            return
        end
        
        -- Move towards owner
        local owner_pos = self.owner:GetPosition()
        self.inst.components.locomotor:GoToPoint(owner_pos)
    end
    
    function AICompanion:ThinkFighting()
        if not self.target or not self.target:IsValid() then
            self:SetState(AI_STATE.IDLE)
            return
        end
        
        -- Simple combat logic
        if self.inst.components.combat then
            self.inst.components.combat:SetTarget(self.target)
        end
        
        -- If target is dead or too far, stop fighting
        if self.inst:GetDistanceSqToInst(self.target) > 100 then
            self.target = nil
            self:SetState(AI_STATE.IDLE)
        end
    end
    
    -- Ghost state handling for revival
    function AICompanion:HandleGhostState()
        self.is_ghost = true
        
        -- Find nearest resurrection device
        local resurrector = self:FindNearestResource("resurrector", 50)
        if resurrector then
            -- Move to resurrector
            self.inst.components.locomotor:GoToEntity(resurrector)
            
            -- Try to use it if close enough
            if self.inst:GetDistanceSqToInst(resurrector) < 4 then
                if resurrector.components.resurrector then
                    resurrector.components.resurrector:Resurrect(self.inst)
                    self.is_ghost = false
                end
            end
        end
    end
    
    -- Check survival needs (hunger, health, sanity)
    function AICompanion:CheckSurvivalNeeds()
        local needs_attention = false
        
        -- Check hunger
        if self.last_hunger_check > 10 and self.inst.components.hunger then
            local hunger_percent = self.inst.components.hunger.current / self.inst.components.hunger.max
            if hunger_percent < 0.3 then
                self:HandleHunger()
                needs_attention = true
            end
            self.last_hunger_check = 0
        end
        
        -- Check health
        if self.last_health_check > 15 and self.inst.components.health then
            local health_percent = self.inst.components.health.current / self.inst.components.health.max
            if health_percent < 0.5 then
                self:HandleHealth()
                needs_attention = true
            end
            self.last_health_check = 0
        end
        
        -- Check sanity
        if self.last_sanity_check > 12 and self.inst.components.sanity then
            local sanity_percent = self.inst.components.sanity.current / self.inst.components.sanity.max
            if sanity_percent < 0.4 then
                self:HandleSanity()
                needs_attention = true
            end
            self.last_sanity_check = 0
        end
        
        return needs_attention
    end
    
    -- Handle hunger by cooking/eating food
    function AICompanion:HandleHunger()
        -- First try to eat existing food
        local food = self:FindFoodInInventory()
        if food then
            self.target = food
            self:SetState(AI_STATE.EATING)
            return
        end
        
        -- Try to cook food if we have ingredients
        if self:CanCookFood() then
            self:SetState(AI_STATE.COOKING)
            return
        end
        
        -- Gather food ingredients
        local food_source = self:FindNearestResource("pickable", 25) or 
                          self:FindNearestResource("cookable", 25)
        if food_source then
            self.target = food_source
            self:SetState(AI_STATE.GATHERING)
        end
    end
    
    -- Handle health by making healing items
    function AICompanion:HandleHealth()
        local healing_item = self:FindHealingInInventory()
        if healing_item then
            self.target = healing_item
            self:SetState(AI_STATE.EATING)
            return
        end
        
        -- Try to craft healing items
        if self:CanCraftHealing() then
            self:SetState(AI_STATE.CRAFTING)
        end
    end
    
    -- Handle sanity by making sanity items or staying near light
    function AICompanion:HandleSanity()
        local sanity_item = self:FindSanityInInventory()
        if sanity_item then
            self.target = sanity_item
            self:SetState(AI_STATE.EATING)
            return
        end
        
        -- Look for nearby fire or light source
        local light_source = self:FindNearestResource("fire", 15)
        if light_source then
            self.inst.components.locomotor:GoToEntity(light_source)
        end
    end
    
    -- Check lighting needs during dark periods
    function AICompanion:CheckLightingNeeds()
        -- Check if it's dark and we need light
        local darkness_threshold = 0.3  -- When light becomes critically low
        local current_light = self.inst.LightWatcher and self.inst.LightWatcher:GetLightValue() or 1
        
        if current_light < darkness_threshold then
            -- Check if we have a light source equipped or nearby
            local torch = self:FindItemInInventory("torch")
            local lantern = self:FindItemInInventory("lantern")
            
            -- If we have a torch but it's not equipped, equip it
            if torch and torch.components.equippable then
                self.inst.components.inventory:Equip(torch)
                return true
            end
            
            -- If we have a lantern but it's not equipped, equip it
            if lantern and lantern.components.equippable then
                self.inst.components.inventory:Equip(lantern)
                return true
            end
            
            -- If we don't have portable light, try to make one
            if self:CanCraftTorch() then
                self:SetState(AI_STATE.CRAFTING)
                return true
            end
            
            if self:CanCraftLantern() then
                self:SetState(AI_STATE.CRAFTING)
                return true
            end
            
            -- If we can't make portable light, try to make a fire
            if self:CanMakeFire() then
                self:SetState(AI_STATE.BUILDING)
                return true
            end
            
            -- If we can't make fire, gather materials
            local materials = self:GetLightingMaterials()
            if materials then
                self.target = materials
                self:SetState(AI_STATE.GATHERING)
                return true
            end
        end
        
        return false
    end
    
    -- Check if we can craft a torch
    function AICompanion:CanCraftTorch()
        local twigs = self:FindItemInInventory("twigs")
        local grass = self:FindItemInInventory("cutgrass")
        return twigs and grass
    end
    
    -- Check if we can craft a lantern
    function AICompanion:CanCraftLantern()
        local twigs = self:FindItemInInventory("twigs")
        local rope = self:FindItemInInventory("rope")
        local fireflies = self:FindItemInInventory("fireflies")
        return twigs and rope and fireflies
    end
    
    -- Check if we can make a campfire
    function AICompanion:CanMakeFire()
        local logs = self:FindItemInInventory("log")
        local grass = self:FindItemInInventory("cutgrass")
        return logs and grass
    end
    
    -- Get materials needed for lighting
    function AICompanion:GetLightingMaterials()
        -- Priority: logs for fire, then twigs for torch
        return self:FindNearestResource("tree", 20) or 
               self:FindNearestResource("sapling", 20) or
               self:FindNearestResource("grass", 20)
    end
    
    -- Check equipment needs
    function AICompanion:CheckEquipmentNeeds()
        if self.equip_timer < 20 then
            return false
        end
        
        self.equip_timer = 0
        
        -- Check weapon
        local current_weapon = self.inst.components.combat and self.inst.components.combat:GetWeapon()
        if not current_weapon or self:ShouldUpgradeWeapon(current_weapon) then
            return self:HandleWeaponNeeds()
        end
        
        -- Check armor
        local current_armor = self.inst.components.inventory:GetEquippedItem(EQUIPSLOTS.BODY)
        if not current_armor or self:ShouldUpgradeArmor(current_armor) then
            return self:HandleArmorNeeds()
        end
        
        return false
    end
    
    -- Handle weapon crafting and equipping
    function AICompanion:HandleWeaponNeeds()
        local weapon = self:FindWeaponInInventory()
        if weapon then
            self.inst.components.inventory:Equip(weapon)
            return true
        end
        
        if self:CanCraftWeapon() then
            self:SetState(AI_STATE.CRAFTING)
            return true
        end
        
        -- Gather weapon materials
        local materials = self:GetWeaponMaterials()
        if materials then
            self.target = materials
            self:SetState(AI_STATE.GATHERING)
            return true
        end
        
        return false
    end
    
    -- Handle armor crafting and equipping
    function AICompanion:HandleArmorNeeds()
        local armor = self:FindArmorInInventory()
        if armor then
            self.inst.components.inventory:Equip(armor)
            return true
        end
        
        if self:CanCraftArmor() then
            self:SetState(AI_STATE.CRAFTING)
            return true
        end
        
        return false
    end
    
    -- Check seasonal item needs
    function AICompanion:CheckSeasonalNeeds()
        if self.last_season_check < 30 then
            return false
        end
        
        self.last_season_check = 0
        local season = TheWorld.state.season
        
        if season == "winter" then
            return self:HandleWinterNeeds()
        elseif season == "summer" then
            return self:HandleSummerNeeds()
        end
        
        return false
    end
    
    -- Handle winter survival items
    function AICompanion:HandleWinterNeeds()
        -- Check for warm clothing
        local body_item = self.inst.components.inventory:GetEquippedItem(EQUIPSLOTS.BODY)
        if not body_item or not body_item:HasTag("warm") then
            if self:CanCraftWarmClothing() then
                self:SetState(AI_STATE.CRAFTING)
                return true
            end
        end
        
        -- Check for thermal stone
        local thermal_stone = self:FindItemInInventory("heatrock")
        if not thermal_stone then
            if self:CanCraftThermalStone() then
                self:SetState(AI_STATE.CRAFTING)
                return true
            end
        end
        
        return false
    end
    
    -- Handle summer survival items
    function AICompanion:HandleSummerNeeds()
        -- Check for cooling items
        local body_item = self.inst.components.inventory:GetEquippedItem(EQUIPSLOTS.BODY)
        if not body_item or not body_item:HasTag("cool") then
            if self:CanCraftCoolClothing() then
                self:SetState(AI_STATE.CRAFTING)
                return true
            end
        end
        
        -- Check for chilled thermal stone
        local thermal_stone = self:FindItemInInventory("heatrock")
        if thermal_stone and thermal_stone.components.heater and thermal_stone.components.heater.temperature > 0 then
            -- Need to cool it down
            local ice_box = self:FindNearestResource("icebox", 20)
            if ice_box then
                self.inst.components.locomotor:GoToEntity(ice_box)
                return true
            end
        end
        
        return false
    end
    
    -- Crafting state logic
    function AICompanion:ThinkCrafting()
        -- Implement crafting logic based on current needs
        if self:TryCraftItem() then
            self:SetState(AI_STATE.IDLE)
        end
    end
    
    -- Cooking state logic
    function AICompanion:ThinkCooking()
        if self:TryCookFood() then
            self:SetState(AI_STATE.IDLE)
        end
    end
    
    -- Eating state logic
    function AICompanion:ThinkEating()
        if self.target and self.target:IsValid() then
            if self.inst.components.eater and self.inst.components.eater:CanEat(self.target) then
                self.inst.components.eater:Eat(self.target)
            end
        end
        self.target = nil
        self:SetState(AI_STATE.IDLE)
    end
    
    -- Helper functions for inventory management
    function AICompanion:FindFoodInInventory()
        if not self.inst.components.inventory then return nil end
        
        local items = self.inst.components.inventory.itemslots
        for slot, item in pairs(items) do
            if item and item.components.edible and item.components.edible.foodvalue > 0 then
                return item
            end
        end
        return nil
    end
    
    function AICompanion:FindHealingInInventory()
        if not self.inst.components.inventory then return nil end
        
        local items = self.inst.components.inventory.itemslots
        for slot, item in pairs(items) do
            if item and item.components.edible and item.components.edible.healthvalue > 0 then
                return item
            end
        end
        return nil
    end
    
    function AICompanion:FindSanityInInventory()
        if not self.inst.components.inventory then return nil end
        
        local items = self.inst.components.inventory.itemslots
        for slot, item in pairs(items) do
            if item and item.components.edible and item.components.edible.sanityvalue > 0 then
                return item
            end
        end
        return nil
    end
    
    function AICompanion:FindItemInInventory(prefab_name)
        if not self.inst.components.inventory then return nil end
        
        local items = self.inst.components.inventory.itemslots
        for slot, item in pairs(items) do
            if item and item.prefab == prefab_name then
                return item
            end
        end
        return nil
    end
    
    function AICompanion:FindWeaponInInventory()
        if not self.inst.components.inventory then return nil end
        
        local items = self.inst.components.inventory.itemslots
        for slot, item in pairs(items) do
            if item and item.components.weapon then
                return item
            end
        end
        return nil
    end
    
    function AICompanion:FindArmorInInventory()
        if not self.inst.components.inventory then return nil end
        
        local items = self.inst.components.inventory.itemslots
        for slot, item in pairs(items) do
            if item and item.components.armor then
                return item
            end
        end
        return nil
    end
    
    -- Crafting capability checks
    function AICompanion:CanCookFood()
        -- Check if we have a fire/crock pot and ingredients
        local fire = self:FindNearestResource("fire", 15)
        local crock_pot = self:FindNearestResource("cookpot", 15)
        return fire ~= nil or crock_pot ~= nil
    end
    
    function AICompanion:CanCraftWeapon()
        -- Check for basic weapon materials (twigs, flint)
        local twigs = self:FindItemInInventory("twigs")
        local flint = self:FindItemInInventory("flint")
        return twigs and flint
    end
    
    function AICompanion:CanCraftArmor()
        -- Check for basic armor materials (grass, twigs)
        local grass = self:FindItemInInventory("cutgrass")
        local twigs = self:FindItemInInventory("twigs")
        return grass and twigs
    end
    
    function AICompanion:CanCraftHealing()
        -- Check for spider gland or other healing materials
        return self:FindItemInInventory("spidergland") ~= nil
    end
    
    function AICompanion:CanCraftThermalStone()
        local rocks = self:FindItemInInventory("rocks")
        local pickaxe = self:FindItemInInventory("pickaxe")
        return rocks and pickaxe
    end
    
    function AICompanion:CanCraftWarmClothing()
        local beefalo_wool = self:FindItemInInventory("beefalowool")
        return beefalo_wool ~= nil
    end
    
    function AICompanion:CanCraftCoolClothing()
        local silk = self:FindItemInInventory("silk")
        return silk ~= nil
    end
    
    -- Simple crafting and cooking implementation
    function AICompanion:TryCraftItem()
        -- Priority 1: Lighting items if it's dark
        if self:CanCraftTorch() then
            local recipe = GetValidRecipe("torch")
            if recipe and self.inst.components.builder:CanBuild("torch") then
                local torch = self.inst.components.builder:MakeRecipe(recipe)
                if torch then
                    self.inst.components.inventory:Equip(torch)
                    return true
                end
            end
        end
        
        -- Priority 2: Weapons
        if self:CanCraftWeapon() then
            local recipe = GetValidRecipe("spear")
            if recipe and self.inst.components.builder:CanBuild("spear") then
                local spear = self.inst.components.builder:MakeRecipe(recipe)
                if spear then
                    self.inst.components.inventory:Equip(spear)
                    return true
                end
            end
        end
        
        -- Priority 3: Armor
        if self:CanCraftArmor() then
            local recipe = GetValidRecipe("armorgrass")
            if recipe and self.inst.components.builder:CanBuild("armorgrass") then
                local armor = self.inst.components.builder:MakeRecipe(recipe)
                if armor then
                    self.inst.components.inventory:Equip(armor)
                    return true
                end
            end
        end
        
        return false
    end
    
    function AICompanion:TryCookFood()
        local fire = self:FindNearestResource("fire", 15)
        if fire then
            local morsel = self:FindItemInInventory("morsel")
            local berries = self:FindItemInInventory("berries")
            
            if morsel then
                self.inst.components.locomotor:GoToEntity(fire)
                if self.inst:GetDistanceSqToInst(fire) < 4 then
                    -- Cook the morsel
                    local cooked = SpawnPrefab("morsel_cooked")
                    if cooked then
                        self.inst.components.inventory:GiveItem(cooked)
                        morsel:Remove()
                        return true
                    end
                end
            elseif berries then
                self.inst.components.locomotor:GoToEntity(fire)
                if self.inst:GetDistanceSqToInst(fire) < 4 then
                    -- Cook the berries
                    local cooked = SpawnPrefab("berries_cooked")
                    if cooked then
                        self.inst.components.inventory:GiveItem(cooked)
                        berries:Remove()
                        return true
                    end
                end
            end
        end
        return false
    end
    
    function AICompanion:ShouldUpgradeWeapon(current_weapon)
        if not current_weapon then return true end
        -- Simple upgrade logic - replace wooden weapons with better ones
        return current_weapon.prefab == "spear" and self:FindItemInInventory("tentaclespike")
    end
    
    function AICompanion:ShouldUpgradeArmor(current_armor)
        if not current_armor then return true end
        -- Simple upgrade logic
        return current_armor.prefab == "armorgrass" and self:FindItemInInventory("armorwood")
    end
    
    function AICompanion:GetWeaponMaterials()
        -- Return nearest material needed for basic weapons
        return self:FindNearestResource("flint", 20) or self:FindNearestResource("twigs", 20)
    end
    
    return AICompanion
end

-- Create AI Companion function
local function CreateAICompanion(owner, character_prefab)
    character_prefab = character_prefab or AI_CHARACTER
    
    local companion = SpawnPrefab(character_prefab)
    if not companion then
        print("Failed to spawn AI companion:", character_prefab)
        return nil
    end
    
    -- Add AI component
    local AICompanion = AddAICompanionComponent()
    companion:AddComponent("ai_companion", AICompanion)
    
    -- Set up the AI companion
    local ai_comp = companion.components.ai_companion
    ai_comp:SetOwner(owner)
    ai_comp:SetState(AI_STATE.FOLLOWING)
    
    -- Make sure the companion doesn't starve immediately
    if companion.components.hunger then
        companion.components.hunger:SetMax(150)
        companion.components.hunger.current = 150
    end
    
    if companion.components.sanity then
        companion.components.sanity:SetMax(200)
        companion.components.sanity.current = 200
    end
    
    if companion.components.health then
        companion.components.health:SetMaxHealth(150)
        companion.components.health.current = 150
    end
    
    -- Give starting materials
    if companion.components.inventory then
        -- Starting materials as requested
        local cutgrass = SpawnPrefab("cutgrass")
        if cutgrass then
            cutgrass.components.stackable:SetStackSize(40)
            companion.components.inventory:GiveItem(cutgrass)
        end
        
        local twigs = SpawnPrefab("twigs")
        if twigs then
            twigs.components.stackable:SetStackSize(40)
            companion.components.inventory:GiveItem(twigs)
        end
        
        local flint = SpawnPrefab("flint")
        if flint then
            flint.components.stackable:SetStackSize(40)
            companion.components.inventory:GiveItem(flint)
        end
        
        local log = SpawnPrefab("log")
        if log then
            log.components.stackable:SetStackSize(20)
            companion.components.inventory:GiveItem(log)
        end
    end
    
    -- Set up death handling for revival
    companion:ListenForEvent("death", function()
        ai_comp.death_pos = companion:GetPosition()
        -- The companion will become a ghost and be handled by HandleGhostState
    end)
    
    -- Add to companions list
    table.insert(AI_COMPANION.companions, companion)
    
    -- Start AI thinking
    companion:DoPeriodicTask(1, function()
        if companion.components.ai_companion then
            companion.components.ai_companion:Think(1)
        end
    end)
    
    return companion
end

-- Console commands for managing AI companions
local function AddAICommands()
    -- Spawn AI companion command
    AddUserCommand("spawn_ai", {
        prettyname = "Spawn AI Companion",
        desc = "Spawns an AI companion to help you",
        handler = function(params)
            local player = UserToPlayer(params.userId)
            if player then
                local character = params.character or AI_CHARACTER
                local companion = CreateAICompanion(player, character)
                if companion then
                    player.components.talker:Say("AI companion spawned!")
                    return "AI companion created successfully"
                else
                    return "Failed to create AI companion"
                end
            end
        end,
        vote = false,
        localonly = true,
    })
    
    -- Remove all AI companions command
    AddUserCommand("remove_ai", {
        prettyname = "Remove AI Companions",
        desc = "Removes all AI companions",
        handler = function(params)
            local player = UserToPlayer(params.userId)
            if player then
                for i, companion in ipairs(AI_COMPANION.companions) do
                    if companion and companion:IsValid() then
                        companion:Remove()
                    end
                end
                AI_COMPANION.companions = {}
                player.components.talker:Say("AI companions removed!")
                return "All AI companions removed"
            end
        end,
        vote = false,
        localonly = true,
    })
    
    -- AI follow command
    AddUserCommand("ai_follow", {
        prettyname = "AI Follow",
        desc = "Make AI companions follow you",
        handler = function(params)
            local player = UserToPlayer(params.userId)
            if player then
                for i, companion in ipairs(AI_COMPANION.companions) do
                    if companion and companion:IsValid() and companion.components.ai_companion then
                        companion.components.ai_companion:SetOwner(player)
                        companion.components.ai_companion:SetState(AI_STATE.FOLLOWING)
                    end
                end
                player.components.talker:Say("AI companions now following!")
                return "AI companions set to follow"
            end
        end,
        vote = false,
        localonly = true,
    })
end

-- Auto spawn AI on player join if enabled
local function OnPlayerJoined(world, player)
    if AUTO_SPAWN and player and player:IsValid() then
        -- Wait a bit for the player to fully load
        player:DoTaskInTime(3, function()
            local companion = CreateAICompanion(player)
            if companion then
                player.components.talker:Say("Your AI companion has arrived!")
            end
        end)
    end
end

-- Initialize the mod
AddSimPostInit(function()
    -- Add console commands
    AddAICommands()
    
    -- Listen for player joined events
    if AUTO_SPAWN then
        TheWorld:ListenForEvent("ms_playerjoined", OnPlayerJoined)
    end
end)

print("AI Companion mod loaded successfully!")