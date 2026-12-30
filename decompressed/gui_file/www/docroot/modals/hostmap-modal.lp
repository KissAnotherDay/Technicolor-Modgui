--pretranslated: do not change this file
 
--[[
   Hostmap Page
   Page is to show a more logical layout of how devices are connected
]]
-- Localization
gettext.textdomain('webui-core')
local proxy = require("datamodel")
local ch = require("web.content_helper")
local string, pairs, ngx = string, pairs, ngx
local ui_helper = require("web.ui_helper")
local format, print, match = string.format, ngx.print , string.match
local eth0, eth1, eth2, eth3, eth4, wifi, moca0 = {}, {}, {}, {}, {}, {}, {}
local moca_interface = proxy.get("uci.moca.global.enable")


-- FriendlyName edited in the device list lives in rpc.hosts.host.
local function plain(value)
  if string.untaint then value = string.untaint(value) end
  return type(value) == "string" and value or ""
end
local function esc(value)
  return plain(value):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")
end
local host_names = {}
do
  local ok, result = pcall(proxy.get, "rpc.hosts.host.")
  if ok and type(result) == "table" then
    local ok2, rows = pcall(ch.convertResultToObject, "rpc.hosts.host.", result)
    if ok2 and type(rows) == "table" then
      for _, host in ipairs(rows) do
        if plain(host.MACAddress) ~= "" then
          host_names[plain(host.MACAddress):lower()] = {
            friendly = plain(host.FriendlyName), hostname = plain(host.HostName),
          }
        end
      end
    end
  end
end
local function display_name(host)
  local names = host_names[plain(host.MACAddress):lower()] or {}
  if names.friendly ~= "" and names.friendly ~= nil then return names.friendly end
  if plain(host.HostName) ~= "" then return plain(host.HostName) end
  if names.hostname ~= "" and names.hostname ~= nil then return names.hostname end
  return format("%s-%s", T"Unknown", plain(host.MACAddress))
end
local function AJAX(ap,path,mac)
  -- URI arguments are tainted userdata, not strings: untaint before the
  -- type checks below, or every valid popup request fails with 400.
  -- Duplicates stay tables and are still rejected by valid().
  local function clean(value)
    if string.untaint and string.istainted and string.istainted(value) then
      return string.untaint(value)
    end
    return value
  end
  ap, path, mac = clean(ap), clean(path), clean(mac)
  -- Only single, whitelisted parameters may reach the datamodel: duplicate
  -- query parameters arrive as tables and must not crash or be concatenated.
  local function valid(value, pattern, max_length)
    return type(value) == "string" and #value <= max_length
      and value:match(pattern) ~= nil
  end
  if not (valid(ap, "^[%w_%-]+$", 32)
      and valid(path, "^sys%.hosts%.host%.@?[%w_:%-]+$", 64)
      and valid(mac, "^%x%x:%x%x:%x%x:%x%x:%x%x:%x%x$", 17)) then
    print({'{"error":"invalid parameters"}'})
    return 400
  end
  local ok, res = pcall(proxy.get,
    "rpc.wireless.ap.@" .. ap .. ".station.@" .. mac .. ".rssi")
  local rssi = ok and type(res) == "table" and res[1]
    and tonumber(res[1].value) or nil
  if not rssi or rssi == 0 then rssi = -100 end
  local content = {
    Speed = path .. ".Speed",
    State = path .. ".State",
  }
  pcall(ch.getExactContent, content)
  -- A missing path yields "Exact path not found!", never a speed.
  local speed = tonumber(content.Speed)
  speed = speed and speed > 0 and format("%s Mbps", speed) or "-"
  local state = content.State == "1" and T"Online" or T"Offline"
  local function json_string(value)
    local escapes = {
      ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f",
      ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t",
    }
    return '"' .. tostring(value):gsub('[%z\1-\31"\\]', function(char)
      return escapes[char] or format("\\u%04x", char:byte())
    end) .. '"'
  end
  print({format('{"Speed":%s,"State":%s,"AP":%s,"MAC":%s,"RSSI":%s}',
    json_string(speed), json_string(state), json_string(ap),
    json_string(mac), json_string(format("%s", rssi)))})
  return 200
end
local args = ngx.req.get_uri_args()
if args.isAjax == "1" or type(args.isAjax) == "table" then
   ngx.header["Content-Type"] = "application/json"
   ngx.exit(AJAX(args.ap,args.path,args.mac) or ngx.HTTP_OK)
