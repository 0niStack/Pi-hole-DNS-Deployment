# pihole-docker

Pi-hole (pinned image) on Docker Compose on one Ubuntu VM, with every other VM using it as its DNS resolver.

```
 other VMs ──DNS 53──►  Pi-hole VM (Docker)  ──► 1.1.1.1 / 8.8.8.8
 (systemd-resolved)     10.0.0.10
```

Pinned version: `pihole/pihole:2026.07.2` (set by `PIHOLE_VERSION` in `.env`). Check
https://github.com/pi-hole/docker-pi-hole/releases for a newer tag, change it, then `make update`.

## Layout

```
compose.yaml            Pi-hole service
.env.example            version, password, IPs
Makefile                shortcuts
scripts/
  01-free-port-53.sh    Pi-hole VM: stop systemd-resolved binding :53
  02-client-dns.sh      other VMs: use Pi-hole (--remove to undo)
  03-test.sh            dig tests
  04-firewall.sh        UFW: allow 53 + web UI from your subnet only
ansible/                configure many client VMs at once
```

## 1. Pi-hole VM

```bash
make init              # then edit .env: PIHOLE_PASSWORD, PIHOLE_IP, ALLOW_CIDR
make prepare           # free port 53
make up
make test
make firewall          # optional, if you use UFW
```

Web UI: `http://<PIHOLE_IP>/admin`

## 2. Other VMs

One VM at a time (copy this project or just `scripts/02-client-dns.sh`):

```bash
bash scripts/02-client-dns.sh 10.0.0.10
bash scripts/03-test.sh 10.0.0.10
```

All at once with Ansible:

```bash
cp ansible/inventory.ini.example ansible/inventory.ini   # edit hosts + pihole_ip
make ansible-clients
```

Do not list the Pi-hole VM in `[clients]`; it is configured by `make prepare`.

## 3. Verify

On any client VM:

```bash
resolvectl status | grep -A3 "DNS Servers"
dig doubleclick.net +short      # 0.0.0.0 = blocked
```

The client IP should show up in the Pi-hole dashboard under queries.

## Notes

- **Fallback:** `FALLBACK_DNS` is appended after Pi-hole so VMs keep resolving if the container is down.
  systemd-resolved prefers the first server and only moves on when it fails. For strict filtering,
  remove the fallback from the scripts and the Ansible playbook.
- **AWS:** open TCP/UDP 53 (and 80) in the Pi-hole VM's security group with the VPC CIDR or the clients'
  security group as source, never `0.0.0.0/0`. For the whole VPC, create a DHCP option set with
  domain-name-servers set to the Pi-hole IP and associate it with the VPC.
- **Local names:** add them under Settings → Local DNS Records in the web UI.
- **Docker + UFW:** published Docker ports bypass UFW rules, so rely on the cloud security group too.
- **Password:** `make password`, or change `PIHOLE_PASSWORD` in `.env` and run `make up`
  (v6 only applies the env password on first start; use `make password` afterwards).
- **Data:** `./etc-pihole` holds Pi-hole config and the query database.
- **Pi-hole host loses DNS:** `docker compose up` needs working DNS to pull images; the fallback in step 1
  covers this while the container is not yet running.
