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

local FixedLinkColor = Setting("book_link_color_fixed", true)

-- Cache
local link_cached = ColorSetting:new({
    prefix = "book_link",
    default_hex = nil,
    default_night_hex = nil,
    fallback_night_hex = "#FFFF11",
    color_field = "linkcolor",
    doc_css_inversion = true,
    extra_cache = {
        set_fixed_color = FixedLinkColor.get(),
    },
})

local function getLinkColor()
    return link_cached:get_hex()
end

-- Menus
local _ = require("gettext")
local T = require("ffi/util").template

local function link_color_menu()
    return {
        text_func = function()
            return T(nf_icons.label(nf_icons.LINK, _("Link color: %1")), getLinkColor() or "default")
        end,
        sub_item_table = {
            {
                text_func = function()
                    return T(_("Link color: %1"), getLinkColor() or "default")
                end,
                keep_menu_open = true,
                callback = link_cached:make_picker_callback({
                    title = _("Pick link color"),
                    fallback = "#0000EE",
                    on_change = common.refreshPage,
                }),
            },
            {
                text = _("Reset color"),
                enabled_func = function() return getLinkColor() ~= nil end,
                keep_menu_open = true,
                callback = function(touchmenu_instance)
                    link_cached:set_hex(nil)
                    common.refreshPage()
                    if touchmenu_instance then
                        touchmenu_instance:updateItems()
                    end
                end,
                separator = true,
            },
            {
                text = _("Alternative night mode color"),
                checked_func = link_cached.alt_night_setting.get,
                callback = function()
                    link_cached:toggle_alt_night(common.refreshPage)
                end,
            },
            {
                text = _("Invert color in night mode"),
                enabled_func = function() return not link_cached.alt_night_setting.get() end,
                checked_func = link_cached.invert_setting.get,
                callback = function()
                    link_cached:toggle_invert_in_night(common.refreshPage)
                end,
                separator = true,
            },
            {
                text = _("Apply to reader pages (pdf, djvu, cbz...)"),
                checked_func = FixedLinkColor.get,
                callback = function()
                    FixedLinkColor.toggle()
                    link_cached.set_fixed_color = FixedLinkColor.get()
                    common.refreshPage()
                end,
            },
        },
    }
end

-- Add link color to reader style tweak CSS if enabled
local original_ReaderStyleTweak_getCssText = ReaderStyleTweak.getCssText
function ReaderStyleTweak:getCssText()
    local original_css = original_ReaderStyleTweak_getCssText(self) or ""

    link_cached:recompute(true, self.ui.document)

    if link_cached.computed_hex then
        local link_css = [[
            a {
                color: ]] .. link_cached.computed_hex .. [[ !important;
            }
        ]]
        return util.trim(link_css .. original_css)
    end
    return original_css
end

-- Add link color to footnote popup CSS
local original_FootnoteWidget_init = FootnoteWidget.init
function FootnoteWidget:init()
    original_FootnoteWidget_init(self)

    local htmlwidget = self.htmlwidget
    local original_css = htmlwidget.css

    link_cached:recompute()

    if link_cached.computed_hex then
        local link_css = [[
            a {
                color: ]] .. link_cached.computed_hex .. [[ !important;
            }
        ]]
        htmlwidget.css = util.trim(link_css .. original_css)
        htmlwidget.htmlbox_widget:setContent(htmlwidget.html_body, htmlwidget.css, htmlwidget.default_font_size,
            htmlwidget.is_xhtml, nil, htmlwidget.html_resource_directory)
    end
end

link_cached:install_hooks()

-- Register toggling/setting application of link color to fixed document pages as dispatcher actions
local function ToggleBookLinkColorFixed()
    FixedLinkColor.toggle()
    link_cached.set_fixed_color = FixedLinkColor.get()
    common.refreshPage()
end

local function SetBookLinkColorFixed(apply_on)
    FixedLinkColor.set(apply_on)
    link_cached.set_fixed_color = apply_on
    common.refreshPage()
end

FileManager.onToggleBookLinkColorFixed = ToggleBookLinkColorFixed
ReaderUI.onToggleBookLinkColorFixed = ToggleBookLinkColorFixed

FileManager.onSetBookLinkColorFixed = SetBookLinkColorFixed
ReaderUI.onSetBookLinkColorFixed = SetBookLinkColorFixed

Dispatcher:registerAction("toggle_book_link_color_fixed", {
    category = "none",
    event = "ToggleBookLinkColorFixed",
    title = _("Toggle link color application for reader pages (pdf, djvu, cbz...)"),
    general = true,
})

Dispatcher:registerAction("set_book_link_color_fixed", {
    category = "string",
    event = "SetBookLinkColorFixed",
    title = _("Set link color application for reader pages (pdf, djvu, cbz...)"),
    args = { true, false },
    toggle = { _("on"), _("off") },
    general = true,
})

return {
    menu = link_color_menu,
    linkcolor = function() return link_cached.linkcolor end,
    hex = function() return link_cached.hex end,
    is_default = function() return link_cached.computed_hex == nil end,
    set_fixed_color = function() return link_cached.set_fixed_color end
}
