# Self-hosted SSH

This fork can hand a Claude Code CLI session to an always-on Linux machine. Use a dedicated, isolated VM and a separate non-root account for one Mac. The account runs arbitrary project commands. The upstream default permission mode is `bypassPermissions`. Limit network access and do not give it passwordless sudo, production credentials or the host Docker socket.

## Prepare Linux

Example for a fresh Ubuntu VM. Replace `macuser` with the Mac short name from `id -un` and `agent` with your Linux user. Only create a new, dedicated tree. Do not point it at another checkout.

```sh
sudo apt-get update
sudo apt-get install -y openssh-server rsync git bash coreutils util-linux curl ca-certificates
sudo systemctl enable --now ssh
sudo install -d -o agent -g "$(id -gn agent)" -m 700 /Users/macuser
```

As that Linux user, install [Claude Code](https://code.claude.com/docs/en/setup), run `claude auth login`, then `claude auth status`. Use matching CLI versions on both machines. Install the project toolchain separately. The remote must have independent model access, Git authentication if needed, and network access to dependencies. A gateway that cannot pass the Claude auth check requires separate integration.

## Connect the Mac

Put the public key in the Linux account’s authorized_keys. Example Mac ~/.ssh/config entry:

```sshconfig
Host office-agent
    HostName office.example.org
    User agent
    Port 22
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes
```

Verify the server fingerprint independently before accepting it with `ssh office-agent`. Check `ssh -o BatchMode=yes office-agent true` without a prompt. An alias can include a ProxyJump in the config. Keep the alias stable until all sessions return.

Build this fork with `bash scripts/bundle.sh` (macOS, Swift and Xcode). The original upstream DMG does not include SSH. Open Setup → SSH, enter `office-agent`, then **Save & test**. This checks SSH and the toolchain. Claude login and workspace checks run before stopping your local process. You can also quit the menu app and run:

```sh
APP=build/Unhinged.app/Contents/MacOS/Unhinged
"$APP" setup --ssh office-agent
"$APP" status
```

## First round trip

Use a disposable Git repository under /Users/macuser/ and an active Claude Code CLI session. Use **Send to SSH** and bring the work back. Alternatively, with the menu app closed, use `up --session ID`, `peek` and `down` in sequence. Check the returned transcript and Git diff. If you edit locally while away the result stays on the unhinged branch. Only one active handover per repository is supported. Use ordinary Git checkouts with a .git directory and simple ASCII paths (letters, digits, dot, underscore and hyphen, no spaces).

Warm copy can send all active eligible projects before lid close. Unhinged mirrors Git metadata, tracked files and non-ignored untracked files. Git history, repository configuration and transcripts can contain secrets. Review your repositories first. The SSH provider does not install or remove the Mac’s Claude login or GitHub token. The remote retains project files, transcripts and logs after return.

An existing nonempty destination without its sibling .unhinged-managed marker is refused. Never reuse a managed workspace for unrelated work. It is disposable and synchronization may delete files there. If a transfer fails after local shutdown, inspect the remote runner and branch before resuming the local conversation to avoid two writers.
