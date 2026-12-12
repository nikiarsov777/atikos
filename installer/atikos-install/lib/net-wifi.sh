# SPDX-License-Identifier: MIT
# atikos-install helper: WiFi откриване, scan, connect в live env.
#
# Използва wpa_supplicant + wpa_cli + dhcpcd (вече в live ISO).
# Function-и, без side effects при `source`. Callers подават whiptail
# dialog (`dialog`) и логър (`log`, `fail`) като външни функции.
#
# Public API:
#   atikos_wifi_interfaces           → stdout: space-separated IF names (или empty)
#   atikos_wifi_scan IFACE           → stdout: redи "SSID\0SIGNAL\0FLAGS" NUL-delim
#   atikos_wifi_connect IFACE SSID PSK → 0=success, 1=fail
#   atikos_net_online                → 0 ако има default route + DNS работи

atikos_wifi_interfaces() {
    # ip -o link показва всички интерфейси; филтрираме чрез /sys/class/net
    for iface_path in /sys/class/net/*; do
        [ -d "$iface_path/wireless" ] || [ -d "$iface_path/phy80211" ] || continue
        printf '%s ' "$(basename "$iface_path")"
    done
    printf '\n'
}

atikos_wifi_scan() {
    iface=$1
    [ -n "$iface" ] || return 1
    # wpa_cli scan + scan_results. Чакаме максимум 5 секунди.
    wpa_cli -i "$iface" scan >/dev/null 2>&1 || return 1
    i=0
    while [ "$i" -lt 10 ]; do
        sleep 0.5
        results=$(wpa_cli -i "$iface" scan_results 2>/dev/null) && break
        i=$((i + 1))
    done
    [ -n "${results:-}" ] || return 1
    # Пропускаме header реда, сортираме по signal desc, uniq SSID.
    printf '%s\n' "$results" | awk -F '\t' 'NR>1 && $5 != "" {
        if (!seen[$5]++) printf "%s\t%s\t%s\n", $5, $3, $4
    }' | sort -t '	' -k2,2nr
}

atikos_wifi_rfkill_unblock() {
    command -v rfkill >/dev/null 2>&1 || return 0
    rfkill unblock wifi >/dev/null 2>&1 || true
}

atikos_wifi_connect() {
    iface=$1
    ssid=$2
    psk=$3
    [ -n "$iface" ] && [ -n "$ssid" ] || return 1

    atikos_wifi_rfkill_unblock

    conf=/run/atikos-install-wpa.conf
    umask 077
    {
        printf 'ctrl_interface=/run/wpa_supplicant\n'
        printf 'update_config=1\n\n'
        printf 'network={\n'
        printf '    ssid="%s"\n' "$ssid"
        if [ -n "$psk" ]; then
            printf '    psk="%s"\n' "$psk"
        else
            printf '    key_mgmt=NONE\n'
        fi
        printf '}\n'
    } > "$conf"

    # Убий предишен supplicant на същия iface, ако живее.
    pkill -f "wpa_supplicant.*-i$iface" 2>/dev/null || true
    sleep 0.5

    wpa_supplicant -B -i "$iface" -c "$conf" -D nl80211,wext >/dev/null 2>&1 || return 1

    # Чакай associate (max 20s).
    i=0
    while [ "$i" -lt 40 ]; do
        state=$(wpa_cli -i "$iface" status 2>/dev/null | awk -F= '/^wpa_state=/ {print $2}')
        [ "$state" = "COMPLETED" ] && break
        sleep 0.5
        i=$((i + 1))
    done
    [ "${state:-}" = "COMPLETED" ] || return 1

    # DHCP.
    pkill -f "dhcpcd.*$iface" 2>/dev/null || true
    sleep 0.3
    dhcpcd -q -t 15 "$iface" >/dev/null 2>&1 || return 1

    return 0
}

atikos_net_online() {
    ip route show default 2>/dev/null | grep -q '^default' || return 1
    # Минимален reachability check — опит до няколко DNS (не разчитаме на
    # един vendor); не искаме DNS resolution, само L3 reachability.
    for host in 1.1.1.1 9.9.9.9 8.8.8.8; do
        ping -c 1 -W 2 "$host" >/dev/null 2>&1 && return 0
    done
    return 1
}
