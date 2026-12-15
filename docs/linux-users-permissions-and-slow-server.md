# Linux users, sudo, permissions, and a slow server

Practised on 15 Dec 2026 in AWS CloudShell (Amazon Linux). Part of my interview
preparation for a Linux & cloud system administrator role.

---

## 1. Users and groups

Linux gives every person and every program an identity, so each one can only do
what it needs (least privilege – the same idea as IAM in AWS).

| Type | Example | UID | What it can do |
|---|---|---|---|
| root (superuser) | `root` | 0 | Everything, no permission checks. Used only through `sudo` |
| Normal user | `ssm-user`, `cloudshell-user` | 1000+ | Its own files in `/home/<user>`; `sudo` only if allowed |
| System user (service account) | `www-data` (runs nginx) | under 1000 | Only what its service needs; cannot log in (`/usr/sbin/nologin`) |

Why nginx runs as `www-data` and not root: if an attacker breaks in through nginx,
they only get `www-data`'s rights (read the site files), not the whole server.

**Where it is stored**

| File | Content |
|---|---|
| `/etc/passwd` | One line per user |
| `/etc/group` | Groups and their members |
| `/etc/shadow` | Password hashes – readable by root only |

**One line of `/etc/passwd`** (fields separated by `:`)

```
cloudshell-user:x:1000:996::/home/cloudshell-user:/bin/bash
```

| # | Value | Meaning |
|---|---|---|
| 1 | `cloudshell-user` | User name |
| 2 | `x` | Password is in `/etc/shadow` |
| 3 | `1000` | UID (user ID) |
| 4 | `996` | GID of the primary group |
| 5 | (empty) | Comment / full name |
| 6 | `/home/cloudshell-user` | Home directory (`~`) |
| 7 | `/bin/bash` | Login shell. (`ssm-user` on my lab server had `/bin/sh` – that is why `type -a` failed there) |

**Commands**

| Command | Meaning |
|---|---|
| `whoami` | Which user am I? |
| `id` / `id ali` | UID, primary group, all groups |
| `sudo useradd -m ali` | Create user `ali` with a home directory (`-m` = make home) |
| `sudo groupadd devteam` | Create a group |
| `sudo usermod -aG devteam ali` | **Add** `ali` to `devteam` (`-a` = append, `-G` = groups) |

Trap: `usermod -G devteam ali` **without `-a`** replaces all of ali's extra groups –
if ali was in `sudo`, he silently loses admin rights.

Each new user also gets a private group with the same name, so new files belong only
to them. UIDs and GIDs are given in order (1000, 1001, 1002 ...).

Security note: membership of the `docker` group is effectively root, because Docker
can mount the whole disk into a container.

---

## 2. sudo and the sudoers files

`sudo` = "superuser do": run one command with root power. Every `sudo` is logged
(who, when, which command) – useful for audits, like CloudTrail in AWS.

Rules live in `/etc/sudoers` and in extra files in `/etc/sudoers.d/` (put your own
rules in a separate file there; the OS manages the main file).

**Anatomy of a rule**

```
cloudshell-user   ALL  =  (ALL)   NOPASSWD:   ALL
      who        hosts    run as  no password  commands
```

Ubuntu default: `%sudo ALL=(ALL:ALL) ALL` – every member of group `sudo` (`%` = group),
all commands, password required. On EC2 the SSM agent adds a NOPASSWD rule for
`ssm-user`, which is why `sudo` never asked me for a password on the lab server.

**Least privilege example** – the dev team may only restart nginx:

```
%devteam ALL=(root) /usr/bin/systemctl restart nginx
```

`sudo systemctl stop nginx` or any other command is refused. The full path
`/usr/bin/systemctl` stops a fake program with the same name in another PATH folder.

**Writing a root-owned file safely**

```
echo '%devteam ALL=(root) /usr/bin/systemctl restart nginx' | sudo tee /etc/sudoers.d/devteam
```

- `sudo echo '...' > file` fails with *Permission denied*: the `>` redirect is done
  by **my own shell, before sudo starts**, as a normal user.
- `sudo tee file` makes a root process do the writing. `tee` writes its input to the
  file **and** to the screen (like a T-shaped pipe), so I can see what was written.

**Check before it breaks** – a syntax error in sudoers breaks `sudo` for everyone
(locked out of admin):

```
sudo visudo -c                 # check all sudoers files
sudo chmod 440 /etc/sudoers.d/devteam   # sudoers files must be 0440
sudo -l -U ali                 # list what ali may run with sudo
```

Result: `User ali may run ... (root) /usr/bin/systemctl restart nginx`

**sudo cleans the environment** (`env_reset`), so a user cannot use a modified PATH to
run a fake program as root. `env_keep` lists exceptions (CloudShell keeps the AWS
credential variables so `sudo aws ...` still works). `secure_path` gives sudo its own
fixed PATH.

---

## 3. Environment variables

