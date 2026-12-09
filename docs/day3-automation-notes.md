# Day 3 — Bash automation, cron, IAM role and S3 backup

**Goal:** stop doing checks and backups by hand. Write scripts, schedule them with cron,
and give the server safe access to S3 without storing any keys on it.

**Server:** `lab-server` — EC2 t3.micro, Ubuntu 24.04, region eu-north-1 (Stockholm)

## What I built

| Piece | What it does |
|---|---|
| `scripts/hello.sh` | First script: prints hostname, date and uptime |
| `scripts/health_check.sh` | Checks disk, memory, nginx and the website; exit code 0 = OK, 1 = problem |
| cron job (every 15 min) | Runs the health check and appends the result to `logs/health.log` |
| IAM policy + role | Lets the server read/write only one S3 bucket (no delete) |
| `scripts/backup.sh` | Packs nginx config, website and scripts into a `.tar.gz` and uploads it to S3 |
| cron job (every night 02:00) | Runs the backup and appends the result to `logs/backup.log` |

---

## 1. First script — hello.sh

A script is a text file with commands that run one after another.

- `#!/bin/bash` (shebang) — first line; tells Linux to run the file with **bash**.
- **Shell** = the program that reads my commands and passes them to the operating system
  (the kernel). On Windows I use PowerShell; on the Linux server the shell is bash.
- `$(command)` — run the command and put its output here, e.g. `$(hostname)`.
- A new file is not executable. `chmod +x file` adds the execute permission.
- `ls -l` shows permissions, owner and group, e.g. `-rwxrwxr-x 1 ubuntu ubuntu ... hello.sh`
  - `r` read, `w` write, `x` execute — for owner / group / others
  - first `ubuntu` = owner, second `ubuntu` = group
- Run a script with its path: `./hello.sh` or `$HOME/scripts/hello.sh`.
  Linux does not search the current folder for programs, so the path is required.
- **Current folder** = the folder I am in now. The prompt shows it:
  `ubuntu@ip-172-31-34-55:~$` → user `ubuntu`, server name, folder `~` (home = `/home/ubuntu`),
  `$` = ready for a command. `pwd` prints it.

## 2. Exit codes

Every command finishes with a number:

- `0` = success
- anything else (usually `1`) = failure

`echo $?` shows the exit code of the **last** command only.
`$` = "give me the value of", `?` = special variable where bash keeps the last exit code
(same idea as `$HOME` = value of the HOME variable).

Lesson: I ran `chmod` and then `echo $?` → `0`. That was chmod's result, not the script's —
the script had not run yet. Always run `echo $?` **right after** the command you want to check.

Exit codes matter because automation (cron, CI/CD, monitoring) reads the number, not the text.

## 3. Health check script — health_check.sh

Checks four things and counts problems:

| Check | How |
|---|---|
| Disk usage of `/` | `df --output=pcent /` → WARN if ≥ 90% |
| Available memory | `free -m` → "available" column |
| nginx service | `systemctl is-active --quiet nginx` |
| Website | `curl -s -o /dev/null -w '%{http_code}' http://localhost` → must be `200` |

- Prints a timestamp, then `OK` / `WARN` lines.
- Ends with `exit 0` (all OK) or `exit 1` (at least one problem).
- Failure test: `sudo systemctl stop nginx` → run the script → WARN lines and exit code 1
  → `sudo systemctl start nginx`.

## 4. cron — run scripts automatically

cron is the Linux scheduler. Each user has a list of jobs (crontab).

- `crontab -e` — edit my jobs (`-e` = edit)
- `crontab -l` — list my jobs (`-l` = list)

Format: 5 time fields + command

```
┌ minute (0-59)
│ ┌ hour (0-23)
│ │ ┌ day of month (1-31)
│ │ │ ┌ month (1-12)
│ │ │ │ ┌ day of week (0-7, Sunday = 0 or 7)
│ │ │ │ │
* * * * *  command
```

My jobs:

```
*/15 * * * * /home/ubuntu/scripts/health_check.sh >> /home/ubuntu/logs/health.log 2>&1
0 2 * * * /home/ubuntu/scripts/backup.sh >> /home/ubuntu/logs/backup.log 2>&1
```

- `*/15` in the minute field = every 15 minutes
- `0 2 * * *` = every day at 02:00
- **Full paths everywhere** — cron runs with a very small PATH, so short names may not be found.
- `>> file` — append output to the log (a single `>` would overwrite it every time).
- `2>&1` — every program has two output channels:
  - `1` = standard output (stdout), normal messages
  - `2` = standard error (stderr), error messages

  `2>&1` sends errors to the same place as normal output, so errors are saved in the log too.
  The `&` means "channel 1", not a file named `1`.
  Without it, cron tries to email the errors and they are lost.
- `2>/dev/null` (used inside backup.sh) does the opposite: throws error messages away.
- A timestamp line at the start of each run makes the log readable.
- cron uses the **server time, which is UTC**. 02:00 UTC = 03:00 in Italy (winter).
- cron only runs while the server is on. I stop the lab server after each session,
  so the nightly job does not run in the lab. In a company, servers run 24/7.

## 5. IAM role — give the server access to S3 without keys

**Idea:** in AWS everything is **denied by default**. The server needs permission to upload
backups to S3. Storing access keys on the server is risky (if the server is hacked, the keys leak).
The safe way is an **IAM role**: AWS gives the server temporary credentials automatically.

| Piece | Simple meaning |
|---|---|
| **Policy** | A permission list in JSON: which actions on which resources |
| **Role** | An identity with policies attached, that a service can "wear" |
| **Trust policy** | Who is allowed to use the role (here: the EC2 service) |
| **Instance profile** | The "holder" that attaches a role to an EC2 instance |

### Policy: lab-backup-s3-policy (least privilege)

- `s3:ListBucket` on the bucket — see the file list
- `s3:PutObject`, `s3:GetObject` on objects in the bucket — upload and download
- **No delete** — if the server is hacked, the attacker cannot delete old backups
- Only **one bucket**: `ehsan-lab-backups-2026`

File: [`iam/lab-backup-s3-policy.json`](../iam/lab-backup-s3-policy.json)

### Policies attached to the role

- `lab-backup-s3-policy` (mine)
- `AmazonSSMManagedInstanceCore` (AWS managed) — allows login with **Session Manager**
  (from the browser, without SSH and without opening port 22). Planned for later.

### I did it two ways

1. **AWS CLI in CloudShell** — role `lab-server-role`, instance profile `lab-server-profile`.
   With the CLI the instance profile must be created and linked **by hand**.
   Commands: [`iam/create-role-cli.md`](../iam/create-role-cli.md)
2. **AWS Console** — IAM → Roles → Create role → AWS service → EC2 → attach both policies →
   name `lab-server-role-console`. The console creates the instance profile **automatically**
   with the same name. Then EC2 → Actions → Security → Modify IAM role.

### Verify from the server

```
aws sts get-caller-identity
```

Output contains:

```
arn:aws:sts::<ACCOUNT_ID>:assumed-role/lab-server-role-console/<INSTANCE_ID>
```

`assumed-role` = the server is using the role, not a user with stored keys.
The temporary credentials come from the Instance Metadata Service (`169.254.169.254`),
an internal address only the instance can reach. AWS rotates them automatically.

```
aws s3 ls s3://ehsan-lab-backups-2026
```

No error = the server can reach the bucket.

## 6. Backup script — backup.sh

The script in one line: **define names → pack → upload → clean up → report**.

1. Variables: path of the AWS CLI, bucket name, folders to back up, timestamp, archive name.
2. `tar -czf /tmp/backup-<timestamp>.tar.gz /etc/nginx /var/www/html /home/ubuntu/scripts`
   - `-c` create, `-z` compress with gzip, `-f` archive file name comes next
3. `aws s3 cp <archive> s3://ehsan-lab-backups-2026/backups/ --only-show-errors`
4. `rm -f <archive>` — delete the temp file (the copy is in S3 now). `-f` = no questions.
5. `exit 0` if everything worked, `exit 1` at the first failure.

