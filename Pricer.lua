_addon.name        = 'Pricer'
_addon.author      = 'windower-user'
_addon.version     = '1.0.0'
_addon.description = 'Shows NPC sell prices for inventory items'
_addon.command     = 'pricer'

local texts = require('texts')

local overlay = texts.new({
    text = {
        font   = 'Consolas',
        size   = 11,
    },
    pos = {
        x = 10,
        y = 100,
    },
    flags = {
        draggable = true,
    },
    bg = {
        red   = 0,
        green = 0,
        blue  = 0,
        alpha = 210,
    },
    stroke = {
        width = 0,
    },
})

overlay:color(255, 220, 100)
overlay:bgcolor(0, 0, 0, 210)

local visible = true

local function refresh_display()
    local inv = windower.ffxi.get_items()
    if not inv then return end

    local lines = { '[Pricer]\n' }

    -- inventory is 0-indexed, slots 0-80
    for slot = 0, 80 do
        local item = inv.inventory[slot]
        if item and item.id and item.id > 0 then
            local price_str = (item.price and item.price > 0) and (item.price .. 'g') or 'N/A'
            local count_str = item.count and item.count > 1 and (' x' .. item.count) or ''
            local name = item.name or ('ID:' .. item.id)
            lines[#lines + 1] = string.format('%-22s %s\n', name .. count_str, price_str)
        end
    end

    if #lines == 1 then
        lines[#lines + 1] = '(inventory empty)'
    end

    overlay:text(table.concat(lines))
end

windower.register_event('load', function()
    refresh_display()
    overlay:show()
end)

windower.register_event('unload', function()
    overlay:hide()
    overlay:save()
end)

windower.register_event('slot update', function(bag, index, count, omit)
    -- only refresh for main inventory (bag 0)
    if bag == 0 then
        refresh_display()
    end
end)

windower.register_event('zone change', function(new_id, old_id)
    refresh_display()
end)

windower.register_event('addon command', function(cmd, ...)
    local args = { ... }
    cmd = cmd and cmd:lower() or 'toggle'

    if cmd == 'show' then
        visible = true
        overlay:show()

    elseif cmd == 'hide' then
        visible = false
        overlay:hide()

    elseif cmd == 'toggle' or cmd == '' then
        if visible then
            visible = false
            overlay:hide()
        else
            visible = true
            overlay:show()
        end

    elseif cmd == 'reload' then
        -- Phase 2: hot-reload data/items.lua
        -- For MVP, just refresh the display
        refresh_display()
        windower.add_to_chat(207, '[Pricer] Refreshed.')

    elseif cmd == 'pos' then
        local x = tonumber(args[1])
        local y = tonumber(args[2])
        if x and y then
            overlay:pos(x, y)
        else
            windower.add_to_chat(207, '[Pricer] Usage: //pricer pos <x> <y>')
        end

    else
        windower.add_to_chat(207, '[Pricer] Commands: show | hide | toggle | reload | pos <x> <y>')
    end
end)
