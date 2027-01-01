-- Wi-Fi health from real radio mappings only.
local M = {}
function M.radios()
  local ok, radios = pcall(require("dga4331_helper").wifi6)
  if not ok or type(radios) ~= "table" then return {} end
  return radios
end
function M.rows(ui_helper, escape)
  local html = {}
  for _, radio in ipairs(M.radios()) do
    local band = radio.supported_frequency_bands ~= "" and radio.supported_frequency_bands or radio.name
    local channel = radio.channel ~= "" and radio.channel or radio.requested_channel
    local up = radio.oper_state == "Up" or radio.admin_state == "Up" or (radio.clients and (radio.clients.total or 0) > 0) or channel ~= ""
    local detail = string.format("%s · %s client", channel ~= "" and ("ch " .. channel) or "-",
      tostring(radio.clients and radio.clients.total or 0))
    if radio.error_pct then detail = detail .. string.format(" · %.2f%% err", radio.error_pct) end
    html[#html + 1] = string.format('<div class="wh-row"><span>%s %s</span><span class="wh-dim">%s</span></div>',
      ui_helper.createSimpleLight(up and "1" or "0", ""), escape(band), escape(detail))
  end
  if #html == 0 then html[1] = '<div class="wh-row"><span>-</span></div>' end
  return table.concat(html)
end
return M
