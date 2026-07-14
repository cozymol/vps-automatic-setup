#!/usr/bin/env bash
# Whiptail UI wrapper functions with plain-text fallback

WHIPTAIL_AVAILABLE=false
if command -v whiptail &>/dev/null; then
    WHIPTAIL_AVAILABLE=true
fi

_get_terminal_size() {
    local rows cols
    if [[ -t 0 ]]; then
        rows=$(tput lines 2>/dev/null || echo 24)
        cols=$(tput cols 2>/dev/null || echo 80)
    else
        rows=24
        cols=80
    fi
    echo "$rows $cols"
}

# Called when the user hits Cancel/ESC in a dialog. Asks for confirmation:
# confirmed -> exit 130 (aborts the whole wizard via set -e in the caller),
# not confirmed -> returns 1 so the calling dialog loop re-prompts.
_ui_abort_confirm() {
    if whiptail --title "Abort Setup?" --yesno "Do you really want to abort the setup?\n\nWARNING: The server may be left partially configured." 10 60; then
        echo "Setup aborted by user." >&2
        exit 130
    fi
    return 1
}

ui_msgbox() {
    local title="$1" text="$2"
    if $WHIPTAIL_AVAILABLE; then
        whiptail --title "$title" --msgbox "$text" 12 70 || true
    else
        echo ""
        echo "=== $title ==="
        echo "$text"
        echo ""
        read -rp "Press Enter to continue..."
    fi
}

ui_yesno() {
    local title="$1" text="$2"
    if $WHIPTAIL_AVAILABLE; then
        # ESC (rc 255) is treated like "No"
        whiptail --title "$title" --yesno "$text" 12 70
        [[ $? -eq 0 ]]
        return $?
    else
        echo ""
        echo "=== $title ==="
        echo "$text"
        read -rp "[y/N]: " answer
        [[ "${answer,,}" == "y" || "${answer,,}" == "yes" ]]
    fi
}

ui_inputbox() {
    local title="$1" text="$2" default="${3:-}"
    if $WHIPTAIL_AVAILABLE; then
        local result
        while true; do
            if result=$(whiptail --title "$title" --inputbox "$text" 12 70 "$default" 3>&1 1>&2 2>&3); then
                echo "$result"
                return 0
            fi
            _ui_abort_confirm || continue
        done
    else
        echo ""
        echo "=== $title ==="
        echo "$text"
        read -rp "[${default}]: " answer
        echo "${answer:-$default}"
    fi
}

ui_passwordbox() {
    local title="$1" text="$2"
    if $WHIPTAIL_AVAILABLE; then
        local result
        while true; do
            if result=$(whiptail --title "$title" --passwordbox "$text" 12 70 3>&1 1>&2 2>&3); then
                echo "$result"
                return 0
            fi
            _ui_abort_confirm || continue
        done
    else
        echo ""
        echo "=== $title ==="
        read -rsp "$text: " answer
        echo ""
        echo "$answer"
    fi
}

