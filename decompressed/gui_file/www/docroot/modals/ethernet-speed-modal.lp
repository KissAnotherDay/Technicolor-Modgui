--pretranslated: do not change this file

gettext.textdomain('webui-core')

local ui_helper = require("web.ui_helper")
local post_helper = require("web.post_helper")
local message_helper = require("web.uimessage_helper")
local helper = require("ethernet_helper")

local ports = helper.ports()
local mapParams, mapValid = {}, {}
local speed_options = {
  {"auto", T"Auto"},
  {"10", "10 Mbps"},
  {"100", "100 Mbps"},
}
local duplex_options = {
  {"full", T"Full duplex"},
  {"half", T"Half duplex"},
}
for _, port in ipairs(ports) do
  local options = {}
  local known = false
  for _, option in ipairs(speed_options) do
    options[#options + 1] = option
    if option[1] == port.speed then known = true end
  end
  if not known then options[#options + 1] = {port.speed, port.speed .. " Mbps"} end
  port.options = options
  mapParams["speed_" .. port.name] = "uci.ethernet.port.@" .. port.name .. ".speed"
  mapValid["speed_" .. port.name] = post_helper.getValidateInEnumSelect(options)
  mapParams["duplex_" .. port.name] = "uci.ethernet.port.@" .. port.name .. ".duplex"
  mapValid["duplex_" .. port.name] = post_helper.getValidateInEnumSelect(duplex_options)
end

local content, helpmsg = post_helper.handleQuery(mapParams, mapValid)
if ngx.req.get_method() == "POST" and not next(helpmsg) then
  -- UCI alone does not reapply media type; reload does, without link-down
  -- on ports already in auto-negotiation.
  require("modgui").execute("/etc/init.d/ethernet reload")
end

ngx.print(ui_helper.createHeader(T"Ethernet speed", false, false))
ngx.print('<div class="modal-body update">')
ngx.print(ui_helper.createMessages(message_helper.popMessages()))
ngx.print('<form class="form-horizontal" method="post" action="modals/ethernet-speed-modal.lp">')
if #ports == 0 then
  ngx.print(ui_helper.createAlertBlock(T"No Ethernet ports", {alert = {class = "alert alert-info"}}))
else
  ngx.print(ui_helper.createAlertBlock(
    T"Changing the speed renegotiates the link: the connection on that port drops briefly. A forced speed must match the device on the other side, otherwise the link may stay down.",
    {alert = {class = "alert alert-info"}}))
  local html = {}
  for _, port in ipairs(ports) do
    local number = port.name:match("^eth(%d+)$")
    local label = number and (T"Port" .. " " .. (tonumber(number) + 1)) or port.name
    if port.wan then label = label .. " (WAN)" end
    local link = port.status == "up"
      and (port.link_speed ~= "" and (port.link_speed .. " Mbps") or T"Connected")
      or T"Disconnected"
    html[#html + 1] = "<fieldset><legend>" .. label .. " (" .. port.name .. ")</legend>"
    html[#html + 1] = ui_helper.createLabel(T"Link speed", link)
    html[#html + 1] = ui_helper.createInputSelect(T"Configured speed", "speed_" .. port.name,
      port.options, content["speed_" .. port.name])
    html[#html + 1] = ui_helper.createInputSelect(T"Duplex", "duplex_" .. port.name,
      duplex_options, content["duplex_" .. port.name])
    html[#html + 1] = "</fieldset>"
  end
  ngx.print(html)
end
ngx.print('</form></div>')
ngx.print(ui_helper.createFooter())
