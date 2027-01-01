--pretranslated: do not change this file

gettext.textdomain('webui-core')
local ui_helper = require("web.ui_helper")
ngx.print(ui_helper.createHeader(T"Latency", false, false))
ngx.print('<div class="modal-body">')
ngx.print('<style>.kv{width:100%;border-collapse:collapse}.kv td{padding:8px 4px;border-bottom:1px solid rgba(127,127,127,.25)}.kv td:first-child{opacity:.75;width:45%}.kv td:last-child{text-align:right}</style>')
local function esc(v) return tostring(v or ""):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;") end
for _, row in ipairs(require("latency_helper").measure()) do
  ngx.print("<fieldset><legend>", esc(row.label), "</legend><table class=\"kv\">")
  ngx.print("<tr><td>", T"Target", "</td><td>", esc(row.ip or "-"), "</td></tr>")
  ngx.print("<tr><td>", T"Average", "</td><td>", esc(row.avg and string.format("%.1f ms", row.avg) or "-"), "</td></tr>")
  ngx.print("<tr><td>", T"Jitter", "</td><td>", esc(row.jitter and string.format("%.1f ms", row.jitter) or "-"), "</td></tr>")
  ngx.print("<tr><td>", T"Packet loss", "</td><td>", esc(row.loss and string.format("%.0f%%", row.loss) or "-"), "</td></tr>")
  ngx.print("</table></fieldset>")
end
ngx.print('</div>')
ngx.print(ui_helper.createFooter())
