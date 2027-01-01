local ColorSetting = require("lib/color_setting")
local Dispatcher = require("dispatcher")
local FileManager = require("apps/filemanager/filemanager")
local FootnoteWidget = require("ui/widget/footnotewidget")
local ReaderStyleTweak = require("apps/reader/modules/readerstyletweak")
local ReaderUI = require("apps/reader/readerui")
local Setting = require("lib/setting")
local common = require("lib/common")
local nf_icons = require("lib/nf_icons")
local util = require("util")

local FixedFontColor = Setting("book_font_color_fixed", true)

-- Cache
local fg_cached = ColorSetting:new({
    prefix = "book_font",
    default_hex = "#000000",
    default_night_hex = "#FFFFFF",
    color_field = "fgcolor",
    doc_css_inversion = true,
    extra_cache = {
        set_fixed_color = FixedFontColor.get(),
    },
})

local function getFontColor()
    return fg_cached:get_hex()
end

-- Menus
local _ = require("gettext")
local T = require("ffi/util").template

local function font_color_menu()
    return {
        text_func = function()
            return T(nf_icons.label(nf_icons.BORDER_COLOR, _("Font color: %1")), getFontColor())
        end,
        sub_item_table = {
            {
                text_func = function()
                    return T(_("Font color: %1"), getFontColor())
                end,
                keep_menu_open = true,
                callback = fg_cached:make_picker_callback({
                    title = _("Pick font color"),
                    on_change = common.refreshPage,
                }),
            },
            {
                text = _("Alternative night mode color"),
                checked_func = fg_cached.alt_night_setting.get,
                callback = function()
                    fg_cached:toggle_alt_night(common.refreshPage)
                end,
            },
            {
                text = _("Invert color in night mode"),
                enabled_func = function() return not fg_cached.alt_night_setting.get() end,
                checked_func = fg_cached.invert_setting.get,
                callback = function()
                    fg_cached:toggle_invert_in_night(common.refreshPage)
                end,
                separator = true,
            },
            {
                text = _("Apply to reader pages (pdf, djvu, cbz...)"),
                checked_func = FixedFontColor.get,
                callback = function()
                    FixedFontColor.toggle()
                    fg_cached.set_fixed_color = FixedFontColor.get()
                    common.refreshPage()
                end,
            },
        },
    }
end

-- Add font color to reader style tweak CSS if enabled
local original_ReaderStyleTweak_getCssText = ReaderStyleTweak.getCssText
function ReaderStyleTweak:getCssText()
    local original_css = original_ReaderStyleTweak_getCssText(self) or ""
    local css_hex = fg_cached:calculate_hex(true, self.ui.document)

    local fg_css = [[
        body {
            color: ]] .. css_hex .. [[ !important;
        }
    ]]
    return util.trim(fg_css .. original_css)
end

-- Add font color to footnote popup CSS
local original_FootnoteWidget_init = FootnoteWidget.init
function FootnoteWidget:init()
    original_FootnoteWidget_init(self)

    local htmlwidget = self.htmlwidget
    local original_css = htmlwidget.css

    local fg_css = [[
        body {
            color: ]] .. fg_cached:calculate_hex() .. [[ !important;
        }
    ]]
    htmlwidget.css = util.trim(fg_css .. original_css)
    htmlwidget.htmlbox_widget:setContent(htmlwidget.html_body, htmlwidget.css, htmlwidget.default_font_size,
        htmlwidget.is_xhtml, nil, htmlwidget.html_resource_directory)

    -- Use book foreground color for top border
    local vgroup = self.container[1]
    local single_page_height = self.htmlwidget:getSinglePageHeight()
    if single_page_height then
        vgroup = vgroup[1]
    end
    local linewidget = vgroup[1]
    linewidget.original_background = fg_cached.fgcolor
    linewidget.background = common.EXCLUSION_COLOR
end

fg_cached:install_hooks()

-- Register toggling/setting application of font color to fixed document pages as dispatcher actions
local function ToggleBookFontColorFixed()
    FixedFontColor.toggle()
    fg_cached.set_fixed_color = FixedFontColor.get()
    common.refreshPage()
end

local function SetBookFontColorFixed(apply_on)
    FixedFontColor.set(apply_on)
    fg_cached.set_fixed_color = apply_on
    common.refreshPage()
end

FileManager.onToggleBookFontColorFixed = ToggleBookFontColorFixed
ReaderUI.onToggleBookFontColorFixed = ToggleBookFontColorFixed

FileManager.onSetBookFontColorFixed = SetBookFontColorFixed
ReaderUI.onSetBookFontColorFixed = SetBookFontColorFixed

Dispatcher:registerAction("toggle_book_font_color_fixed", {
    category = "none",
    event = "ToggleBookFontColorFixed",
    title = _("Toggle font color application for reader pages (pdf, djvu, cbz...)"),
    general = true,
})

Dispatcher:registerAction("set_book_font_color_fixed", {
    category = "string",
    event = "SetBookFontColorFixed",
    title = _("Set font color application for reader pages (pdf, djvu, cbz...)"),
    args = { true, false },
    toggle = { _("on"), _("off") },
    general = true,
})

return {
    menu = font_color_menu,
    fgcolor = function() return fg_cached.fgcolor end,
    hex = function() return fg_cached.hex end,
    night_hex = function() return fg_cached.night_hex end,
    set_fixed_color = function() return fg_cached.set_fixed_color end
}
