local proxy = require("datamodel")
local content_helper = require("web.content_helper")

local M = {}

local function untaint(value)
  if value == nil then return "" end
  if string.untaint then value = string.untaint(value) end
  return tostring(value)
end

local function sysfs(name, file)
  if not name:match("^[%w_%-]+$") then return "" end
  local handle = io.open("/sys/class/net/" .. name .. "/" .. file, "r")
  if not handle then return "" end
  local data = handle:read("*l") or ""
  handle:close()
  return data
end

function M.ports()
  local ports = {}
  local ok, rows = pcall(function()
    return content_helper.convertResultToObject("uci.ethernet.port.", proxy.get("uci.ethernet.port."))
  end)
  if not ok or type(rows) ~= "table" then return ports end
  for _, row in ipairs(rows) do
    local name = untaint(row.paramindex):gsub("^@", "")
    if name and name ~= "" then
      ports[#ports + 1] = {
        name = name,
        enable = untaint(row.enable),
        speed = (untaint(row.speed) == "10" or untaint(row.speed) == "100") and untaint(row.speed) or "auto",
        duplex = untaint(row.duplex) ~= "" and untaint(row.duplex) or "full",
        wan = untaint(row.wan) == "1",
        status = sysfs(name, "carrier") == "1" and "up" or "down",
        link_speed = sysfs(name, "speed"),
      }
    end
  end
  table.sort(ports, function(a, b) return a.name < b.name end)
  return ports
end

return M