end
-- Unknown, zero or non-numeric speeds stay empty instead of showing 0 Mbps.
local function speed_text(value)
   local speed = tonumber(plain(value))
   return speed and speed > 0 and format("%s", speed) or ""
end
local function generate_host(HostName,IPAddress,MACAddress,Speed,State,hostpath,wifiDetails,ap)
   local online = plain(State) == "1"
   return format("<div class=\"map-host%s\">%s<span class=\"host map-name\" data-host=\"%s\" data-ip=\"%s\" data-MAC=\"%s\" data-speed=\"%s\" data-state=\"%s\" data-wifi=\"%s\" data-hostpath=\"%s\" data-ap=\"%s\">%s</span></div>",
     online and "" or " map-offline", ui_helper.createSimpleLight(online and "1" or "0", ""),
     esc(HostName), esc(IPAddress), esc(MACAddress), esc(speed_text(Speed)), esc(State), esc(wifiDetails or "0"),
     esc(hostpath or "0"), esc(ap or "0"), esc(HostName))
end
local function group_html(title, icon, hosts, speed, wifiDetails, ap)
   local items = {}
   for _, host in ipairs(hosts) do
     -- A down or unmeasured port falls back to the host speed, if any.
     local host_speed = speed_text(speed)
     if host_speed == "" then host_speed = speed_text(host.Speed) end
     local host_wifi = type(wifiDetails) == "function" and wifiDetails(host) or wifiDetails
     local host_ap = type(ap) == "function" and ap(host) or ap
     items[#items + 1] = generate_host(display_name(host), host.IPAddress, plain(host.MACAddress):upper(),
       host_speed, host.State, host.path, host_wifi, host_ap)
   end
   if #items == 0 then items[1] = '<div class="map-empty">-</div>' end
   return format('<div class="map-group"><div class="map-group-title"><i class="%s"></i> %s</div>%s</div>',
     icon, esc(title), table.concat(items))
end
print(ui_helper.createHeader(T"Devices", false, true))
  ngx.print('\
<div class="modal-body update">\
');
	local lp = require("web.lp")
    lp.setpath("/www/snippets/")
    lp.include("tabs-device.lp")
  ngx.print('\
<form class="form-horizontal" method="post" action="modals/hostmap-modal.lp">\
<fieldset>\
');
local html = {}
local eth_sys_path = "sys.eth.port."
local eth_sys_content = proxy.get(eth_sys_path)
eth_sys_content = ch.convertResultToObject(eth_sys_path,eth_sys_content)
-- Only ports that are up with a measured speed get one; the rest stay nil.
local ethstate, eth_present = {}, {}
for _, v in pairs (eth_sys_content or {}) do
  local port = match(plain(v.paramindex), "(eth%d+)")
  if port then
    eth_present[port] = true
    if plain(v.status) == "up" and speed_text(v.speed) ~= "" then
      ethstate[port] = speed_text(v.speed)
    end
  end
