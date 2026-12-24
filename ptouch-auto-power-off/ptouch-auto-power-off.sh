#!/bin/sh
# Set the auto power off timer of a Brother P-touch label printer over Wi-Fi.
# Uses only tools that ship with macOS. See README.md for the command format.

set -eu

PRINT_PORT=9100
FIND_SECONDS=3
STEP_MINUTES=10
MAX_MINUTES_AC=720
MAX_MINUTES_BATTERY=60

# Printer commands, as octal escapes for printf.
ESC_INIT='\033@'             # ESC @      reset the command parser
ESC_RASTER_MODE='\033ia\001' # ESC i a 1  accept raster commands
ESC_AUTO_POWER_OFF='\033iUA' # ESC i U A  auto power off setting
OP_WRITE='\000'
SUPPLY_AC='\000'
SUPPLY_BATTERY='\001'

# Status block that Brother printers report over SNMP. Byte 4 is the series.
STATUS_OID=1.3.6.1.4.1.2435.3.3.9.1.6.1.0
SERIES_PTOUCH=30

usage() {
    cat <<'EOF'
Usage: ptouch-auto-power-off.sh [-b] [-f] [-n] HOST off|MINUTES
       ptouch-auto-power-off.sh -l

  HOST      printer name or IP address, such as BRW0123456789AB.local
  off       never power off automatically
  MINUTES   a multiple of 10: up to 720 on AC power, up to 60 on battery

  -b        set the battery timer (default: the AC adapter timer)
  -f        skip the check that HOST is a P-touch printer
  -n        show the bytes and send nothing
  -l        list the Brother printers on this network
  -h        show this help
EOF
}

die() {
    echo "ptouch-auto-power-off.sh: $*" >&2
    exit 1
}

# dns-sd runs until it is stopped, so give it a few seconds.
browse() {
    dns-sd "$@" & pid=$!
    sleep "$FIND_SECONDS"
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
}

list_printers() {
    browse -B _pdl-datastream._tcp local |
        sed -n 's/.* Add .*_pdl-datastream\._tcp\. *\(Brother.*\)$/\1/p' |
        sort -u |
        while IFS= read -r name; do
            host=$(browse -L "$name" _pdl-datastream._tcp local |
                sed -n 's/.*can be reached at \(.*\)\.:[0-9]*.*/\1/p' | head -n 1)
            printf '%s\t%s\n' "${host:-unknown}" "$name"
        done
}

check_series() {
    status=$(snmpget -v1 -c public -t 3 -r 1 -Oxqv "$1" "$STATUS_OID" 2>/dev/null) ||
        die "no status from $1. Is it switched on? Use -f to skip this check."
    series=$(printf '%s' "$status" | tr -d '"' | awk 'NR == 1 { print $4 }')
    [ "$series" = "$SERIES_PTOUCH" ] ||
        die "$1 is not a P-touch (PT) series printer. Use -f to send anyway."
}

supply=$SUPPLY_AC
supply_name='AC adapter'
max=$MAX_MINUTES_AC
force=no
dry_run=no

while getopts bfnlh opt; do
    case $opt in
        b) supply=$SUPPLY_BATTERY supply_name=battery max=$MAX_MINUTES_BATTERY ;;
        f) force=yes ;;
        n) dry_run=yes ;;
        l) list_printers; exit ;;
        h) usage; exit ;;
        *) usage >&2; exit 2 ;;
    esac
done
shift $((OPTIND - 1))
[ $# -eq 2 ] || { usage >&2; exit 2; }

host=$1
case $2 in
    off) minutes=0 ;;
    0* | *[!0-9]* | '' | ?????*) die "'$2' is not 'off' or a number of minutes" ;;
    *) minutes=$2 ;;
esac
[ $((minutes % STEP_MINUTES)) -eq 0 ] || die "minutes must be a multiple of $STEP_MINUTES"
[ "$minutes" -le "$max" ] || die "the longest $supply_name timer is $max minutes"

time_byte=$(printf '\\%03o' $((minutes / STEP_MINUTES)))
command=$ESC_INIT$ESC_RASTER_MODE$ESC_AUTO_POWER_OFF$OP_WRITE$supply$time_byte

if [ "$dry_run" = yes ]; then
    # The format string is built only from the constants above.
    # shellcheck disable=SC2059
    printf "$command" | xxd -g 1
    exit
fi

[ "$force" = yes ] || check_series "$host"

# shellcheck disable=SC2059
printf "$command" | nc -G 5 -w 3 "$host" "$PRINT_PORT" >/dev/null ||
    die "could not send to $host port $PRINT_PORT"

echo "Sent to $host: $supply_name auto power off = $2"
echo "The printer does not confirm this setting over Wi-Fi."
