
---

## Part B – The whole lab in Terraform (13 Dec 2026)

Full notes: [../terraform-lab/README.md](../terraform-lab/README.md)

### What I did
- Installed Terraform 1.17.3 in AWS CloudShell (in `~/bin`, which survives sessions).
- Wrote the whole lab as code: S3 bucket (public access blocked, 7-day lifecycle rule),
  IAM role with least privilege + Session Manager policy + instance profile,
  security group with only port 80 (no SSH), and an EC2 server that installs nginx
  by itself with user data.
- Built it piece by piece with `terraform plan` and `terraform apply`.
- Tested: website opened, Session Manager login worked (`ssm-user`),
  `terraform plan` showed "No changes" after apply.
- Full rebuild test: `terraform destroy` (9 destroyed), then one `terraform apply`
  rebuilt all 9 resources in about a minute.
- Uploaded the code (without state files) and ran `terraform destroy` at the end.

### What broke
- Terraform was not installed in the CloudShell of my IAM user.
- After `terraform init` my CloudShell home was 901 MB of about 1 GB (AWS provider is large).
- A paste joined with old text on the prompt (`du -sh ~rm -rf ...`).
- I pasted only the first line of a `cat > file <<'EOF'` command, so the shell waited with `>`.
- CloudShell sessions timed out after idle time.
- `git clone` of my repo asked for a username: signed out, my GitHub profile and repos return 404.

### How I fixed it
- Downloaded the Terraform binary and unzipped it into `~/bin`.
- Deleted `.terraform/` and set `TF_DATA_DIR=/tmp/tf-data` in `~/.bashrc`: home went down to 124 MB.
- Press `Ctrl + C` to get a clean line before every paste.
- `Ctrl + C` to cancel, then paste the whole block until the `EOF` line.
- New session routine: `cd ~/tf-lab` and `terraform init`.
- Sent a reinstatement request to GitHub Support; uploaded the code with the web UI meanwhile.
