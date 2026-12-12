# Part B – Deepening the lab: operations and security (12 Dec 2026)

After the 7-day basics, I went back to the same server and practised the things a
sysadmin really does in day-to-day work: **test the backups, clean up storage,
secure the account, get alerts on my phone, reboot safely, and log in without SSH.**

| # | Task | Result |
|---|------|--------|
| 1 | Health check before starting | All 3 containers up |
| 2 | Backup restore test + simulated outage | Backup is usable, site restored |
| 3 | S3 lifecycle rule | Backups older than 7 days are deleted by S3 |
| 4 | Account security | Root has MFA, daily work with IAM user + MFA |
| 5 | Grafana alert to Telegram | Firing and Resolved messages on my phone |
| 6 | Planned reboot | All services came back by themselves |
| 7 | Session Manager | Logged in with port 22 closed |

> Values like the account ID, bucket name, chat ID and public IP are replaced with
> `<placeholders>`. Tokens and passwords are never stored in this repo.

---

## 1. Health check before starting

```bash
docker ps
```

| Part | Meaning |
|------|---------|
| `docker` | the Docker command-line tool |
| `ps` | "process status": list running containers |

**Why:** before changing anything, check that the system is healthy. If something is
already broken, I want to know *before* my changes, not after.

Result: `prometheus`, `grafana` and `node-exporter` were all `Up`.

---

## 2. Backup restore test (disaster recovery practice)

**Idea:** a backup that was never restored is only a hope. The test is: download the
backup, open it, and compare it with the live files.

### 2.1 Find and download the backup

```bash
aws s3 ls s3://<bucket-name>/backups/
aws s3 cp s3://<bucket-name>/backups/<backup-file>.tar.gz /tmp/
```

| Part | Meaning |
|------|---------|
| `aws s3 ls` | list objects in S3 |
| `aws s3 cp` | copy a file from S3 to the server |
| `s3://<bucket-name>/backups/` | bucket + folder (prefix) where `backup.sh` uploads |
| `/tmp/` | temporary folder on the server |

The nightly cron job had already created a backup at 02:00 UTC
(`backup-2026-12-10_020001.tar.gz`), so cron + S3 upload were working.

### 2.2 Look inside without extracting

```bash
tar -tzf /tmp/<backup-file>.tar.gz
tar -tzf /tmp/<backup-file>.tar.gz | wc -l
```

| Part | Meaning |
|------|---------|
| `tar` | "tape archive": pack/unpack many files into one |
| `-t` | list the contents |
| `-z` | the file is gzip-compressed |
| `-f` | the archive file name follows |
| `\|` | pipe: send the output to the next command |
| `wc -l` | "word count", `-l` = count lines → number of files |

Note: tar removes the leading `/` from paths (`var/www/html/...` instead of
`/var/www/html/...`). This is a safety feature, and it is the reason `backup.sh`
sends that warning to `2>/dev/null`.

### 2.3 Extract into a separate folder and compare

```bash
mkdir ~/restore-test
tar -xzf /tmp/<backup-file>.tar.gz -C ~/restore-test
diff -r ~/restore-test/var/www/html /var/www/html && echo SAME
```

| Part | Meaning |
|------|---------|
| `-x` | extract |
| `-C ~/restore-test` | "change directory": extract here, not over the real files |
| `diff -r` | compare two folders, `-r` = recursive (all subfolders) |
| `&& echo SAME` | print SAME only if `diff` found no difference |

I compared every folder in the backup with the live one: **all were SAME.**

**Backup files vs site files:** the site files are the live files nginx serves
(`/var/www/html`). The backup is a compressed copy of them (plus config and scripts)
stored in S3. If the server dies, the backup still exists.

### 2.4 Simulated outage and restore

1. I made the site's `index.html` disappear from `/var/www/html`.
2. Status code check:

   ```bash
   curl -s -o /dev/null -w '%{http_code}\n' http://localhost
   ```

   | Part | Meaning |
   |------|---------|
   | `-s` | silent: no progress bar |
   | `-o /dev/null` | output: throw the page body away |
   | `-w '%{http_code}\n'` | write-out: print only the HTTP status code, then a new line |

   Result: **403** – nginx has no index file and directory listing is off.
