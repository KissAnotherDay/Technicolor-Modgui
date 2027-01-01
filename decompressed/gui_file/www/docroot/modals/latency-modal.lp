--pretranslated: do not change this file

gettext.textdomain('webui-core')
local ui_helper = require("web.ui_helper")
ngx.print(ui_helper.createHeader(T"Latency", false, false))
ngx.print('<div class="modal-body">')
for _, row in ipairs(require("latency_helper").measure()) do
  ngx.print("<fieldset><legend>", row.label, "</legend>")
  ngx.print(ui_helper.createLabel(T"Target", row.ip or "-"))
  ngx.print(ui_helper.createLabel(T"Average", row.avg and string.format("%.1f ms", row.avg) or "-"))
  ngx.print(ui_helper.createLabel(T"Jitter", row.jitter and string.format("%.1f ms", row.jitter) or "-"))
  ngx.print(ui_helper.createLabel(T"Packet loss", row.loss and string.format("%.0f%%", row.loss) or "-"))
  ngx.print("</fieldset>")
end
ngx.print('</div>')
ngx.print(ui_helper.createFooter())
