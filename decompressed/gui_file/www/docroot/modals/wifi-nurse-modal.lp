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
--Funtion that gets information of a particular wireless station, the parameter received is the MAC address
local stationConf = {}
local getStationData = function(stationMAC)
		stationConf = {}
		local stationPath = format("rpc.wireless.ap.@ap0.station.@%s.", stationMAC)
		stationConf = {
				state = stationPath .. "state",
				flags = stationPath .. "flags",
				capabilities = stationPath .. "capabilities",
				last_rssi = stationPath .. "last_rssi",
				rssi = stationPath .. "rssi",
				av_rssi = stationPath .. "av_rssi",
				rx_bytes = stationPath .. "rx_bytes",
				tx_bytes = stationPath .. "tx_bytes",
				tx_phy_rate = stationPath .. "tx_phy_rate",
				rx_phy_rate = stationPath .. "rx_phy_rate",
		}

		local m_status, m_error = content_helper.getExactContent(stationConf)

		stationConf["radio"] = "2.4GHz"
		return m_status
end

local getStationData5G = function(stationMAC)
		stationConf = {}
		local stationPath = format("rpc.wireless.ap.@ap1.station.@%s.", stationMAC)
		stationConf = {
			state = stationPath .. "state",
			flags = stationPath .. "flags",
			capabilities = stationPath .. "capabilities",
			last_rssi = stationPath .. "last_rssi",
			rssi = stationPath .. "rssi",
			av_rssi = stationPath .. "av_rssi",
			rx_bytes = stationPath .. "rx_bytes",
			tx_bytes = stationPath .. "tx_bytes",
			tx_phy_rate = stationPath .. "tx_phy_rate",
			rx_phy_rate = stationPath .. "rx_phy_rate",
		}

		local m_status, m_error = content_helper.getExactContent(stationConf)
		stationConf["radio"] = "5GHz"
		return m_status
end

local hosts = proxy.get("sys.hosts.host.")
local hosts = content_helper.convertResultToObject("sys.hosts.host.",hosts)

local datarows ={}
local index = 1

--Only handle the devices that on "br-lan", others will be filtered out.
for x = 1, #hosts, 1 do
    if hosts[x].L3Interface == "br-lan" then
			local n_status
			--Here the WiFi Nurse info is populated
			if hosts[x].InterfaceType == "wireless" then
				n_status= getStationData(hosts[x].MACAddress)
				if tostring(n_status) == "true" then
					datarows[index]={}
					datarows[index][1] = display_name(hosts[x])
					datarows[index][2] = stationConf["capabilities"]
					datarows[index][3] = format_speed(stationConf["tx_phy_rate"])
					datarows[index][4] = "5"

					local lastRSSI = tonumber(stationConf["last_rssi"]) or -100
					if stationConf["state"] ~= "Disconnected" then
						if lastRSSI > -41 then
							datarows[index][5] = T"Excellent"
							datarows[index][4] = "1"
						else
							if lastRSSI > -55 then
								datarows[index][5] = T"Good"
								datarows[index][4] = "1"
							else
								if lastRSSI > - 71 then
									datarows[index][5] = T"Ok"
									datarows[index][4] = "1"
								else
									if lastRSSI > - 81 then
										datarows[index][5] = T"Satisfactoy"
										datarows[index][4] = "3"
									else
										datarows[index][5] = T"Limited. Expect dropouts."
										datarows[index][4] = "4"
									end
								end
							end
						end
					else
						datarows[index][5] = T"Disconnected"
						datarows[index][4] = "5"
					end

					datarows[index][6] = stationConf["last_rssi"]
					datarows[index][7] = stationConf["av_rssi"]
					datarows[index][8] = stationConf["rssi"]
					datarows[index][9] = format_bytes(stationConf["tx_bytes"])
					datarows[index][10] = format_bytes(stationConf["rx_bytes"])
					datarows[index][11] = stationConf["radio"]
					index = index + 1
				end

				n_status= getStationData5G(hosts[x].MACAddress)

				if tostring(n_status) == "true" then
					datarows[index]={}
					datarows[index][1] = display_name(hosts[x])
					datarows[index][2] = stationConf["capabilities"]
					datarows[index][3] = format_speed(stationConf["tx_phy_rate"])
					datarows[index][4] = "5"

					local lastRSSI = tonumber(stationConf["last_rssi"]) or -100
					if stationConf["state"] ~= "Disconnected" then
						if lastRSSI > -41 then
							datarows[index][5] = T"Excellent"
							datarows[index][4] = "1"
						else
							if lastRSSI > -55 then
								datarows[index][5] = T"Good"
								datarows[index][4] = "1"
							else
								if lastRSSI > - 71 then
									datarows[index][5] = T"Ok"
									datarows[index][4] = "1"
								else
									if lastRSSI > - 81 then
										datarows[index][5] = T"Satisfactory"
										datarows[index][4] = "3"
									else
										datarows[index][5] = T"Limited. Expect dropouts."
										datarows[index][4] = "4"
									end
								end
							end
						end
					else
						datarows[index][5] = T"Disconnected"
						datarows[index][4] = "5"
					end

					datarows[index][6] = stationConf["last_rssi"]
					datarows[index][7] = stationConf["av_rssi"]
					datarows[index][8] = stationConf["rssi"]
					datarows[index][9] = format_bytes(stationConf["tx_bytes"])
					datarows[index][10] = format_bytes(stationConf["rx_bytes"])
					datarows[index][11] = stationConf["radio"]
					index = index + 1
				end
			end
    end
end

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