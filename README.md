# Pi-hole DNS Deployment

Pi-hole (Docker Compose, pinned image) runs on **one** Ubuntu VM and acts as the DNS server for **all other** VMs. It blocks ads and trackers and can also serve your own internal names such as `web1.internal`.

---

## 1. Who is who (your addresses)

| Role | Hostname | Private IP | What runs there |
|---|---|---|---|
| **Pi-hole server** | `ip-172-31-27-102` | `172.31.27.102` | Docker, Pi-hole container, web UI |
| **Client VM** | `ip-172-31-19-59` | `172.31.19.59` | nothing extra, just uses Pi-hole for DNS |
| Other VMs | any | `172.31.x.x` | same as the client VM |

Other addresses used in this guide:

| Name | Value | Meaning |
|---|---|---|
| VPC network (CIDR) | `172.31.0.0/16` | every VM in your VPC; used in firewall rules |
| AWS default resolver | `172.31.0.2` | what VMs use before Pi-hole is configured |
| Pi-hole web UI | `http://172.31.27.102/admin` | admin dashboard (from inside the VPC) |
| Pinned image | `pihole/pihole:2026.07.2` | set by `PIHOLE_VERSION` in `.env` |

> If your IPs change, replace `172.31.27.102` (server) and `172.31.19.59` (client) everywhere below.

---

## 2. How it works

```
 Client VM 172.31.19.59                Pi-hole VM 172.31.27.102
 ┌───────────────────────┐   DNS 53    ┌─────────────────────────────┐   ┌──────────────┐
 │ nslookup web1.internal│ ──────────► │ Docker: pihole container    │──►│ 1.1.1.1      │
 │ systemd-resolved      │             │  • blocks ad domains        │   │ 8.8.8.8      │
 │ DNS=172.31.27.102     │ ◄────────── │  • answers .internal names  │   │ (upstream)   │
 └───────────────────────┘   answer    └─────────────────────────────┘   └──────────────┘
```

- Normal domain (`google.com`): Pi-hole forwards to the upstream and returns the real IP.
- Ad domain (`doubleclick.net`): Pi-hole returns `0.0.0.0` (blocked).
- Internal name (`web1.internal`): Pi-hole answers directly from its local records.

---

## 3. Project layout

```
.env.example            copy to .env and edit
compose.yaml            Pi-hole service
Makefile                shortcuts (make help)
scripts/
  01-free-port-53.sh    Pi-hole VM: free port 53 from systemd-resolved
  02-client-dns.sh      client VMs: use Pi-hole as DNS (--remove to undo)
  03-test.sh            dig tests
  04-firewall.sh        UFW rules for DNS + web UI
ansible/                configure many client VMs at once
```

---

## 4. Setup on the Pi-hole VM (172.31.27.102)

### 4.1 Configure `.env`

```bash
make init
nano .env
```

Set these values:

```ini
PIHOLE_VERSION=2026.07.2
PIHOLE_PASSWORD=choose-a-strong-password
PIHOLE_IP=172.31.27.102
ALLOW_CIDR=172.31.0.0/16
FALLBACK_DNS=1.1.1.1
UPSTREAM_DNS="1.1.1.1;8.8.8.8"
TZ=Asia/Phnom_Penh
```

### 4.2 Install Docker (if missing)

```bash
sudo apt update && sudo apt install -y docker.io docker-compose-v2 dnsutils
sudo usermod -aG docker $USER      # log out and back in afterwards
```

### 4.3 Start Pi-hole

```bash
make prepare     # free port 53 (stops systemd-resolved from using it)
make up          # pull the pinned image and start
make test        # expect PASS: blocked
```

### 4.4 Open the AWS security group (required)

Without these rules clients time out. Add **inbound** rules to the security group of the **Pi-hole VM**:

| Type | Protocol | Port | Source | Why |
|---|---|---|---|---|
| Custom UDP | UDP | 53 | `172.31.0.0/16` | DNS queries |
| Custom TCP | TCP | 53 | `172.31.0.0/16` | DNS over TCP |
| HTTP | TCP | 80 | **your own public IP only** | web UI (optional) |

Never use `0.0.0.0/0` for port 53 (open resolver abuse) or for port 80 (exposes the admin login).

Optional UFW on the VM: `make firewall`. Docker-published ports can bypass UFW, so the security group is the real protection.

---

## 5. Setup on every other VM (e.g. 172.31.19.59)

Copy `scripts/02-client-dns.sh` (or the whole project) to the VM, then:

```bash
bash scripts/02-client-dns.sh 172.31.27.102
bash scripts/03-test.sh 172.31.27.102
```

Expected output:

```
== Normal domain via 172.31.27.102 ==
172.253.122.100 ...
== Ad domain via 172.31.27.102 (expect 0.0.0.0) ==
0.0.0.0
PASS: blocked
```

What the script writes (`/etc/systemd/resolved.conf.d/pihole.conf`):

