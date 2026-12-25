--pretranslated: do not change this file
 
-- Localization
gettext.textdomain('webui-core')

local proxy = require("datamodel")
local ui_helper = require("web.ui_helper")
local post_helper = require("web.post_helper")
local content_helper = require("web.content_helper")
local message_helper = require("web.uimessage_helper")

local match, gsub, lower, format = string.match, string.gsub, string.lower, string.format
local sort, concat = table.sort, table.concat
local tonumber, tostring, ipairs, type = tonumber, tostring, ipairs, type

local DEVICE_PATH = "uci.bwlimit.device."
local MAX_MBIT = 10000

-- BEGIN bwlimit logic

-- Datamodel and POST values are tainted objects in the web framework:
-- tostring() does not give their text, they have to be untainted first
local function plain(value)
    if value and string.untaint then value = string.untaint(value) end
    return tostring(value or "")
end

local function esc(value)
    value = plain(value)
    return (gsub(value, "[&<>\"']", {
        ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#39;",
    }))
end

local function trim(value)
    return (gsub(plain(value), "^%s*(.-)%s*$", "%1"))
end

-- "12:ab:..." or "12AB..." -> twelve lowercase hex digits, nil when it is not a MAC
local function macId(mac)
    local id = lower((gsub(plain(mac), "[:%-]", "")))
    if match(id, "^%x%x%x%x%x%x%x%x%x%x%x%x$") then return id end
    return nil
end

local function idToMac(id)
    return (gsub(id, "(%x%x)", "%1:"):sub(1, 17))
end

-- Takes something like "192.168.1.X" and gives it back cleaned up, or nil if it isn't a usable IPv4
local function ipAddress(text)
    local a, b, c, d = match(trim(text), "^(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)$")
    a, b, c, d = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
    if not a or a < 1 or a > 223 or b > 255 or c > 255 or d > 255 then return nil end
    return format("%d.%d.%d.%d", a, b, c, d)
end

-- Hand-added addresses have no MAC, so we build their id (and uci section name) from the IP
local function ipId(ip)
    return "ip_" .. gsub(ip, "%.", "_")
end

-- Limit in Mbit/s: empty or 0 means "no limit". Returns the cleaned text, or nil + error.
local function parseLimit(text)
    text = trim(text)
    if text == "" then return "" end
    if not match(text, "^%d+%.?%d*$") then return nil end
    local number = tonumber(text)
    if not number or number > MAX_MBIT then return nil end
    if number == 0 then return "" end
    -- below 8 kbit/s tc cannot do anything useful
    if number < 0.008 then return nil end
    return format("%g", number)
end

