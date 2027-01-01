local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local ColorWheelWidget = require("widgets/colorwheelwidget")
local ConfirmBox = require("ui/widget/confirmbox")
local Dispatcher = require("dispatcher")
local Event = require("ui/event")
local FileManager = require("apps/filemanager/filemanager")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local MultiConfirmBox = require("ui/widget/multiconfirmbox")
local ReaderUI = require("apps/reader/readerui")
local Screen = require("device").screen
local Settings = require("lib/settings")
local ThemeApply = require("lib/theme_apply")
local ThemeSchema = require("lib/theme_schema")
local TripleConfirmBox = require("widgets/tripleconfirmbox")
local UIManager = require("ui/uimanager")
local common = require("lib/common")
local nf_icons = require("lib/nf_icons")
local theme_list = require("lib/theme_list")

local DayThemes = ThemeSchema.theme_lists.day
local NightThemes = ThemeSchema.theme_lists.night
local CurrentUIDayTheme = ThemeSchema.current_theme.ui.day
local CurrentUINightTheme = ThemeSchema.current_theme.ui.night
local CurrentBookDayTheme = ThemeSchema.current_theme.book.day
local CurrentBookNightTheme = ThemeSchema.current_theme.book.night

-- Cache of current theme lists
local cached = {
    dayThemes = DayThemes.get(),
    nightThemes = NightThemes.get(),
}

-- Menus
local _ = require("gettext")
local T = require("ffi/util").template

local ColorType = { BACKGROUND = "background", FOREGROUND = "foreground", ACCENT = "accent", LINK = "link", }

local function pick_color_menu(touchmenu_instance, type, original_hex, callback, skippable)
    if not original_hex then
        if type == ColorType.BACKGROUND then
            original_hex = theme_list.DEFAULT_DAY_THEME.bg
        elseif type == ColorType.FOREGROUND then
            original_hex = theme_list.DEFAULT_DAY_THEME.fg
        elseif type == ColorType.ACCENT then
            original_hex = "#AAAAAA"
        elseif type == ColorType.LINK then
            original_hex = "#0000EE"
        end
    end

    local h, s, v = common.hexToHSV(original_hex)
    local wheel
    local should_invert_wheel = ThemeSchema.ui_background.alt_night.get()
        or not ThemeSchema.ui_background.inverted.get()
    wheel = ColorWheelWidget:new({
        title_text = T(_("Pick %1 color"), type),
        cancel_text = skippable and "Skip" or "Cancel",
        hue = h,
        saturation = s,
        value = v,
        invert_in_night_mode = should_invert_wheel,
        callback = function(hex)
            callback(hex)

            if touchmenu_instance then
                touchmenu_instance:updateItems()
            end
            UIManager:setDirty(nil, "ui")
        end,
        close_callback = function()
            UIManager:setDirty(nil, "ui")
        end,
        cancel_callback = function()
            if skippable then
                callback(nil)
            end
        end
    })
    return wheel
end

-- Add theme to the appropriate list
local function add_theme(name, bg_hex, fg_hex, accent_hex, link_hex, night)
    local key = string.lower(name:gsub(" ", "_"))
    local theme = {
        key = key,
        label = name,
        bg = bg_hex,
        fg = fg_hex,
        accent = accent_hex,
        link = link_hex,
        night = night
    }

    if not night then
        table.insert(cached.dayThemes, theme)
        DayThemes.set(cached.dayThemes)
    else
        table.insert(cached.nightThemes, theme)
        NightThemes.set(cached.nightThemes)
    end
    Settings:flushSettings()

    return theme
end

-- Replace theme with new version
local function replace_theme(theme, val)
    if not theme.night then
        for i, v in ipairs(cached.dayThemes) do
            if v == theme then
                cached.dayThemes[i] = val
                break
            end
        end
        DayThemes.set(cached.dayThemes)
    else
        for i, v in ipairs(cached.nightThemes) do
            if v == theme then
                cached.nightThemes[i] = val
                break
            end
        end
        NightThemes.set(cached.nightThemes)
    end
    Settings:flushSettings()