ui_menu() {
    local title="$1" text="$2"
    shift 2
    if $WHIPTAIL_AVAILABLE; then
        local items=()
        while [[ $# -gt 0 ]]; do
            items+=("$1" "$2")
            shift 2
        done
        local size
        size=$(_get_terminal_size)
        local rows cols menu_height
        rows=$(echo "$size" | cut -d' ' -f1)
        cols=$(echo "$size" | cut -d' ' -f2)
        menu_height=$(( (${#items[@]} / 2) + 2 ))
        (( menu_height > rows - 8 )) && menu_height=$((rows - 8))
        local result
        while true; do
            if result=$(whiptail --title "$title" --menu "$text" "$rows" "$cols" "$menu_height" "${items[@]}" 3>&1 1>&2 2>&3); then
                echo "$result"
                return 0
            fi
            _ui_abort_confirm || continue
        done
    else
        echo ""
        echo "=== $title ==="
        echo "$text"
        local i=1
        local options=()
        while [[ $# -gt 0 ]]; do
            echo "  $i) $1 - $2"
            options+=("$1")
            shift 2
            i=$((i + 1))
        done
        read -rp "Choice [1]: " choice
        choice=${choice:-1}
        echo "${options[$((choice - 1))]}"
    fi
}

ui_checklist() {
    local title="$1" text="$2"
    shift 2
    if $WHIPTAIL_AVAILABLE; then
        local items=()
        while [[ $# -gt 0 ]]; do
            items+=("$1" "$2" "$3")
            shift 3
        done
        local size
        size=$(_get_terminal_size)
        local rows cols menu_height
        rows=$(echo "$size" | cut -d' ' -f1)
        cols=$(echo "$size" | cut -d' ' -f2)
        menu_height=$(( (${#items[@]} / 3) + 2 ))
        (( menu_height > rows - 8 )) && menu_height=$((rows - 8))
        local result
        while true; do
            if result=$(whiptail --title "$title" --checklist "$text" "$rows" "$cols" "$menu_height" "${items[@]}" 3>&1 1>&2 2>&3); then
                echo "$result"
                return 0
            fi
            _ui_abort_confirm || continue
        done
    else
        echo ""
        echo "=== $title ==="
        echo "$text"
        local i=1
        local all_items=()
        while [[ $# -gt 0 ]]; do
            local mark=" "
            [[ "$3" == "ON" ]] && mark="x"
            echo "  $i) [$mark] $1 - $2"
            all_items+=("$1")
            shift 3
            i=$((i + 1))
        done
        read -rp "Select (comma-separated numbers, e.g. 1,3,5): " choices
        local result=""
        IFS=',' read -ra selected <<< "$choices"
        for idx in "${selected[@]}"; do
            idx=$(echo "$idx" | tr -d ' ')
            if [[ -n "$idx" ]] && (( idx >= 1 && idx <= ${#all_items[@]} )); then
                result+="\"${all_items[$((idx - 1))]}\" "
            fi
        done
        echo "$result"
    fi
}

ui_radiolist() {
    local title="$1" text="$2"
    shift 2
    if $WHIPTAIL_AVAILABLE; then
        local items=()
        while [[ $# -gt 0 ]]; do
            items+=("$1" "$2" "$3")
            shift 3
        done
        local size
        size=$(_get_terminal_size)
        local rows cols menu_height
        rows=$(echo "$size" | cut -d' ' -f1)
        cols=$(echo "$size" | cut -d' ' -f2)
        menu_height=$(( (${#items[@]} / 3) + 2 ))
        (( menu_height > rows - 8 )) && menu_height=$((rows - 8))
        local result
        while true; do
            if result=$(whiptail --title "$title" --radiolist "$text" "$rows" "$cols" "$menu_height" "${items[@]}" 3>&1 1>&2 2>&3); then
                echo "$result"
                return 0
            fi
            _ui_abort_confirm || continue
        done
    else
        echo ""
        echo "=== $title ==="
        echo "$text"
        local i=1
        local options=()
        while [[ $# -gt 0 ]]; do
            local mark=" "
            [[ "$3" == "ON" ]] && mark="*"
            echo "  $i) ($mark) $1 - $2"
            options+=("$1")
            shift 3
            i=$((i + 1))
        done
        read -rp "Choice [1]: " choice
        choice=${choice:-1}
        echo "${options[$((choice - 1))]}"
    fi
}

ui_gauge() {
    local title="$1" text="$2" percent="$3"
    if $WHIPTAIL_AVAILABLE; then
        echo "$percent" | whiptail --title "$title" --gauge "$text" 8 70 0
    else
        printf "\r  [%-50s] %d%%" "$(printf '#%.0s' $(seq 1 $((percent / 2))))" "$percent"
        [[ "$percent" -ge 100 ]] && echo ""
    fi
}