-- Currently connected hosts + hosts that already have a limit, one row per MAC
local function buildRows()
    local rows, order = {}, {}

    local hosts = content_helper.getMatchedContent("rpc.hosts.host.") or {}
    for _, host in ipairs(hosts) do
        local id = macId(host.MACAddress)
        if id and not rows[id] then
            local name = trim(host.FriendlyName)
            if name == "" then name = trim(host.HostName) end
            rows[id] = {
                id = id, mac = idToMac(id), name = name, ip = trim(host.IPAddress),
                online = host.State == "1", down = "", up = "",
            }
            order[#order + 1] = id
        end
    end

    local saved = content_helper.getMatchedContent(DEVICE_PATH .. "@.") or {}
    for _, entry in ipairs(saved) do
        local id = macId(entry.mac)
        if id then
            if not rows[id] then
                rows[id] = {
                    id = id, mac = idToMac(id), name = trim(entry.name), ip = "",
                    online = false, down = "", up = "",
                }
                order[#order + 1] = id
            end
            rows[id].down = trim(entry.down)
            rows[id].up = trim(entry.up)
            -- getMatchedContent gives the uci section name as paramindex
            local section = plain(entry.paramindex)
            rows[id].section = section ~= "" and section or nil
            rows[id].saved = true
        elseif trim(entry.mac) == "" and ipAddress(entry.ip) then
            local ip = ipAddress(entry.ip)
            id = ipId(ip)
            if not rows[id] then
                order[#order + 1] = id
            end
            local section = plain(entry.paramindex)
            rows[id] = {
                id = id, mac = "", ip = ip, name = trim(entry.name), manual = true, online = false,
                down = trim(entry.down), up = trim(entry.up), saved = true,
                section = section ~= "" and section or nil,
            }
        end
    end

    sort(order, function(a, b)
        local x, y = rows[a], rows[b]
        local ox, oy = x.online or x.manual or false, y.online or y.manual or false
        if ox ~= oy then return ox end
        local nx, ny = lower(x.name ~= "" and x.name or x.mac), lower(y.name ~= "" and y.name or y.mac)
        if nx ~= ny then return nx < ny end
        return a < b
    end)
    return rows, order
end

-- Validate and store the limits posted from the table.
-- Returns changed (boolean) and a list of error messages; nothing is written when there are errors.
local function saveDevices(args, rows)
    local errors, plan = {}, {}

    for key in pairs(args) do
        local id = match(key, "^down_(%x%x%x%x%x%x%x%x%x%x%x%x)$")
        local manualIp
        if id then
            id = lower(id)
        else
            local a, b, c, d = match(key, "^down_ip_(%d+)_(%d+)_(%d+)_(%d+)$")
            manualIp = a and ipAddress(a .. "." .. b .. "." .. c .. "." .. d)
            if manualIp then id = ipId(manualIp) end
        end
        if id then
            local row = rows[id]
            local mac = manualIp or row and row.mac or idToMac(id)
            local label = row and row.name ~= "" and row.name or mac
            local down = parseLimit(args["down_" .. id] or args["down_" .. id:upper()])
            local up = parseLimit(args["up_" .. id] or args["up_" .. id:upper()])
            if not down or not up then
                errors[#errors + 1] = format("%s: %s", esc(label), T"enter a number of Mbit/s between 0.01 and 10000, or leave it empty for no limit")
            else
                plan[#plan + 1] = { id = id, mac = mac, field = manualIp and "ip" or "mac",
                                    name = row and row.name or "", down = down, up = up, row = row }
            end
        end
    end

    -- Did the user fill in the "add by hand" fields? Check them before saving anything
    local newIp, newName = trim(args.new_ip), trim((gsub(plain(args.new_name), "%c", ""))):sub(1, 32)
    local newDown, newUp = trim(args.new_down), trim(args.new_up)
    if newIp ~= "" or newName ~= "" or newDown ~= "" or newUp ~= "" then
        local ip, down, up = ipAddress(newIp), parseLimit(newDown), parseLimit(newUp)
        local err
        if not ip then
            err = T"enter a valid IPv4 address, for example 192.168.1.50"
        elseif rows[ipId(ip)] then
            err = T"this address is already in the list: change it in the table"
        elseif not down or not up then
            err = T"enter a number of Mbit/s between 0.01 and 10000, or leave it empty for no limit"
        elseif down == "" and up == "" then
            err = T"enter at least one limit"
        else
            plan[#plan + 1] = { id = ipId(ip), mac = ip, field = "ip", name = newName, down = down, up = up }
        end
        if err then
            errors[#errors + 1] = format("%s: %s", esc(newIp ~= "" and newIp or T"IP address"), err)
        end
    end
    if #errors > 0 then return false, errors end

    local changed = false
    local function check(mac, ok, err)
        if ok then
            changed = true
        else
            if type(err) == "table" then err = err[1] and err[1].errmsg end
            errors[#errors + 1] = format("%s: %s", mac, tostring(err or T"cannot save the limit"))
        end
    end
    for _, item in ipairs(plan) do
        local row = item.row
        local section = row and row.section or (item.field == "ip" and item.id or "m_" .. item.id)
        local path = DEVICE_PATH .. "@" .. section .. "."
        local exists = row and row.saved
        if item.down == "" and item.up == "" then
            if exists then
                check(item.mac, proxy.del(path))
            end
        else
            local current = exists and row or { down = "", up = "", name = "" }
            if not exists then
                local ok, err = proxy.add(DEVICE_PATH, section)
                if not ok then
                    errors[#errors + 1] = format("%s: %s", item.mac, tostring(err or T"cannot save the limit"))
                end
                if ok then
                    changed = true
                    check(item.mac, proxy.set(path .. item.field, item.mac))
                    check(item.mac, proxy.set(path .. "enabled", "1"))
                end
            end
            if #errors == 0 then
                if not exists or current.down ~= item.down then check(item.mac, proxy.set(path .. "down", item.down)) end
                if not exists or current.up ~= item.up then check(item.mac, proxy.set(path .. "up", item.up)) end
                if item.name ~= "" and (not exists or current.name ~= item.name) then check(item.mac, proxy.set(path .. "name", item.name)) end
            end
        end
    end
    return changed, errors
end

-- The engine writes its messages in English: show the known ones translated
local function statusMessage(message)
    local fixed = {
        ["limiter disabled"] = T"limiter disabled",
        ["no device has a limit"] = T"no device has a limit",
        ["stopped"] = T"stopped",
    }
    message = plain(message)
    if fixed[message] then return fixed[message] end
    local dev = match(message, "^limits applied on (.+)$")
    if dev then return format(T"limits applied on %s", dev) end
    return message
end

-- END bwlimit logic

local function readStatus()
    local status = { state = "", message = "", rules = "0" }
    local file = io.open("/tmp/bwlimit.status", "r")
    if file then
        for line in file:lines() do
            local key, value = match(line, "^(%w+)=(.*)$")
            if key then status[key] = value end
        end
        file:close()
    end
    return status
end

local available = io.open("/etc/init.d/bwlimit", "r") and proxy.get("uci.bwlimit.config.")

if not available then
    ngx.print(ui_helper.createHeader(T"Bandwidth Limiter", false, false))
    ngx.print('<div class="modal-body update">')
    ngx.print(ui_helper.createMessages({ { content = T"The bandwidth limiter is not installed on this gateway.", level = "error" } }))
    ngx.print('</div>')
    ngx.print(ui_helper.createFooter())
    return
end

local mapParams = {
    enabled = "uci.bwlimit.config.enabled",
    disable_fastcache = "uci.bwlimit.config.disable_fastcache",
}

local mapValid = {
    enabled = post_helper.validateBoolean,
    disable_fastcache = post_helper.validateBoolean,
}

local rows = buildRows()
local deviceErrors = {}
local devicesChanged = false
local saved = false

if ngx.var.request_method == "POST" then
    local args = ngx.req.get_post_args()
    if args.action == "SAVE" then
        devicesChanged, deviceErrors = saveDevices(args, rows)
        for _, err in ipairs(deviceErrors) do
            message_helper.pushMessage(err, "error")
        end
        saved = #deviceErrors == 0
    end
end

local data, helpmsg = post_helper.handleQuery(mapParams, mapValid)

if devicesChanged then
    proxy.apply()
end

if data["disable_fastcache"] == nil or data["disable_fastcache"] == "" then
    data["disable_fastcache"] = "1"
end

-- Show the stored values (not the rejected input) after a save
local order
rows, order = buildRows()
local status = readStatus()

local statusText = statusMessage(status.message)
if status.state == "active" then
    statusText = format("%s (%s %s)", statusText, status.rules, T"device(s) limited")
end
if statusText == "" then statusText = T"not applied yet" end

-- Light like on the home card: grey off, green active, red error, orange being applied
local statusLight = "2"
if plain(data["enabled"]) ~= "1" then
    statusLight = "0"
elseif saved then
    statusLight = "2"
    statusText = T"Applying changes..."
elseif status.state == "error" then
    statusLight = "4"
elseif status.state == "active" then
    statusLight = "1"
end

local statusFinal = statusLight ~= "2" or #order == 0

ngx.print('\n\n')
ngx.print(ui_helper.createHeader(T"Bandwidth Limiter", false, false))
ngx.print('\n<div class="modal-body update">\n')
local lp = require("web.lp")
lp.setpath("/www/snippets/")
lp.include("tabs-wanservices.lp")
ngx.print('\n  <form class="form-horizontal" method="post" action="/modals/bwlimit-modal.lp">\n    ')
ngx.print(ui_helper.createMessages(message_helper.popMessages()))
ngx.print('\n      <fieldset>\n        ')
ngx.print(ui_helper.createSwitch(T"Enabled", "enabled", data["enabled"], nil, helpmsg["enabled"]),
          ui_helper.createSwitch(T"Turn Fast Cache off while limits are active", "disable_fastcache", data["disable_fastcache"], nil, helpmsg["disable_fastcache"]),
          '<div class="control-group"><label class="control-label">', esc(T"Status"), '</label>',
          '<div class="controls" id="bwlimit-status" data-final="', statusFinal and "1" or "0", '">', ui_helper.createSimpleLight(statusLight, esc(statusText)), '</div></div>')
ngx.print('<div class="bwlimit-notes" style="margin: 5px 0 20px 0; padding: 0 20px 0 12px; max-width: 900px; box-sizing: border-box;">',
          '<p style="margin: 0 0 8px 0;">', esc(T"Fast Cache speeds up routing but lets traffic skip the limiter: leave this on for the limits to work. It is turned back on when no limit is active."), '</p>',
          '<p style="margin: 0;">', esc(T"Speeds are in Mbit/s (for example 20 or 0.5). Leave a field empty for no limit. Download is internet to the device, upload is device to internet."), '</p>',
          '</div>\n')

-- If something was wrong, don't make the user type it all again
local typed = {}
if #deviceErrors > 0 then typed = ngx.req.get_post_args() end
local function field(name, label, class, size)
    ngx.print('<input type="text" class="', class, '" maxlength="', size, '" name="', name,
              '" placeholder="', esc(label), '" value="', esc(typed[name]), '"> ')
end
ngx.print('      <div id="bwlimit-add" style="margin: 0 0 20px 0;"><p><strong>', esc(T"Add an IP address by hand"), '</strong></p>')
field("new_ip", T"IP address", "span2", "15")
field("new_name", T"Name (optional)", "span2", "32")
field("new_down", T"Download", "span1", "8")
field("new_up", T"Upload", "span1", "8")
ngx.print('<p>', esc(T"IPv4 only. To remove it later, clear both its limits and save."), '</p></div>\n')

ngx.print('      <table class="table table-striped" id="bwlimit-table">\n        <thead><tr>')
ngx.print('<th>', esc(T"Device"), '</th><th>', esc(T"IP address"), '</th><th>', esc(T"MAC address"),
          '</th><th>', esc(T"Download (Mbit/s)"), '</th><th>', esc(T"Upload (Mbit/s)"), '</th>')
ngx.print('</tr></thead>\n        <tbody>\n')
if #order == 0 then
    ngx.print('<tr><td colspan="5">', esc(T"No device found."), '</td></tr>\n')
end
for _, id in ipairs(order) do
    local row = rows[id]
    local name = row.name ~= "" and row.name or T"Unknown"
    if row.manual then name = name .. " (" .. T"manual" .. ")"
    elseif not row.online then name = name .. " (" .. T"offline" .. ")" end
    ngx.print('<tr><td>', esc(name), '</td><td>', esc(row.ip), '</td><td>', esc(row.mac), '</td>',
              '<td><input type="text" class="span1" maxlength="8" name="down_', id, '" value="', esc(row.down), '"></td>',
              '<td><input type="text" class="span1" maxlength="8" name="up_', id, '" value="', esc(row.up), '"></td></tr>\n')
end
ngx.print('        </tbody>\n      </table>\n  </form>\n</div>\n')
ngx.print([===[
<script>
$("#bwlimit-table input, #bwlimit-add input").on("input", function () {
    $("#modal-no-change").hide();
    $("#modal-changes").removeClass("hide").show();
});
// The engine applies the changes after the page is built: ask again for a few seconds
// and update the status text, so there is no need to close and reopen the modal
(function () {
    var tries = 0, started = Date.now(), finished = false;
    function poll() {
        var node = $("#bwlimit-status");
        if (finished || !node.length || ++tries > 40) return;
        if (node.attr("data-final") === "1") return;
        $.ajax({url: "/modals/bwlimit-modal.lp", type: "GET", dataType: "html", cache: false})
            .done(function (html) {
                var fresh = $("<div>").append($.parseHTML(html, document, false)).find("#bwlimit-status");
                var current = $("#bwlimit-status");
                if (!current.length || !fresh.length || Date.now() - started < 3000) return;
                current.html(fresh.html());
                if (fresh.attr("data-final") === "1") finished = true;
            })
            .always(function () { window.setTimeout(poll, 1000); });
    }
    window.setTimeout(poll, 1000);
}());
</script>
]===])
-- Just saved: prepare what the home card should show and hand it over.
-- That way the card changes at once, without waiting for the (busy) router
if saved and plain(data["enabled"]) == "1" then
    local limited = {}
    for _, id in ipairs(order) do
        local row = rows[id]
        if row.saved and (row.down ~= "" or row.up ~= "") then
            local name = row.name ~= "" and row.name or (row.manual and row.ip or row.mac)
            limited[#limited + 1] = { name = name, down = row.down, up = row.up }
        end
    end
    sort(limited, function(x, y) return lower(x.name) < lower(y.name) end)

    ngx.print('<div id="bwlimit-preview" style="display:none"><div class="bwlimit-light">',
              ui_helper.createSimpleLight("2", T"Applying changes..."), '</div>')
    if #limited > 0 then
        ngx.print('<p class="subinfos">', format(N("<strong>%d</strong> " .. T"device with a limit",
                  "<strong>%d</strong> " .. T"devices with a limit", #limited), #limited), '</p>')
        -- same three lines the card shows
        for index = 1, #limited < 3 and #limited or 3 do
            local device = limited[index]
            ngx.print('<p class="subinfos">', esc(device.name), ': <strong>&darr; ',
                      device.down ~= "" and esc(device.down) or "&ndash;", ' &uarr; ',
                      device.up ~= "" and esc(device.up) or "&ndash;", '</strong> Mbit/s</p>')
        end
        if #limited > 3 then
            ngx.print('<p class="subinfos">', format(T"and %d more", #limited - 3), '</p>')
        end
    end
    ngx.print('</div>')
    ngx.print([===[
<script>
(function () {
    window.sessionStorage.setItem("bwlimitCard", $("#bwlimit-preview").html());
    function tellCard(windowOpen) {
        // while the window is open the card stays on "applying", the countdown starts on close
        window.bwlimitWindowOpen = windowOpen;
        window.sessionStorage.setItem("bwlimitSavedAt", Date.now());
        $(document).trigger("bwlimit:saved");
    }
    tellCard(true);
    $(document).off("hidden.bwlimit").on("hidden.bwlimit", function (e) {
        if (!$(e.target).hasClass("modal")) return;
        $(document).off("hidden.bwlimit");
        tellCard(false);
    });
}());
</script>
]===])
end
ngx.print(ui_helper.createFooter())
ngx.print('\n')