end

-- Remove theme from the appropriate list
local function remove_theme(theme)
    if not theme.night then
        for i, v in ipairs(cached.dayThemes) do
            if v == theme then
                table.remove(cached.dayThemes, i)
                break
            end
        end
        DayThemes.set(cached.dayThemes)
    else
        for i, v in ipairs(cached.nightThemes) do
            if v == theme then
                table.remove(cached.nightThemes, i)
                break
            end
        end
        NightThemes.set(cached.nightThemes)
    end
    Settings:flushSettings()
end

local function apply_theme_slots(slots)
    for _, slot in ipairs(slots) do
        ThemeApply.apply(slot.theme, slot.scope, slot.night, { broadcast = false })
    end
    UIManager:broadcastEvent(Event:new("ApplyTheme"))
end

-- Declare edit_menu stub
local edit_menu

local function show_mode_choice(theme, scope)
    UIManager:show(MultiConfirmBox:new({
        text = _("Apply the theme to:"),
        choice1_text = _("§orange ☀️ Day mode§r "),
        choice1_callback = function()
            ThemeApply.apply(theme, scope, false)
        end,
        choice2_text = _("§blue ⏾ Night mode§r "),
        choice2_callback = function()
            ThemeApply.apply(theme, scope, true)
        end,
    }))
end

-- Fetch theme preview buttons for the theme list dialog
local function getThemeButtons(touchmenu_instance, dialog_ref)
    local buttons = {}
    local themes = {}
    for _, v in ipairs(cached.dayThemes) do table.insert(themes, v) end
    for _, v in ipairs(cached.nightThemes) do table.insert(themes, v) end

    for i, theme in ipairs(themes) do
        local bgcolor = Blitbuffer.colorFromString(theme.bg)
        buttons[i] = { {
            -- Could also use ↗ symbol ¯\_('' )_/¯
            text = T(_("§%1 §%2 %3 §%4 %5 §%6 %7 §r"), theme.night and "blue ⏾" or "orange ☀️",
                string.lower(theme.fg), theme.label, theme.accent or "#AAAAAA", nf_icons.CREATION,
                theme.link or "#0000EE", nf_icons.LINK_VARIANT_1),
            menu_style = true,
            original_background = Screen.night_mode and bgcolor:invert() or bgcolor,
            background = common.EXCLUSION_COLOR,
            callback = function()
                UIManager:show(TripleConfirmBox:new({
                    text = _("Apply the theme to:"),
                    choice1_text = _("UI"),
                    choice1_callback = function()
                        show_mode_choice(theme, ThemeSchema.SCOPES.UI)
                    end,
                    choice2_text = _("Book"),
                    choice2_callback = function()
                        show_mode_choice(theme, ThemeSchema.SCOPES.BOOK)
                    end,
                    choice3_text = _("Both"),
                    choice3_callback = function()
                        show_mode_choice(theme, ThemeSchema.SCOPES.BOTH)
                    end,
                }))

                UIManager:close(dialog_ref.dialog)
            end,
            hold_callback = function()
                UIManager:show(edit_menu(touchmenu_instance, theme, dialog_ref))
            end
        } }
    end
    return buttons
end

-- Message to show when there are no themes in either list
local function showNoThemesMessage()
    UIManager:show(InfoMessage:new({ text = "No themes! Either add a new theme or reset all themes.", timeout = 5, }))
end

