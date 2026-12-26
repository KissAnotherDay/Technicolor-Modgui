--pretranslated: do not change this file

-- Enable localization
gettext.textdomain('webui-core')

local format = string.format

local modal_link = nil

local session = ngx.ctx.session
if session:hasAccess("/modals/qos-queue-modal.lp") and session:hasAccess("/modals/qos-classify-modal.lp") then
 modal_link = "/modals/qos-queue-modal.lp"
end

local ui_helper = require("web.ui_helper")
local content_helper = require("web.content_helper")

-- Menu display information (policy classgroup name MUST match value in qos config)
local dataQoS = {
    numQueues   = "uci.qos.classNumberOfEntries",
    numClassify = "uci.qos.classifyNumberOfEntries",
}
content_helper.getExactContent(dataQoS)

-- Same switches as the QoS modal: QoS is off only when all of them are off.
local proxy = require("datamodel")
local function option(kind, name)
    local result = proxy.get("uci.qos." .. kind .. ".@" .. name .. ".enable")
    return result and result[1] and string.untaint(result[1].value)
end

local function isQoSEnabled()
    -- WAN: an unset option is shown as off
    if (option("device", "ptm0") or option("interface", "wan")) == "1" then
        return true
    end
    -- LAN and Wi-Fi: an unset option is shown as on
    local function on(value) return value == "1" or value == "" end
    local lan = option("interface", "lan")
    if lan then
        if on(lan) then return true end
    else
        -- eth4 is the WAN port and has no switch in the modal
        for _, port in ipairs({"eth0", "eth1", "eth2", "eth3", "eth5"}) do
            if on(option("device", port)) then return true end
        end
    end
    return on(option("device", "wl0")) or on(option("device", "wl1"))
        or on(option("interface", "wlnet_b_24")) or on(option("interface", "wlnet_b_5"))
end

ngx.print('\
<div class="span3">\
    <div class="smallcard" data-aos="zoom-in" data-aos-anchor-placement="center-bottom" data-aos-easing="ease-in-back">\
        '); ngx.print( ui_helper.createCardHeader(T"QoS", modal_link) ); ngx.print('\
        <div class="content card_bg" data-bg-text="&#xf362;">\
		<div class="divtable">\
			');
                local html = {}
				if not isQoSEnabled() then
					html[#html + 1] = '<span class="simple-desc"><i class="fas fa-power-off" aria-hidden="true">&nbsp</i>' .. T"<strong>QoS disabled</strong>" .. '</span>'
				else
				html[#html + 1] = "<span class=\"simple-desc\">"
                html[#html + 1] = '<i class="fas fa-list-ul" aria-hidden="true" href="#">&nbsp</i>'
                html[#html + 1] = format(N("<strong>%s queue</strong> active","<strong>%s queues</strong> active"), dataQoS.numQueues,dataQoS.numQueues)
				html[#html + 1] = "</span>"
				html[#html + 1] = "<span class=\"simple-desc\">"
                html[#html + 1] = '<i class="fas fa-list-ul" aria-hidden="true" href="#">&nbsp</i>'
                html[#html + 1] = format(N("<strong>%s classify rule</strong> active","<strong>%s classify rules</strong> active"), dataQoS.numClassify,dataQoS.numClassify)
				html[#html + 1] = "</span>"
				end
                ngx.print (html)
            ngx.print('\
        </div>\
		</div>\
    </div>\
</div>\
');
