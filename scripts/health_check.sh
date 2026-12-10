#!/bin/bash
# Health check: disk, memory, nginx, website
# Exit code 0 = all OK, 1 = at least one problem

DISK_LIMIT=90
problems=0

echo "===== $(date '+%Y-%m-%d %H:%M:%S') ====="

disk_used=$(df --output=pcent / | tail -1 | tr -dc '0-9')
if [ "$disk_used" -ge "$DISK_LIMIT" ]; then
    echo "WARN: disk is ${disk_used}% full"
    problems=$((problems + 1))
else
    echo "OK: disk is ${disk_used}% full"
fi

mem_free=$(free -m | awk '/^Mem:/ {print $7}')
echo "INFO: ${mem_free} MB memory available"

if systemctl is-active --quiet nginx; then
    echo "OK: nginx is running"
else
    echo "WARN: nginx is NOT running"
    problems=$((problems + 1))
fi

http_code=$(curl -s -o /dev/null -w '%{http_code}' http://localhost)
if [ "$http_code" = "200" ]; then
    echo "OK: website answers 200"
else
    echo "WARN: website answers $http_code"
    problems=$((problems + 1))
fi

if [ "$problems" -gt 0 ]; then
    echo "RESULT: $problems problem(s)"
    exit 1
fi

echo "RESULT: all OK"
exit 0
