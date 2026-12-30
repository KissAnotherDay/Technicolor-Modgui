--pretranslated: do not change this file
 
-- Enable localization
gettext.textdomain('webui-core')

local proxy = require("datamodel")
local ui_helper = require("web.ui_helper")
local message_helper = require("web.uimessage_helper")
local post_helper = require("web.post_helper")
local content_helper = require("web.content_helper")
local table, string = table, string
local tonumber = tonumber
local format = string.format


-- FriendlyName edited in the device list lives in rpc.hosts.host.
local function plain(value)
  if string.untaint then value = string.untaint(value) end
  return type(value) == "string" and value or ""
end
local function esc(value)
  return plain(value):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
end
local host_names = {}
do
  local ok, result = pcall(proxy.get, "rpc.hosts.host.")
  if ok and type(result) == "table" then
    local ok2, rows = pcall(content_helper.convertResultToObject, "rpc.hosts.host.", result)
    if ok2 and type(rows) == "table" then
      for _, host in ipairs(rows) do
        if plain(host.MACAddress) ~= "" then
          host_names[plain(host.MACAddress):lower()] = {
            friendly = plain(host.FriendlyName), hostname = plain(host.HostName),
          }
        end
      end
    end
  end
end
local function display_name(host)
  local names = host_names[plain(host.MACAddress):lower()] or {}
  if names.friendly and names.friendly ~= "" then return names.friendly end
  if plain(host.HostName) ~= "" then return plain(host.HostName) end
  if names.hostname and names.hostname ~= "" then return names.hostname end
  return format("%s-%s", T"Unknown", plain(host.MACAddress))
end
local function format_bytes(value)
  local bytes = tonumber(value)
  if not bytes then return "-" end
  if bytes >= 1073741824 then return format("%.1f GB", bytes / 1073741824) end
  if bytes >= 1048576 then return format("%.1f MB", bytes / 1048576) end
  if bytes >= 1024 then return format("%.1f KB", bytes / 1024) end
  return format("%d B", bytes)
end
local function format_speed(value)
  local rate = tonumber(value)
  if not rate or rate <= 0 then return "-" end
  local mbps = rate / 1000
  if mbps == math.floor(mbps) then return format("%d Mbps", mbps) end
  return format("%.1f Mbps", mbps)
end
-- Discover every AP (main, guest and extra bands) instead of assuming
-- ap0/ap1. An AP entry names its SSID iface, whose radio gives the real
-- band through supported_frequency_bands, never the AP index.
local function rows(path)
  local ok, result = pcall(proxy.get, path)
  if not ok or type(result) ~= "table" then return {} end
  local ok2, converted = pcall(content_helper.convertResultToObject, path, result)
  return ok2 and type(converted) == "table" and converted or {}
end
local function value(path)
  local ok, result = pcall(proxy.get, path)
  if ok and type(result) == "table" and result[1] then return plain(result[1].value) end
  return ""
end
local function shown(field)
  local text = plain(field)
  return text ~= "" and text or "-"
end

local ssid_radio = {}
for _, ssid in ipairs(rows("rpc.wireless.ssid.")) do
  local name = plain(ssid.paramindex):match("@([^%.]+)")
  if name and plain(ssid.radio) ~= "" then ssid_radio[name] = plain(ssid.radio) end
end
local band_by_radio = {}
local function band_label(radio)
  if not radio or not radio:match("^[%w_%-]+$") then return "-" end
  if band_by_radio[radio] == nil then
    local band = value("rpc.wireless.radio.@" .. radio .. ".supported_frequency_bands")
    band_by_radio[radio] = band ~= "" and band or "-"
  end
  return band_by_radio[radio]
end
-- EasyMesh backhaul APs are infrastructure, not client networks.
local function is_backhaul_only(iface)
  if not iface:match("^[%w_%-]+$") then return false end
  local base = "uci.wireless.wifi-iface.@" .. iface .. "."
  return value(base .. "backhaul") == "1" and value(base .. "fronthaul") ~= "1"
end

-- Hostnames for stations; guest clients need not sit on br-lan.
local sys_hosts = {}
for _, host in ipairs(rows("sys.hosts.host.")) do
  local mac = plain(host.MACAddress):lower()
  if mac ~= "" and not sys_hosts[mac] then sys_hosts[mac] = host end
end

-- Disconnected/Authenticated-only entries linger after a station leaves
-- or roams, so they never become rows. Empty state falls back to the
-- flags/RSSI pair other pages use to spot a live station.
local function is_connected(station)
  local state = plain(station.state)
  if state ~= "" then
    return state ~= "Disconnected" and state ~= "Authenticated"
  end
  local rssi = plain(station.rssi)
  return plain(station.flags) ~= "" and rssi ~= "" and rssi ~= "0"
end
-- Same MAC on several APs: keep the latest association.
local function is_newer(candidate, current)
  local cand = tonumber(plain(candidate.last_assoc_timestamp))
  local cur = tonumber(plain(current.last_assoc_timestamp))
  if cand and cur and cand ~= cur then return cand > cur end
  -- assoc_time is association duration: smaller means it joined later.
  cand, cur = tonumber(plain(candidate.assoc_time)), tonumber(plain(current.assoc_time))
  if cand and cur and cand ~= cur then return cand < cur end
  cand = tonumber(plain(candidate.last_rssi)) or -100
  cur = tonumber(plain(current.last_rssi)) or -100
  return cand > cur
