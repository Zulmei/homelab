#!/usr/bin/env bash
# Prints the Ansible Vault password from the macOS Keychain, so it never sits in a file.
# Store it once with:
#   security add-generic-password -a "$USER" -s homelab-ansible-vault -w
# (it prompts for the password; the same password is in my password manager)
exec security find-generic-password -a "$USER" -s homelab-ansible-vault -w
