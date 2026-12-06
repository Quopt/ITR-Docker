# Server hardening (optional)

Hardens a fresh server before you install ITR with `prepareITR.sh`. The script installs Docker, turns on automatic daily updates (Ubuntu security updates and Docker's own packages), creates an admin account, allows SSH login with a key only (no passwords), moves SSH to another port, sets up fail2ban, and adds a firewall for IPv4 and IPv6 that also protects the Docker containers.

**Developed for Ubuntu Server 26.04 LTS.**

**This is a basic hardening.** It is a starting point, not a complete security setup: monitoring, intrusion detection, restarting after kernel updates, updating the ITR containers and your organisation's own security rules are not covered. You remain responsible for your own server. Check for yourself whether this is sufficient for you or your organisation. The scripts are provided as is, without any warranty (see the licence).

The full documentation is on the wiki: **<https://wiki.itr365.com/index.php?title=Server_hardening>**

Quick start:

```bash
git clone https://github.com/Quopt/ITR-Docker.git ~/ITR-Docker
cd ~/ITR-Docker/server-hardening
cp harden-ubuntu.conf.example harden-ubuntu.conf
nano harden-ubuntu.conf          # set ADMIN_USER and ADMIN_SSH_PUBLIC_KEY
sudo ./harden-ubuntu.sh harden-ubuntu.conf
```

Create the SSH key pair on your own computer first (`ssh-keygen -t ed25519`); only the public `.pub` part goes in the settings file. Keep your SSH session open until you have logged in with your key through the new port in a second terminal.

| File | Purpose |
|---|---|
| `harden-ubuntu.sh` | The hardening script |
| `harden-ubuntu.conf.example` | All settings, with an explanation of each one |
| `itr-firewall.sh` | The firewall, installed as `/usr/local/sbin/itr-firewall`. It never opens PostgreSQL. |
| `itr-postgres-access.sh` | Opens PostgreSQL temporarily for one IP address, for maintenance. Installed as `/usr/local/sbin/itr-postgres-access`. |
