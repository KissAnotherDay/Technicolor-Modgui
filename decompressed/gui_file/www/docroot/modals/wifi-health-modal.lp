--pretranslated: do not change this file

gettext.textdomain('webui-core')
local ui_helper = require("web.ui_helper")
local helper = require("dga4331_helper")
local function esc(v) return tostring(v or ""):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;") end
ngx.print(ui_helper.createHeader(T"Wi-Fi Health", false, false))
ngx.print('<div class="modal-body">')
ngx.print('<style>.kv{width:100%;border-collapse:collapse}.kv td{padding:8px 4px;border-bottom:1px solid rgba(127,127,127,.25)}.kv td:first-child{opacity:.75;width:45%}.kv td:last-child{text-align:right}</style>')
for _, radio in ipairs(require("wifi_health_helper").radios()) do
  local band = radio.supported_frequency_bands ~= "" and radio.supported_frequency_bands or radio.name
  ngx.print("<fieldset><legend>", esc(band), "</legend><table class=\"kv\">")
  ngx.print("<tr><td>", T"Channel", "</td><td>", esc(radio.channel ~= "" and radio.channel or "-"), "</td></tr>")
  ngx.print("<tr><td>", T"Channel width", "</td><td>", esc(radio.channel_width ~= "" and radio.channel_width or "-"), "</td></tr>")
  ngx.print("<tr><td>", T"Standard", "</td><td>", esc(radio.standard ~= "" and radio.standard or "-"), "</td></tr>")
  ngx.print("<tr><td>", T"Clients", "</td><td>", esc(tostring(radio.clients.total)), "</td></tr>")
  ngx.print("<tr><td>", T"Traffic", "</td><td>", esc((helper.format_bytes(radio.stats.tx_bytes) or "-") .. " TX / " .. (helper.format_bytes(radio.stats.rx_bytes) or "-") .. " RX"), "</td></tr>")
  ngx.print("<tr><td>", T"Errors", "</td><td>", esc(radio.error_pct and string.format("%.2f%%", radio.error_pct) or "-"), "</td></tr>")
  ngx.print("</table></fieldset>")
end
ngx.print('</div>')
ngx.print(ui_helper.createFooter())
