#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

threshold=60
explain=false
os=$(uname -s)

if [[ $# -gt 1 ]] || { [[ $# -eq 1 ]] && [[ $1 != "explain" ]]; }; then
    printf 'Usage: %s [explain]\n' "$0" >&2
    exit 2
fi

if [[ $# -eq 1 ]]; then
    explain=true
fi

case "$os" in
    Linux)
        read_cpu_stats() {
            awk '
                /^cpu / {
                    total = 0
                    for (i = 2; i <= NF; i++) {
                        total += $i
                    }
                    idle = $5 + $6
                    print total, idle
                    exit
                }
            ' /proc/stat
        }

        read -r cpu_total_1 cpu_idle_1 < <(read_cpu_stats)
        sleep 1
        read -r cpu_total_2 cpu_idle_2 < <(read_cpu_stats)

        cpu_total_delta=$((cpu_total_2 - cpu_total_1))
        cpu_idle_delta=$((cpu_idle_2 - cpu_idle_1))
        if (( cpu_total_delta <= 0 )); then
            printf 'Unable to calculate CPU utilization.\n' >&2
            exit 1
        fi
        cpu_percent=$(awk -v total="$cpu_total_delta" -v idle="$cpu_idle_delta" \
            'BEGIN { printf "%.2f", (total - idle) * 100 / total }')

        memory_percent=$(awk '
            /^MemTotal:/ { total = $2 }
            /^MemAvailable:/ { available = $2 }
            END {
                if (total <= 0 || available < 0) {
                    exit 1
                }
                printf "%.2f", (total - available) * 100 / total
            }
        ' /proc/meminfo) || {
            printf 'Unable to calculate memory utilization.\n' >&2
            exit 1
        }
        ;;
    Darwin)
        cpu_percent=$(top -l 2 -n 0 | awk '
            /^CPU usage:/ {
                user = 0
                system = 0
                for (i = 3; i < NF; i++) {
                    value = $i
                    label = $(i + 1)
                    gsub(/[%]/, "", value)
                    gsub(/[,]/, "", label)
                    if (label == "user") user = value
                    if (label == "sys") system = value
                }
                result = user + system
                found = 1
            }
            END {
                if (!found) exit 1
                printf "%.2f", result
            }
        ') || {
            printf 'Unable to calculate CPU utilization.\n' >&2
            exit 1
        }

        total_bytes=$(sysctl -n hw.memsize)
        page_size=$(pagesize)
        memory_percent=$(vm_stat | awk -v total_bytes="$total_bytes" -v page_size="$page_size" '
            /^Pages free:/ {
                free = $3
                gsub(/[.]/, "", free)
            }
            /^Pages inactive:/ {
                inactive = $3
                gsub(/[.]/, "", inactive)
            }
            /^Pages speculative:/ {
                speculative = $3
                gsub(/[.]/, "", speculative)
            }
            /^Pages purgeable:/ {
                purgeable = $3
                gsub(/[.]/, "", purgeable)
            }
            END {
                if (total_bytes <= 0 || page_size <= 0) exit 1
                total_pages = total_bytes / page_size
                used_pages = total_pages - free - inactive - speculative - purgeable
                if (used_pages < 0) exit 1
                printf "%.2f", used_pages * 100 / total_pages
            }
        ') || {
            printf 'Unable to calculate memory utilization.\n' >&2
            exit 1
        }
        ;;
    *)
        printf 'Unsupported operating system: %s\n' "$os" >&2
        exit 1
        ;;
esac

if [[ ! $cpu_percent =~ ^[0-9]+([.][0-9]+)?$ || ! $memory_percent =~ ^[0-9]+([.][0-9]+)?$ ]]; then
    printf 'Unable to calculate CPU or memory utilization.\n' >&2
    exit 1
fi

disk_percent=$(df -P / | awk 'NR == 2 { gsub(/%/, "", $5); print $5 }')
if [[ ! $disk_percent =~ ^[0-9]+$ ]]; then
    printf 'Unable to calculate root filesystem utilization.\n' >&2
    exit 1
fi

cpu_healthy=$(awk -v value="$cpu_percent" -v limit="$threshold" 'BEGIN { print (value >= limit) ? 1 : 0 }')
memory_healthy=$(awk -v value="$memory_percent" -v limit="$threshold" 'BEGIN { print (value >= limit) ? 1 : 0 }')
disk_healthy=$(( disk_percent >= threshold ? 1 : 0 ))

if (( cpu_healthy && memory_healthy && disk_healthy )); then
    state=healthy
else
    state=unhealthy
fi

if [[ $explain == true ]]; then
    printf 'Instance state: %s\n' "$state"
    cpu_result=below
    memory_result=below
    disk_result=below
    (( cpu_healthy )) && cpu_result=meets
    (( memory_healthy )) && memory_result=meets
    (( disk_healthy )) && disk_result=meets
    printf 'CPU utilization: %s%% (%s the %s%% threshold)\n' "$cpu_percent" "$cpu_result" "$threshold"
    printf 'Memory utilization: %s%% (%s the %s%% threshold)\n' "$memory_percent" "$memory_result" "$threshold"
    printf 'Root disk utilization: %s%% (%s the %s%% threshold)\n' "$disk_percent" "$disk_result" "$threshold"
else
    printf '%s\n' "$state"
fi
