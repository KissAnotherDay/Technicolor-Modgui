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
  html[#html + 1] = '<style>.eth-list{max-height:100%;overflow-y:auto;overflow-x:hidden;padding-left:4px}.eth-row{display:flex;justify-content:space-between;gap:6px;min-width:0;padding:1px 0;white-space:nowrap;font-size:11px}.eth-dim{opacity:.75}</style>'
  for _, port in ipairs(ports) do
    local number = port.name:match("^eth(%d+)$")
    local label = number and (T"Port" .. " " .. (tonumber(number) + 1)) or port.name
    if port.wan then label = label .. " WAN" end
    local up = port.status == "up"
    local detail = up and (port.link_speed ~= "" and (port.link_speed .. " Mbps") or T"Connected")
      or T"Disconnected"
    local configured = port.speed == "auto" and T"Auto" or (port.speed .. " Mbps")
    html[#html + 1] = string.format('<div class="eth-row"><span>%s %s</span><span class="eth-dim">%s · %s</span></div>',
      ui_helper.createSimpleLight(up and "1" or "0", ""),
      escape(label), escape(detail), escape(configured))
  end
  ngx.print([[
<div class="span3">
  <div class="smallcard" data-aos="zoom-in" data-aos-anchor-placement="center-bottom" data-aos-easing="ease-in-back">
    ]])
  ngx.print(ui_helper.createCardHeader(T"Ethernet", modalPath, nil, nil))
  ngx.print([[
    <div class="content card_bg" data-bg-text="&#xf0ec;">
      <div class="divtable">
  ]])
  ngx.print('<div class="eth-list" id="ethernet-ports">', html, '</div>')
  ngx.print([[
      </div>
    </div>
  </div>
</div>
<script>
$(document).ready(function() {
  new modgui.createAjaxUpdateCard("ethernet-ports", null, "EthernetCardInterval", 5000, function() {
    return $.get("/ajax/ethernet.lua", function(rows) {
      if (rows) $("#ethernet-ports").html(rows);
    });
  }, true, true);
});
</script>
  ]])
end