3. My Python `site_check.py` (cron every 5 min) detected it:
   `site_check.log` showed **3 ERROR lines (403)** at 11:40, 11:45, 11:50 UTC.
4. I restored the file from the extracted backup:

   ```bash
   sudo cp ~/restore-test/var/www/html/index.html /var/www/html/
   ```

5. `curl` showed **200** again and the next log line was **OK**.
6. Clean-up: deleted `~/restore-test` and the file in `/tmp`.

### 2.5 HTTP status code families

| Code | Meaning | Restaurant analogy |
|------|---------|--------------------|
| 2xx | success (200 OK) | you get your food |
| 3xx | redirect | "please go to the other table" |
| 4xx | client-side problem (403, 404) | the item is not on the menu / not allowed |
| 5xx | server-side problem (500, 502) | the kitchen is broken |
| 000 | no answer at all (curl) | the restaurant is closed |

Why 403 and not 5xx: nginx itself was working fine. It answered correctly that
there was nothing it was allowed to show.

### 2.6 Recovery terms

| Term | Meaning | In my lab |
|------|---------|-----------|
| MTTD | Mean Time To Detect | ≤ 5 min (site check runs every 5 min) |
| MTTR | Mean Time To Recover | about 15 min (first ERROR → OK) |
| RPO | Recovery Point Objective: how much data can be lost | up to 24 h (nightly backup) |
| RTO | Recovery Time Objective: how fast service must be back | minutes (download + extract + copy) |

---

## 3. S3 lifecycle rule – automatic clean-up of old backups

**Idea:** the server is allowed to *upload* backups but **not to delete** them
(least privilege). So who deletes old backups? **S3 itself**, with a lifecycle rule.
Even if an attacker gets into the server, they cannot delete the backups.

Console: **S3 → my bucket → Management tab → Lifecycle rules → Create lifecycle rule**

| Setting | Value |
|---------|-------|
| Rule name | `delete-old-backups` |
| Scope | limited by prefix `backups/` |
| Action | Expire current versions of objects |
| Days after creation | 7 |

S3 runs lifecycle rules about once per day, so deletion is not instant.
The rule as JSON: [`../s3/lifecycle-rule.json`](../s3/lifecycle-rule.json)

### Check from the server → AccessDenied (expected)

```bash
aws s3api get-bucket-lifecycle-configuration --bucket <bucket-name>
```

| Part | Meaning |
|------|---------|
| `aws s3api` | low-level S3 API (every S3 setting), `aws s3` = simple file commands |
| `get-bucket-lifecycle-configuration` | read the lifecycle rules of a bucket |
| `--bucket` | which bucket |

Result: `AccessDenied ... s3:GetLifecycleConfiguration`. This is **correct**: the
server's role only has the permissions `backup.sh` needs. The error message names
the exact missing permission, which is very useful for debugging.

From **CloudShell** (my console user) the same command returned the rule as JSON.

---

## 4. Account security – stop using root

| Identity | What it is | Used for |
|----------|-----------|----------|
| Root user | owner of the AWS account, can do everything | only billing / account settings |
| IAM user `ehsan-admin` | my personal admin login | daily console + CloudShell work |
| IAM role `lab-server-role-console` | identity of the EC2 server | backups to S3, Session Manager |
| Linux user `ubuntu` | user *inside* the server | a different layer, not AWS IAM |

What I did:
- Root already had **MFA**.
- Created IAM user **`ehsan-admin`** with console access, policy `AdministratorAccess`,
  and its **own MFA**.
- Logged out of root and now sign in at `https://<account-id>.signin.aws.amazon.com/console`
  (an account alias can replace the ID in this URL).

```bash
aws sts get-caller-identity
```

| Part | Meaning |
|------|---------|
| `sts` | Security Token Service |
| `get-caller-identity` | "who am I in AWS?" |

- As root: `arn:aws:iam::<account-id>:root`
- As IAM user: `arn:aws:iam::<account-id>:user/ehsan-admin`

