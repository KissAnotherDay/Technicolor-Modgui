--pretranslated: do not change this file

gettext.textdomain('webui-core')
local ui_helper = require("web.ui_helper")
local helper = require("latency_helper")
local function escape(v) return tostring(v or ""):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;") end
local modalPath
if ngx.ctx.session:hasAccess("/modals/latency-modal.lp") then modalPath = "/modals/latency-modal.lp" end
ngx.print('<div class="span3"><div class="smallcard" data-aos="zoom-in">')
ngx.print(ui_helper.createCardHeader(T"Latency", modalPath, nil, nil))
ngx.print('<div class="content card_bg" data-bg-text="&#xf0e4;"><div class="divtable">')
ngx.print('<style>.lat-list{max-height:100%;overflow-y:auto;overflow-x:hidden;padding-left:4px}.lat-row{display:flex;justify-content:space-between;gap:6px;min-width:0;padding:1px 0;white-space:nowrap;font-size:11px}.lat-dim{opacity:.75}</style>')
ngx.print('<div class="lat-list" id="latency-rows">', helper.rows(ui_helper, escape), '</div>')
ngx.print([[</div></div></div></div>
<script>
$(document).ready(function() {
  new modgui.createAjaxUpdateCard("latency-rows", null, "latency-rowsInterval", 30000, function() {
    return $.get("/ajax/latency.lua", function(rows) { if (rows) $("#latency-rows").html(rows); });
  }, true, true);
});
</script>]])
