-- Vendor lookup by MAC, with a plain text cache in /tmp
local M = {}

local function plain(value)
    if string.untaint then value = string.untaint(value) end
    return value
end

-- Return the canonical lowercase MAC, or nil when invalid
function M.normalize(mac)
    if type(mac) ~= "string" then return nil end
    mac = plain(mac):gsub("_.*", ""):gsub("^%s+", ""):gsub("%s+$", "")
        :lower():gsub("-", ":"):gsub("%.", "")
    if mac:match("^%x%x%x%x%x%x%x%x%x%x%x%x$") then
        mac = mac:gsub("(%x%x)", "%1:"):sub(1, -2)
    end
    if mac:match("^%x%x:%x%x:%x%x:%x%x:%x%x:%x%x$") then return mac end
    return nil
end

local function read_cache(path, mac)
    local file = io.open(path, "r")
    if not file then return nil end
    for line in file:lines() do
        local vendor, cached = line:match("^(.-)|([%x:]+)%s*$")
        if vendor and vendor ~= "" and cached and cached:lower() == mac then
            file:close()
            return vendor
        end
    end
    file:close()
    return nil
end

local function fetch(mac)
    -- mac is validated hex and colons only, safe to interpolate
    local handle = io.popen("curl -fksm 4 https://api.maclookup.app/v2/macs/"
        .. mac .. "/company/name")
    if not handle then return nil end
    local vendor = handle:read("*a") or ""
    handle:close()
    vendor = vendor:gsub("^%s+", ""):gsub("%s+$", "")
    if vendor == "" or #vendor > 100 or vendor:sub(1, 1) == "<" then return nil end
    return vendor
end

-- fetch_fn is injectable for tests
function M.lookup(mac, cache_path, fetch_fn)
    mac = M.normalize(mac)
    if not mac then return nil end
    cache_path = cache_path or "/tmp/mac_cache"
    local vendor = read_cache(cache_path, mac)
    if vendor then return vendor end
    vendor = (fetch_fn or fetch)(mac)
    if not vendor then return nil end
    local file = io.open(cache_path, "a")
    if file then
        file:write(vendor .. "|" .. mac .. "\n")
        file:close()
    end
    return vendor
end

return M
