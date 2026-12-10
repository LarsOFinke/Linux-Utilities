#!/usr/bin/env bash
# Öffnet beide Hardwarekanäle vollständig, wenn das H848 die Standardausgabe ist.

set -u

wait_for_pactl() {
    local attempt
    for ((attempt = 0; attempt < 30; attempt++)); do
        pactl info >/dev/null 2>&1 && return 0
        sleep 0.2
    done
    return 1
}

find_alsa_card_index() {
    awk '
        /^[[:space:]]*[0-9]+[[:space:]]+\[/ && /H848/ {
            print $1
            exit
        }
    ' /proc/asound/cards 2>/dev/null
}

apply_h848_fix() {
    local default_sink alsa_index
    default_sink="$(pactl get-default-sink 2>/dev/null)" || return 0
    [[ "${default_sink}" == alsa_output.usb-XiiSound_Technology_Corporation_H848_*.analog-stereo ]] || return 0

    alsa_index="$(find_alsa_card_index)"
    if [[ -n "${alsa_index}" ]]; then
        # Der USB-Chip stellt die beiden Ohrkanäle als getrennte Controls bereit.
        amixer -q -c "${alsa_index}" sset 'PCM',0 100% unmute >/dev/null 2>&1 || true
        amixer -q -c "${alsa_index}" sset 'PCM',1 100% unmute >/dev/null 2>&1 || true
    fi
}

case "${1:---watch}" in
    --once)
        apply_h848_fix
        exit 0
        ;;
    --watch)
        ;;
    *)
        printf 'Aufruf: %s [--once|--watch]\n' "$0" >&2
        exit 2
        ;;
esac

wait_for_pactl || exit 0

# Änderungen der Standardausgabe erzeugen Server-Events.
# Wenn PipeWire neu startet, endet pactl subscribe; systemd startet diesen
# Guard anschließend automatisch neu.
LC_ALL=C pactl subscribe 2>/dev/null |
    {
        apply_h848_fix
        while IFS= read -r event; do
            case "${event}" in
                *"on card"*|*"on server"*)
                    sleep 0.3
                    apply_h848_fix
                    ;;
            esac
        done
    }
