--pretranslated: do not change this file

gettext.textdomain('webui-core')

local ui_helper = require("web.ui_helper")
local helper = require("dga4331_helper")

local function escape(value)
  return tostring(value or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
end

ngx.print(ui_helper.createHeader(T"Wi-Fi 6", false, false))
ngx.print('<div class="modal-body update">')
ngx.print('<form class="form-horizontal" method="post" action="modals/wifi6-modal.lp"></form>')

if not helper.is_dga4331() then
  ngx.print(ui_helper.createAlertBlock(T"This page is only available on DGA4331.", {alert = {class = "alert alert-info"}}))
else
  local radios, totals = helper.wifi6()
  local html = {}
  for _, radio in ipairs(radios) do
    local band = radio.supported_frequency_bands ~= "" and radio.supported_frequency_bands or radio.name
    html[#html + 1] = string.format("<fieldset><legend>%s</legend>", escape(band))
    local rows = {}
    local function row(label, value)
      if value and value ~= "" then
        rows[#rows + 1] = string.format("<tr><td>%s</td><td>%s</td></tr>", escape(label), escape(value))
      end
    end
    row(T"Standard", radio.standard)
    row(T"Supported standards", radio.supported_standards)
    row(T"Channel", radio.channel)
    row(T"Requested channel", radio.requested_channel)
    row(T"Used channels", radio.used_channels)
    row(T"Channel width", radio.channel_width ~= "" and
      (radio.channel_width .. (radio.channel_width:match("^%d+$") and " MHz" or "")) or "")
    row(T"Extension channel", radio.ext_channel_location)
    row(T"PHY rate", helper.format_phy(radio.phy_rate))
    row(T"Max PHY rate", helper.format_phy(radio.max_phy_rate))
    row(T"Target power", radio.max_target_power_adjusted ~= "" and
      (radio.max_target_power_adjusted .. " dBm") or "")
    row(T"Driver", radio.driver_version)
    row(T"Clients", string.format("ax %d · ac %d · n %d · %s %d",
      radio.clients.ax, radio.clients.ac, radio.clients.n, T"other", radio.clients.other))
    row(T"Traffic TX / RX", (helper.format_bytes(radio.stats.tx_bytes) or "-") ..
      " / " .. (helper.format_bytes(radio.stats.rx_bytes) or "-"))
    row(T"Packets TX / RX", radio.stats.tx_packets ~= "" and
      (radio.stats.tx_packets .. " / " .. radio.stats.rx_packets) or "")
    if radio.error_pct then
      row(T"Errors and discards", string.format("%.2f%%", radio.error_pct))
    end
    html[#html + 1] = '<table class="table table-striped"><tbody>' ..
      table.concat(rows) .. "</tbody></table></fieldset>"
  end
  if #radios == 0 then
    html[#html + 1] = ui_helper.createAlertBlock(T"No radio data", {alert = {class = "alert alert-info"}})
  else
    html[#html + 1] = string.format("<p>%s: <strong>%d</strong> (ax %d · ac %d · n %d)</p>",
      escape(T"Total clients"), totals.total, totals.ax, totals.ac, totals.n)
  end
  ngx.print(html)
end

ngx.print('</div>')
ngx.print(ui_helper.createFooter())