Notes:
- IAM is a **global** service (not per region).
- Resources belong to the **account**, not to the user who created them, so the
  server kept running when I signed out of root.
- `AdministratorAccess` is fine for a one-person lab. In a company, admins usually
  get narrower permissions or SSO roles.

---

## 5. Alerting – Grafana → Telegram

**Idea:** a dashboard only helps if someone is looking at it. An alert comes to me.

### 5.1 Telegram bot
1. In Telegram: **@BotFather → `/newbot`** → created a bot → got the **bot token**
   (secret, never in git).
2. Sent `/start` and a message to my bot.
3. Opened `https://api.telegram.org/bot<TOKEN>/getUpdates` in the browser and read
   `"chat":{"id": <chat-id>}`.

### 5.2 Grafana contact point
**Alerting → Contact points → + Create contact point**
- Name: `telegram-ehsan`, Integration: **Telegram**, Bot API token + Chat ID
- **Test** button → test message arrived → **Save contact point**

### 5.3 Alert rule
**Alerting → Alert rules → + New alert rule**

| Field | Value |
|-------|-------|
| Name | `Disk usage high` |
| Data source | prometheus |
| Query | see below |
| Condition | IS ABOVE `80` |
| Folder | `Lab alerts` |
| Evaluation group | `lab-group`, every 1m |
| Pending period | 1m |
| Contact point | `telegram-ehsan` |
| Summary | Root disk on lab-server is above 80% |

```promql
100 * (1 - node_filesystem_avail_bytes{mountpoint="/", fstype="ext4"} / node_filesystem_size_bytes{mountpoint="/", fstype="ext4"})
```

| Part | Meaning |
|------|---------|
| `node_filesystem_avail_bytes` | free bytes (from node-exporter) |
| `node_filesystem_size_bytes` | total bytes |
| `{mountpoint="/", fstype="ext4"}` | only the root disk |
| `1 - avail/size` | used fraction, `100 *` → percent |

Current value was about **34.8 %**.

### 5.4 Test the alert
I lowered the threshold to **30** → state **Pending → Firing** → Telegram message.
Back to **80** → **Resolved** message.

| State | Meaning |
|-------|---------|
| Normal | condition is false |
| Pending | condition is true, waiting for the pending period |
| Firing | still true after the pending period → notification sent |
| Resolved | condition is false again → "resolved" notification |

![Alert test: threshold 30 Firing, threshold 80 Normal](partB-alert-test-firing-vs-normal.png)

---

## 6. Planned reboot

**Idea:** unattended upgrades install security updates, but some (kernel, libc)
need a reboot. Reboot on purpose, at a quiet time (maintenance window), and verify.

```bash
ls -l /var/run/reboot-required*
cat /var/run/reboot-required.pkgs
uptime -p
sudo reboot
```

| Part | Meaning |
|------|---------|
| `/var/run/reboot-required` | flag file (32 bytes: `*** System restart required ***`) |
| `*` | wildcard: also shows `reboot-required.pkgs` |
| `reboot-required.pkgs` | which packages need it (here `libc6`, `dbus`) |
| `uptime -p` | how long the server is running, `-p` = pretty format (before: up 6 hours, 11 minutes) |
| `sudo reboot` | restart the server |

Reboot vs stop/start: after a **reboot** the public IP stays the same. After
**stop/start** it changes.

After about 1 minute I connected again and checked:

| Check | Result | Why it survived |
|-------|--------|-----------------|
| `uptime -p` | a few minutes | the reboot happened |
| `docker ps` | 3 containers Up | `restart: unless-stopped` |
| `free -h` | 1G swap active | swap is in `/etc/fstab` |
| `df -h /` | 15G disk | the resize is permanent |
| Grafana alert rules | still there | Grafana data is in a Docker volume |
| reboot flag | gone | the reboot finished the update |

---

## 7. Session Manager – login without SSH

**Idea:** the SSM agent on the server makes an **outbound** connection to AWS.
I connect through AWS with my IAM user (+ MFA). No open inbound port, no key file,
no "My IP" problems, and every session is logged with my user name.

