gettext.textdomain('webui-core')
local ui_helper = require("web.ui_helper")
local helper = require("wifi_health_helper")
local function escape(v) return tostring(v or ""):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;") end
ngx.print(helper.rows(ui_helper, escape))
ngx.exit(ngx.HTTP_OK)
