# Create the IAM role for lab-server with the AWS CLI

Run in **AWS CloudShell**. Replace `<ACCOUNT_ID>` and `<INSTANCE_ID>` with real values.

The policy `lab-backup-s3-policy` was created in the console from
[`lab-backup-s3-policy.json`](lab-backup-s3-policy.json).
CLI equivalent:

```
aws iam create-policy --policy-name lab-backup-s3-policy --policy-document file://lab-backup-s3-policy.json
```

## 1. Create the role with a trust policy

```
aws iam create-role --role-name lab-server-role --assume-role-policy-document file://trust.json
```

[`trust.json`](trust.json) says: only the **EC2 service** may use (assume) this role.

## 2. Attach the permissions

```
aws iam attach-role-policy --role-name lab-server-role --policy-arn arn:aws:iam::<ACCOUNT_ID>:policy/lab-backup-s3-policy
aws iam attach-role-policy --role-name lab-server-role --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
aws iam list-attached-role-policies --role-name lab-server-role
```

- My policy: read/write one S3 bucket, no delete
- AWS managed policy: allows Session Manager

## 3. Create the instance profile (the "holder") and put the role in it

```
aws iam create-instance-profile --instance-profile-name lab-server-profile
aws iam add-role-to-instance-profile --instance-profile-name lab-server-profile --role-name lab-server-role
```

With the CLI this is done **by hand**. The console does it automatically when you create a role for EC2.

## 4. Attach the instance profile to the EC2 instance

```
aws ec2 associate-iam-instance-profile --instance-id <INSTANCE_ID> --iam-instance-profile Name=lab-server-profile
```

## 5. Verify from the server

```
aws sts get-caller-identity
aws s3 ls s3://ehsan-lab-backups-2026
```

Expected: `arn:aws:sts::<ACCOUNT_ID>:assumed-role/<ROLE_NAME>/<INSTANCE_ID>` and no error from S3.

## Command pattern

`aws <service> <action> --options`, e.g. `aws iam create-role --role-name ...`

| Part | Meaning |
|---|---|
| `aws` | AWS CLI |
| `iam` / `ec2` / `sts` / `s3` | Service |
| `create-role`, `attach-role-policy`, ... | Action |
| `--role-name`, `--policy-arn`, ... | Options |
| `file://trust.json` | Read the JSON from a local file |
