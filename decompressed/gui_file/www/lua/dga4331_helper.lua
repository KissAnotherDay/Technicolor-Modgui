-- DGA4331-only read-only data for the Wi-Fi 6 and LED cards.
local M = {}

local function plain(value)
  if string.untaint then value = string.untaint(value) end
  if type(value) == "string" then return value end
  return ""
end

local function get(path)
  local ok, result = pcall(require("datamodel").get, path)
  if ok and type(result) == "table" and result[1] then
    return plain(result[1].value)
  end
  return ""
end

local function entries(path)
  local ok, result = pcall(require("datamodel").getPN, path, true)
  if not ok or type(result) ~= "table" then return {} end
  local names, seen = {}, {}
  for _, entry in ipairs(result) do
    local name = plain(entry.path):match("@([^%.]+)%.$")
    if name and name:match("^[%w_%-]+$") and not seen[name] then
      names[#names + 1], seen[name] = name, true
    end
  end
  table.sort(names)
  return names
end

local function rows(path)
  local ok, result = pcall(require("datamodel").get, path)
  if not ok or type(result) ~= "table" then return {} end
  local ok2, converted = pcall(require("web.content_helper").convertResultToObject, path, result)
  if ok2 and type(converted) == "table" then return converted end
  return {}
end

function M.is_dga4331()
  return get("uci.env.var.prod_friendly_name"):find("4331", 1, true) ~= nil
end

-- Capabilities strings look like "802.11ax 2x2 80MHz".
function M.classify(capabilities, flags)
  local text = (plain(capabilities) .. " " .. plain(flags)):lower()
  if text:find("11ax", 1, true) or text:find("802.11ax", 1, true) then return "ax" end
  if text:find("11ac", 1, true) or text:find("vht", 1, true) then return "ac" end
  if text:find("11n", 1, true) or text:find("%f[%a]ht%f[%A]") then return "n" end
  return "other"
end

function M.format_bytes(value)
  local bytes = tonumber(value)
  if not bytes or bytes < 0 then return nil end
  local units = {"B", "KB", "MB", "GB", "TB"}
  local unit = 1
  while bytes >= 1024 and unit < #units do
    bytes, unit = bytes / 1024, unit + 1
  end
  if unit == 1 then return string.format("%d %s", bytes, units[unit]) end
  return string.format("%.1f %s", bytes, units[unit])
end

-- Radio PHY rates are reported in kbit/s.
function M.format_phy(value)
  local rate = tonumber(value)
  if not rate or rate <= 0 then return nil end
  if rate >= 1000 then return string.format("%g Mbps", rate / 1000) end
  return string.format("%g Kbps", rate)
end

local function client_counts()
  local ssid_radio = {}
  for _, ssid in ipairs(rows("rpc.wireless.ssid.")) do
    local name = plain(ssid.paramindex):match("@([^%.]+)")
    if name and plain(ssid.radio) ~= "" then ssid_radio[name] = plain(ssid.radio) end
  end
  -- Deduplicate by MAC per radio: guest and main APs share clients.
  local seen, by_radio, totals = {}, {}, {ax = 0, ac = 0, n = 0, other = 0, total = 0}
  for _, ap in ipairs(rows("rpc.wireless.ap.")) do
    local ap_name = plain(ap.paramindex):match("@([^%.]+)")
    local radio = ssid_radio[plain(ap.ssid)]
    if ap_name and radio then
      for _, station in ipairs(rows("rpc.wireless.ap.@" .. ap_name .. ".station.")) do
        local mac = plain(station.paramindex):match("@([^%.]+)")
        local state = plain(station.state)
        local active = state:find("Associated", 1, true) or
          (plain(station.flags) ~= "" and plain(station.rssi) ~= "" and plain(station.rssi) ~= "0")
        if mac and active and not seen[radio .. "/" .. mac] then
          seen[radio .. "/" .. mac] = true
          local kind = M.classify(station.capabilities, station.flags)
          by_radio[radio] = by_radio[radio] or {ax = 0, ac = 0, n = 0, other = 0, total = 0}
          by_radio[radio][kind] = by_radio[radio][kind] + 1
          by_radio[radio].total = by_radio[radio].total + 1
          totals[kind] = totals[kind] + 1
          totals.total = totals.total + 1
        end
      end
    end
  end
  return by_radio, totals
end

function M.wifi6()
  local by_radio, totals = client_counts()
  local radios = {}
  for _, name in ipairs(entries("rpc.wireless.radio.")) do
    local base = "rpc.wireless.radio.@" .. name .. "."
    local radio = {name = name, clients = by_radio[name] or {ax = 0, ac = 0, n = 0, other = 0, total = 0}}
    for _, field in ipairs({"supported_frequency_bands", "supported_standards", "standard",
      "admin_state", "oper_state", "channel", "requested_channel", "used_channels",
      "channel_width", "requested_channel_width", "ext_channel_location", "phy_rate",
      "max_phy_rate", "max_target_power_adjusted", "driver_version"}) do
      radio[field] = get(base .. field)
    end
    radio.ax_supported = radio.supported_standards:find("ax", 1, true) ~= nil
    radio.ax_active = radio.standard:find("ax", 1, true) ~= nil
    radio.stats = {}
    for _, field in ipairs({"tx_bytes", "rx_bytes", "tx_packets", "rx_packets",
      "tx_errors", "rx_errors", "tx_discards", "rx_discards"}) do
      radio.stats[field] = get(base .. "stats." .. field)
    end
    local packets = (tonumber(radio.stats.tx_packets) or 0) + (tonumber(radio.stats.rx_packets) or 0)
    local errors = (tonumber(radio.stats.tx_errors) or 0) + (tonumber(radio.stats.rx_errors) or 0) +
      (tonumber(radio.stats.tx_discards) or 0) + (tonumber(radio.stats.rx_discards) or 0)
    if packets > 0 then radio.error_pct = errors * 100 / packets end
    radios[#radios + 1] = radio
  end
  table.sort(radios, function(a, b)
    local rank = {["2.4GHz"] = 1, ["5GHz"] = 2, ["6GHz"] = 3}
    return (rank[a.supported_frequency_bands] or 9) < (rank[b.supported_frequency_bands] or 9)
  end)
  return radios, totals
end

local led_order = {power = 1, broadband = 2, internet = 3, ethernet = 4,
  wireless = 5, wifi = 5, wps = 6, voip = 7, phone = 7}

function M.leds()
  local leds = {}
  for _, row in ipairs(rows("rpc.Leds.Led.")) do
    local name = plain(row.Name) ~= "" and plain(row.Name) or plain(row.paramindex)
    if name ~= "" then
      leds[#leds + 1] = {
        name = name,
        label = name,
        status = plain(row.Status),
        color = plain(row.Color),
        brightness = plain(row.Brightness),
      }
    end
  end
  table.sort(leds, function(a, b)
    local ra, rb = led_order[a.name:lower()] or 99, led_order[b.name:lower()] or 99
    if ra ~= rb then return ra < rb end
    return a.name < b.name
  end)
  return leds
end

return M
