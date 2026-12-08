local can_run = require(GetScriptDirectory() .. "/meepo_test_solo")
local think = require(GetScriptDirectory() .. "/meepo_test_brain")("lina")
function Think()
    if can_run() then think() end
end
