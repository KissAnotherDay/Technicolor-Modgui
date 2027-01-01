--pretranslated: do not change this file

gettext.textdomain('webui-core')
local ui_helper = require("web.ui_helper")
local helper = require("wifi_health_helper")
local function escape(v) return tostring(v or ""):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;") end
local modalPath
if ngx.ctx.session:hasAccess("/modals/wifi-health-modal.lp") then modalPath = "/modals/wifi-health-modal.lp" end
ngx.print('<div class="span3"><div class="smallcard" data-aos="zoom-in">')
ngx.print(ui_helper.createCardHeader(T"Wi-Fi Health", modalPath, nil, nil))
ngx.print('<div class="content card_bg" data-bg-text="&#xf1eb;"><div class="divtable">')
ngx.print('<style>.wh-list{max-height:100%;overflow-y:auto;overflow-x:hidden;padding-left:4px}.wh-row{display:flex;justify-content:space-between;gap:6px;min-width:0;padding:1px 0;white-space:nowrap;font-size:11px}.wh-dim{opacity:.75}</style>')
ngx.print('<div class="wh-list" id="wifi-health-rows">', helper.rows(ui_helper, escape), '</div>')
ngx.print([[</div></div></div></div>
<script>
$(document).ready(function() {
  new modgui.createAjaxUpdateCard("wifi-health-rows", null, "wifi-health-rowsInterval", 10000, function() {
    return $.get("/ajax/wifi_health.lua", function(rows) { if (rows) $("#wifi-health-rows").html(rows); });
  }, true, true);
});
</script>]])
