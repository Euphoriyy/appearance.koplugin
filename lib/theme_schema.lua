local Setting = require("lib/setting")
local theme_list = require("lib/theme_list")

local ThemeSchema = {}

ThemeSchema.SCOPES = {
    UI = "ui",
    BOOK = "book",
    BOTH = "both",
}

ThemeSchema.MODES = {
    DAY = "day",
    NIGHT = "night",
}

local function day_night_definition(scope, field, defaults)
    local prefix = scope .. "_" .. field
    return {
        day = {
            setting = Setting(prefix .. "_color_hex", defaults.day),
        },
        night = {
            alt = Setting(prefix .. "_color_alt_night", false),
            setting = Setting(prefix .. "_color_night_hex", defaults.night),
        },
    }
end

-- Map each palette field in a theme to its persisted color settings.
-- Night targets enable the alternative-night setting and write the night hex.
local ui_background = day_night_definition("ui", "background", { day = "#FFFFFF", night = "#000000" })

ThemeSchema.fields = {
    {
        key = "bg",
        scopes = {
            ui = ui_background,
            book = day_night_definition("book", "background", { day = "#FFFFFF", night = "#000000" }),
        },
    },
    {
        key = "fg",
        scopes = {
            ui = day_night_definition("ui", "font", { day = "#000000", night = "#FFFFFF" }),
            book = day_night_definition("book", "font", { day = "#000000", night = "#FFFFFF" }),
        },
    },
    {
        key = "accent",
        scopes = {
            ui = day_night_definition("ui", "accent", { day = nil, night = nil }),
        },
    },
    {
        key = "link",
        scopes = {
            book = day_night_definition("book", "link", { day = nil, night = nil }),
        },
    },
}

ThemeSchema.ui_background = {
    inverted = Setting("ui_background_color_inverted", true),
    alt_night = ui_background.night.alt,
}

ThemeSchema.theme_lists = {
    day = Setting("ui_themes_day", theme_list.DEFAULT_DAY_THEMES),
    night = Setting("ui_themes_night", theme_list.DEFAULT_NIGHT_THEMES),
}

ThemeSchema.current_theme = {
    ui = {
        day = Setting("ui_themes_current_day", theme_list.DEFAULT_DAY_THEME),
        night = Setting("ui_themes_current_night", theme_list.DEFAULT_NIGHT_THEME),
    },
    book = {
        day = Setting("book_themes_current_day", theme_list.DEFAULT_DAY_THEME),
        night = Setting("book_themes_current_night", theme_list.DEFAULT_NIGHT_THEME),
    },
}

ThemeSchema.ui_icon_inversion = {
    day = Setting("ui_background_color_invert_icons_day", false),
    night = Setting("ui_background_color_invert_icons_night", true),
}

return ThemeSchema
