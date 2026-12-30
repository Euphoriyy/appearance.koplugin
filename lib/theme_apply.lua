local Event = require("ui/event")
local ThemeSchema = require("lib/theme_schema")
local UIManager = require("ui/uimanager")

local ThemeApply = {}

local function scopes_for(scope)
    if scope == ThemeSchema.SCOPES.BOTH then
        return { ThemeSchema.SCOPES.UI, ThemeSchema.SCOPES.BOOK }
    end
    return { scope }
end

local function apply_icon_inversion(theme, night)
    local setting = ThemeSchema.ui_icon_inversion[night and ThemeSchema.MODES.NIGHT or ThemeSchema.MODES.DAY]
    if night then
        if theme.night then
            setting.set(setting.default)
        else
            setting.set(false)
        end
    else
        if theme.night then
            setting.set(true)
        else
            setting.set(setting.default)
        end
    end
end

-- Apply a theme to the selected scope (UI, Book, or Both) and target mode.
-- This is the single write/broadcast path used by every theme-selection UI.
function ThemeApply.apply(theme, scope, night, opts)
    local mode = night and ThemeSchema.MODES.NIGHT or ThemeSchema.MODES.DAY
    local scopes = scopes_for(scope)

    for _, target_scope in ipairs(scopes) do
        ThemeSchema.current_theme[target_scope][mode].set(theme)

        for _, field in ipairs(ThemeSchema.fields) do
            local defs = field.scopes[target_scope]
            if defs then
                local def = defs[mode]
                if def.alt then
                    def.alt.set(true)
                end
                def.setting.set(theme[field.key])
            end
        end
    end

    for _, target_scope in ipairs(scopes) do
        if target_scope == ThemeSchema.SCOPES.UI then
            apply_icon_inversion(theme, night)
        end
    end

    if not (opts and opts.broadcast == false) then
        UIManager:broadcastEvent(Event:new("ApplyTheme"))
    end
end

return ThemeApply
