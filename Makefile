HOST := beef.taco.moe
SSH := ssh -o RemoteCommand=none ${HOST}
REMOTE_TMP := C:\Users\Ryan\AppData\Local\Temp\ai-sandbox
VAULT_PASS_FILE := ${HOME}/ansible/rhel-claude-sandbox.pw
VAULT_FILE := ${HOME}/ansible/rhel-claude-sandbox.yml

.PHONY: help
help:
	@echo "=== VARIABLES ==========================================================================="
	@echo
	@echo "   HOST:            ${HOST}"
	@echo "   VAULT_PASS_FILE: ${VAULT_PASS_FILE}"
	@echo "   VAULT_FILE:      ${VAULT_FILE}"
	@echo
	@echo "========================================================================================="
	@echo
	@echo "=== COMMANDS ============================================================================"
	@echo
	@echo "make help             - Show this message"
	@echo "make sandbox-create   - Create and start the ai-sandbox VM on HOST"
	@echo "make sandbox-delete   - Tear down the ai-sandbox VM and its VHDs"
	@echo "make sandbox-wait     - Block until the ai-sandbox node answers SSH"
	@echo "make configure        - Host Prep + Claude Code setup on the ai-sandbox node (idempotent)"
	@echo "make vault-edit       - Edit the encrypted Ansible Vault file"
	@echo
	@echo "========================================================================================="

# Create and start the ai-sandbox VM on HOST, then block until it answers
# SSH - a VM existing isn't the same as Ansible being able to reach it yet
# (kickstart install + reboot takes a few minutes).
.PHONY: sandbox-create
sandbox-create:
	${SSH} "powershell -NoProfile -Command \"New-Item -ItemType Directory -Force -Path '${REMOTE_TMP}' | Out-Null\""
	scp -o RemoteCommand=none hyperv/Create-AiSandboxVM.ps1 kickstart/lime.taco.moe.ks "${HOST}:${REMOTE_TMP}/"
	${SSH} "powershell -NoProfile -Command \"& '${REMOTE_TMP}\\Create-AiSandboxVM.ps1'\""
	${SSH} "powershell -NoProfile -Command \"Remove-Item -Recurse -Force '${REMOTE_TMP}' -ErrorAction SilentlyContinue\""
	${MAKE} sandbox-wait

# Tear down the ai-sandbox VM and its VHDs
.PHONY: sandbox-delete
sandbox-delete:
	${SSH} "powershell -NoProfile -Command \"New-Item -ItemType Directory -Force -Path '${REMOTE_TMP}' | Out-Null\""
	scp -o RemoteCommand=none hyperv/Delete-AiSandboxVM.ps1 "${HOST}:${REMOTE_TMP}/"
	${SSH} "powershell -NoProfile -Command \"& '${REMOTE_TMP}\\Delete-AiSandboxVM.ps1'\""
	${SSH} "powershell -NoProfile -Command \"Remove-Item -Recurse -Force '${REMOTE_TMP}' -ErrorAction SilentlyContinue\""

# Block until the ai-sandbox node answers SSH - poll instead of guessing how
# long kickstart install + reboot takes.
.PHONY: sandbox-wait
sandbox-wait:
	ansible ai_sandbox -m wait_for_connection -a "timeout=600" --vault-password-file ${VAULT_PASS_FILE}

# Host Prep + Claude Code setup, in sequence. Idempotent - safe to rerun
# against a node fresh out of `sandbox-create` or an already-configured one.
.PHONY: configure
configure: sandbox-wait
	ansible-playbook playbooks/configure.yml --vault-password-file ${VAULT_PASS_FILE} -e @${VAULT_FILE}

# Decrypt the Ansible Vault file into $EDITOR and re-encrypt it on save
.PHONY: vault-edit
vault-edit:
	ansible-vault edit ${VAULT_FILE} --vault-password-file ${VAULT_PASS_FILE}
