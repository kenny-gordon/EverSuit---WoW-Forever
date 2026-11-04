local _, EC = ...
local S = {}
EC.Specialization = S

local function Index(value)
    if not EC.IsSecret(value) and type(value) == "number" and value > 0
        and value < math.huge and value % 1 == 0 then return value end
end

local function TalentGroup()
    return GetActiveTalentGroup and Index(GetActiveTalentGroup())
end

local function UseTalentGroups()
    local count = GetNumTalentGroups and Index(GetNumTalentGroups())
    return count and count > 1
end

function S:Active()
    -- Some custom clients expose modern APIs alongside two independent talent groups.
    local group
    if UseTalentGroups() then
        group = TalentGroup()
        if group then return "talent:" .. group, "Talent group " .. group end
        return
    end
    local index = GetSpecialization and Index(GetSpecialization())
    if index and GetSpecializationInfo then
        local id, name = GetSpecializationInfo(index)
        if Index(id) then return "spec:" .. id, EC.SafeString(name, "Specialization " .. index) end
    end
    group = TalentGroup()
    if group then return "talent:" .. group, "Talent group " .. group end
end

function S:Choices()
    local choices = {}
    if not UseTalentGroups() and GetNumSpecializations and GetSpecializationInfo then
        local count = Index(GetNumSpecializations()) or 0
        for i = 1, count do
            local id, name = GetSpecializationInfo(i)
            if Index(id) then
                choices[#choices + 1] = { value = "spec:" .. id, label = EC.SafeString(name, "Specialization " .. i) }
            end
        end
    end
    if #choices == 0 and TalentGroup() then
        local count = (GetNumTalentGroups and Index(GetNumTalentGroups())) or 2
        for i = 1, count do
            choices[#choices + 1] = { value = "talent:" .. i, label = "Talent group " .. i }
        end
    end
    local key, label = self:Active()
    local found = false
    for _, choice in ipairs(choices) do if choice.value == key then found = true; break end end
    if key and not found then choices[#choices + 1] = { value = key, label = label } end
    return choices
end

local function Refresh(_, unit)
    if unit and unit ~= "player" then return end
    local key, label = S:Active()
    if key and (key ~= S.key or label ~= S.label) then
        S.key, S.label = key, label
        EC:Fire("EverCore_SpecializationChanged", key, label)
    end
end

for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_SPECIALIZATION_CHANGED",
    "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE" }) do
    EC:On(event, function(_, unit)
        Refresh(nil, event == "PLAYER_SPECIALIZATION_CHANGED" and unit or nil)
    end)
end