```bash
sudo snap services amazon-ssm-agent
```

| Part | Meaning |
|------|---------|
| `snap` | Ubuntu's package system (the agent is preinstalled as a snap) |
| `services` | show the service status |
| `amazon-ssm-agent` | the Systems Manager agent |

Result: `enabled` and `active`.

Console: **EC2 → Instances → lab-server → Connect → SSM Session Manager → Connect**

![Connect page: SSM Session Manager, agent Online](partB-ssm-connect-options.png)

- Ping status **Online**. The agent registers with the server's IAM role
  (`lab-server-role-console`); the "default host management" role is not enabled,
  so the permissions come from that role.
- Session ID starts with my IAM user name (`ehsan-admin-...`) → audit trail.

```bash
whoami
sudo su - ubuntu
```

| Part | Meaning |
|------|---------|
| `whoami` | "who am I": prints the current Linux user → `ssm-user` |
| `sudo` | "superuser do": run as admin |
| `su` | "switch user" |
| `-` | full login (load that user's home and environment) |
| `ubuntu` | the user to switch to |

### The big test: close port 22
1. Deleted the SSH (TCP 22) inbound rule from the security group.
2. From Windows:

   ```powershell
   ssh -o ConnectTimeout=10 -i .ssh\lab-key.pem ubuntu@<public-ip>
   ```

   Result: `Connection timed out` → port 22 is really closed.
3. Opened a **new** Session Manager session → `whoami` → `ssm-user`. **It still works.**
4. Added the SSH rule back (**SSH, Source: My IP**) because my Grafana tunnel
   (`-L 3000:localhost:3000`) still uses SSH. Then SSH worked again.

Security groups are **stateful**: an SSH session that was already open is not cut
when the rule is removed. The rule only blocks **new** connections.

### Two different SSH errors

| Error | What happened | Analogy |
|-------|---------------|---------|
| `Connection timed out` | no answer: the security group dropped the packets | the guard at the building door does not let you in |
| `Permission denied (publickey)` | port is open, the server answered, but no valid key | you are inside, but your key card does not open the room |

Later option: SSM **port forwarding** can replace the SSH tunnel for Grafana
(needs the AWS CLI and the Session Manager plugin on Windows). Then port 22 can stay
closed all the time.

---

## What broke and how I fixed it

| Problem | Cause | Fix |
|---------|-------|-----|
| `ls /var/ww/html`: No such file or directory | typo (`ww`) | `/var/www/html` |
| Server: `AccessDenied` reading lifecycle rules | role has only backup permissions (by design) | read it from CloudShell |
| SSH `Connection timed out` | my hotspot IP changed | updated the SG rule to **My IP** (as `ehsan-admin`) |
| `Identity file lab-key.pem not accessible` | ran `ssh` from inside the server / from the wrong folder | run it on Windows, give the path `.ssh\lab-key.pem` |
| Telegram `getUpdates`: 404 Not Found | wrong URL: `bot` and the token must be joined, no space or `/` | fixed the URL |
| Telegram `getUpdates`: `"result":[]` | no new message for the bot yet | sent a message to the bot, refreshed |

## What I can say in an interview

- "I don't just take backups, I test restores: I downloaded the backup from S3,
  extracted it to a separate folder and compared it with `diff -r`. Then I simulated
  an outage; my monitoring script detected the 403 within 5 minutes and I restored
  the site from the backup."
- "The server can upload backups but cannot delete them. Old backups are removed by
  an S3 lifecycle rule after 7 days, so a compromised server cannot wipe them."
- "I don't use the root user for daily work. Root has MFA, and I work with an IAM
  user that also has MFA."
- "Grafana sends alerts to Telegram. I tested the alert by lowering the threshold
  and got both the Firing and the Resolved message."
- "I tested Session Manager by closing port 22: SSH timed out, but Session Manager
  still worked, because the agent connects outbound and access is controlled by IAM."

## Not in this repo (on purpose)

Telegram bot token, chat ID, Grafana password, IAM credentials, account ID,
bucket name, `.pem` key.
