--pretranslated: do not change this file

gettext.textdomain('webui-core')

local ui_helper = require("web.ui_helper")
local helper = require("dga4331_helper")

if helper.is_dga4331() then
  local function escape(value)
    return tostring(value or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
  end
  local colors = {red = "#d9534f", green = "#5cb85c", orange = "#f0ad4e",
    blue = "#337ab7", cyan = "#5bc0de", magenta = "#c86dd7", white = "#f5f5f5"}
  local modalPath
  if ngx.ctx.session:hasAccess("/modals/diagnostics-leds-modal.lp") then
    modalPath = "/modals/diagnostics-leds-modal.lp"
  end
  local leds = helper.leds()
  local html = {}
  html[#html + 1] = '<style>.d4331-leds{display:flex;flex-wrap:wrap;gap:6px;padding:4px 0}'
    .. '.d4331-led{display:flex;align-items:center;gap:5px;border:1px solid rgba(128,128,128,.35);border-radius:10px;padding:2px 8px}'
    .. '.d4331-dot{width:10px;height:10px;border-radius:50%;background:#777;flex:0 0 auto}'
    .. '.d4331-blink{animation:d4331blink 1s steps(2,start) infinite}'
    .. '@keyframes d4331blink{50%{opacity:.25}}</style><div class="d4331-leds">'
  for _, led in ipairs(leds) do
    local color = colors[led.color:lower()]
    local style = color and led.status ~= "Off" and (' style="background:' .. color .. '"') or ""
    local blink = led.status == "Blinking" and " d4331-blink" or ""
    local title = led.status .. (led.color ~= "" and led.color ~= "None" and (" · " .. led.color) or "")
    html[#html + 1] = string.format(
      '<span class="d4331-led" title="%s"><span class="d4331-dot%s"%s></span>%s</span>',
      escape(title), blink, style, escape(led.label))
  end
  html[#html + 1] = '</div>'
  if #leds == 0 then
    html[#html + 1] = ui_helper.createSimpleLight("0", T"No LED data", nil, "fa fa-lightbulb")
  end
  ngx.print([[
<div class="span3">
  <div class="smallcard" data-aos="zoom-in" data-aos-anchor-placement="center-bottom" data-aos-easing="ease-in-back">
    ]])
  ngx.print(ui_helper.createCardHeader(T"Front LEDs", modalPath, nil, nil))
  ngx.print([[
    <div class="content card_bg" data-bg-text="&#xf0eb;">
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
