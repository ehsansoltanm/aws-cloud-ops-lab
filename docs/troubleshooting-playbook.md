# Troubleshooting Playbook – 10 Real Scenarios

Practised on the lab server (`tf-lab-server`, Ubuntu 24.04 + nginx, built with Terraform)
on 13–14 Dec 2026. Several scenarios were broken and fixed by hand on the server.

## The method: troubleshoot outside-in

```
1. User view      curl -I http://<ip>          What does the user see?
2. DNS            dig <domain>                 Does the name resolve?
3. Network        security group, ufw          Can packets reach the server?
4. Server         instance state, status checks Is the machine alive?
5. Service        systemctl status, ss -tlnp   Is the program running and listening?
6. Logs/resources journalctl, df -h, top       Why did it fail?
```

### Read the error first

| Error | Meaning | Go to step |
|---|---|---|
| `Connection timed out` | packet dropped, nobody answered | 3–4 network / server |
| `Connection refused` | server answered, nothing listens on the port | 5 service |
| any HTTP code (200, 403, 502 …) | server **and** nginx are alive | 5–6 |
| `403` | file permissions / missing index | 6 |
| `502` | nginx is up, backend app is down | 5 backend |
| `503` / `504` | backend overloaded / too slow | 6 |

---

## 1. Connection refused
- **Step:** 5 Service (the server replied, so it is up and reachable).
- **Commands:** `systemctl status nginx`, `ss -tlnp | grep :80`, `journalctl -u nginx`
- **Causes:** service stopped or crashed, wrong port, config error (`nginx -t`).
- **Interview line:** *"Refused means the host is up but nothing listens on the port, so I go straight to the service."*

## 2. Connection timed out
- **Step:** 3–4 Network / Server.
- **Check:** security group inbound rule for the port, `sudo ufw status`, instance state,
  the 3 status checks (system / instance / EBS), public IP changed after stop/start
  (use an Elastic IP).
- **Interview line:** *"Timeout means no answer at all, so the packet was dropped: firewall, security group, or the machine is down."*

## 3. Domain does not resolve
- **Step:** 2 DNS.
- **Commands:** `dig example.com`, `dig @8.8.8.8 example.com` (compare with a public resolver)
- **Look for:** `NXDOMAIN` (name does not exist), wrong `A` record, old IP still cached (TTL).
- **Interview line:** *"If curl to the IP works but the name fails, it is DNS. I check the A record and the TTL."*

## 4. 502 Bad Gateway
- **Step:** 5 Service – the backend behind nginx (reverse proxy).
- **Commands:** `tail /var/log/nginx/error.log` → `connect() failed (111: Connection refused) while connecting to upstream`,
  `systemctl status <backend>`, `ss -tlnp` (is the backend port, e.g. 5000, listening?)
- **Interview line:** *"502 means nginx is fine but the upstream app is down or not listening."*

## 5. Disk full
- **Step:** 6 Resources.
- **Commands:**
  ```
  df -h                                            # which filesystem is full
  sudo du -xh --max-depth=1 / 2>/dev/null | sort -h # which folder is big (-x: stay on this disk)
  sudo lsof +L1                                    # deleted files still held open
  sudo truncate -s 0 /var/log/big.log              # empty a log without deleting it
  sudo journalctl --vacuum-time=7d                 # shrink the systemd journal
  sudo apt-get clean                               # remove package cache
  ```
- **Lab finding:** after `rm` of an open file, `df` still showed the space used; `lsof +L1`
  found the process holding it; killing it (or `truncate`) freed the space.
- **Prevention:** logrotate, disk alerts.

## 6. High CPU
- **Step:** 6 Resources.
- **Commands:** `top` (sort by %CPU), `ps -fp <PID>` (who started it, when, from where), `kill <PID>`
- **Think about:** runaway process, crypto miner (compromise), t3 CPU credits exhausted,
  scale up vs scale out.

## 7. Session Manager shows "Offline"
- **How SSM works:** the SSM agent on the server makes an **outbound** HTTPS (443) connection
  to AWS. No inbound port, no SSH key. Port 80 and ping are unrelated.
- **Offline = server side:** agent not running, instance role missing
  `AmazonSSMManagedInstanceCore`, or outbound 443 blocked.
