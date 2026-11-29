do
-- Retail includes Blood Drinker (+24) and the weapon's inherent Blood Thirst cantrips.
local blood_thirst = {[2598]=2, [2586]=4, [4661]=7, [6089]=10}
local function expected_damage(maximum, variance)
    return 0.9 * (maximum + maximum * (1 - variance)) / 2 + 0.1 * maximum * 2
end

local function melee_stats(item)
    local ints = item.int_properties or {}
    local maximum = ints["218103842"] or ints["44"]
    local floats = item.float_properties or {}
    local variance = floats["167772171"] or floats["22"]
    if not maximum or maximum < 0 or not variance or variance < 0 or variance > 1 then return end
    maximum = maximum + 24
    for _, spell in ipairs(item.inherent_spell_ids or {}) do maximum = maximum + (blood_thirst[spell] or 0) end
    return maximum, variance
end

local function prefer_iron(maximum, variance)
    return expected_damage(maximum + 1, variance) >= expected_damage(maximum, variance * 0.8)
end

function ilt_commands.tink_selected(snapshot, action)
    local item = snapshot.selection
    if item and item.id and not item.identified then
        local pending = ilt_commands.tink_pending
        if pending and pending.id == item.id then
            pending.action = action
            return
        end
        quests.identify_queue = quests.identify_queue or {}
        quests.next_identify = quests.next_identify or 0
        quests.identify_queue[#quests.identify_queue + 1] = item.id
        ilt_commands.tink_pending = {id=item.id, action=action, deadline=(snapshot.time or 0) + 30}
        return
    end
    ilt_commands.tink_pending = nil
    if action == "recommend" or action == "chance" or action == "imbue" then
        ilt_commands.weapon_salvage_chances(snapshot, action == "recommend", action == "imbue")
    elseif action == "plan" then
        ilt_commands.damage_plan(snapshot)
    elseif action == "missile" then
        ilt_commands.calcdamage(item)
    elseif item and item.id then
        ilt_commands.tinkcalc(item)
    else
        chat_line("Select a melee weapon")
    end
end

local attempt_factor = {1, 1.1, 1.3, 1.6, 2, 2.5, 3, 3.5, 4, 4.5}

local armor_materials = {[1]="Ceramic", [8]="Wool", [53]="Armoredillo Hide", [55]="Reedshark Hide",
    [58]="Bronze", [59]="Copper", [63]="Silver", [64]="Steel", [66]="Alabaster", [68]="Marble"}
local jewelry_materials = {[10]="Agate", [14]="Azurite", [17]="Bloodstone", [18]="Carnelian",
    [19]="Citrine", [25]="Hematite", [29]="Lavender Jade", [30]="Malachite",
    [36]="Red Jade", [37]="Rose Quartz", [40]="Smoky Quartz"}
local caster_materials = {[23]="Green Garnet", [33]="Opal", [57]="Brass"}
local weapon_materials = {[7]="Velvet", [57]="Brass", [61]="Iron", [67]="Granite", [74]="Mahogany", [75]="Oak"}
local material_modifiers = {[23]=12, [33]=11, [7]=11, [57]=11, [61]=12, [67]=11, [74]=12, [75]=10}

local defensive_materials = {[34]="Peridot", [49]="Yellow Topaz", [50]="Zircon"}
local imbue_materials = {[13]="Aquamarine", [15]="Black Garnet", [16]="Black Opal", [21]="Emerald",
    [22]="Fire Opal", [26]="Imperial Topaz", [27]="Jet", [35]="Red Garnet", [41]="Sunstone", [47]="White Sapphire"}
-- Ordinary salvage and its pre-filled variant share a recipe. Foolproof recipes differ.
local default_imbue = {[0]=16,[1]=26,[2]=15,[3]=26,[4]=47,[8]=13,[16]=35,[32]=21,[64]=27,[1024]=16}
local imbue_templates = {[21066]=34,[21088]=49,[21089]=50,[21037]=13,[29571]=13,[21039]=15,[29572]=15,[21040]=16,[29573]=16,
    [21048]=21,[29574]=21,[21049]=22,[29575]=22,[21054]=26,[29577]=26,[21056]=27,[29578]=27,
    [21069]=35,[29580]=35,[21079]=41,[29582]=41,[21086]=47,[30260]=47}

local foolproof_templates = {[30101]=34,[36634]=34,[30105]=49,[36635]=49,[30106]=50,[36636]=50,[30094]=13,[36619]=13,[30095]=15,[36620]=15,[30096]=16,[36621]=16,
    [30097]=21,[36622]=21,[30098]=22,[36623]=22,[30099]=26,[36624]=26,[30100]=27,[36625]=27,
    [30102]=35,[36626]=35,[30103]=41,[36627]=41,[30104]=47,[36628]=47}

local function salvage_chance(tool, workmanship, mod, attempt, effective)
    local multiplier = tool >= workmanship and 2 or 1
    local difficulty = math.floor((5*mod + workmanship*mod*2 - tool*multiplier*mod/5) * attempt_factor[attempt])
    return 100 / (1 + 2.718281828459045 ^ (0.03 * (difficulty - effective)))
end

local exclusions = {[1]="excludemeleeweapons", [256]="excludemissileweapons", [32768]="excludewandweapons"}

local damage_options = {{-1,"All"},{0,"Normal"},{1,"Slash"},{2,"Pierce"},{3,"Slash/Pierce"},{4,"Bludgeon"},
    {8,"Cold"},{16,"Fire"},{32,"Acid"},{64,"Electric"},{1024,"Nether"}}
local material_options = {0,13,15,16,21,22,26,27,35,41,47}
function ilt_commands.bulk_option(which, advance)
    local options = which == "damage" and damage_options or material_options
    local key = "bulk_" .. which .. "_index"
    local index = ilt_commands[key] or 1
    if advance then
        index = index % #options + 1
        ilt_commands[key] = index
        ilt_commands.bulk_scan, ilt_commands.bulk_review = nil, nil
    end
    local value = options[index]
    if which == "damage" then return value[2], value[1] end
    return imbue_materials[value] or "By damage type", value
end

function ilt_commands.bulk_imbue_plan(snapshot, refreshed)
    local _, damage_filter = ilt_commands.bulk_option("damage")
    local _, selected_material = ilt_commands.bulk_option("material")
    local unknown, rows = {}, {}
    local bags, used = {}, {}
    for _, bag in ipairs(snapshot.inventory or {}) do
        local material = imbue_templates[bag.wcid] or foolproof_templates[bag.wcid]
        if material and material == bag.material and bag.id and bag.type == 1073741824 and bag.structure == 100 then
            bags[material] = bags[material] or {}
            bags[material][#bags[material]+1] = bag
        end
    end
    local targets = {}
    for _, item in ipairs(snapshot.inventory or {}) do
        local exclusion = exclusions[item.type]
        if exclusion and item.id and not settings_get(settings.by_name["autotinker." .. exclusion]) then
            targets[#targets+1] = item
        end
    end
    table.sort(targets, function(a,b) return a.id < b.id end)
    local matched, pending = 0, 0
    for _, item in ipairs(targets) do
        local ints = item.int_properties or {}
        local profile_damage = ints["218103841"]
        local elemental_damage = ints["45"]
        if not item.identified then
            pending = pending + 1
            unknown[item.id] = true
        elseif (ints["105"] or 0) > 0 and (ints["179"] or 0) == 0 and
            (damage_filter == -1 or damage_filter == (item.damage_type or 0) or
             damage_filter == profile_damage or damage_filter == elemental_damage) then
            local attempt = (ints["171"] or 0) + 1
            local material = selected_material ~= 0 and selected_material or default_imbue[item.damage_type or 0]
            if item.type == 32768 and material == 41 then material = nil end
            local magic = material == 16 or material == 22 or material == 41
            local skill = (snapshot.skills or {})[magic and "30" or "28"]
            local best, chance, guaranteed
            for _, bag in ipairs(bags[material] or {}) do
                if attempt_factor[attempt] and not used[bag.id] then
                    if foolproof_templates[bag.wcid] then
                        if not guaranteed or bag.id < guaranteed.id then guaranteed = bag end
                    elseif skill and skill.current and (bag.workmanship or 0) > 0 then
                        local effective = skill.current + ((snapshot.char_ints or {})["326"] == 1 and 5 or 0)
                        local estimate = salvage_chance(bag.workmanship, ints["105"], 20, attempt, effective)/3
                            + 5*((snapshot.char_ints or {})["236"] or 0)
                        local qualifies = estimate >= 30 or (selected_material ~= 0 and estimate > 0)
                        if qualifies and (not best or bag.workmanship < best.workmanship or
                            (bag.workmanship == best.workmanship and bag.id < best.id)) then
                            best, chance = bag, estimate
                        end
                    end
                end
            end
            if not best then best, chance = guaranteed, 100 end
            if best then
                used[best.id], matched = true, matched+1
                local salvage = (foolproof_templates[best.wcid] and "Foolproof " or "") .. imbue_materials[material]
                local workmanship = best.workmanship and string.format(" (%.2f)",best.workmanship) or ""
                rows[matched] = {target=item.id, text=string.format("Tink %d | %s | %s%s | %.2f%% | 0x%08X",
                    attempt, item.name or "Weapon", salvage, workmanship, chance, best.id)}
                chat_line(string.format("%s (0x%08X): %s bag 0x%08X, %.2f%%", item.name or "Weapon", item.id, imbue_materials[material], best.id, chance))
            end
        end
    end
    if not refreshed then
        local scan = ilt_commands.bulk_scan or {}
        scan.ids = unknown
        ilt_commands.bulk_scan = pending > 0 and scan or nil
    end
    local previous = refreshed and ilt_commands.bulk_review
    ilt_commands.bulk_review = {rows=rows,pending=pending,page=math.min(previous and previous.page or 1,math.max(1,math.ceil(#rows/5)))}
    chat_line(string.format("Bulk imbue preview: %d matched, %d need appraisal", matched, pending))
end

function ilt_commands.bulk_appraise_tick(snapshot, now)
    local scan = ilt_commands.bulk_scan
    if not scan or not snapshot.inventory then return end
    local next_id, waiting
    for _,item in ipairs(snapshot.inventory) do
        local exclusion = exclusions[item.type]
        if scan.ids[item.id] and not item.identified and exclusion and
            not settings_get(settings.by_name["autotinker." .. exclusion]) then
            if item.id == scan.active then waiting = true
            elseif not next_id then next_id = item.id end
        end
    end
    if waiting then
        if now < scan.deadline then return end
        scan.ids[scan.active] = nil
    end
    if not next_id then
        ilt_commands.bulk_scan = nil
        ilt_commands.bulk_imbue_plan(snapshot,true)
        return
    end
    quests.identify_queue = quests.identify_queue or {}
    quests.next_identify = quests.next_identify or 0
    for _,id in ipairs(quests.identify_queue) do if id == next_id then return end end
    if #quests.identify_queue > 0 then return end
    quests.identify_queue[1] = next_id
    scan.active, scan.deadline = next_id, now+30
end

ilt_commands.jewelry_options = {10,14,17,18,19,25,29,30,36,37,40}
function ilt_commands.jewelry_target(item)
    local slot = item and (item.int_properties or {})["9"]
    return item and item.item_type == 8 and slot and slot ~= 67108864
end
function ilt_commands.jewelry_modifier(material)
    return (material == 10 or material == 14 or material == 40) and 20 or 25
end
local armor_plan_options = {64,58,59,63,66,1,8,53,55,68}
local function activation_allowed(ints, material)
    return ints["115"] ~= nil and ints["176"] == (material == 59 and 7 or 6)
end
local function armor_target(item)
    if not item then return false end
    local slot = (item.int_properties or {})["9"]
    return item.item_type == 2 or (item.item_type == 4 and (slot == 1 or slot == 32 or slot == 256))
end
local weapon_plan_options = {[1]={0,61,67,7,57,75}, [256]={0,74,57,75}, [32768]={23,33,57}}
local plan_choice = {}
function ilt_commands.weapon_plan_material(item, advance)
    local options = ilt_commands.jewelry_target(item) and ilt_commands.jewelry_options or armor_target(item) and armor_plan_options or item and weapon_plan_options[item.item_type]
    if not options then return end
    local index = plan_choice[item.item_type] or 1
    if advance and not ilt_commands.tink_attempt then
        index = index % #options + 1
        plan_choice[item.item_type] = index
        ilt_commands.damage_preview = nil
    end
    return options[index]
end

function ilt_commands.weapon_plan_label(item)
    local material = ilt_commands.weapon_plan_material(item)
    if material then return weapon_materials[material] or caster_materials[material] or armor_materials[material] or jewelry_materials[material] or "Best damage" end
end

function ilt_commands.damage_plan(snapshot, apply_id, sequence)
    local preview = ilt_commands.damage_preview
    ilt_commands.damage_preview = nil
    if ilt_commands.tink_attempt then chat_line("Waiting for the previous tinker result") return end
    if apply_id and (not preview or preview.control ~= apply_id) then return end
    local item = snapshot.selection
    local choice = ilt_commands.weapon_plan_material(item)
    if choice == nil then chat_line("Select a weapon, casting implement, jewelry, or armor") return end
    if apply_id and (item.id ~= preview.target or not item.identified) then return end
    local ints = item.int_properties or {}
    local workmanship = ints["105"]
    local armor = armor_target(item)
    if armor and (ints["28"] or 0) <= 0 then chat_line("Selected item requires a positive armor level") return end
    if choice == 64 and (ints["36"] or 0) >= 9999 then chat_line("Steel requires enchantable armor") return end
    local jewelry = ilt_commands.jewelry_target(item)
    if jewelry and (ints["179"] or 0) ~= 0 then chat_line("Selected jewelry already has an imbue") return end
    local names = jewelry and jewelry_materials or armor and armor_materials or item.item_type == 32768 and caster_materials or weapon_materials
    local activation = choice == 59 or choice == 63
    if activation and not activation_allowed(ints, choice) then
        chat_line(choice == 59 and "Copper requires a Missile Defense activation requirement" or "Silver requires a Melee Defense activation requirement")
        return
    end
    local magic = jewelry or choice == 23 or choice == 33
    local skill = (snapshot.skills or {})[activation and "18" or armor and "29" or magic and "30" or "28"]
    if not workmanship or workmanship < 1 or not skill or not skill.current then
        chat_line(jewelry and "Jewelry appraisal and magic item tinkering skill required" or activation and "Armor appraisal and item tinkering skill required" or armor and "Armor appraisal and armor tinkering skill required" or magic and "Caster appraisal and magic item tinkering skill required" or "Weapon appraisal and weapon tinkering skill required")
        return
    end
    local maximum, variance = melee_stats(item)
    if choice == 0 and item.item_type == 1 and not maximum then chat_line("Weapon damage appraisal unavailable") return end
    local effective = skill.current + ((snapshot.char_ints or {})["326"] == 1 and 5 or 0)
    local minimum = settings_get(settings.by_name["autotinker.minpercentage"])
    local limit = math.min(10, settings_get(settings.by_name["autotinker.maxtinks"]))
    local first = (ints["171"] or 0) + 1
    if first > limit then chat_line("Configured maximum tinker count reached") return end
    if activation or jewelry then limit = first end
    local used = {}
    for attempt = first, limit do
        local material = choice
        if choice == 0 then material = item.item_type == 1 and (prefer_iron(maximum, variance) and 61 or 67) or 74 end
        local modifier = jewelry and ilt_commands.jewelry_modifier(material) or activation and 20 or armor and (material == 64 and 12 or 11) or material_modifiers[material]
        local best, best_chance
        for _, bag in ipairs(snapshot.inventory or {}) do
            if bag.material == material and bag.id and not used[bag.id] and bag.type == 1073741824 and
                bag.structure == 100 and bag.workmanship and bag.workmanship > 0 then
                local chance = salvage_chance(bag.workmanship, workmanship, modifier, attempt, effective)
                if chance > minimum and (not best or bag.workmanship < best.workmanship) then best, best_chance = bag, chance end
            end
        end
        if not best then
            chat_line(string.format("Plan stops at tinker %d: no unused %s bag exceeds %.2f%%", attempt, names[material], minimum))
            return
        end
        if attempt == first then
            local control = string.format("ub_tink_apply_%X_%X_%d", item.id, best.id, attempt)
            if apply_id then
                if control ~= apply_id or best_chance < preview.chance then chat_line("Tinker plan changed. Preview it again.") return end
                local owned = false
                for _, row in ipairs(snapshot.inventory or {}) do
                    if row.id == item.id then owned = true break end
                end
                if not owned then chat_line("Select an item in your inventory") return end
                if #ilt_commands.actions > 0 then chat_line("Another action is pending. Preview the tinker again.") return end
                ilt_commands.tink_attempt = {target=item.id,bag=best.id,count=attempt,material=names[material],armor=armor,deadline=(snapshot.time or 0)+30,sequence=sequence}
                ilt_commands.queue_inventory({action="apply_item",item=best.id,target=item.id})
                return
            end
            ilt_commands.damage_preview = {control=control,target=item.id,chance=best_chance,steps={},
                label=string.format("Apply %s to %s (%.2f%%)", names[material], item.name or "weapon", best_chance)}
        end
        ilt_commands.damage_preview.steps[attempt] = {target=item.id,bag=best.id,material=names[material],chance=best_chance,
            text=string.format("Tinker %d: %s bag 0x%08X (%.2f%%)", attempt, names[material], best.id, best_chance),
            control=string.format("ub_tink_apply_%X_%X_%d", item.id, best.id, attempt)}
        used[best.id] = true
        chat_line(string.format("Tinker %d: %s bag 0x%08X, %.2f%% success", attempt, names[material], best.id, best_chance))
        if choice == 0 then
            if material == 61 then maximum = maximum + 1 elseif material == 67 then variance = variance * 0.8 end
        end
    end
end

function ilt_commands.getjob(snapshot)
    local pending, plan = ilt_commands.tink_attempt, ilt_commands.damage_preview
    local target = pending and pending.target or plan and plan.target
    if not target then return end
    local names = {}
    for _, item in ipairs(snapshot.inventory or {}) do
        if item.id then names[item.id] = item.name end
    end
    chat_line("Target item: " .. (names[target] or tostring(target)))
    local function show(bag, material)
        chat_line("salvage: " .. (names[bag] or material or tostring(bag)) .. " " .. bag)
    end
    if pending then show(pending.bag, pending.material) end
    if plan and plan.target == target then
        for attempt = 1, 10 do
            local step = plan.steps and plan.steps[attempt]
            if step and step.bag and (not pending or attempt > pending.count) then show(step.bag, step.material) end
        end
    end
end

function ilt_commands.check_tink_result(snapshot, now, lines)
    local pending = ilt_commands.tink_attempt
    if not pending then return end
    local character = snapshot.character_name
    if character and character ~= "" then
        local prefix = character .. " fails to apply the " .. pending.material .. " "
        local suffix = ". The target is destroyed."
        for _,line in ipairs(lines) do
            if starts_with(line, prefix) and string.sub(line, -#suffix) == suffix and string.findplain(line, ") to the ") then
                pending.failure_seen = true
                pending.sequence = nil
            end
        end
    end
    if pending.failure_seen and snapshot.inventory then
        local present = false
        for _,row in ipairs(snapshot.inventory) do
            if row.id == pending.target or row.id == pending.bag then present = true break end
        end
        if not present then
            ilt_commands.tink_attempt = nil
            chat_line(string.format("Tinker %d failed. The %s was destroyed.", pending.count, pending.armor and "armor" or "weapon"))
            return
        end
    end
    if now >= pending.deadline then
        ilt_commands.tink_attempt = nil
        chat_line("Tinker outcome unconfirmed. Check the item before planning again.")
        return
    end
    local item = snapshot.selection
    if not item or item.id ~= pending.target then
        pending.sequence = nil
        return
    end
    if not snapshot.inventory then return end
    local owned = false
    for _,row in ipairs(snapshot.inventory) do
        if row.id == pending.bag then return end
        if row.id == pending.target then owned = true end
    end
    if not owned then return end
    if item.identified and (item.int_properties or {})["171"] == pending.count then
        ilt_commands.tink_attempt = nil
        chat_line(string.format("Appraisal confirms tinker %d on %s", pending.count, item.name or "weapon"))
        local next_step = pending.sequence and pending.sequence[pending.count+1]
        if next_step then
            ilt_commands.damage_preview = next_step
            ilt_commands.damage_plan(snapshot, next_step.control, pending.sequence)
        elseif pending.sequence then
            chat_line("Weapon tinker plan complete")
        else
            ilt_commands.damage_plan(snapshot)
        end
    elseif not pending.requested then
        quests.identify_queue = quests.identify_queue or {}
        quests.next_identify = quests.next_identify or 0
        quests.identify_queue[#quests.identify_queue+1] = pending.target
        pending.requested = true
    end
end

function ilt_commands.weapon_salvage_chances(snapshot, recommend, imbue)
    local item = snapshot.selection
    local ints = item and item.int_properties or {}
    local slot = ints["9"]
    local armor = armor_target(item)
    local caster = item and item.item_type == 32768
    local jewelry = ilt_commands.jewelry_target(item)
    local defensive = imbue and (ints["28"] or 0) > 0
    if not item or (not defensive and not jewelry and not armor and not caster and item.item_type ~= 1 and item.item_type ~= 256) then
        chat_line("Select a weapon, casting implement, jewelry, armor, or armored headwear, handwear or footwear")
        return
    end
    if imbue and not defensive and (armor or jewelry) then chat_line("Select a weapon, casting implement, or item with a positive armor level") return end
    if jewelry and (ints["179"] or 0) ~= 0 then chat_line("Selected jewelry already has an imbue") return end
    if imbue and (ints["179"] or 0) ~= 0 then chat_line("Selected item already has an imbue") return end
    local workmanship = ints["105"]
    local skills = snapshot.skills or {}
    local skill = skills[defensive and "29" or jewelry and "30" or armor and "29" or "28"]
    local magic_skill = not defensive and (caster or imbue) and skills["30"]
    local item_skill = armor and not imbue and skills["18"]
    if not item.identified or (workmanship or 0) < 1 or not ((skill and skill.current) or (item_skill and item_skill.current) or (magic_skill and magic_skill.current)) then
        chat_line(defensive and "Armor appraisal and armor tinkering skill required" or jewelry and "Jewelry appraisal and magic item tinkering skill required" or caster and "Caster appraisal and a relevant tinkering skill required" or armor and "Armor appraisal and a relevant tinkering skill required" or "Weapon appraisal and weapon tinkering skill required")
        return
    end
    if armor and (ints["28"] or 0) <= 0 then
        chat_line("Selected item requires a positive armor level")
        return
    end
    local attempt = (ints["171"] or 0) + 1
    if not attempt_factor[attempt] then chat_line("No tinkers remaining") return end
    local bonus = (snapshot.char_ints or {})["326"] == 1 and 5 or 0
    if recommend and attempt > settings_get(settings.by_name["autotinker.maxtinks"]) then
        chat_line("Configured maximum tinker count reached")
        return
    end
    local minimum = settings_get(settings.by_name["autotinker.minpercentage"])
    local damage_type = ints["45"] or 0
    if not caster then damage_type = ints["218103841"] or damage_type end
    local preferred_material = imbue and not defensive and default_imbue[damage_type]
    local preferred_bag
    local choices, foolproof = {}, {}
    for _, bag in ipairs(snapshot.inventory or {}) do
        local material, tool = bag.material, bag.workmanship
        local suitable = material == 75 or material == 57 or
            (item.item_type == 256 and material == 74) or
            (item.item_type == 1 and (material == 7 or material == 61 or material == 67))
        if armor then suitable = armor_materials[material] and (material ~= 64 or (ints["36"] or 0) < 9999) end
        local bag_skill = skill
        if jewelry then suitable = jewelry_materials[material] ~= nil end
        if caster then
            suitable = caster_materials[material] ~= nil
            if material ~= 57 then bag_skill = magic_skill end
        end
        local activation_tink = material == 59 or material == 63
        if activation_tink then
            bag_skill = item_skill
            suitable = armor and activation_allowed(ints, material)
        end
        if imbue then
            local eligible = imbue_materials[material] and (not caster or material ~= 41)
            if defensive then eligible = defensive_materials[material] end
            if eligible and foolproof_templates[bag.wcid] == material and bag.type == 1073741824 and bag.structure == 100 and bag.id then
                foolproof[material] = foolproof[material] or bag.id
            end
            suitable = eligible and imbue_templates[bag.wcid] == material
            bag_skill = skills[defensive and "29" or "28"]
            if material == 16 or material == 22 or material == 41 then bag_skill = magic_skill end
        end
        if suitable and bag_skill and bag_skill.current and bag.type == 1073741824 and bag.structure == 100 and tool and tool > 0 then
            local mod = armor and (material == 64 and 12 or 11) or material_modifiers[material]
            if jewelry then mod = ilt_commands.jewelry_modifier(material) end
            if activation_tink or imbue then mod = 20 end
            local effective = bag_skill.current + bonus
            local chance = salvage_chance(tool, workmanship, mod, attempt, effective)
            if imbue then chance = chance / 3 + 5 * ((snapshot.char_ints or {})["236"] or 0) end
            if material == preferred_material and bag.id and chance >= 30 and
                (not preferred_bag or tool < preferred_bag.workmanship) then
                preferred_bag = {id=bag.id,workmanship=tool,chance=chance}
            end
            local prior = choices[material]
            if recommend then
                if bag.id and chance > minimum and (not prior or tool < prior.workmanship) then
                    choices[material] = {id=bag.id, workmanship=tool, chance=chance}
                end
            elseif not prior or tool > prior.workmanship then
                choices[material] = {workmanship=tool, chance=chance}
            end
        end
    end
    local names = defensive and defensive_materials or imbue and imbue_materials or jewelry and jewelry_materials or caster and caster_materials or armor and armor_materials or weapon_materials
    if preferred_material then
        local label = imbue_materials[preferred_material]
        if preferred_bag then
            chat_line(string.format("Damage-type imbue: %s bag 0x%08X, %.2f%% success", label, preferred_bag.id, preferred_bag.chance))
        elseif foolproof[preferred_material] then
            chat_line(string.format("Damage-type imbue: Foolproof %s bag 0x%08X, 100.00%% success", label, foolproof[preferred_material]))
        else
            chat_line("Damage-type imbue: " .. label .. " (no full bag at or above 30% success)")
        end
    end
    if recommend and item.item_type == 1 then
        local maximum, variance = melee_stats(item)
        if maximum then
            local material = prefer_iron(maximum, variance) and 61 or 67
            local bag = choices[material]
            if bag then
                chat_line(string.format("Best damage next tink: %s bag 0x%08X", names[material], bag.id))
            else
                chat_line("Best damage next tink: " .. names[material] .. " (no qualifying bag)")
            end
        end
    end
    local found = false
    for _, material in ipairs(defensive and {34,49,50} or imbue and {13,15,16,21,22,26,27,35,41,47} or jewelry and ilt_commands.jewelry_options or caster and {23,33,57} or armor and {1,8,53,55,58,59,63,64,66,68} or {7,57,61,67,74,75}) do
        if foolproof[material] then
            chat_line(string.format("%s, tinker %d: Foolproof %s bag 0x%08X, 100.00%% success", item.name, attempt, names[material], foolproof[material]))
            found = true
        end
        local bag = choices[material]
        if bag then
            local label = names[material]
            if recommend then label = string.format("%s bag 0x%08X",label,bag.id) end
            chat_line(string.format("%s, tinker %d: %s workmanship %.2f, %.2f%% success", item.name, attempt, label, bag.workmanship, bag.chance))
            found = true
        end
    end
    if recommend and not found then chat_line(string.format("No full salvage bag exceeds %.2f%% success",minimum)) return end
    if not found then chat_line("No suitable full salvage bags with known workmanship") end
end

function ilt_commands.calcdamage(item)
    if not item then chat_line("Nothing selected") return end
    if not item.identified then chat_line("Examine the selected weapon first") return end
    if item.item_type ~= 256 then chat_line("Calc Damage requires a missile weapon") return end
    local ints, floats = item.int_properties or {}, item.float_properties or {}
    local damage = ints["218103842"] or ints["44"] or 0
    local modifier = floats["167772174"] or floats["63"]
    if not modifier or damage < 0 then chat_line("Weapon damage appraisal unavailable") return end
    local scaled = modifier * 100
    local rounded = math.floor(scaled)
    if scaled - rounded > 0.5 or (scaled - rounded == 0.5 and rounded % 2 == 1) then rounded = rounded + 1 end
    modifier = rounded / 100
    local bonus = 0
    for _, spell in ipairs(item.inherent_spell_ids or {}) do bonus = bonus + (blood_thirst[spell] or 0) end
    local elemental = ints["204"] or 0
    local reserved = (ints["179"] or 0) > 0 and 0 or 1
    local tinkers = math.max(0, 10 - (ints["171"] or 0) - reserved)
    local result = (damage + bonus + elemental) * (modifier - 1 + 0.04 * tinkers)
    chat_line(string.format("%s: (%d damage + %d cantrip + %d elemental) x (%.2f + %.2f from %d mahogany)", item.name, damage, bonus, elemental, modifier - 1, 0.04 * tinkers, tinkers))
    chat_line(string.format("Calculated (after tinks): %.2f", result))
end

function ilt_commands.tinkcalc(item)
    if item.item_type ~= 1 then
        chat_line("Tinkcalc requires a melee weapon")
        return
    end
    local maximum, variance = melee_stats(item)
    if not maximum then chat_line("Weapon damage appraisal unavailable") return end
    local granite, iron = 0, 0
    for i = ((item.int_properties or {})["171"] or 0) + 1, 10 do
        if prefer_iron(maximum, variance) then
            maximum, iron = maximum + 1, iron + 1
        else
            variance, granite = variance * 0.8, granite + 1
        end
    end
    chat_line(string.format("%s: Estimated damage %.2f, %d granite, %d iron", item.name, expected_damage(maximum, variance), granite, iron))
end
end
