--pretranslated: do not change this file
 
-- Enable localization
gettext.textdomain('webui-core')

local ui_helper = require("web.ui_helper")
local message_helper = require("web.uimessage_helper")
local post_helper = require("web.post_helper")
local string, ngx, os = string, ngx, os
local tonumber = tonumber
local format, match = string.format, string.match
local gOrV = post_helper.getOrValidation
local vSIDN = post_helper.validateStringIsDomainName
local gVIES = post_helper.getValidateInEnumSelect
local pattern = "^Unknown%-%x%x:%x%x:%x%x:%x%x:%x%x:%x%x$"
local proxy = require("datamodel")
local content_helper = require("web.content_helper")

local function validateUnknownHostname(value)
   return value:match(pattern)
end

-- devices forwarding rules
local devicetypes = {
    { "Generic", T"Generic" },
    { "DesktopComputer", T"DesktopComputer" },
    { "Laptop", T"Laptop" },
    { "STB", T"STB" },
    { "PDA", T"PDA" },
    { "GS", T"GS" },
    { "Phone", T"Phone" },
    { "GSM", T"GSM" },
    { "Printer", T"Printer" },
    { "Storage", T"Storage" },
    { "None", T"None" },
}
local priorityvalues = {
	{ "1", T"Priority"},
	{ "0", T"Normal"},
}
local devices_columns = {
  {--[1]
    header = T"Status",
    name = "state",
    param = "State",
    type = "light",
    readonly = true,
    attr = { input = { class="span1" } },
  },
  {--[2]
    header = T"Hostname",
    name = "FriendlyName",
    param = "FriendlyName",
    type = "text",
    attr = { input = { class="span3" } },
  },
  {--[3]
    header = T"IPv4",
    name = "ipv4",
    param = "IPv4",
    type = "text",
    readonly = true,
    attr = { input = { class="span1" } },
  },
  {--[4]
    header = T"MAC address",
    name = "macaddress",
    param = "MACAddress",
    type = "text",
    readonly = true,
    attr = { input = { class="span1" } },
    additional_class = 'data-type="mac"',
  },
  {--[5]
    header = T"InterfaceType",
    name = "interfacetype",
    param = "InterfaceType",
    type = "text",
    readonly = true,
    attr = { input = { class="span1" } },
  },
  {--[6]
    header = T"Speed",
    name = "speed",
    param = "Speed",
    type = "text",
    readonly = true,
    attr = { input = { class="span1" } },
  },
  {--[7]
    header = T"Signal",
    name = "signal",
    param = "Signal",
    type = "text",
    readonly = true,
    attr = { input = { class="span1" } },
  },
  {--[8]
    header = T"Connection Time",
    name = "ConnectionTime",
    param = "ConnectedTime",
    type = "text",
    readonly = true,
    attr = { input = { class="span1" } },
  },
  {--[9]
    header = T"Device Type",
    name = "devicetype",
    param = "DeviceType",
    type = "select",
    values = devicetypes,
    attr = { select = { class="span2" } },
  },
  {--[10]
    header = T"SSID",
    name = "ssid",
    param = "SSID",
    type = "text",
    readonly = true,
    attr = { input = { class="span1" } },
  },
}

-- Names sent by devices often contain spaces or underscores: accept them too,
-- otherwise Priority and Device Type can't be saved for those devices
local function validateSimpleName(value)
   return #value <= 63 and value:match("^%w[%w _%-]*$")
end

local device_valid = {
    FriendlyName = gOrV(vSIDN, validateUnknownHostname, validateSimpleName),
	DeviceType = gVIES(devicetypes),
	Priority = gVIES(priorityvalues),
}
local devices_options = {
    canEdit = true,
    canAdd = false,
    canDelete = false,
    tableid = "devices",
    basepath = "rpc.hosts.host.",
}


-- Wi-Fi station details by MAC: signal and standard.
local function plain(value)
  if string.untaint then value = string.untaint(value) end
  return type(value) == "string" and value or ""
end
local station_info = {}
local arp_ip = {}
do
  local f = io.open("/proc/net/arp")
  if f then
    for line in f:lines() do
      local ip, mac = line:match("^(%d+%.%d+%.%d+%.%d+)%s+%S+%s+%S+%s+(%S+)")
      if ip and mac and mac ~= "00:00:00:00:00:00" then arp_ip[mac:lower()] = ip end
    end
    f:close()
  end
