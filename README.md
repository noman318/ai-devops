# VM Health Check

`vm-health.sh` is a Bash script that reports the health of a Linux or macOS virtual machine. It checks CPU, memory, and root-filesystem utilization against a fixed `60%` threshold.

The instance is considered **healthy** only when all three utilization values are at least `60%`. This script is intended for VM image or deployment checks where resource usage above the threshold indicates a usable, populated instance.

## Prerequisites

- Bash
- Linux or macOS
- Standard command-line utilities:
  - Linux: `awk`, `df`
  - macOS: `awk`, `df`, `top`, `sysctl`, `pagesize`, `vm_stat`

No additional packages are required on supported systems.

## Supported Platforms

| Platform | CPU source | Memory source | Disk source |
| --- | --- | --- | --- |
| Linux | `/proc/stat` | `/proc/meminfo` | `df -P /` |
| macOS | `top -l 2 -n 0` | `vm_stat` and `hw.memsize` | `df -P /` |

Other operating systems are unsupported.

## Download

Clone the repository:

```bash
git clone https://github.com/noman318/ai-devops.git
cd ai-devops
```

Alternatively, download `vm-health.sh` and run it from a directory of your choice.

## Installation

Make the script executable:

```bash
chmod +x vm-health.sh
```

This step is optional if you run the script with Bash.

## Usage

Show only the final state:

```bash
./vm-health.sh
```

Show the state and a breakdown of each metric:

```bash
./vm-health.sh explain
```

You can also run the script explicitly with Bash:

```bash
bash vm-health.sh
bash vm-health.sh explain
```

## Output

### Standard output

Without `explain`, the script prints one of two values:

```text
healthy
```

```text
unhealthy
```

Example:

```bash
$ ./vm-health.sh
healthy
```

### Detailed output

With `explain`, the script prints the overall state and each measured value:

```text
Instance state: unhealthy
CPU utilization: 12.34% (below the 60% threshold)
Memory utilization: 68.20% (meets the 60% threshold)
Root disk utilization: 75% (meets the 60% threshold)
```

The detailed output shows whether each metric is:

- `meets`: utilization is greater than or equal to `60%`
- `below`: utilization is less than `60%`

## Health Logic

The script uses these checks:

| Metric | Healthy condition |
| --- | --- |
| CPU | CPU utilization >= 60% |
| Memory | Memory utilization >= 60% |
| Root disk | Root-filesystem utilization >= 60% |

An instance is healthy only when all conditions are true:

```text
healthy = CPU >= 60 AND Memory >= 60 AND Disk >= 60
```

The threshold is currently hard-coded in the script:

```bash
threshold=60
```

To change it, edit this value and ensure it remains a valid integer.

## How the Script Works

### Linux

- Reads CPU values twice from `/proc/stat`, one second apart.
- Calculates the percentage of CPU time that was not idle.
- Reads `MemTotal` and `MemAvailable` from `/proc/meminfo`.
- Runs `df -P /` to calculate root-filesystem utilization.

### macOS

- Samples CPU usage with `top`.
- Calculates memory usage from `vm_stat`, `hw.memsize`, and `pagesize`.
- Runs `df -P /` to calculate root-filesystem utilization.

### Final check

- Validates CPU and memory percentages.
- Validates root-disk utilization as an integer.
- Prints the final state or the detailed explanation.

## Exit Codes

| Exit code | Meaning |
| --- | --- |
| `0` | Script completed and printed its health state |
| `1` | Unsupported platform or inability to calculate a metric |
| `2` | Invalid command-line arguments |

`0` means the script completed successfully; it does **not** mean the instance is healthy. Use the printed state or the detailed output to distinguish `healthy` from `unhealthy`.

## Examples

### Basic VM check

```bash
./vm-health.sh
```

Possible output:

```text
unhealthy
```

### Diagnostic check

```bash
./vm-health.sh explain
```

Possible output:

```text
Instance state: unhealthy
CPU utilization: 21.43% (below the 60% threshold)
Memory utilization: 72.10% (meets the 60% threshold)
Root disk utilization: 81% (meets the 60% threshold)
```

### Use in a shell condition

```bash
state=$(./vm-health.sh)

if [[ "$state" == "healthy" ]]; then
    echo "VM is healthy"
else
    echo "VM is unhealthy"
fi
```

The check prints only `healthy` or `unhealthy` in this mode, so it is suitable for scripts and automation.

### Scheduled health check

Run it every 5 minutes with cron:

```cron
*/5 * * * * /path/to/ai-devops/vm-health.sh explain >> /var/log/vm-health.log 2>&1
```

Replace `/path/to/ai-devops` with the repository's absolute path.

## Error Handling

The script exits with an error if:

- The operating system is neither Linux nor macOS.
- CPU utilization cannot be calculated.
- Memory utilization cannot be calculated.
- Root-filesystem utilization cannot be calculated.
- An invalid argument is supplied.

Errors are written to standard error. Run with `explain` to see which valid metrics were available before an output-format error occurs.

Invalid usage example:

```bash
./vm-health.sh unknown
```

The script prints:

```text
Usage: ./vm-health.sh [explain]
```

and exits with code `2`.

## Troubleshooting

### `Permission denied`

Make the script executable:

```bash
chmod +x vm-health.sh
```

Or run it with Bash:

```bash
bash vm-health.sh
```

### `Unsupported operating system`

Confirm the operating system:

```bash
uname -s
```

The script supports `Linux` and `Darwin` only.

### Metric calculation error

Run the script with Bash tracing enabled:

```bash
bash -x vm-health.sh explain
```

This shows the commands and variable values used during execution. Review the output for missing system commands or unexpected command responses.
