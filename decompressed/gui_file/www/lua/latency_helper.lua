-- Latency via fixed ping targets, cached to avoid spam.
local M = {}
local CACHE, TTL = "/tmp/modgui_latency.txt", 90
local function plain(v)
  if string.untaint then v = string.untaint(v) end
  return type(v) == "string" and v or ""
end
local function get(path)
  local ok, r = pcall(require("datamodel").get, path)
  if ok and type(r) == "table" and r[1] then return plain(r[1].value) end
  return ""
end
local function ipv4(v)
  local a, b, c, d = plain(v):match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
  if not a then return nil end
  for _, n in ipairs({a, b, c, d}) do if tonumber(n) > 255 then return nil end end
  return table.concat({a, b, c, d}, ".")
end
function M.parse_ping(text)
  local times, sent, received = {}, nil, nil
  for t in tostring(text or ""):gmatch("time[=<]([%d%.]+)") do times[#times + 1] = tonumber(t) end
  sent, received = tostring(text or ""):match("(%d+) packets transmitted, (%d+)")
  if #times == 0 then return nil end
  local sum, jitter = 0, 0
  for i, t in ipairs(times) do
    sum = sum + t
    if i > 1 then jitter = jitter + math.abs(t - times[i - 1]) end
  end
  return {avg = sum / #times, jitter = #times > 1 and jitter / (#times - 1) or 0,
    loss = sent and tonumber(sent) > 0 and (tonumber(sent) - (tonumber(received) or #times)) * 100 / tonumber(sent) or 0}
end
local function ping(ip)
  if not ip then return nil end
  local ok, h = pcall(require("modgui").popen, "ping -c 3 -W 2 " .. ip)
  if not ok then h = io.popen("ping -c 3 -W 2 " .. ip) end
  if not h then return nil end
  local text = h:read("*a") or ""
  h:close()
  return M.parse_ping(text)
end
function M.measure()
  local f = io.open(CACHE)
  if f then
    local stamp, body = f:read("*l"), f:read("*a")
    f:close()
    if tonumber(stamp) and os.time() - tonumber(stamp) < TTL and body and body ~= "" then
      local rows = {}
      for label, ip, avg, jitter, loss in body:gmatch("([^\t]+)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\n]*)") do
        rows[#rows + 1] = {label = label, ip = ip ~= "" and ip or nil, avg = tonumber(avg), jitter = tonumber(jitter), loss = tonumber(loss)}
      end
      if #rows > 0 then return rows end
    end
  end
  local dns = get("rpc.network.interface.@wan.dnsservers"):match("[^, ]+")
  local targets = {
    {label = "Gateway", ip = ipv4(get("rpc.network.interface.@wan.nexthop"))},
    {label = "DNS", ip = ipv4(dns)},
    {label = "google.com", ip = "google.com"},
  }
  local rows, lines = {}, {}
  for _, target in ipairs(targets) do
    local result = ping(target.ip)
    local row = {label = target.label, ip = target.ip}
    if result then row.avg, row.jitter, row.loss = result.avg, result.jitter, result.loss end
    rows[#rows + 1] = row
    lines[#lines + 1] = string.format("%s\t%s\t%s\t%s\t%s", row.label, row.ip or "",
      row.avg and string.format("%.2f", row.avg) or "", row.jitter and string.format("%.2f", row.jitter) or "",
      row.loss and string.format("%.1f", row.loss) or "")
  end
  f = io.open(CACHE, "w")
  if f then f:write(os.time(), "\n", table.concat(lines, "\n")); f:close() end
  return rows
end
function M.rows(ui_helper, escape)
  local html = {}
  for _, row in ipairs(M.measure()) do
    local up = row.avg ~= nil
    local detail = up and string.format("%.0f ms · jitter %.0f ms · %.0f%%", row.avg, row.jitter or 0, row.loss or 0) or "-"
    html[#html + 1] = string.format('<div class="lat-row"><span>%s %s</span><span class="lat-dim">%s</span></div>',
      ui_helper.createSimpleLight(up and "1" or "0", ""), escape(row.label), escape(detail))
  end
  return table.concat(html)
end
return M
