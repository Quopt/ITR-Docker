# HAProxy (optional)

You only need HAProxy to run several ITR instances on one server. Each instance gets its own ports (80 + n and 443 + n for instance n). HAProxy listens on the normal ports 80 and 443 and sends each domain name to its own instance.

The full documentation is on the wiki: **<https://wiki.itr365.com/index.php?title=Install_on_linux#Several_instances_on_one_server>**

| File | Purpose |
|---|---|
| `HAProxy.cfg` | Example configuration. Change the domain names and ports to your own instances. |
| `HAProxy.sh` | Installs HAProxy and copies `HAProxy.cfg` to `/etc/haproxy/haproxy.cfg`. Run it from this folder: `sudo ./HAProxy.sh` |
| `HAProxy_iptables.sh` | Example firewall rules for a server without the ITR server hardening. It is not needed on a server hardened with `../server-hardening`. |