A name=value pair (e.g. `HOME=/home/cloudshell-user`) kept in the memory of a running
process. Every program started from a shell gets a copy. Programs read them as
settings, without changing their code.

| Variable | Where I met it |
|---|---|
| `HOME` | `~` in the prompt |
| `PATH` | The cron trap: cron and sudo can use a different PATH |
| `TF_DATA_DIR` | Set in `~/.bashrc` to move Terraform plugins to `/tmp` |
| `AWS_PAGER` | The `:` pager of the AWS CLI (`--no-cli-pager`) |

Where permanent values are written: `~/.bashrc` (one user), `/etc/environment`
(all users – Ubuntu's cron reads it), a systemd unit file (one service), or
`export` (this terminal only). See them with `echo $HOME` or `env`.

Environment variables are **settings** (how a program behaves), not **permissions**
(who may do what – sudoers, file permissions, IAM).

---

## 4. When someone leaves the company

Do not delete the account at once (files and logs may be needed). Close access:

| Step | Command | Why |
|---|---|---|
| Lock the password | `sudo usermod -L ali` | Puts `!` in front of the hash in `/etc/shadow` |
| Expire the account | `sudo usermod -e 1 ali` | Blocks **every** login, including SSH keys |
| Remove from groups | `sudo gpasswd -d ali devteam` | Removes group rights, e.g. the sudo rule |

Trap: locking the password does **not** stop SSH key logins.

**One line of `/etc/shadow`**

```
ali:!!:20802:0:99999:7:::
```

`!!` = no password was ever set (Red Hat / Amazon Linux). `20802` = last change, in
days since 1 Jan 1970. `0` / `99999` / `7` = min days, max days, warning days.
`usermod -L` only adds `!` if the field does not already start with `!`.

Real-server cleanup: `sudo rm /etc/sudoers.d/devteam`, then `sudo groupdel devteam`,
then `sudo userdel -r ali` (`-r` = remove home).

---

## 5. File permissions

```
-rw-r--r--
│└┬┘└┬┘└┬┘
│ │  │  └── others (everyone else)
│ │  └───── group
│ └──────── owner
└────────── type: - file, d directory, l symbolic link
```

Each letter has a value; the digit is the sum:

```
r (read) = 4    w (write) = 2    x (execute) = 1    - = 0
```

| Digit | Sum | Letters | Meaning |
|---|---|---|---|
| 0 | 0 | `---` | Nothing |
| 1 | 1 | `--x` | Execute only |
| 2 | 2 | `-w-` | Write only |
| 3 | 2+1 | `-wx` | Write and execute |
| 4 | 4 | `r--` | Read only |
| 5 | 4+1 | `r-x` | Read and execute |
| 6 | 4+2 | `rw-` | Read and write |
| 7 | 4+2+1 | `rwx` | Everything |

In practice you mostly see 0, 4, 5, 6 and 7. Writing or executing a file you cannot
read is rarely useful.

**Common combinations** (owner, group, others)

| Mode | Letters | Used for | Why |
|---|---|---|---|
| `644` | `rw-r--r--` | Normal files, e.g. `index.html` | Owner edits, everyone (also nginx) reads |
| `755` | `rwxr-xr-x` | Scripts and **directories** | Owner everything, others read and run/enter |
| `600` | `rw-------` | Private files, e.g. an SSH key (`.pem`) | Owner only; SSH refuses keys that are not 600 |
| `700` | `rwx------` | Private directories or scripts | Owner only |
| `440` | `r--r-----` | sudoers files | Read only, root only |
| `777` | `rwxrwxrwx` | **Never** on a real server | Anyone can change or delete it |

`chmod +x backup.sh` adds execute for everyone (644 → 755).

**What `chmod 440 /etc/sudoers.d/devteam` changed** (content and owner unchanged)

| Who | Before (644) | After (440) |
|---|---|---|
| Owner (root) | `rw-` read + write | `r--` read only |
| Group (root) | `r--` | `r--` |
| Others | `r--` read | `---` nothing |

**r, w, x on a directory**

| | File | Directory |
|---|---|---|
| `r` | Read the content | List the names inside (`ls`) |
| `w` | Change the content | Create or delete files inside |
| `x` | Run it as a program | Enter it (`cd`) and reach the files inside |

Trap: without `x` on a directory you cannot read a `644` file inside it.

---

## 6. Troubleshooting: "the site is slow"

"Slow" means something is waiting. Find where.

**Step 1 – network or server?**

```
curl -o /dev/null -s -w 'connect: %{time_connect}s  first byte: %{time_starttransfer}s  total: %{time_total}s\n' http://<server>
```

Slow `time_connect` → network. Fast connect but slow `time_starttransfer`
(TTFB, time to first byte) → the server is slow.

**Step 2 – which resource on the server?**

```
nproc     # number of CPUs (capacity, does not change)
uptime    # load average over 1, 5, 15 minutes
top       # CPU line, memory, heaviest processes
free -h   # RAM and swap
```

- **Load average** = average number of processes running or waiting. Compare with
  `nproc`: on 2 CPUs, 1 = half used, 2 = full, above 2 = a queue. The three numbers
  show the trend (1-minute higher than 15-minute → getting worse).
- Linux counts processes waiting for the disk (state `D`) in the load average too.
  High load + idle CPU + high `wa` = the disk is the problem, not the CPU.

**The CPU line of `top`** – the whole CPU time split into 8 parts that add up to 100%:

| Field | Word | The CPU is ... | Group |
|---|---|---|---|
| `us` | user | running programs | working |
| `sy` | system | doing kernel work (e.g. system calls) | working |
| `ni` | nice | running low-priority programs | working |
| `hi` | hardware interrupts | answering hardware signals | working |
| `si` | software interrupts | follow-up work for those signals | working |
| `id` | idle | doing nothing | idle |
| `wa` | I/O wait | idle, but waiting for the disk | waiting |
| `st` | steal | time AWS gave to another VM (e.g. t3 credits used up) | stolen |

Quick reading: `us + sy` high → CPU bottleneck · `wa` high → disk bottleneck ·
`st` high → noisy neighbour or t3 CPU credits.

Why I/O wait exists: a CPU runs an instruction in about a nanosecond; an SSD write
takes about 0.1 ms – hundreds of thousands of times slower. While a program waits for
the disk to confirm a write, the CPU has nothing to do for it, and `top` counts that
time as `wa`.

**Process states** (column `S`): `R` running · `S` sleeping (waiting for a normal event)
· `D` uninterruptible sleep – waiting for disk I/O; not even `kill` works until the
disk answers.

**Memory: RAM, cache and swap**

| | RAM | Disk |
|---|---|---|
| Role | Working memory of running programs | Permanent storage of files |
| Speed | Very fast | About 1000× slower |
| On reboot | Cleared | Kept |

- Linux uses spare RAM as **disk cache** (`buff/cache`): copies of recently read files.
  When a program needs RAM, Linux simply drops those copies (the originals are on
  disk); unsaved written data ("dirty") is written to disk first.
- **Swap** is space on the disk used as extra RAM when RAM is really full. Data of
  running programs moves RAM → disk, and reading it back is slow.
- Low `free` is normal. Look at **`available`** and at **swap used**.

| | Disk cache | Swap |
|---|---|---|
| What | Copies of disk files, in RAM | Data of running programs, on disk |
| When | Always, when RAM is idle | Only when RAM is short |
| Effect | Makes the system faster | Makes the system slower |
| A problem? | No | Yes, if used a lot |

**Lab: CPU pressure vs disk pressure (2 CPUs)**

```
yes > /dev/null &                         # CPU pressure, one process
dd if=/dev/zero of=/tmp/testfile bs=4k count=100000 oflag=direct   # disk pressure
```

`oflag=direct` writes straight to the disk, skipping the RAM cache – otherwise Linux
would write to RAM first and the disk would not be under pressure.

![CPU pressure with yes](top-cpu-yes-annotated.png)

![Disk pressure with dd](top-disk-dd-annotated.png)

| Box | CPU pressure (`yes`) | Disk pressure (`dd`) |
|---|---|---|
| 1 Load average (1 min) | 1.04 | 0.50 (rising, although the CPU is almost idle) |
| 2 Working (`us+sy+ni+hi+si`) | 53.4 | 2.9 |
| 2 Idle (`id`) | 46.6 | 48.3 |
| 2 Waiting for disk (`wa`) | 0.0 | 48.8 |
| 2 Stolen (`st`) | 0.0 | 0.0 |
| 3 Heaviest process | `yes`, 96% CPU, state `R` | `dd`, 1.7% CPU, state `D` |

Both tests kept one of two CPUs busy (about 50%), but in two different ways: `yes`
made it **work**, `dd` made it **wait for the disk**. Only the CPU line shows the
difference. (`yes` shows mostly `sy` because every write to `/dev/null` is a system
call to the kernel.)

---

## Interview lines

```
"Slow" means something is waiting. First I measure with curl timing: a slow connect
means the network, a slow first byte means the server. On the server I compare the
load average with the number of CPUs, then read the CPU line in top: high user and
system time means the CPU is the bottleneck, high I/O wait means the disk, high steal
means AWS is limiting the instance. I check free -h for available memory and swap.
If all of that is normal, the bottleneck is in the application or the database.
```

```
I give each person and service only the access it needs. For example, a team that
only needs to restart nginx gets a sudoers rule for exactly that command, written in
/etc/sudoers.d/, checked with visudo -c, with mode 0440, and tested with sudo -l -U.
```

```
When someone leaves, I lock the password, expire the account so SSH keys stop working
too, and remove them from their groups – without deleting their files and logs.
```