end
  --Get Wireless Device details
  local hosts = proxy.get("sys.hosts.host.")
  hosts = ch.convertResultToObject("sys.hosts.host.",hosts) or {}
  local wifiAP = ch.getMatchedContent("rpc.wireless.ap.") or {}
  -- Every host lands in exactly one group, whatever its interface is.
  local eth_groups = {eth0, eth1, eth2, eth3, eth4}
  local other = {}
  local function add_other(host, intf)
    other[intf] = other[intf] or {}
    other[intf][#other[intf] + 1] = host
  end
  for _,f in ipairs(hosts) do
      local intf = plain(f.L2Interface)
      if plain(f.paramindex) ~= "" then
        f.path = "sys.hosts.host." .. plain(f.paramindex)
      end
      local port = intf:match("^vlan_eth(%d+)$") or intf:match("^waneth(%d+)$")
        or intf:match("^eth(%d+)_%d+$") or intf:match("^eth(%d+)%.%d+$")
        or intf:match("^eth(%d+)$")
      if port and tonumber(port) <= 4 then
        local group = eth_groups[tonumber(port) + 1]
        group[#group + 1] = f
      elseif intf:match("^moca%d*$") then
        moca0[#moca0+1] = f
      elseif intf:match("^wl%d") then
        wifi[#wifi+1] = f
      else
        add_other(f, intf)
      end
  end

  html[#html+1] = [[
<style>
.map-columns{display:grid;grid-template-columns:repeat(auto-fit,minmax(210px,1fr));gap:28px}
.map-group-title{font-size:17px;color:#1f7ae0;border-bottom:2px solid rgba(127,127,127,.45);padding:8px 2px;margin-bottom:4px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.map-host{display:flex;align-items:center;gap:9px;padding:9px 2px 9px 6px;border-bottom:1px solid rgba(127,127,127,.25)}
.map-name{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;cursor:pointer}
.map-offline{opacity:.45}.map-empty{padding:9px 2px;opacity:.45}
.map-section{margin:18px 0 6px}
</style>]]
  html[#html+1]=format("<legend class=\"map-section\"><i class=\"fa fa-sitemap\"></i> %s</legend>",T"Ethernet Ports")
  html[#html+1]='<div class="map-columns">'
  html[#html+1]=group_html(T"Port 1", "fa fa-sitemap", eth0, ethstate["eth0"])
  html[#html+1]=group_html(T"Port 2", "fa fa-sitemap", eth1, ethstate["eth1"])
  html[#html+1]=group_html(T"Port 3", "fa fa-sitemap", eth2, ethstate["eth2"])
  html[#html+1]=group_html(T"Port 4", "fa fa-sitemap", eth3, ethstate["eth3"])
  if eth_present["eth4"] or #eth4 > 0 then
    html[#html+1]=group_html("WAN (eth4)", "fa fa-sitemap", eth4, ethstate["eth4"])
  end
  if moca_interface or #moca0 > 0 then
    html[#html+1]=group_html("MoCA", "fa fa-sitemap", moca0)
  end
  html[#html+1]='</div>'
  --WIFI
  local wifiintf = proxy.get("uci.wireless.wifi-iface.")
  wifiintf = ch.convertResultToObject("uci.wireless.wifi-iface.",wifiintf) or {}
  local wifiintf_extra = proxy.get("rpc.wireless.ssid.")
  wifiintf_extra = ch.convertResultToObject("rpc.wireless.ssid.",wifiintf_extra) or {}
  -- Interface names differ in punctuation (wl0_1 vs wl0.1); compare bare.
  local function norm_iface(value)
    return plain(value):gsub("^@", ""):gsub("[._]", "")
  end
  local ap_by_iface = {}
  for _, v in pairs(wifiAP) do
    local ap_name = plain(v["path"]):match("@([^%.]+)%.")
    if ap_name and plain(v["ssid"]) ~= "" then
      ap_by_iface[norm_iface(v["ssid"])] = ap_name
    end
  end
  local matched_wifi = {}
  html[#html+1]=format("<legend class=\"map-section\"><i class=\"fa fa-wifi\"></i> %s</legend>",T"Wireless Networks")
  html[#html+1]='<div class="map-columns">'
  for x=1, #wifiintf, 1 do
      local radio = "2.4GHz"
      local paramindex = plain(wifiintf[x].paramindex)
      local ap = ap_by_iface[norm_iface(paramindex)]
      if wifiintf[x].device ~= "radio_2G" then radio = "5GHz" end
      if plain(wifiintf[x].ssid) == "" then
         for k, v in pairs (wifiintf_extra) do
            if paramindex == plain(v.paramindex) then
                    wifiintf[x].ssid = v.ssid
            end
         end
      end
      -- Check if the ssid has an ap_display_name, if so, display that instead
      local display_ssid = plain(wifiintf[x].ssid)
      if plain(wifiintf[x].ap_display_name) ~= "" then
          display_ssid = plain(wifiintf[x].ap_display_name)
      elseif wifiintf[x].stb == "1" then
          display_ssid = "IPTV"
      end
      local members = {}
      for y=1, #wifi, 1 do
         if not matched_wifi[wifi[y]]
             and norm_iface(paramindex) == norm_iface(wifi[y].L2Interface) then
            matched_wifi[wifi[y]] = true
            members[#members + 1] = wifi[y]
         end
      end
      html[#html+1]=group_html(format("%s (%s)", display_ssid, radio), "fa fa-wifi", members, nil, "1", ap)
  end
  html[#html+1]='</div>'
  -- Wireless hosts on an unlisted SSID and every other interface still show.
  for _, host in ipairs(wifi) do
    if not matched_wifi[host] then add_other(host, plain(host.L2Interface)) end
  end
  local other_intfs = {}
  for intf in pairs(other) do other_intfs[#other_intfs + 1] = intf end
  table.sort(other_intfs, function(a, b)
    if a == "" then return false end
    if b == "" then return true end
    return a < b
  end)
  if #other_intfs > 0 then
    html[#html+1]=format("<legend class=\"map-section\"><i class=\"fa fa-question-circle\"></i> %s</legend>",T"Other")
    html[#html+1]='<div class="map-columns">'
    for _, intf in ipairs(other_intfs) do
      local is_wifi = intf:match("^wl%d") ~= nil
      html[#html+1]=group_html(intf ~= "" and intf or T"Unknown",
        is_wifi and "fa fa-wifi" or "fa fa-sitemap", other[intf], nil,
        function(host) return ap_by_iface[norm_iface(host.L2Interface)] and "1" or "0" end,
        function(host) return ap_by_iface[norm_iface(host.L2Interface)] or "0" end)
    end
    html[#html+1]='</div>'
  end
  print(html)
  ngx.print('\
</fieldset>\
</form>\
</div>\
');  ngx.print( ui_helper.createFooter() ); ngx.print('\
<script type=\'text/javascript\'>\
function Popupdevice(Title,txt,height){\
    var moveLeft = 10;\
    var moveRight = -390;\
    var moveDown = -50;\
    var header = \'<div class="header"><div  class="header-title pull-left"><p id="device_poptitle"></p></div></div>\';\
   $("body").append(\'<div class=\\"device_popUpBG\\"></div>\');\
   $("body").append(\'<div id="device_popUp" class="popUp smallcard span4">\'+header+\'<div id="device_Poptxt" class="content"></div>\');\
   $("#device_poptitle").html(Title);\
   $("#device_Poptxt").html(txt);\
   $d = $("#device_popUp");\
   var pagewidth = $("body").width();\
   var thiswidth = $d.width();\
   var center = (pagewidth / 2) - (thiswidth / 2);\
   var width = window.innerWidth || document.documentElement.clientWidth;\
   $d.css({\'left\': center,  \'margin\' : \'0px\', \'border-radius\': \'13px\'}).appendTo(\'body\').slideDown("fast");\
   $(\'html, body\').css({\'overflow\': \'hidden\',\'height\': \'100%\'});\
  $( ".device_popUpBG" ).on("click", function() {\
        $(".device_popUpBG").remove();\
        $("#device_popUp").remove();\
        clearTimeout(timerajax);\
        $(\'html, body\').css({\'overflow\': \'auto\',\'height\': \'auto\'});\
  });\
  $( "#device_popUp" ).on("click", function() {\
        $(".device_popUpBG").remove();\
        $("#device_popUp").remove();\
        clearTimeout(timerajax);\
        $(\'html, body\').css({\'overflow\': \'auto\',\'height\': \'auto\'});\
  });\
}\
var timerajax = "";\
function getInfo(mac,path,wifi,ap) {\
  var url = \'/modals/hostmap-modal.lp\';\
  var checktimer = 1000;\
  var gets = {};\
  gets.isAjax = "1";\
  //gets.wifi = wifi;\
  gets.path = path;\
  gets.mac = mac;\
  gets.ap = ap;\
  $.getJSON(url, gets )\
   .done(function( data ) {\
      $("#speed").html(data.Speed);\
      $("#state").html(data.State);\
      $("#rssivalue").html(data.RSSI + "dBm");\
      bars(data.RSSI);\
   })\
   .fail(function() {\
   });\
   timerajax = window.setTimeout(function () {getInfo(mac,path,wifi,ap);}, checktimer);\
};\
// Wifi chart scripts\
   var countwifi = 0;\
   function bars(x){\
          var y = 100 + parseInt(x);\
          var x = parseInt(x) * -1;\
          $("#chartcontainerwifi").append(\'<div class=\\"barswifi\\" id=\\"bar-\'+countwifi+\'\\"></div>\');\
          var $d = $("#bar-"+countwifi);\
          var color = \'#FF0000\'; //default red\
          if (x <= 55){\
            color =  \'#00FF00\'; //green\
          }else if (x<80 && x>55){\
            color =  \'#FF9900\'; //orange\
          }\
          $d.css({\'height\': y+\'px\', \'left\': $(\'#chartcontainerwifi\').width() + \'px\', \'background-color\': color }).appendTo(\'#div-1\');;\
          $(".barswifi").each(function(){\
                $(this).animate({//left: \'5px\'\
                //$(this).css({\
                  \'left\': $(this).position().left -5,\
                  \'opacity\': $(this).css(\'opacity\')-0.02,\
                  \'filter\': \'alpha(opacity=\'+toString(($(this).css(\'opacity\')-0.02)*100)+\')\'\
                },\'1500\');\
                if ($(this).position().left < 0){$(this).remove();}\
           });\
           countwifi++;\
           //window.setTimeout(function(){ bars(random(100));}, 1500);\
		  };\
   $(function(d) {\
      $( ".host" ).on("click", function(e) {\
        var height = "300";\
        var wifi = $(this).attr(\'data-wifi\');\
        var path = $(this).attr(\'data-hostpath\');\
        var ap = $(this).attr(\'data-ap\');\
        var host = $(this).html();\
        var ip = ($(this).attr(\'data-ip\') != "" ? $(this).attr(\'data-ip\') : "');  ngx.print(T"No-IP"); ngx.print('");\
        var mac = $(this).attr(\'data-mac\');\
        var rawspeed = $(this).attr(\'data-speed\');\
        var speed = (!rawspeed ? "-" : ($(this).attr(\'data-state\') == "1" ? rawspeed+" Mbps" : "');  ngx.print(T"Last"); ngx.print('@ "+rawspeed+" Mbps"));\
        var state = ($(this).attr(\'data-state\') == "1" ? "');  ngx.print(T"Online"); ngx.print('" : "');  ngx.print(T"Offline"); ngx.print('");\
        var ips=ip.split(\' \');\
        var txt = "<div class=\\"ctsinfoline\\"><span class=\\"hostinfoleft\\">');  ngx.print(T"IP Address"); ngx.print('</span><span class=\\"hostinforight\\">"+ips[0]+"</span></div>";\
        if (ips[1]) {\
            txt = txt + "<div class=\\"ctsinfoline\\"><span class=\\"hostinfoleft\\"></span><span class=\\"hostinforight\\">"+ips[1]+"</span></div>";\
        }\
        if (ips[2]) {\
            txt = txt + "<div class=\\"ctsinfoline\\"><span class=\\"hostinfoleft\\"></span><span class=\\"hostinforight\\">"+ips[2]+"</span></div>";\
            //height = "225";\
        }\
        if (ips[3]) {\
            txt = txt + "<div class=\\"ctsinfoline\\"><span class=\\"hostinfoleft\\"></span><span class=\\"hostinforight\\">"+ips[3]+"</span></div>";\
            //height = "250";\
        }\
        txt = txt + "<div class=\\"ctsinfoline\\"><span class=\\"hostinfoleft\\">');  ngx.print(T"MAC Address"); ngx.print('</span><span class=\\"hostinforight\\">"+mac+"</span></div>";\
        if (rawspeed || wifi == "1"){\
          txt = txt + "<div class=\\"ctsinfoline\\"><span class=\\"hostinfoleft\\">');  ngx.print(T"Port Speed"); ngx.print('</span><span class=\\"hostinforight\\" id=\\"speed\\">"+speed+"</span></div>";\
        }\
        txt = txt + "<div class=\\"ctsinfoline\\"><span class=\\"hostinfoleft\\">');  ngx.print(T"Status"); ngx.print('</span><span class=\\"hostinforight\\" id=\\"state\\">"+state+"</span></div>";\
        if (wifi == "1"){\
          txt = txt + "<div id=\\"charttitalwifiwifi\\" class=\\"hostinfoleft\\">RSSI</div><div id=\\"chartcontainerwifi\\"><div id=\\"scale1wifi\\" class=\\"scalewifi\\">-0dBm</div><div id=\\"scale2wifi\\" class=\\"scalewifi\\">-100dBm</div><div id=\\"rssivalue\\" class=\\"scalewifi\\">-50dBm</div></div>";\
          getInfo(mac,path,wifi,ap);\
        }\
        Popupdevice(host,txt,height);\
        });\
  });\
</script>\
'); 