- **Online but "access denied" = user side:** the IAM user lacks `ssm:StartSession`.
- **Check from outside:** EC2 → Actions → Monitor and troubleshoot → Get system log;
  Security tab (role, outbound rules); CloudTrail.

## 8. Nightly backup missing in S3
- **Idea:** a backup is a chain – **cron → script → upload**. Check each link in order.
- **Commands:**
  ```
  crontab -l                          # is the job scheduled?
  tail backup.log                     # no line at all = cron never ran it
  bash -x backup.sh                   # trace: which line fails?
  aws s3 cp <file> s3://<bucket>/backups/   # run the failing line by hand
  * * * * * env > /tmp/cron-env.txt   # temporary job: see cron's real environment
  ```
- **Causes:** server stopped at night, cron uses UTC, minimal PATH in cron (use full paths),
  script not executable, disk full, AccessDenied, wrong bucket.
- **Lab finding:** the snap-packaged AWS CLI exited with code `120` when its output was
  redirected to a file – it worked by hand, failed in the script. Found by changing one
  variable at a time.
- **Prevention:** alert on failure + a freshness check (newest backup < 26 h old).

## 9. AccessDenied from S3
- **How AWS decides:** identity → action → resource → does a policy allow it?
- **Decision order:** explicit Deny > explicit Allow > implicit deny (nothing written = denied).
- **Commands:**
  ```
  aws sts get-caller-identity                      # on the server: who am I really?
  aws iam get-role-policy --role-name <role> --policy-name <policy> --no-cli-pager   # admin shell
  ```
- **Read the whole error:** `no identity-based policy allows` = implicit deny (add an Allow);
  `with an explicit deny in ...` = find and remove the Deny.
- **Traps:** leftover access keys on the server override the instance role;
  `s3:ListBucket` needs the **bucket** ARN, `s3:PutObject`/`GetObject` need **bucket/path/***.
- **"It worked yesterday"** → something changed → CloudTrail event history.

## 10. Service down after reboot
- **Two independent switches:**
  - **enabled** = a symlink in `/etc/systemd/system/multi-user.target.wants/` → starts at boot (disk, survives reboot)
  - **active** = the process is running now (RAM, lost on reboot)
- **Commands:**
  ```
  systemctl status nginx --no-pager   # Loaded: enabled/disabled   Active: active/inactive/failed
  systemctl is-enabled nginx
  journalctl -u nginx -b              # logs from this boot only
  sudo systemctl enable --now nginx   # enable for boot + start now
  ```
- **If `failed`:** `nginx -t` (config), `ss -tlnp` (port taken), `df -h` (disk).
- **Lab:** `disable` → reboot → refused → `status` showed `disabled` + `inactive (dead)` →
  `enable --now` → reboot again → `200 OK`.
- **Interview line:** *"After the fix I reboot once more to prove it survives a reboot."*

---

## Command cheat sheet

| Area | Command | Purpose |
|---|---|---|
| Web | `curl -I http://<host>` | status line + headers only |
| DNS | `dig <name>` / `dig @8.8.8.8 <name>` | resolve a name / compare with public DNS |
| Ports | `ss -tlnp` | which program listens on which TCP port |
| Services | `systemctl status / start / stop / enable / disable <svc>` | control systemd services |
| Logs | `journalctl -u <svc> -b` | service logs since last boot |
| nginx | `nginx -t`, `/var/log/nginx/error.log` | test config, read errors |
| Disk | `df -h`, `du -xh --max-depth=1 /`, `lsof +L1` | space per filesystem / folder / deleted-open files |
| CPU/RAM | `top`, `free -h`, `ps -fp <PID>`, `kill <PID>` | find and stop heavy processes |
| Scripts | `bash -x script.sh`, `echo $?` | trace each line, last exit code (0 = OK, 127 = not found) |
| Cron | `crontab -l`, `crontab -r` | list / remove the user's scheduled jobs |
| AWS identity | `aws sts get-caller-identity` | which user/role the CLI is using |
| AWS IAM | `aws iam get-role-policy ...` | read a role's inline policy |
| AWS S3 | `aws s3 cp`, `aws s3 rm --recursive` | upload / empty a bucket |