end
local host_info = {}
do
  local function plain(value)
    if string.untaint then value = string.untaint(value) end
    return type(value) == "string" and value or ""
  end
  local function rows(path)
    local ok, result = pcall(proxy.get, path)
    if not ok or type(result) ~= "table" then return {} end
    local ok2, converted = pcall(content_helper.convertResultToObject, path, result)
    return ok2 and type(converted) == "table" and converted or {}
  end
  for _, host in ipairs(rows("rpc.hosts.host.")) do
    if plain(host.MACAddress) ~= "" then
      -- IPv4 only carries connected/stale addresses; a private/spoofed MAC
      -- record can be offline while its DHCP lease still knows the IP.
      local ip = plain(host.IPv4):match("%S+") or plain(host.IPAddress):match("%S+")
        or plain(host.DhcpLeaseIP):match("%S+") or arp_ip[plain(host.MACAddress):lower():gsub("-", ":")] or ""
      host_info[plain(host.MACAddress):lower():gsub("-", ":")] = {
        name = plain(host.FriendlyName), priority = plain(host.Priority),
        type = plain(host.DeviceType), ip = ip,
      }
    end
  end
  for _, ap in ipairs(rows("rpc.wireless.ap.")) do
    local ap_name = plain(ap.paramindex):match("@([^%.]+)")
    if ap_name then
      for _, station in ipairs(rows("rpc.wireless.ap.@" .. ap_name .. ".station.")) do
        local mac = plain(station.paramindex):match("@([^%.]+)")
        if mac and plain(station.rssi) ~= "" and plain(station.rssi) ~= "0" then
          local caps = (plain(station.capabilities) .. " " .. plain(station.flags)):lower()
          local standard = caps:find("11ax", 1, true) and "ax"
            or caps:find("11ac", 1, true) and "ac"
            or caps:find("11n", 1, true) and "n" or ""
          station_info[mac:lower()] = {rssi = plain(station.rssi), standard = standard}
        end
      end
    end
  end
end

--Construct the device type based on value of L2Interface
local devices_filter = function(data)
  --Display only the IP Address of physically connected devices
  if data["State"] and data["State"] == "0" then
     data["IPAddress"] = ""
  end

  --Display Interface Type to the user
  if not data["L2Interface"] or data["L2Interface"] == "" then
    return false
  elseif match(data["L2Interface"], "^wl0") then
    data["InterfaceType"] = "wireless - 2.4GHz"
  elseif match(data["L2Interface"], "^wl1") then
    data["InterfaceType"] = "wireless - 5GHz"
  elseif match(data["L2Interface"], "^eth") then
    if data["Port"] and data["Port"] ~= "" then
      data["InterfaceType"] = format("Ethernet - %s",data["Port"])
    else
      data["InterfaceType"] = "Ethernet"
    end
  elseif match(data["L2Interface"], "^moca") then
    data["InterfaceType"] = "MoCA"
  end

  local speed = tonumber(data["Speed"])
  data["Speed"] = speed and speed > 0 and format("%s Mbps", speed) or "-"
  if plain(data["IPv4"]) == "" then
    local host = host_info[plain(data["MACAddress"]):lower():gsub("-", ":")]
    if host and host.ip ~= "" then data["IPv4"] = host.ip end
  end
  local info = station_info[plain(data["MACAddress"]):lower()]
  if info then
    data["Signal"] = info.rssi .. " dBm" .. (info.standard ~= "" and (" · " .. info.standard) or "")
  else
    data["Signal"] = "-"
  end

  return true
end

if ngx.req.get_method() == "POST" then
  local args = ngx.req.get_post_args()
  if args.action == "editdevice" and args.mac then
    local function plain(value)
      if string.untaint then value = string.untaint(value) end
      return type(value) == "string" and value or ""
    end
    local hosts = proxy.get("rpc.hosts.host.")
    hosts = content_helper.convertResultToObject("rpc.hosts.host.", hosts)
    local saved = false
    for _, host in ipairs(hosts or {}) do
      if plain(host.MACAddress):lower() == plain(args.mac):lower() then
        local base = "rpc.hosts.host." .. plain(host.paramindex) .. "."
        if args.hostname then
          if device_valid.FriendlyName(plain(args.hostname)) then
            proxy.set(base .. "FriendlyName", plain(args.hostname)); saved = true
          else saved = false; break end
        end
        local priority = plain(args.priority)
        if priority == "0" or priority == "1" then
          proxy.set(base .. "Priority", priority); saved = true
        elseif args.priority then saved = false; break end
        if args.devicetype then
          if device_valid.DeviceType(plain(args.devicetype)) then
            proxy.set(base .. "DeviceType", plain(args.devicetype)); saved = true
          else saved = false; break end
        end
        break
      end
    end
    ngx.header.content_type = "text/plain"
    ngx.print(saved and "ok" or "error")
    ngx.exit(ngx.HTTP_OK)
  end
