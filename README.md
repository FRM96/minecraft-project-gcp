# Minecraft on GCP — Initial Project

This repository contains the initial automation to deploy and operate a Minecraft server on Google Cloud Platform using Terraform and a Compute Engine VM.

Overview
- Infrastructure is declared with Terraform (VM, persistent disk, GCS bucket, firewall rules, service account).
- A startup script is injected into the VM metadata (`terraform/startup-script.sh`) that bootstraps the Minecraft server, installs Forge, configures RCON (mcrcon) and registers two systemd services:
  - `minecraft.service` — runs the Minecraft/Forge server
  - `mods-poller.service` — polls `gs://<bucket>/mods/`, syncs files into `/mnt/minecraft-server/mods/`, and restarts the server when changes are detected.
- Terraform creates a placeholder object for the `mods/` prefix to avoid race conditions during provisioning.

Project status (initial version)
- Source: Terraform files under `terraform/`.
- Startup script template: `terraform/startup-script.sh` (this script is injected as instance metadata and writes the runtime `mods-poller.sh` onto the VM).
- Example variables: `terraform/terraform.tfvars.example`.
- `.gitignore` updated to exclude Terraform state, credentials, and runtime artifacts.

What was implemented

- GCS bucket creation and a placeholder object for the `mods/` prefix so the poller has a stable source path.
- A VM module that mounts a persistent disk at `/mnt/minecraft-server` and prepares a `minecraft` user with appropriate permissions.
- `startup-script.sh` that:
  - formats and mounts the persistent disk, installs Java 17, Forge, mcrcon and minimal tools,
  - writes systemd unit files for `minecraft.service` and `mods-poller.service`,
  - implements `mods-poller.sh` which:
    - normalizes the bucket URI and lists remote files,
    - compares normalized, sorted remote and local file name lists,
    - when differences exist: runs `gsutil -m rsync -r -d` (the `-d` flag removes local files that no longer exist in the bucket), announces via RCON, and restarts the server,
    - reduces log noise by not logging every poll when there are no changes.
- A targeted sudoers file is created on the VM (`/etc/sudoers.d/minecraft-systemctl`) allowing the `minecraft` user to run only `systemctl restart minecraft.service` without a password, preventing TTY/password prompts during automated restarts.

Key files and paths

- Terraform root: `terraform/`
- Startup script source: `terraform/startup-script.sh`
- Bucket module: `terraform/modules/bucket/` (includes `mods_placeholder` used to create the `mods/` object)
- Example variables: `terraform/terraform.tfvars.example`

How to use (minimum steps)

Prerequisites

- A GCP account with permissions to create Compute Engine and Storage resources.
- Terraform installed locally.
- gcloud configured for the target project and credentials available to Terraform.

1) Configure variables

Copy the example vars and edit the values (bucket name, zone, RCON password, etc.):

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
# Edit terraform/terraform.tfvars with your values
```

2) Initialize and apply Terraform (run from the `terraform` directory)

```bash
cd terraform
terraform init
terraform apply -auto-approve
```

Note: The `startup-script` is injected as instance metadata. After editing `terraform/startup-script.sh`, re-run `terraform apply` to push changes to the VM.

3) SSH into the VM (become the `minecraft` user)

Recommended access is via `gcloud compute ssh` or use `sudo su - minecraft` if you already have shell access as a privileged user.

Example:

```bash
gcloud compute ssh <instance-name> --zone=<zone>
sudo su - minecraft
# you are now in the minecraft user's home
```

4) Test the mods poller

- Upload a test mod to the `mods/` prefix:

```bash
# from your local machine (or use the GCP console)
gsutil cp my-test-mod.jar gs://<bucket-name>/mods/
```

- On the VM the poller should detect the new file, sync it to `/mnt/minecraft-server/mods/`, announce a restart via RCON and restart the server. Check the startup/poller log (path is set in `startup-script.sh`, e.g. `/var/log/minecraft-startup.log`).

- Delete the file from the bucket and confirm it is removed locally (the poller uses `gsutil -m rsync -r -d` to delete local files not present in the bucket).

Security notes and production considerations

- The setup creates a sudoers entry limited to `systemctl restart minecraft.service` for the `minecraft` user. While this is narrowly scoped, it still grants elevated privileges for that operation. For production consider:
  - wrapping the restart in a helper that performs additional validation,
  - exposing a local socket/daemon that authorizes requests before restarting,
  - adding monitoring and audit logging around restarts.

- Terraform sets `force_destroy = true` on the GCS bucket to make `terraform destroy` succeed during testing by removing objects automatically. This is dangerous for production data—remove `force_destroy` or add lifecycle safeguards for production.

Decisions and known issues

- A placeholder object for `mods/` is created to avoid "bucket or prefix not found" errors during provisioning.
- The poller originally compared file lists after syncing, which could hide changes; it now compares first, then syncs and restarts if needed.
- The `-d` flag is used with `gsutil rsync` to ensure local deletions mirror the bucket.

Recommended checks before production deploy

- Run `terraform validate` and `terraform plan` in a safe environment prior to apply.
- Review and customize `startup-script.sh` in the `terraform/` directory for log paths, restart countdown, and any additional checks.

Next steps (suggested)

- (optional) Implement a validation wrapper for restart requests to limit accidental or frequent restarts.
- Add smoke tests that verify mod upload -> sync -> server restart and mod deletion -> local deletion.
- Tag this state as `v0.1-initial` and add a CHANGELOG.

Author / contact

This README was generated to summarize the initial project and decisions. Review git history for implementation details.