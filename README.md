# rhel-claude-sandbox

Builds a single RHEL VM for running Claude Code sessions outside your
laptop. Everything is rebuildable from code: this repo bootstraps the VM
(Hyper-V, OS, Node.js, Claude Code CLI).

## Prerequisites

- Ansible core 2.21+ with the `community.general` and `ansible.posix`
  collections
- An Ansible Vault password at `~/ansible/rhel-claude-sandbox.pw` (or pass
  `VAULT_PASS_FILE=<path>` to `make`), protecting
  `~/ansible/rhel-claude-sandbox.yml` (or pass `VAULT_FILE=<path>`),
  which holds `rhsm_username` and `rhsm_password`
- SSH access to `beef.taco.moe`, the Hyper-V host (VM lifecycle only)
- An SSH agent holding a key that can read the private `claude-config` repo
  (`ssh-add -l` to check). The agent is forwarded to the VM only while cloning

## Usage

```
make help            # show all targets
make sandbox-create  # create and boot the ai-sandbox VM, wait for SSH
make configure       # Host Prep + Claude Code setup, idempotent
make vault-edit      # edit the Ansible Vault file
```

`sandbox-create` is **not** idempotent - it errors if the VM already exists
(run `make sandbox-delete` first for a clean rebuild). `configure` **is**
idempotent - safe to rerun against a live VM.

To use Claude Code's Remote Control feature (steer the sandbox's session
from claude.ai/code or the mobile app), SSH to the VM and run
`~/bin/claude-rc.sh`. It starts `claude remote-control` inside a tmux
session in `~/workspace`, so it keeps running after you disconnect. Running
it again reattaches to the existing session instead of starting a new one.

## Claude config

`CLAUDE.md`, skills, and memory live in the private `claude-config` repo.
`make configure` clones it to `~/workspace/claude-config` and runs its
`setup.sh`. The clone is never updated by reruns.

To push changes from a rebuilt VM, generate a new SSH key on it, add the
public key to GitHub, and remove the old VM's key.

## SkillSpector

`make configure` also installs NVIDIA's SkillSpector, which the
`skill-inspector` skill uses to scan third-party skills. Each run installs the
newest release, so rerunning it also upgrades.

## Ponytail

`make configure` installs the Ponytail Claude Code plugin at the commit in
`ponytail_commit`, with auto-update and its task ledger off. To upgrade, review
the new code, change the commit, and rerun.

## Layout

- `hyperv/` - PowerShell scripts run on `beef.taco.moe` to create/delete the
  VM
- `kickstart/` - static RHEL kickstart file, delivered via OEMDRV
- `inventory/` - Ansible inventory, group/host vars, and the encrypted
  vault
- `roles/`, `playbooks/` - Ansible: Host Prep, Claude Code setup
- `Makefile` - the only interface meant for day-to-day use; wraps the above
