# Server hardening (optional)

Hardens a fresh server before you install ITR with `prepareITR.sh`. The script installs Docker, creates an admin account, moves SSH to another port, sets up fail2ban, and adds a firewall for IPv4 and IPv6 that also protects the Docker containers.

**Developed for Ubuntu Server 26.04 LTS.**

The full documentation is on the wiki: **<https://wiki.itr365.com/index.php?title=Server_hardening>**

Quick start:

```bash
git clone https://github.com/Quopt/ITR-Docker.git ~/ITR-Docker
cd ~/ITR-Docker/server-hardening
cp harden-ubuntu.conf.example harden-ubuntu.conf
nano harden-ubuntu.conf          # set at least ADMIN_USER
sudo ./harden-ubuntu.sh harden-ubuntu.conf
```

Keep your SSH session open until you have logged in through the new port in a second terminal.

| File | Purpose |
|---|---|
| `harden-ubuntu.sh` | The hardening script |
| `harden-ubuntu.conf.example` | All settings, with an explanation of each one |
| `itr-firewall.sh` | The firewall, installed as `/usr/local/sbin/itr-firewall`. It never opens PostgreSQL. |
| `itr-postgres-access.sh` | Opens PostgreSQL temporarily for one IP address, for maintenance. Installed as `/usr/local/sbin/itr-postgres-access`. |