-- Menu for editing theme
-- Shown when holding down on a theme in the theme list
edit_menu = function(touchmenu_instance, theme, updialog_ref)
    local function refreshThemeButtons()
        local scrolled_offset = 0
        if updialog_ref.dialog then
            scrolled_offset = updialog_ref.dialog:getScrolledOffset()
            UIManager:close(updialog_ref.dialog)
        end
        local new_ref = {}
        local buttons = getThemeButtons(touchmenu_instance, new_ref)
        if #buttons == 0 then
            showNoThemesMessage()
            return
        end

        local new_updialog = ButtonDialog:new {
            buttons = buttons,
            width_factor = 0.6,
            colorful = true,
            dithered = true,
            rows_per_page = 10,
        }
        new_updialog:setScrolledOffset(scrolled_offset)
        new_ref.dialog = new_updialog
        updialog_ref.dialog = new_updialog -- Update the ref so future calls are correct
        UIManager:show(new_updialog)
    end

    local button_bg_colors = {
        Blitbuffer.colorFromString("#BA8E23"),
        Blitbuffer.colorFromString("#2D728F"),
        Blitbuffer.colorFromString("#60AB9A"),
        Blitbuffer.colorFromString("#9B5DE5"),
        Blitbuffer.colorFromString("#090C9B"),
        Blitbuffer.colorFromString("#700548"),
        Blitbuffer.colorFromString("#FF5964"),
    }

    for i, color in ipairs(button_bg_colors) do
        if Screen.night_mode then
            button_bg_colors[i] = color:invert()
        end
    end

    local dialog

    local edit_buttons = {
        { {
            text = T(_("§white %1 Rename§r "), nf_icons.CURSOR_TEXT),
            menu_style = true,
            original_background = button_bg_colors[1],
            background = common.EXCLUSION_COLOR,
            callback = function()
                local input_dialog
                input_dialog = InputDialog:new({
                    title = "Enter the theme's new name:",
                    input = theme.label,
                    buttons = {
                        {
                            {
                                text = "Cancel",
                                callback = function()
                                    UIManager:close(input_dialog)
                                end,
                            },
                            {
                                text = "Save",
                                callback = function()
                                    local text = input_dialog:getInputText()

                                    if text ~= "" then
                                        theme.label = text
                                        replace_theme(theme, theme)
                                        refreshThemeButtons()

                                        UIManager:close(input_dialog)
                                        UIManager:close(dialog)
                                    end
                                end,
                            }
                        }
                    }
                })
                UIManager:show(input_dialog)
                input_dialog:onShowKeyboard()
            end,
        } },
        { {
            text = T(_("§white %1 Edit background color§r "), nf_icons.FORMAT_COLOR),
            menu_style = true,
            original_background = button_bg_colors[2],
            background = common.EXCLUSION_COLOR,
            callback = function()
                UIManager:show(pick_color_menu(touchmenu_instance, ColorType.BACKGROUND, theme.bg, function(bg_hex)
                    theme.bg = bg_hex
                    replace_theme(theme, theme)

                    UIManager:close(dialog)
                    refreshThemeButtons()
                end))
            end,
        } },
        { {
            text = T(_("§white %1 Edit foreground color§r "), nf_icons.BORDER_COLOR),
            menu_style = true,
            original_background = button_bg_colors[3],
            background = common.EXCLUSION_COLOR,
            callback = function()
                UIManager:show(pick_color_menu(touchmenu_instance, ColorType.FOREGROUND, theme.fg, function(fg_hex)
                    theme.fg = fg_hex
                    replace_theme(theme, theme)

                    UIManager:close(dialog)
                    refreshThemeButtons()
                end))
            end,
        } },
        { {
            text = T(_("§white %1 Edit accent color§r "), nf_icons.CREATION),
            menu_style = true,
            original_background = button_bg_colors[4],
            background = common.EXCLUSION_COLOR,
            callback = function()
                UIManager:show(pick_color_menu(touchmenu_instance, ColorType.ACCENT, theme.accent, function(accent_hex)
                    theme.accent = accent_hex
                    replace_theme(theme, theme)

                    UIManager:close(dialog)
                    refreshThemeButtons()
                end))
            end,
        } },
        { {
            text = T(_("§white %1 Edit link color§r "), nf_icons.LINK_VARIANT_1),
            menu_style = true,
            original_background = button_bg_colors[5],
            background = common.EXCLUSION_COLOR,
            callback = function()
                UIManager:show(pick_color_menu(touchmenu_instance, ColorType.LINK, theme.link, function(link_hex)
                    theme.link = link_hex
                    replace_theme(theme, theme)

                    UIManager:close(dialog)
                    refreshThemeButtons()
                end))
            end,
        } },
        { {
            text = T(_("§white %1 Delete§r "), nf_icons.REMOVE),
            menu_style = true,
            original_background = button_bg_colors[7],
            background = common.EXCLUSION_COLOR,
            callback = function()
                remove_theme(theme)

                UIManager:close(dialog)
                refreshThemeButtons()
            end,
        } },
    }

    if theme.accent then
        table.insert(edit_buttons, 5, { {
            text = T(_("§white ⟳ Reset accent color§r ")),
            menu_style = true,
            original_background = button_bg_colors[6],
            background = common.EXCLUSION_COLOR,
            callback = function()
                theme.accent = nil
                replace_theme(theme, theme)

                UIManager:close(dialog)
                refreshThemeButtons()
            end,
        } })
    end

    if theme.link then
        table.insert(edit_buttons, 5, { {
            text = T(_("§white ⟳ Reset link color§r ")),
            menu_style = true,
            original_background = button_bg_colors[6],
            background = common.EXCLUSION_COLOR,
            callback = function()
                theme.link = nil
                replace_theme(theme, theme)

                UIManager:close(dialog)
                refreshThemeButtons()
            end,
        } })
    end

    dialog = ButtonDialog:new {
        buttons = edit_buttons,
        width_factor = 0.5,
        colorful = true,
        dithered = true,
    }
    return dialog
