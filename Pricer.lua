_addon.name        = 'Pricer'
_addon.author      = 'windower-user'
_addon.version     = '1.0.0'
_addon.description = 'Shows NPC sell prices for inventory items'
_addon.command     = 'pricer'

local texts   = require('texts')
local res     = require('resources')
local packets = require('packets')
local config  = require('config')

local prices = require('data/prices')

local defaults = {
    pos_x = 10,
    pos_y = 100,
}
local settings = config.load(defaults)

local overlay = texts.new({
    text = {
        font   = 'Consolas',
        size   = 11,
    },
    pos = {
        x = settings.pos_x,
        y = settings.pos_y,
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

local visible = true

local function flush_prices()
    local path = windower.addon_path .. 'data/prices.lua'
    local fh = io.open(path, 'w')
    if not fh then
        windower.add_to_chat(207, '[Pricer] Error: could not write data/prices.lua')
        return
    end
    fh:write('-- NPC sell prices keyed by item ID\n')
    fh:write('-- Format: [item_id] = npc_sell_price\n')
    fh:write('-- Updated automatically when live prices differ (Option D)\n')
    fh:write('return {\n')
    local ids = {}
    for id in pairs(prices) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        fh:write(string.format('    [%d] = %d,\n', id, prices[id]))
    end
    fh:write('}\n')
    fh:close()
end

local function npc_sellable(item_id)
    local entry = res.items[item_id]
    return entry and entry.flags and not entry.flags['No NPC Sale']
end

local function refresh_display()
    local inv = windower.ffxi.get_items()
    if not inv then return end

    local lines = { '[Pricer]\n' }

    -- Aggregate stacks of the same item
    local totals = {}
    for slot = 0, 80 do
        local item = inv.inventory[slot]
        if item and item.id and item.id > 0 and npc_sellable(item.id) then
            local id = item.id
            if not totals[id] then
                totals[id] = { count = 0, name = res.items[id] and res.items[id].name or ('ID:' .. id) }
            end
            totals[id].count = totals[id].count + (item.count or 1)
        end
    end

    local entries = {}
    for id, data in pairs(totals) do
        local count_str = data.count > 1 and (' x' .. data.count) or ''
        local price = prices[id]
        local price_str = price and (price .. 'g') or 'N/A'
        entries[#entries + 1] = { name = data.name, display = string.format('%-22s %s\n', data.name .. count_str, price_str) }
    end
    table.sort(entries, function(a, b) return a.name:lower() < b.name:lower() end)
    for _, e in ipairs(entries) do lines[#lines + 1] = e.display end

    if #lines == 1 then
        lines[#lines + 1] = '(no sellable items)'
    end

    overlay:text(table.concat(lines))
end

windower.register_event('load', function()
    refresh_display()
    overlay:show()
end)

windower.register_event('unload', function()
    overlay:hide()
end)

windower.register_event('add item', function(bag, index, id, count)
    if bag == 0 then refresh_display() end
end)

windower.register_event('remove item', function(bag, index, id, count)
    if bag == 0 then refresh_display() end
end)

windower.register_event('zone change', function(new_id, old_id)
    refresh_display()
end)

-- Option D: sniff incoming packet 0x03D (NPC price/sale response)
-- Fires when player queries sell price at an NPC, or when a sale is finalized.
-- Fields: Price, Inventory Index (0-based), Type (0=price check, 1=sale finalized), Count
windower.register_event('incoming chunk', function(id, data)
    if id ~= 0x03D then return end

    local pkt = packets.parse('incoming', data)
    local price = pkt['Price']
    local inv_index = pkt['Inventory Index']

    if not price or not inv_index or price <= 0 then return end

    local inv = windower.ffxi.get_items()
    if not inv then return end

    local item = inv.inventory[inv_index]
    if not item or not item.id or item.id == 0 then return end

    local item_id = item.id
    if not npc_sellable(item_id) then return end
    if prices[item_id] ~= price then
        local old = prices[item_id]
        prices[item_id] = price
        flush_prices()
        local name = res.items[item_id] and res.items[item_id].name or ('ID:' .. item_id)
        if old then
            windower.add_to_chat(207, string.format('[Pricer] Updated %s: %dg → %dg', name, old, price))
        else
            windower.add_to_chat(207, string.format('[Pricer] Learned %s: %dg', name, price))
        end
        refresh_display()
    end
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
        refresh_display()
        windower.add_to_chat(207, '[Pricer] Refreshed.')

    elseif cmd == 'pos' then
        local x = tonumber(args[1])
        local y = tonumber(args[2])
        if x and y then
            overlay:pos(x, y)
            settings.pos_x = x
            settings.pos_y = y
            config.save(settings)
        else
            windower.add_to_chat(207, '[Pricer] Usage: //pricer pos <x> <y>')
        end

    elseif cmd == 'debug' then
        local inv = windower.ffxi.get_items()
        if not inv then
            windower.add_to_chat(207, '[Pricer] No inventory data.')
            return
        end
        local target_name = args[1] and args[1]:lower()
        for slot = 0, 80 do
            local item = inv.inventory[slot]
            if item and item.id and item.id > 0 then
                local entry = res.items[item.id]
                local name = entry and entry.name or ('ID:' .. item.id)
                if not target_name or name:lower():find(target_name, 1, true) then
                    windower.add_to_chat(207, string.format('[Pricer] "%s" slot=%d id=%d', name, slot, item.id))
                    if entry then
                        local parts = {}
                        for k, v in pairs(entry) do
                            parts[#parts + 1] = string.format('%s=%s', tostring(k), tostring(v))
                        end
                        table.sort(parts)
                        for _, p in ipairs(parts) do
                            windower.add_to_chat(207, '  ' .. p)
                        end
                    else
                        windower.add_to_chat(207, '  res.items entry: nil')
                    end
                    break
                end
            end
        end

    else
        windower.add_to_chat(207, '[Pricer] Commands: show | hide | toggle | reload | pos <x> <y> | debug')
    end
end)
