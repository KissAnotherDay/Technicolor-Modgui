--pretranslated: do not change this file

gettext.textdomain('webui-core')

local ui_helper = require("web.ui_helper")
local helper = require("ethernet_helper")

local ports = helper.ports()
if #ports > 0 then
  local function escape(value)
    return tostring(value or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
  end
  local modalPath
  if ngx.ctx.session:hasAccess("/modals/ethernet-speed-modal.lp") then
    modalPath = "/modals/ethernet-speed-modal.lp"
  end
  local html = {}
  html[#html + 1] = '<style>.eth-row{display:flex;justify-content:space-between;gap:8px;padding:2px 0}.eth-dim{opacity:.75}</style>'
  for _, port in ipairs(ports) do
    local number = port.name:match("^eth(%d+)$")
    local label = number and (T"Port" .. " " .. (tonumber(number) + 1)) or port.name
    if port.wan then label = label .. " (WAN)" end
    local up = port.status == "up"
    local detail = up and (port.link_speed ~= "" and (port.link_speed .. " Mbps") or T"Connected")
      or T"Disconnected"
    local configured = port.speed == "auto" and T"Auto" or (port.speed .. " Mbps")
    html[#html + 1] = ui_helper.createSimpleLight(up and "1" or "0",
      string.format("<strong>%s</strong> <span class=\"eth-dim\">%s</span>", escape(label), escape(detail)),
      nil, "fa fa-exchange")
    html[#html + 1] = string.format(
      '<div class="eth-row"><span>%s</span><span>%s · %s</span></div>',
      escape(T"Configured speed"), escape(configured), escape(port.duplex))
  end
  ngx.print([[
<div class="span3">
  <div class="smallcard" data-aos="zoom-in" data-aos-anchor-placement="center-bottom" data-aos-easing="ease-in-back">
    ]])
  ngx.print(ui_helper.createCardHeader(T"Ethernet speed", modalPath, nil, nil))
  ngx.print([[
    <div class="content card_bg" data-bg-text="&#xf0ec;">
      <div class="divtable">
  ]])
  ngx.print(html)
  ngx.print([[
      </div>
    </div>
  </div>
</div>
  ]])
end