end

-- Popup to ask whether the theme should be (re)applied now
-- Used after creation of a new theme or selection of the current theme
local function ask_to_apply(theme, reapply, book, night)
    if night == nil then
        night = theme.night
    end

    UIManager:show(ConfirmBox:new({
        text = T(_("%1 this theme now?"), reapply and "Reapply" or "Apply"),
        ok_text = _("Yes"),
        ok_callback = function()
            if book == nil then
                UIManager:show(TripleConfirmBox:new({
                    text = _("Apply the theme to:"),
                    choice1_text = _("UI"),
                    choice1_callback = function()
                        ThemeApply.apply(theme, ThemeSchema.SCOPES.UI, night)
                    end,
                    choice2_text = _("Book"),
                    choice2_callback = function()
                        ThemeApply.apply(theme, ThemeSchema.SCOPES.BOOK, night)
                    end,
                    choice3_text = _("Both"),
                    choice3_callback = function()
                        ThemeApply.apply(theme, ThemeSchema.SCOPES.BOTH, night)
                    end,
                }))
            else
                local scope = book and ThemeSchema.SCOPES.BOOK or ThemeSchema.SCOPES.UI
                ThemeApply.apply(theme, scope, night)
            end
        end,
    }))
end

-- Popup that asks which mode the theme should be created for
local function select_mode(name, bg_hex, fg_hex, accent_hex, link_hex)
    UIManager:show(MultiConfirmBox:new({
        text = _("The theme is for:"),
        choice1_text = _("§orange ☀️ Day mode§r "),
        choice1_callback = function()
            local theme = add_theme(name, bg_hex, fg_hex, accent_hex, link_hex, false)
            ask_to_apply(theme, false, nil, false)
        end,
        choice2_text = _("§blue ⏾ Night mode§r "),
        choice2_callback = function()
            local theme = add_theme(name, bg_hex, fg_hex, accent_hex, link_hex, true)
            ask_to_apply(theme, false, nil, true)
        end,
    }))
end