```ini
[Resolve]
DNS=172.31.27.102 1.1.1.1
Domains=~.
```

Undo: `bash scripts/02-client-dns.sh --remove`

### Many VMs at once (Ansible)

```bash
cp ansible/inventory.ini.example ansible/inventory.ini
nano ansible/inventory.ini        # list client VMs, set pihole_ip=172.31.27.102
make ansible-clients
```

Do not put the Pi-hole VM in `[clients]`.

### Whole VPC automatically (AWS)

VPC console, then **DHCP option sets**, create one with domain name servers `172.31.27.102`, then **Actions, Edit VPC settings** to associate it. VMs pick it up after a reboot or DHCP renew.

---

## 6. Internal domain (`.internal`)

Use `.internal` (reserved for private networks). Avoid `.local`, which conflicts with mDNS.

| Name | Points to |
|---|---|
| `pihole.internal` | `172.31.27.102` |
| `web1.internal` | `172.31.19.59` |
| `app.internal` | CNAME to `web1.internal` |

### Option A: web UI

`http://172.31.27.102/admin`, then **Settings, Local DNS Records** (and **Local CNAME Records** for aliases). Saved in `./etc-pihole`.

### Option B: in `compose.yaml`

Add under `environment:` and run `docker compose up -d`:

```yaml
      FTLCONF_dns_hosts: "172.31.27.102 pihole.internal;172.31.19.59 web1.internal"
      FTLCONF_dns_cnameRecords: "app.internal,web1.internal"
```

The UI shows these as read-only afterwards; edit the compose file instead.

### Test from any client

```bash
nslookup web1.internal
nslookup app.internal
nslookup 172.31.19.59            # reverse lookup
```

### Optional: short names (`nslookup web1`)

On each client set `Domains=internal ~.` in `/etc/systemd/resolved.conf.d/pihole.conf`, then `sudo systemctl restart systemd-resolved`.

---

## 7. Web UI

- URL: `http://172.31.27.102/admin` (inside the VPC)
- Password: `PIHOLE_PASSWORD` from `.env`
- From your laptop, either allow TCP 80 from your own IP in the security group, or use an SSH tunnel:

```bash
ssh -L 8080:localhost:80 ubuntu@<pihole-public-ip>
# then open http://localhost:8080/admin
```

Useful pages: Dashboard, Query Log (see which client asked what), Adlists, Local DNS Records, Group Management.

Change the password later: `make password`

---

## 8. Everyday commands (on the Pi-hole VM)

| Task | Command |
|---|---|
| Status | `make ps` |
| Logs | `make logs` |
| Test | `make test` |
| Restart | `make restart` |
| Stop | `make down` |
| Update blocklists | `docker exec pihole pihole -g` |
| Check if a domain is blocked | `docker exec pihole pihole -q doubleclick.net` |
| Live query log | `docker exec pihole pihole -t` |
| Upgrade Pi-hole | change `PIHOLE_VERSION` in `.env`, then `make update` |

Check newer versions: https://github.com/pi-hole/docker-pi-hole/releases

---

## 9. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `make test` on the Pi-hole VM times out right after `make up` | Pi-hole still starting | wait a minute, run `make test` again |
| Client: `communications error ... timed out` | Security group blocks port 53 | add the UDP and TCP 53 rules from section 4.4 |
| Ad domain returns real IPs, not `0.0.0.0` | blocklist not loaded, or client not using Pi-hole | `docker exec pihole pihole -g`; check `resolvectl status` on the client |
| `port is already allocated` or `address in use` on 53 | systemd-resolved still on port 53 | `make prepare` |
| Names work but nothing is blocked | client still using `172.31.0.2` | rerun the client script, or use the DHCP option set |
| `.internal` names fail | record missing, or Pi-hole down while only `1.1.1.1` answers | add the record; check `dig @172.31.27.102 web1.internal` |
| `sudo: unable to resolve host` | hostname missing in `/etc/hosts` (harmless) | `echo "127.0.1.1 $(hostname)" \| sudo tee -a /etc/hosts` |

Quick checks on a client:

```bash
resolvectl status | grep -A3 "DNS Servers"
dig @172.31.27.102 google.com +short      # tests Pi-hole directly
dig doubleclick.net +short                 # should be 0.0.0.0
```

---

## 10. Notes

- **Fallback DNS:** `1.1.1.1` is listed after Pi-hole so VMs keep resolving public names if Pi-hole is down. During that time ads are not blocked and `.internal` names do not resolve. For strict filtering, remove the fallback from `.env`, the scripts and the Ansible playbook.
- **Single point of failure:** for high availability, run a second Pi-hole on another VM and list both IPs in `DNS=`.
- **Data:** Pi-hole config and query history live in `./etc-pihole`. Back it up before upgrades.
- **Docker is only needed on the Pi-hole VM.** Client VMs only need the DNS config.
