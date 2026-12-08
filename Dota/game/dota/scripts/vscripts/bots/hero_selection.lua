local select_meepo_test_roster = require(GetScriptDirectory() .. "/meepo_test_selection")

function Think()
    if GetGameMode() == 1 then
        select_meepo_test_roster()
    end
end

local test_bot_names = require(GetScriptDirectory() .. "/meepo_test_names")
function GetBotNames(team)
    local mode = GetGameMode()
    if type(mode) == "number" and mode > 0 and mode ~= 1 then return {} end
    if team ~= TEAM_RADIANT and team ~= TEAM_DIRE then team = GetTeam() end
    return test_bot_names(team)
end