-- Main themes menu
local function themes_menu()
    return {
        text_func = function() return nf_icons.label(nf_icons.PALETTE, _("Themes")) end,
        sub_item_table_func = function()
            local items = {
                {
                    text_func = function()
                        return nf_icons.label(nf_icons.MENU, _("Current UI themes:"))
                    end,
                    keep_menu_open = true,
                    callback = function() end,
                },
                {
                    text_func = function()
                        return T(_("§orange ☀️§r %1"), CurrentUIDayTheme.get().label)
                    end,
                    callback = function()
                        ask_to_apply(CurrentUIDayTheme.get(), true, false, false)
                    end,
                },
                {
                    text_func = function()
                        return T(_("§blue ⏾§r %1"), CurrentUINightTheme.get().label)
                    end,
                    callback = function()
                        ask_to_apply(CurrentUINightTheme.get(), true, false, true)
                    end,
                    separator = true,
                },
                {
                    text_func = function()
                        return nf_icons.label(nf_icons.BOOK_OPEN, _("Current book themes:"))
                    end,
                    keep_menu_open = true,
                    callback = function() end,
                },
                {
                    text_func = function()
                        return T(_("§orange ☀️§r %1"), CurrentBookDayTheme.get().label)
                    end,
                    callback = function()
                        ask_to_apply(CurrentBookDayTheme.get(), true, true, false)
                    end,
                },
                {
                    text_func = function()
                        return T(_("§blue ⏾§r %1"), CurrentBookNightTheme.get().label)
                    end,
                    callback = function()
                        ask_to_apply(CurrentBookNightTheme.get(), true, true, true)
                    end,
                    separator = true,
                },
                {
                    text_func = function() return nf_icons.label(nf_icons.CURSOR_DEFAULT, _("Choose a theme")) end,
                    callback = function(touchmenu_instance)
                        local dialog_ref = {}
                        local buttons = getThemeButtons(touchmenu_instance, dialog_ref)
                        if #buttons == 0 then
                            showNoThemesMessage()
                            return
                        end

                        local dialog = ButtonDialog:new {
                            buttons = buttons,
                            width_factor = 0.6,
                            colorful = true,
                            dithered = true,
                            rows_per_page = 10,
                        }
                        dialog_ref.dialog = dialog
                        UIManager:show(dialog)
                    end,
                },
                {
                    text_func = function() return nf_icons.label(nf_icons.PLUS, _("Add a theme")) end,
                    callback = function(touchmenu_instance)
                        local input_dialog
                        input_dialog = InputDialog:new({
                            title = "Enter a name for the theme",
                            buttons = {
                                {
                                    {
                                        text = "Cancel",
                                        callback = function()
                                            UIManager:close(input_dialog)
                                        end,
                                    },
                                    {
                                        text = "Next",
                                        callback = function()
                                            local text = input_dialog:getInputText()

                                            if text ~= "" then
                                                UIManager:show(pick_color_menu(touchmenu_instance,
                                                    ColorType.BACKGROUND, nil,
                                                    function(bg_hex)
                                                        UIManager:show(pick_color_menu(touchmenu_instance,
                                                            ColorType.FOREGROUND, nil,
                                                            function(fg_hex)
                                                                UIManager:show(pick_color_menu(touchmenu_instance,
                                                                    ColorType.ACCENT, nil,
                                                                    function(accent_hex)
                                                                        UIManager:show(pick_color_menu(touchmenu_instance,
                                                                            ColorType.LINK, nil,
                                                                            function(link_hex)
                                                                                select_mode(text, bg_hex, fg_hex,
                                                                                    accent_hex, link_hex)
                                                                            end, true))
                                                                    end, true))
                                                            end))
                                                    end))

                                                UIManager:close(input_dialog)
                                            end
                                        end,
                                    },
                                },
                            }
                        })
                        UIManager:show(input_dialog)
                        input_dialog:onShowKeyboard()
                    end,
                },
                {
                    text_func = function() return nf_icons.label(nf_icons.REFRESH, _("Reset themes")) end,
                    sub_item_table = {
                        {
                            text = nf_icons.label(nf_icons.THEME_LIGHT_DARK, _("Reset to current themes")),
                            keep_menu_open = true,
                            callback = function()
                                apply_theme_slots({
                                    { theme = CurrentUIDayTheme.get(), scope = ThemeSchema.SCOPES.UI, night = false },
                                    { theme = CurrentUINightTheme.get(), scope = ThemeSchema.SCOPES.UI, night = true },
                                    { theme = CurrentBookDayTheme.get(), scope = ThemeSchema.SCOPES.BOOK, night = false },
                                    { theme = CurrentBookNightTheme.get(), scope = ThemeSchema.SCOPES.BOOK, night = true },
                                })
                            end,
                        },
                        {
                            text = nf_icons.label(nf_icons.REWIND, _("Reset to default themes")),
                            keep_menu_open = true,
                            callback = function()
                                apply_theme_slots({
                                    { theme = theme_list.DEFAULT_DAY_THEME, scope = ThemeSchema.SCOPES.UI, night = false },
                                    { theme = theme_list.DEFAULT_NIGHT_THEME, scope = ThemeSchema.SCOPES.UI, night = true },
                                    { theme = theme_list.DEFAULT_DAY_THEME, scope = ThemeSchema.SCOPES.BOOK, night = false },
                                    { theme = theme_list.DEFAULT_NIGHT_THEME, scope = ThemeSchema.SCOPES.BOOK, night = true },
                                })
                            end,
                        },
                        {
                            text = nf_icons.label(nf_icons.LIST, _("Reset themes list")),
                            keep_menu_open = true,
                            callback = function()
                                DayThemes.set(theme_list.DEFAULT_DAY_THEMES)
                                cached.dayThemes = DayThemes.get()
                                NightThemes.set(theme_list.DEFAULT_NIGHT_THEMES)
                                cached.nightThemes = NightThemes.get()
                            end,
                        },
                    },
                },
            }
            return items
        end,
    }
