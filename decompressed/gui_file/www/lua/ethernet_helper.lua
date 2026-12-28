local proxy = require("datamodel")
local content_helper = require("web.content_helper")

local M = {}

local function value(path)
  local ok, data = pcall(proxy.get, path)
  if ok and data and data[1] and data[1].value ~= nil then
    return tostring(data[1].value)
  end
  return ""
end

function M.ports()
  local ports = {}
  local ok, rows = pcall(function()
    return content_helper.convertResultToObject("uci.ethernet.port.", proxy.get("uci.ethernet.port."))
  end)
  if not ok or type(rows) ~= "table" then return ports end
  for _, row in ipairs(rows) do
    local name = row.paramindex and row.paramindex:gsub("^@", "")
    if name and name ~= "" then
      ports[#ports + 1] = {
        name = name,
        enable = row.enable or "",
        speed = row.speed ~= "" and row.speed or "auto",
        duplex = row.duplex ~= "" and row.duplex or "full",
        wan = row.wan == "1",
        status = value("sys.eth.port.@" .. name .. ".status"),
        link_speed = value("sys.eth.port.@" .. name .. ".speed"),
      }
    end
  end
  table.sort(ports, function(a, b) return a.name < b.name end)
  return ports
end

return M
