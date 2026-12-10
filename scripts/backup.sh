#!/bin/bash
# Backup: pack important folders and upload them to S3
# Exit code 0 = backup OK, 1 = backup failed

AWS=/snap/bin/aws
BUCKET="ehsan-lab-backups-2026"
SOURCES="/etc/nginx /var/www/html /home/ubuntu/scripts"
STAMP=$(date '+%Y-%m-%d_%H%M%S')
ARCHIVE="/tmp/backup-${STAMP}.tar.gz"

echo "===== $(date '+%Y-%m-%d %H:%M:%S') backup started ====="

if ! tar -czf "$ARCHIVE" $SOURCES 2>/dev/null; then
    echo "ERROR: could not create the archive"
    exit 1
fi
echo "OK: archive created ($(du -h "$ARCHIVE" | cut -f1))"

if $AWS s3 cp "$ARCHIVE" "s3://${BUCKET}/backups/" --only-show-errors; then
    echo "OK: uploaded to s3://${BUCKET}/backups/"
else
    echo "ERROR: upload to S3 failed"
    rm -f "$ARCHIVE"
    exit 1
fi

rm -f "$ARCHIVE"
echo "RESULT: backup OK"
exit 0
