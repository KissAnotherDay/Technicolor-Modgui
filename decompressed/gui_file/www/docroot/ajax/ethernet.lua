gettext.textdomain('webui-core')
local ui_helper = require("web.ui_helper")
local helper = require("ethernet_helper")
local function escape(value)
  return tostring(value or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
end
for _, port in ipairs(helper.ports()) do
  local number = port.name:match("^eth(%d+)$")
  local label = number and (T"Port" .. " " .. (tonumber(number) + 1)) or port.name
  if port.wan then label = label .. " WAN" end
  local up = port.status == "up"
  local detail = up and (port.link_speed ~= "" and (port.link_speed .. " Mbps") or T"Connected")
    or T"Disconnected"
  local configured = port.speed == "auto" and T"Auto" or (port.speed .. " Mbps")
  ngx.print(string.format('<div class="eth-row"><span>%s %s</span><span class="eth-dim">%s · %s</span></div>',
    ui_helper.createSimpleLight(up and "1" or "0", ""),
    escape(label), escape(detail), escape(configured)))
end
ngx.exit(ngx.HTTP_OK)
