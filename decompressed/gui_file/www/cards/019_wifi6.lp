--pretranslated: do not change this file

gettext.textdomain('webui-core')

local ui_helper = require("web.ui_helper")
local helper = require("dga4331_helper")

if helper.is_dga4331() then
  local function escape(value)
    return tostring(value or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
  end
  local modalPath
  if ngx.ctx.session:hasAccess("/modals/wifi6-modal.lp") then
    modalPath = "/modals/wifi6-modal.lp"
  end
  local radios, totals = helper.wifi6()
  local html = {}
  html[#html + 1] = '<style>.d4331-row{display:flex;justify-content:space-between;gap:8px;padding:2px 0}.d4331-dim{opacity:.75}</style>'
  for _, radio in ipairs(radios) do
    local band = radio.supported_frequency_bands ~= "" and radio.supported_frequency_bands or radio.name
    local badge = radio.ax_active and "802.11ax" or (radio.ax_supported and T"ax off" or radio.standard)
    local channel = radio.channel ~= "" and radio.channel or radio.requested_channel
    local width = radio.channel_width ~= "" and radio.channel_width or radio.requested_channel_width
    local detail = badge
    if channel ~= "" then detail = detail .. " · ch " .. channel end
    if width ~= "" then detail = detail .. " · " .. width .. (width:match("^%d+$") and " MHz" or "") end
    local on = (radio.admin_state == "1" or radio.admin_state == "true") and "1" or "0"
    html[#html + 1] = ui_helper.createSimpleLight(on,
      string.format("<strong>%s</strong> <span class=\"d4331-dim\">%s</span>", escape(band), escape(detail)),
      nil, "fa fa-wifi")
    html[#html + 1] = string.format(
      '<div class="d4331-row"><span>%s</span><span>ax %d · ac %d · n %d%s</span></div>',
      escape(T"Clients"), radio.clients.ax, radio.clients.ac, radio.clients.n,
      radio.clients.other > 0 and (" · " .. radio.clients.other) or "")
  end
  if #radios == 0 then
    html[#html + 1] = ui_helper.createSimpleLight("0", T"No radio data", nil, "fa fa-wifi")
  else
    html[#html + 1] = string.format('<div class="d4331-row"><span>%s</span><strong>%d</strong></div>',
      escape(T"Total clients"), totals.total)
  end
  ngx.print([[
<div class="span3">
  <div class="smallcard" data-aos="zoom-in" data-aos-anchor-placement="center-bottom" data-aos-easing="ease-in-back">
    ]])
  ngx.print(ui_helper.createCardHeader(T"Wi-Fi 6", modalPath, nil, nil))
  ngx.print([[
    <div class="content card_bg" data-bg-text="&#xf1eb;">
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