- `AWS=/snap/bin/aws` — full path because of cron's small PATH.
- Timestamp in the file name → every backup has a unique name; nothing is overwritten.
- What is backed up: nginx config, website files, my scripts.

Test:

```
$ $HOME/scripts/backup.sh
===== 2026-12-09 16:54:21 backup started =====
OK: archive created (12K)
OK: uploaded to s3://ehsan-lab-backups-2026/backups/
RESULT: backup OK

$ echo $?
0
```

Verified in S3:

```
aws s3 ls s3://ehsan-lab-backups-2026/backups/
```

A good sysadmin does not just trust "OK" from a script: check the result yourself.

## 7. Problems I hit and how I fixed them

| Problem | Cause | Fix |
|---|---|---|
| `Permission denied (publickey)` | Typo in user name (`ubunto`) | Use `ubuntu@<IP>` |
| SSH `Connection timed out` | My hotspot IP changed; the security group allows only "My IP" | Update the SSH rule → My IP |
| Console "Oops, something went wrong" while creating the role | Console error | Did it with the AWS CLI in CloudShell; next day the console worked too |
| nano left `health_check.sh.save` | SSH connection dropped while editing | Deleted it and saved the file again |
| `crontab: No modification made` | Exited without saving | Ctrl+X → Y → Enter |
| `echo $?` showed 0 but the script had not run | Checked the exit code of `chmod` | Run `echo $?` right after the script |
| Log time 1 hour behind Italy | Server uses UTC | Normal: servers use UTC so logs from different places match |

Timed out vs refused vs denied:
- **timed out** → blocked by firewall / security group, no answer at all
- **connection refused** → server reached, but nothing is listening on that port
- **permission denied** → SSH reached, but wrong user or wrong key

## 8. Command cheat sheet

| Command | What it does |
|---|---|
| `pwd` | Show the current folder |
| `mkdir -p ~/scripts ~/logs` | Create folders (`-p` = no error if they already exist) |
| `nano file.sh` | Edit a file (save + exit: Ctrl+X → Y → Enter) |
| `chmod +x file.sh` | Make a file executable |
| `ls -l` | List files with permissions, owner, group, size |
| `./file.sh` | Run a script in the current folder |
| `echo $?` | Exit code of the last command (0 = OK) |
| `df -h` | Disk usage (`-h` = human-readable) |
| `free -m` | Memory in MB (`-m`) |
| `systemctl is-active nginx` | Is the service running? |
| `curl -I http://localhost` | Ask the web server for headers only (`-I`) |
| `crontab -e` / `crontab -l` | Edit / list scheduled jobs |
| `tail -n 20 ~/logs/health.log` | Show the last 20 lines of a log (`-n` = number of lines) |
| `tar -czf out.tar.gz folder` | Create a compressed archive |
| `tar -tzf out.tar.gz` | List what is inside an archive (`-t` = list) |
| `aws sts get-caller-identity` | Who am I in AWS? (user or role) |
| `aws s3 ls s3://bucket/` | List files in a bucket |
| `aws s3 cp file s3://bucket/path/` | Upload a file to S3 |
| `aws iam list-attached-role-policies --role-name X` | Show policies attached to a role |

## 9. Interview answers I can now give

- **Why exit codes?** Automation reads the number: 0 = OK, non-zero = failed. cron, CI/CD and monitoring decide what to do from it.
- **Why full paths in cron?** cron runs with a minimal environment and a small PATH.
- **What does `2>&1` do?** Sends stderr to the same place as stdout, so errors also go to the log.
- **How does an EC2 instance access S3 securely?** With an IAM role through an instance profile: temporary credentials from the metadata service, no access keys stored on disk, and a least-privilege policy.
- **Role vs instance profile?** The role holds the permissions; the instance profile is the holder that attaches the role to an EC2 instance.
- **Why no delete permission for backups?** If the server is compromised, the attacker cannot destroy the backups.

---

Next: a small Python script (requests + logging) that checks the website and writes a log.
