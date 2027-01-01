--pretranslated: do not change this file

gettext.textdomain('webui-core')
local ui_helper = require("web.ui_helper")
local helper = require("dga4331_helper")
local function esc(v) return tostring(v or ""):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;") end
ngx.print(ui_helper.createHeader(T"Wi-Fi Health", false, false))
ngx.print('<div class="modal-body">')
for _, radio in ipairs(require("wifi_health_helper").radios()) do
  local band = radio.supported_frequency_bands ~= "" and radio.supported_frequency_bands or radio.name
  ngx.print("<fieldset><legend>", esc(band), "</legend>")
  ngx.print(ui_helper.createLabel(T"Channel", radio.channel ~= "" and radio.channel or "-"))
  ngx.print(ui_helper.createLabel(T"Channel width", radio.channel_width ~= "" and radio.channel_width or "-"))
  ngx.print(ui_helper.createLabel(T"Standard", radio.standard ~= "" and radio.standard or "-"))
  ngx.print(ui_helper.createLabel(T"Clients", tostring(radio.clients.total)))
  ngx.print(ui_helper.createLabel(T"Traffic", (helper.format_bytes(radio.stats.tx_bytes) or "-") .. " TX / " .. (helper.format_bytes(radio.stats.rx_bytes) or "-") .. " RX"))
  ngx.print(ui_helper.createLabel(T"Errors", radio.error_pct and string.format("%.2f%%", radio.error_pct) or "-"))
  ngx.print("</fieldset>")
end
ngx.print('</div>')
ngx.print(ui_helper.createFooter())