end

local best, order = {}, {}
local aps = rows("rpc.wireless.ap.")
table.sort(aps, function(a, b) return plain(a.paramindex) < plain(b.paramindex) end)
for _, ap in ipairs(aps) do
  local ap_name = plain(ap.paramindex):match("@([^%.]+)")
  local iface = plain(ap.ssid)
  if ap_name and ap_name:match("^[%w_%-]+$") and not is_backhaul_only(iface) then
    local band = band_label(ssid_radio[iface])
    for _, station in ipairs(rows("rpc.wireless.ap.@" .. ap_name .. ".station.")) do
      local mac = plain(station.paramindex):match("@([^%.]+)")
      if mac and mac:match("^[%x:%-]+$") and is_connected(station) then
        local key = mac:lower()
        if not best[key] then
          best[key] = {station = station, band = band, mac = mac}
          order[#order + 1] = key
        elseif is_newer(station, best[key].station) then
          best[key] = {station = station, band = band, mac = mac}
        end
      end
    end
  end
end

local datarows = {}
for _, key in ipairs(order) do
  local entry = best[key]
  local station = entry.station
  local host = sys_hosts[key] or {MACAddress = entry.mac, HostName = ""}
  local last_rssi = tonumber(plain(station.last_rssi)) or -100
  local quality, light
  if last_rssi > -41 then
    quality, light = T"Excellent", "1"
  elseif last_rssi > -55 then
    quality, light = T"Good", "1"
  elseif last_rssi > -71 then
    quality, light = T"Ok", "1"
  elseif last_rssi > -81 then
    quality, light = T"Satisfactory", "3"
  else
    quality, light = T"Limited. Expect dropouts.", "4"
  end
  datarows[#datarows + 1] = {
    display_name(host), shown(station.capabilities),
    format_speed(plain(station.tx_phy_rate)), light, quality,
    shown(station.last_rssi), shown(station.av_rssi), shown(station.rssi),
    format_bytes(plain(station.tx_bytes)), format_bytes(plain(station.rx_bytes)),
    entry.band,
  }
end
table.sort(datarows, function(a, b)
  local a_name, b_name = plain(a[1]):lower(), plain(b[1]):lower()
  if a_name ~= b_name then return a_name < b_name end
  return plain(a[11]) < plain(b[11])
end)

local headers = {T"Name", T"Capabilities", T"Max Speed", "", T"Signal Quality",
  T"Last RSSI", T"Avg RSSI", "RSSI", T"Tx Bytes", T"Rx Bytes", T"Band"}
  ngx.print(ui_helper.createHeader(T"WiFi Nurse", false, true))
  ngx.print('<div class="modal-body update">')
	local lp = require("web.lp")
    lp.setpath("/www/snippets/")
    lp.include("tabs-device.lp")
	ngx.print('<form class="form-horizontal" method="post" action="modals/wifi-nurse-modal.lp">')
    ngx.print(ui_helper.createMessages(message_helper.popMessages()))
      ngx.print("<legend>" .. esc(T"WiFi Nurse") .. "</legend><fieldset>")
      ngx.print([[
<style>
.nurse-wrap{overflow-x:auto}
.nurse-table{width:100%;border-collapse:collapse;font-size:13px}
.nurse-table th,.nurse-table td{padding:8px 10px;text-align:left;vertical-align:top;border-bottom:1px solid rgba(127,127,127,.25);white-space:nowrap}
.nurse-table th{color:#1f7ae0;border-bottom:2px solid rgba(127,127,127,.45)}
.nurse-table td.nurse-name,.nurse-table td.nurse-caps{white-space:normal;min-width:150px}
.nurse-table td.nurse-caps{min-width:260px;opacity:.85;line-height:1.5}
</style>
<div class="nurse-wrap"><table class="nurse-table"><thead><tr>]])
      for _, header in ipairs(headers) do
        ngx.print(format("<th>%s</th>", esc(header)))
      end
      ngx.print("</tr></thead><tbody>")
      if #datarows == 0 then
        ngx.print('<tr><td colspan="11">-</td></tr>')
      end
      for _, row in ipairs(datarows) do
        ngx.print(format(
          '<tr><td class="nurse-name">%s</td><td class="nurse-caps">%s</td><td>%s</td><td>%s</td>'
          .. '<td>%s</td><td>%s</td><td>%s</td><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>',
          esc(row[1]), esc(row[2]), esc(row[3]),
          ui_helper.createSimpleLight(row[4] == "1" and "1" or "0", ""),
          esc(row[5]), esc(row[6]), esc(row[7]), esc(row[8]), esc(row[9]), esc(row[10]), esc(row[11])))
      end
      ngx.print("</tbody></table></div>")
	  ngx.print('\
	  </fieldset>\
  </form>\
</div>\
');  ngx.print( ui_helper.createFooter() ); ngx.print('\
'); 