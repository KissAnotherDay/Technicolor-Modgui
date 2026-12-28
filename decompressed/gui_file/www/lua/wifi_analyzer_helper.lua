local M = {}

-- Parse "wl scanresults" output into analyzer rows.
function M.parse_scanresults(text)
  local rows, current = {}, nil
  for line in (text or ""):gmatch("[^\r\n]+") do
    local ssid = line:match('^SSID:%s*"(.*)"%s*$')
    if ssid ~= nil then
      current = {ssid = ssid, channel = "", rssi = "", cap = "", chan_descr = ""}
      rows[#rows + 1] = current
    elseif current then
      local rssi, channel = line:match("RSSI:%s*(-?%d+)%s*dBm.-Channel:%s*([%d/]+)")
      if rssi then
        current.rssi = rssi
        current.chan_descr = channel
        current.channel = channel:match("^(%d+)") or ""
      end
    end
  end
  local valid = {}
  for _, row in ipairs(rows) do
    if row.channel ~= "" and row.rssi ~= "" then valid[#valid + 1] = row end
  end
  return valid
end

return M
