[![License](https://img.shields.io/github/license/KissAnotherDay/Technicolor-Modgui.svg?style=flat)](https://github.com/KissAnotherDay/Technicolor-Modgui/blob/master/LICENSE) [![Build](https://github.com/KissAnotherDay/Technicolor-Modgui/actions/workflows/build.yml/badge.svg?branch=main)](https://github.com/KissAnotherDay/Technicolor-Modgui/actions/workflows/build.yml) [![Lastest Release](https://img.shields.io/github/release/KissAnotherDay/Technicolor-Modgui/all.svg?style=flat&label=DEV%20version)](https://github.com/KissAnotherDay/Technicolor-Modgui/releases) [![Stable Release](https://img.shields.io/github/release/KissAnotherDay/Technicolor-Modgui.svg?style=flat&label=STABLE%20version)](https://github.com/KissAnotherDay/Technicolor-Modgui/releases)

<h2>Technicolor Modgui — Esposito fork</h2>

<p>This repository is a <strong>fork of <a href="https://github.com/Ansuel/tch-nginx-gui">Ansuel/tch-nginx-gui</a></strong>, the original Technicolor Modgui project. All credit for the original GUI goes to Ansuel and its contributors. This fork adds DGA4331 support, new cards, wireless fixes and UI improvements, and is maintained independently.</p>

<h3><strong>This is a highly modified and universal version of the GUI installed on all Technicolor Modem/Routers compatibile with (and probably not only):</strong></h3>
  <ul>
  <li>DGA4331 / VCNT-3 (Wi-Fi 6)</li>
  <li>DGA4132 / VBNT-S</li>
  <li>DGA4131 / VBNT-O</li>
  <li>DGA4130 / VBNT-K</li>
  <li>TG589vac / VANT-E</li>
  <li>TG788vn v2 / VDNT-W</li>
  <li>TG789vac v2 HP / VBNT-L</li>
  <li>TG789vac v2 / VANT-6</li>
  <li>TG789vac (v1) / VANT-D</li>
  <li>TG789vac XTREAM 35B / VBNT-F</li>
  <li>TG799vac / VANT-F</li>
  <li>TG799vac XTREAM / VBNT-H</li>
  <li>TG800vac / VANT-Y</li>
  </ul>
with many fixes and new features like:
<ul>
<li><b>Quick glance statistics page</b></li>
<li>DLNA Fully working</li>
<li>Visualise CPU load</li>
<li>Show VoIP Password directly on the GUI</li>
<li>Upgrade/Downgrade firmware from the GUI</li>
<li>Export and Save modem configuration from the GUI</li>
<li>Ability to select two channels for the update (DEV or Stable)</li>
<li>Eco settings for the CPU and LEDs</li>
<li>Easy set up for Bridge or Voice Mode</li>
<li>Ability to revert from brige/voice to normal without factory reset</li>
<li>Traffic monitoring with Interactive Charts</li>
<li>Fast Cache Options</li>
<li>DoS Protect Options</li>
<li>Improved Traffic Graph</li>
<li>Dosens of xDSL Stats</li>
<li>Ability to Select many compatable xDSL drivers</li>
<li>Ability to install LuCI GUI or sharing service like transmission</li>
<li>Spoofing of firmware version to bypass CWMP controls</li>
<li>Select many skins for the GUI, like the Fritz!Box one</li>
<li>Install extensions like: Telstra Basic GUI, LuCI, Transmission, Aria2, Adblock, rsyncd, Ookla Speedtest, OpenSpeedTest, AdGuard Home, WireGuard, OpenVPN and Tailscale on TUN-capable firmware, DumaOS on ARMv7 gateways, and the legacy L2TP/IPsec VPN server</li>
<li>Ethernet card with live port status and speed selection (Auto/10/100 Mbps)</li>
<li>Wi-Fi 6 info section in the Wireless modal on ax devices</li>
<li>Grouped connected devices view with vendor, signal and in-place editing</li>
<li>Fixed Wi-Fi channel stays fixed: ACS monitoring disabled on fixed channels</li>
<li>Italian and English UI, updated themes</li>
<li>clear_cache cron and fastfetch included</li>
<li>And many others...</li>
</ul>

<h2><strong>Basic installation instructions for the latest Stable release:</strong></h2>

<h3><strong>First you need to get root access to your Gateway</strong></h3>
Some Topics to help you get root access:
<ul>
<li>DGA4130 TIM: https://www.ilpuntotecnico.com/forum/index.php/topic,77325.html</li>
<li>DGA4132 TIM: https://www.ilpuntotecnico.com/forum/index.php/topic,78162.html</li>
<li>789vac v2 TIM: https://www.ilpuntotecnico.com/forum/index.php/topic,77981.0.html</li>
<li>789vac v2 Tiscali: https://www.ilpuntotecnico.com/forum/index.php/topic,77988.html</li>
<li>789vac v1/2/3, 799vac, 800vac and 797n v3 Any ISP: https://hack-technicolor.rtfd.io</li>
</ul>
General GUI Topic: https://www.ilpuntotecnico.com/forum/index.php/topic,81461.0.html

<h3>Then execute these commands (Active WAN/Internet connection required):</h3>

```
curl -kfL https://github.com/KissAnotherDay/Technicolor-Modgui/releases/latest/download/GUI.tar.bz2 --output /tmp/GUI.tar.bz2
bzcat /tmp/GUI.tar.bz2 | tar -C / -xvf -
/etc/init.d/rootdevice force
```

No Internet/WAN on the device? Download `GUI.tar.bz2` manually, copy it to `/tmp` via SCP, then run:

```
bzcat /tmp/GUI.tar.bz2 | tar -C / -xvf -
/etc/init.d/rootdevice force
```



## What's new in this fork

This fork is maintained and tested on a **DGA4331 (VCNT-3, Damson 19.4)** and keeps full compatibility with the other Technicolor gateways listed above. Recent work includes:

### Dashboard and cards
- **Ethernet card** with live per-port link status (refreshes every 5 seconds, no page reload), negotiated speed, configured speed and a modal to force Auto / 10 / 100 Mbps per port with duplex selection. Returning to Auto renegotiates gigabit correctly.
- **Grouped connected devices**: Wi-Fi 2.4 GHz, Wi-Fi 5 GHz and Ethernet columns with online status, vendor name, signal, PHY rate, IP/MAC details and in-place editing of hostname, priority and device type without closing the modal.
- **Modem card** shows live CPU usage percent, refreshed every 3 seconds from the same source as the System resources chart.
- **QoS, DNS, Eco and other cards** with fixed Italian translations and theme compatibility across all bundled themes.

### Wireless
- **Unlocked and stable channels**: fixed channels stay exactly where you set them. ACS monitoring and periodic rescan are disabled on fixed channels, so the radio never moves on its own; Auto mode restores full ACS behaviour.
- **DFS channels usable at full legal power**: on DGA4331, fixed channel 112 at 80 MHz unlocks the highest legal transmit power without regulatory bypass.
- **Wi-Fi 6 info section** inside the Wireless modal on 802.11ax devices: per-radio standard, supported standards, channel, channel width, PHY/max PHY rate, client counts by generation (ax/ac/n), traffic and error percentage.
- **Fixed channel stays fixed**: setting a fixed Wi-Fi channel disables ACS monitoring and periodic rescan so the radio is never moved by interference checks; returning to Auto restores ACS.
- EasyMesh `frequency_bands` fix for split-band radios.
- WPA3 password field and validation fixes, Wi-Fi standard minimum-mode cleanup, WiFi NSC switch on DGA4331.

### System and maintenance
- `clear_cache` installed by default with a cron job every 2 hours, plus shell aliases and `fastfetch` at SSH login.
- On DGA4331, unused services (mobiled, opticald, lxc, mmpbxd) are disabled once at first install to recover RAM; manually re-enabling them is respected by later updates.
- GUI updates, changelog and xDSL driver downloads point to this repository.
- Italian and English UI only, with updated translations.
- Many crash and robustness fixes across modals and cards: diagnostics, IPv6 LAN save, wireless ACL, device lookups, static-IP internet card, user management, Custom DNS and Speed Test registration.

## Dashboard

<img src="dashboard.png">

## Notes

- A fixed Wi-Fi channel on DFS bands (for example channel 112 at 80 MHz) gives the highest legal transmit power on DGA4331 without any regulatory bypass. The GUI intentionally blocks TX power overrule on this model because it can cause a boot loop.
- Always keep a configuration backup before installing or updating the GUI.
