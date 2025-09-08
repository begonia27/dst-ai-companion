name = "AI Companion"
description = "Adds an AI companion to keep you company in Don't Starve Together. The AI can gather resources, build structures, and help with survival tasks."
author = "Gearmate"
version = "1.0.0"

forumthread = ""
api_version = 10
dst_compatible = true
dont_starve_compatible = false
reign_of_giants_compatible = false
all_clients_require_mod = true
client_only_mod = false

icon_atlas = "modicon.xml"
icon = "modicon.tex"

configuration_options =
{
    {
        name = "ai_spawn",
        label = "Auto Spawn AI",
        options =
        {
            {description = "Yes", data = true},
            {description = "No", data = false},
        },
        default = true,
    },
    {
        name = "ai_character",
        label = "AI Character",
        options =
        {
            {description = "Wilson", data = "wilson"},
            {description = "Willow", data = "willow"},
            {description = "Wolfgang", data = "wolfgang"},
            {description = "Wendy", data = "wendy"},
            {description = "WX-78", data = "wx78"},
            {description = "Wickerbottom", data = "wickerbottom"},
            {description = "Woodie", data = "woodie"},
            {description = "Wes", data = "wes"},
            {description = "Maxwell", data = "maxwell"},
            {description = "Wigfrid", data = "wigfrid"},
            {description = "Webber", data = "webber"},
        },
        default = "wilson",
    },
    {
        name = "ai_intelligence",
        label = "AI Intelligence Level",
        options =
        {
            {description = "Basic", data = 1},
            {description = "Normal", data = 2},
            {description = "Advanced", data = 3},
        },
        default = 2,
    }
}