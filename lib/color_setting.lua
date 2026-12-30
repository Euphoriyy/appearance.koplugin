local Blitbuffer = require("ffi/blitbuffer")
local ColorWheelWidget = require("widgets/colorwheelwidget")
local FileManager = require("apps/filemanager/filemanager")
local ReaderUI = require("apps/reader/readerui")
local Screen = require("device").screen
local Setting = require("lib/setting")
local UIManager = require("ui/uimanager")
local common = require("lib/common")

local ColorSetting = {}
ColorSetting.__index = ColorSetting

local function wrap_after(class, method_name, callback)
    local original = class[method_name]
    class[method_name] = function(self, ...)
        if original then
            original(self, ...)
        end
        callback(self, ...)
    end
end

function ColorSetting:new(opts)
    assert(opts.prefix, "ColorSetting requires a setting prefix")

    local self = setmetatable({}, ColorSetting)
    self.color_field = opts.color_field or "color"
    self.doc_css_inversion = opts.doc_css_inversion
    self.fallback_night_hex = opts.fallback_night_hex
    self.uppercase = opts.uppercase
    self._on_recompute = opts.on_recompute

    self.hex_setting = Setting(opts.prefix .. "_color_hex", opts.default_hex)
    self.invert_setting = Setting(opts.prefix .. "_color_inverted", true)
    self.alt_night_setting = Setting(opts.prefix .. "_color_alt_night", false)
    self.night_hex_setting = Setting(opts.prefix .. "_color_night_hex", opts.default_night_hex)

    self.hex = self.hex_setting.get()
    self.night_hex = self.night_hex_setting.get()
    self.alt_night_color = self.alt_night_setting.get()
    self.invert_in_night_mode = self.invert_setting.get()
    self.last_hex = nil
    self.computed_hex = nil
    self[self.color_field] = nil

    for key, value in pairs(opts.extra_cache or {}) do
        self[key] = value
    end

    self:recompute()
    return self
end

function ColorSetting:calculate_hex(is_doc_css, doc)
    local hex
    if Screen.night_mode and self.alt_night_color then
        hex = self.night_hex or self.fallback_night_hex
    else
        hex = self.hex
    end
    if not hex then return nil end

    if Screen.night_mode then
        if self.alt_night_color or not self.invert_in_night_mode then
            hex = common.invertColor(hex)
        end
        -- Invert again if the reflowable document is inverting colors itself
        if self.doc_css_inversion and is_doc_css
            and common.isColorInversionActive(doc) and not common.isGrayscale(hex)
        then
            hex = common.invertColor(hex)
        end
    end
    return hex
end

function ColorSetting:recompute(is_doc_css, doc)
    local hex = self:calculate_hex(is_doc_css, doc)
    self.computed_hex = hex
    if hex ~= self.last_hex then
        self.last_hex = hex
        self[self.color_field] = hex and Blitbuffer.colorFromString(hex) or nil
    end
    if self._on_recompute then
        self._on_recompute(self)
    end
end

function ColorSetting:get_hex()
    if Screen.night_mode and self.alt_night_color then
        return self.night_hex_setting.get()
    else
        return self.hex_setting.get()
    end
end

function ColorSetting:set_hex(hex)
    if self.uppercase and hex then
        hex = string.upper(hex)
    end
    if Screen.night_mode and self.alt_night_color then
        self.night_hex_setting.set(hex)
        self.night_hex = hex
    else
        self.hex_setting.set(hex)
        self.hex = hex
    end
    self:recompute()
end

function ColorSetting:refresh_from_settings()
    self.hex = self.hex_setting.get()
    self.night_hex = self.night_hex_setting.get()
    self.alt_night_color = self.alt_night_setting.get()
    self.invert_in_night_mode = self.invert_setting.get()
    self:recompute()
end

function ColorSetting:toggle_alt_night(on_night_change)
    self.alt_night_setting.toggle()
    self.alt_night_color = self.alt_night_setting.get()
    self:recompute()
    if Screen.night_mode and on_night_change then
        on_night_change()
    end
end

function ColorSetting:toggle_invert_in_night(on_night_change)
    self.invert_setting.toggle()
    self.invert_in_night_mode = self.invert_setting.get()
    self:recompute()
    if Screen.night_mode and on_night_change then
        on_night_change()
    end
end

function ColorSetting:make_picker_callback(opts)
    opts = opts or {}
    return function(touchmenu_instance)
        local h, s, v = common.hexToHSV(self:get_hex() or opts.fallback)
        local wheel = ColorWheelWidget:new({
            title_text = opts.title,
            hue = h,
            saturation = s,
            value = v,
            invert_in_night_mode = self.alt_night_setting.get() or not self.invert_setting.get(),
            callback = function(hex)
                if opts.set then
                    opts.set(hex)
                else
                    self:set_hex(hex)
                end
                if opts.on_change then
                    opts.on_change()
                end
                if touchmenu_instance then
                    touchmenu_instance:updateItems()
                end
                UIManager:setDirty(nil, "ui")
            end,
            cancel_callback = function()
                UIManager:setDirty(nil, "ui")
            end,
        })
        UIManager:show(wheel)
    end
end

function ColorSetting:install_hooks(opts)
    opts = opts or {}
    local function recompute()
        self:recompute()
    end
    local function apply_theme()
        self:refresh_from_settings()
        if opts.on_apply then
            opts.on_apply()
        end
    end

    wrap_after(FileManager, "onRecomputeAllColors", recompute)
    wrap_after(ReaderUI, "onRecomputeAllColors", recompute)
    wrap_after(FileManager, "onApplyTheme", apply_theme)
    wrap_after(ReaderUI, "onApplyTheme", apply_theme)
end

return ColorSetting