end

local devices_data, devices_helpmsg = post_helper.handleTableQuery(devices_columns, devices_options, devices_filter , nil, device_valid)

for k, v in pairs (devices_data) do
   devices_data[k][1] = format("%s",v[1])
   devices_data[k][5] = format("%s",v[5])

    local connected = tonumber(v[8])
    v[8] = "-"

    if v[1] == "1" and connected then
      local elapsed = os.time() - connected
      -- secondsToTime returns nil on negative values (router clock not synced yet)
      v[8] = post_helper.secondsToTime(elapsed) or "-"
    end
end


  ngx.print('\
\
');  ngx.print( ui_helper.createHeader(T"Devices", false, true) ); ngx.print('\
<div class="modal-body update no-save">\
');
	local lp = require("web.lp")
    lp.setpath("/www/snippets/")
    lp.include("tabs-device.lp")
  ngx.print('\
  <form class="form-horizontal" method="post" action="modals/device-modal.lp">\
    ');  
    ngx.print(ui_helper.createMessages(message_helper.popMessages()))
      ngx.print('\
\
    <fieldset>\
      <legend>');  ngx.print( T"Devices" ); ngx.print('</legend>\
      ');        local function esc(value)
        if string.untaint then value = string.untaint(value) end
        return tostring(value or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
      end
      local groups = {wifi24 = {}, wifi5 = {}, ethernet = {}, other = {}}
      for _, row in ipairs(devices_data) do
        local interface = tostring(row[5] or "")
        local group = interface:find("2.4GHz", 1, true) and groups.wifi24
          or interface:find("5GHz", 1, true) and groups.wifi5
          or interface:find("Ethernet", 1, true) and groups.ethernet or groups.other
        group[#group + 1] = row
      end
      local wifi_count = #groups.wifi24 + #groups.wifi5
      local function device_html(row)
        local online = tostring(row[1]) == "1"
        local details = {}
        local function detail(label, value)
          if value and plain(value) ~= "" and plain(value) ~= "-" then
            details[#details + 1] = string.format('<div class="dev-detail"><span>%s</span><span class="dev-value">%s</span></div>', esc(label), esc(value))
          end
        end
        detail("IPv4", row[3]); detail("MAC", row[4]); detail(T"InterfaceType", row[5])
        local host = host_info[plain(row[4]):lower()] or {}
        local type_options = {}
        for _, option in ipairs(devicetypes) do
          type_options[#type_options + 1] = string.format('<option value="%s"%s>%s</option>',
            esc(option[1]), host.type == option[1] and " selected" or "", esc(option[2]))
        end
        details[#details + 1] = string.format(
          '<div class="dev-detail"><span>%s</span><span class="dev-value dev-hostname-text">%s</span></div>'
          .. '<div class="dev-detail"><span>%s</span><span class="dev-value dev-priority-text">%s</span></div>',
          esc(T"Hostname"), esc(host.name ~= "" and host.name or row[2]),
          esc(T"Priority"), esc(host.priority == "1" and T"Priority" or T"Normal"))
        details[#details + 1] = string.format(
          '<div class="dev-edit" data-mac="%s" data-normal="%s" data-priority-label="%s">'
          .. '<div class="dev-detail"><span>%s</span><input type="text" class="dev-hostname" value="%s" data-original="%s"></div>'
          .. '<div class="dev-detail"><span>%s</span><select class="dev-priority" data-original="%s"><option value="0"%s>%s</option><option value="1"%s>%s</option></select></div>'
          .. '<div class="dev-detail"><span>%s</span><select class="dev-type" data-original="%s">%s</select></div>'
          .. '<button type="button" class="btn dev-save" data-label="%s">%s</button></div>',
          esc(row[4]), esc(T"Normal"), esc(T"Priority"),
          esc(T"Hostname"), esc(host.name ~= "" and host.name or row[2]), esc(host.name ~= "" and host.name or row[2]),
          esc(T"Priority"), esc(host.priority == "1" and "1" or "0"), host.priority ~= "1" and " selected" or "", esc(T"Normal"),
          host.priority == "1" and " selected" or "", esc(T"Priority"),
          esc(T"Device Type"), esc(host.type or ""), table.concat(type_options), esc(T"Save"), esc(T"Save"))
        detail(T"Speed", row[6]); detail(T"Signal", row[7]); detail(T"Connection Time", row[8])
        detail(T"Device Type", row[9]); detail("SSID", row[10])
        return string.format(
          '<details class="dev-item%s"><summary>%s<span class="dev-name">%s<span class="dev-vendor" data-mac="%s"></span></span><span class="dev-ip">%s</span><button type="button" class="dev-pencil" title="%s" aria-label="%s"><i class="fa fa-pencil-alt"></i></button></summary><div class="dev-details">%s</div></details>',
          online and "" or " dev-offline", ui_helper.createSimpleLight(online and "1" or "0", ""),
          esc(row[2]), esc(row[4]), esc(row[3]), esc(T"Edit"), esc(T"Edit"), table.concat(details))
      end
      local function group_html(title, icon, rows)
        local items = {}
        for _, row in ipairs(rows) do items[#items + 1] = device_html(row) end
        if #items == 0 then items[1] = '<div class="dev-empty">-</div>' end
        return string.format('<div class="dev-group"><div class="dev-group-title"><i class="%s"></i> %s</div>%s</div>',
          icon, esc(title), table.concat(items))
      end
      ngx.print([[
<style>
.dev-summary{display:flex;gap:24px;justify-content:space-around;text-align:center;margin:10px 0 22px}
.dev-count{font-size:42px;line-height:1;color:#1f7ae0}
.dev-count-label{font-size:20px;color:#1f7ae0;margin-top:6px}
.dev-columns{display:grid;grid-template-columns:1fr 1fr;gap:28px}
@media(max-width:900px){.dev-columns{grid-template-columns:1fr}}
.dev-group-title{font-size:17px;color:#1f7ae0;border-bottom:2px solid rgba(127,127,127,.45);padding:8px 2px;margin-bottom:4px}
.dev-item{border-bottom:1px solid rgba(127,127,127,.25)}
.dev-item summary{display:flex;align-items:center;gap:9px;padding:11px 2px;cursor:pointer;list-style:none}
.dev-item summary::-webkit-details-marker{display:none}
.dev-item summary:after{content:"▾";opacity:.6}
.dev-item[open] summary:after{content:"▴"}
.dev-name{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.dev-ip{opacity:.55;font-size:12px}
.dev-offline{opacity:.45}
.dev-pencil{margin-left:auto;min-width:30px;height:30px;padding:4px 7px;background:rgba(127,127,127,.12);border:1px solid rgba(127,127,127,.55);border-radius:6px;color:inherit;font-size:13px;line-height:1;cursor:pointer;opacity:.85}
.dev-pencil:hover{opacity:1;background:rgba(127,127,127,.28);border-color:rgba(127,127,127,.9)}
.dev-vendor{display:block;opacity:.55;font-size:12px}
.dev-edit{display:none;margin-top:8px}
.dev-edit.open{display:block}
.dev-edit input,.dev-edit select{max-width:190px}
.dev-save{margin-top:6px}
.dev-details{padding:2px 2px 12px 20px}
.dev-detail{display:flex;justify-content:space-between;gap:14px;padding:3px 0;font-size:13px}
.dev-detail span{opacity:.6}.dev-empty{padding:11px 2px;opacity:.45}
</style>
]])
      ngx.print(string.format(
        '<div class="dev-summary"><div><div class="dev-count">%d</div><div class="dev-count-label"><i class="fa fa-wifi"></i> WiFi</div></div>'
        .. '<div><div class="dev-count">%d</div><div class="dev-count-label"><i class="fa fa-sitemap"></i> %s</div></div>'
        .. '</div>',
        wifi_count, #groups.ethernet, "Ethernet"))
      ngx.print('<div class="dev-columns"><div>')
      ngx.print(group_html("WiFi-2.4GHz", "fa fa-wifi", groups.wifi24))
      ngx.print(group_html("WiFi-5GHz", "fa fa-wifi", groups.wifi5))
      ngx.print('</div><div>')
      ngx.print(group_html(T"Ethernet Ports", "fa fa-sitemap", groups.ethernet))
      if #groups.other > 0 then ngx.print(group_html(T"Other", "fa fa-question-circle", groups.other)) end
      ngx.print('</div></div>'); ngx.print('\
    </fieldset>\
  </form>\
</div>\
<script>\
$(document).ready(function () {\
  $(".dev-pencil").on("click", function (event) {\
    event.preventDefault();\
    event.stopPropagation();\
    var item = $(this).closest(".dev-item");\
    item.prop("open", true);\
    item.find(".dev-edit").toggleClass("open");\
  });\
  $(".dev-save").on("click", function () {\
    var button = $(this);\
    var box = button.closest(".dev-edit");\
    var data = { action: "editdevice", mac: box.data("mac"),\
      CSRFtoken: $("meta[name=CSRFtoken]").attr("content") };\
    var fields = { hostname: ".dev-hostname", priority: ".dev-priority", devicetype: ".dev-type" };\
    $.each(fields, function (key, selector) {\
      var input = box.find(selector);\
      if (input.val() !== input.data("original")) data[key] = input.val();\
    });\
    if (Object.keys(data).length <= 3) {\
      button.text("✓"); setTimeout(function () { box.removeClass("open"); button.text(button.data("label")); }, 900);\
      return;\
    }\
    button.prop("disabled", true).text("...");\
    $.ajax({\
      url: "/modals/device-modal.lp", method: "POST", data: data,\
      success: function () {\
        $.each(fields, function (key, selector) {\
          var input = box.find(selector);\
          input.data("original", input.val());\
        });\
        if (data.hostname) {\
          var item = box.closest(".dev-item");\
          item.find(".dev-name").contents().first().replaceWith(document.createTextNode(data.hostname));\
          item.find(".dev-hostname-text").text(data.hostname);\
        }\
        if (data.priority !== undefined) {\
          box.closest(".dev-item").find(".dev-priority-text")\
            .text(data.priority === "1" ? box.data("priority-label") : box.data("normal"));\
        }\
        button.prop("disabled", false).text("✓");\
        setTimeout(function () { box.removeClass("open"); button.text(button.data("label")); }, 900);\
      },\
      error: function () {\
        button.prop("disabled", false).text("✗");\
        setTimeout(function () { button.text(button.data("label")); }, 1500);\
      }\
    });\
  });\
  // The router has a single web worker and each vendor lookup blocks it:\
  // ask one MAC at a time, and remember the answers\
  var cache = window.deviceVendorCache = window.deviceVendorCache || {};\
  var queue = [];\
\
  function show(item, vendor) {\
    item.div.removeClass("fa fa-sync fa-spin").text(vendor);\
  }\
\
  function next() {\
    var item = queue.shift();\
    // skip rows that are no longer on screen (table reloaded)\
    while (item && !document.body.contains(item.div[0])) item = queue.shift();\
    if (!item) return;\
    if (cache[item.mac]) {\
      show(item, cache[item.mac]);\
      return next();\
    }\
    item.div.addClass("fa fa-sync fa-spin");\
    $.ajax({\
      url: "/modals/modgui-modal.lp?auto_update=true",\
      method: "POST",\
      timeout: 5000,\
      data: { action: "getVendor", mac: item.mac, CSRFtoken: $("meta[name=CSRFtoken]").attr("content") },\
      success: function (data) {\
        var vendor = $.trim(data);\
        if (!vendor || vendor.length > 100 || vendor.charAt(0) === "<") vendor = "Unknown";\
        cache[item.mac] = vendor;\
        show(item, vendor);\
      },\
      error: function () { show(item, "Error"); },\
      complete: function () { setTimeout(next, 600); }\
    });\
  }\
\
  $(".dev-vendor").each(function () {\
    var mac = $(this).data("mac");\
    if (!/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(mac)) return;\
    var item = { mac: mac, div: $(this), name: $() };\
    // random/private MAC (typical of phones): there is no vendor to look up\
    if (/^.[26ae]/i.test(mac)) show(item, "Private MAC");\
    else queue.push(item);\
  });\
  next();\
});\
</script>\
');  ngx.print( ui_helper.createFooter() ); ngx.print('\
'); 
