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
    header = T"IPv6",
    name = "ipv6",
    param = "IPv6",
    type = "text",
    readonly = true,
    attr = { input = { class="span1" } },
  },
  {--[5]
    header = T"MAC address",
    name = "macaddress",
    param = "MACAddress",
    type = "text",
    readonly = true,
    attr = { input = { class="span1" } },
    additional_class = 'data-type="mac"',
  },
  {--[6]
    header = T"InterfaceType",
    name = "interfacetype",
    param = "InterfaceType",
    type = "text",
    readonly = true,
    attr = { input = { class="span1" } },
  },
  {--[7]
    header = T"Priority",
    name = "priority",
    param = "Priority",
    type = "select",
	values = priorityvalues,
    attr = { select = { class="span2" } },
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
    header = T"Lease time",
    name = "dhcpLeaseTime",
    param = "DhcpLeaseTime",
    type = "text",
    readonly = true,
    attr = { input = { class="span1" } },
  },
  {--[10]
    header = T"Device Type",
    name = "devicetype",
    param = "DeviceType",
    type = "select",
    values = devicetypes,
    attr = { select = { class="span2" } },
  },
  {--[11]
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


--Construct the device type based on value of L2Interface
local devices_filter = function(data)
  --Display only the IP Address of physically connected devices
  if data["State"] and data["State"] == "0" then
     data["IPAddress"] = ""
  end

  --Display Interface Type to the user
  if data["L2Interface"] == "" then
    return false
  elseif match(data["L2Interface"], "^wl0") then
    data["InterfaceType"] = "wireless - 2.4GHz"
  elseif match(data["L2Interface"], "^wl1") then
    data["InterfaceType"] = "wireless - 5GHz"
  elseif match(data["L2Interface"], "eth*") then
    if data["Port"] and data["Port"] ~= "" then
      data["InterfaceType"] = format("Ethernet - %s",data["Port"])
    else
      data["InterfaceType"] = "Ethernet"
    end
  elseif match(data["L2Interface"], "moca*") then
    data["InterfaceType"] = "MoCA"
  end

  -- data["MACAddress"] = data["MACAddress"].."<br><div data-type='vendor'></div>"

  return true
end

local devices_data, devices_helpmsg = post_helper.handleTableQuery(devices_columns, devices_options, devices_filter , nil, device_valid)

for k, v in pairs (devices_data) do
   devices_data[k][1] = format("%s",v[1])
   devices_data[k][5] = format("%s",v[5])

    local connected, lease = tonumber(v[8]), tonumber(v[9])
    v[8], v[9] = "-", "-"

    if v[1] == "1" and connected then
      local elapsed = os.time() - connected
      -- secondsToTime returns nil on negative values (router clock not synced yet)
      v[8] = post_helper.secondsToTime(elapsed) or "-"
      if lease then
        v[9] = post_helper.secondsToTime(lease - elapsed % lease) or T"Infinite"
      end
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
      ');  ngx.print( ui_helper.createTable(devices_columns, devices_data, devices_options, nil, devices_helpmsg) ); ngx.print('\
    </fieldset>\
  </form>\
</div>\
<script>\
$(document).ready(function () {\
  // The router has a single web worker and each vendor lookup blocks it:\
  // ask one MAC at a time, and remember the answers\
  var cache = window.deviceVendorCache = window.deviceVendorCache || {};\
  var queue = [];\
\
  function show(item, vendor) {\
    item.div.removeClass("fa fa-sync fa-spin").text(vendor);\
    if (vendor !== "Unknown" && vendor !== "Error") {\
      item.name.append($("<div></div>").text("(" + vendor + ")"));\
    }\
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
  $("td[data-type=mac]").each(function () {\
    var mac = $.trim($(this).text());\
    if (!/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(mac)) return;\
    var name = $(this).closest("tr").children("td").eq(1);\
    if ($.trim(name.text()).indexOf("Unknown-") !== 0) name = $();\
    var div = $("<div data-type=vendor></div>");\
    $(this).append("<br>", div);\
    var item = { mac: mac, div: div, name: name };\
    // random/private MAC (typical of phones): there is no vendor to look up\
    if (/^.[26ae]/i.test(mac)) show(item, "Private MAC");\
    else queue.push(item);\
  });\
  next();\
});\
</script>\
');  ngx.print( ui_helper.createFooter() ); ngx.print('\
'); 
