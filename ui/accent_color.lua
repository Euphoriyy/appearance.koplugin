local ColorSetting = require("lib/color_setting")
local Setting = require("lib/setting")
local nf_icons = require("lib/nf_icons")

local TintIcons = Setting("ui_accent_tint_icons", false) -- Whether icons should be tinted with the accent color

--------------------------------------------
-- Lazy Loading
--------------------------------------------

local ui_bgcolor

local function reloadIcons()
    ui_bgcolor = ui_bgcolor or require("ui/background_color")
    return ui_bgcolor.reloadIcons()
end

-- Cache
local cached = ColorSetting:new({
    prefix = "ui_accent",
    default_hex = nil,
    default_night_hex = nil,
    color_field = "accent_color",
    extra_cache = {
        tint_icons = TintIcons.get(),
    },
})

local function on_color_change()
    if cached.tint_icons then
        reloadIcons()
    end
end

local function setAccentColor(hex)
    cached:set_hex(hex)
    on_color_change()
end

local function getAccentColor()
    return cached:get_hex()
end

-- Menus
local _ = require("gettext")
local T = require("ffi/util").template

local function accent_color_menu()
    return {
        text_func = function()
            return T(nf_icons.label(nf_icons.CREATION, _("Accent color: %1")), getAccentColor() or "default")
        end,
        sub_item_table = {
            {
                text_func = function()
                    return T(_("Accent color: %1"), getAccentColor() or "default")
                end,
                keep_menu_open = true,
                callback = cached:make_picker_callback({
                    title = _("Pick accent color"),
                    fallback = "#AAAAAA",
                    set = setAccentColor,
                }),
            },
            {
                text = _("Reset color"),
                enabled_func = function() return getAccentColor() ~= nil end,
                keep_menu_open = true,
                callback = function(touchmenu_instance)
                    setAccentColor(nil)
                    if touchmenu_instance then
                        touchmenu_instance:updateItems()
                    end
                end,
                separator = true,
            },
            {
                text = _("Alternative night mode color"),
                checked_func = cached.alt_night_setting.get,
                callback = function()
                    cached:toggle_alt_night(on_color_change)
                end,
            },
            {
                text = _("Invert color in night mode"),
                enabled_func = function() return not cached.alt_night_setting.get() end,
                checked_func = cached.invert_setting.get,
                callback = function()
                    cached:toggle_invert_in_night(on_color_change)
                end,
                separator = true,
            },
            {
                text = _("Tint icons"),
                checked_func = TintIcons.get,
                callback = function()
                    TintIcons.toggle()
                    cached.tint_icons = TintIcons.get()
                    reloadIcons()
                end,
            },
        },
    }
end

cached:install_hooks({ on_apply = on_color_change })

return {
    menu = accent_color_menu,
    accent_color = function() return cached.accent_color end,
    accent_hex = function() return cached:calculate_hex() end,
    tint_icons = function() return cached.tint_icons end,
}