end

-- Register theme selection dispatcher actions
local function getThemeActions(night)
    local action_nums, action_texts = {}, {}

    local themes = night and cached.nightThemes or cached.dayThemes

    for i, theme in ipairs(themes) do
        table.insert(action_nums, i)
        table.insert(action_texts, theme.label)
    end
    return action_nums, action_texts
end

local ApplicationMode = {
    DAY_UI = 1,
    DAY_BOOK = 2,
    NIGHT_UI = 3,
    NIGHT_BOOK = 4,
}

local function SelectTheme(_, args)
    if not args or #args < 2 then return end
    local application_mode, action_num = args[1], args[2]

    local book = application_mode == ApplicationMode.DAY_BOOK
        or application_mode == ApplicationMode.NIGHT_BOOK
    local night = application_mode == ApplicationMode.NIGHT_UI
        or application_mode == ApplicationMode.NIGHT_BOOK

    local themes = night and cached.nightThemes or cached.dayThemes

    local theme = themes[action_num]
    if not theme then return end

    local scope = book and ThemeSchema.SCOPES.BOOK or ThemeSchema.SCOPES.UI
    ThemeApply.apply(theme, scope, night)
end

FileManager.onSelectTheme = SelectTheme
ReaderUI.onSelectTheme = SelectTheme

Dispatcher:registerAction("ui_themes_select_day_ui", {
    category = "string",
    event = "SelectTheme",
    arg = ApplicationMode.DAY_UI,
    title = _("Select day theme for UI"),
    args_func = function() return getThemeActions(false) end,
    general = true,
})

Dispatcher:registerAction("ui_themes_select_day_book", {
    category = "string",
    event = "SelectTheme",
    arg = ApplicationMode.DAY_BOOK,
    title = _("Select day theme for book"),
    args_func = function() return getThemeActions(false) end,
    general = true,
})

Dispatcher:registerAction("ui_themes_select_night_ui", {
    category = "string",
    event = "SelectTheme",
    arg = ApplicationMode.NIGHT_UI,
    title = _("Select night theme for UI"),
    args_func = function() return getThemeActions(true) end,
    general = true,
})

Dispatcher:registerAction("ui_themes_select_night_book", {
    category = "string",
    event = "SelectTheme",
    arg = ApplicationMode.NIGHT_BOOK,
    title = _("Select night theme for book"),
    args_func = function() return getThemeActions(true) end,
    general = true,
})

return themes_menu
