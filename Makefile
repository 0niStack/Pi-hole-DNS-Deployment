.PHONY: help init prepare up down restart logs ps test password update firewall client client-remove ansible-clients

help:
	@echo "Pi-hole VM:"
	@echo "  make init            create .env from .env.example"
	@echo "  make prepare         free port 53 (systemd-resolved)"
	@echo "  make firewall        UFW rules for DNS + web UI"
	@echo "  make up              pull pinned image and start Pi-hole"
	@echo "  make test            dig tests against 127.0.0.1"
	@echo "  make password        set a new admin password"
	@echo "  make update          pull image for PIHOLE_VERSION and recreate"
	@echo "  make logs | ps | down | restart"
	@echo "Other VMs:"
	@echo "  make client          use Pi-hole on this VM (reads PIHOLE_IP from .env)"
	@echo "  make client-remove   undo it"
	@echo "  make ansible-clients configure all VMs listed in ansible/inventory.ini"

init:
	@test -f .env || cp .env.example .env
	@echo "Edit .env (password, PIHOLE_IP, version)."

prepare:
	bash scripts/01-free-port-53.sh

firewall:
	bash scripts/04-firewall.sh

up:
	@test -f .env || (echo "Run: make init"; exit 1)
	docker compose pull
	docker compose up -d
	@sleep 5
	@docker compose ps

down:
	docker compose down

restart:
	docker compose restart

logs:
	docker compose logs -f --tail=100

ps:
	docker compose ps

test:
	bash scripts/03-test.sh 127.0.0.1

password:
	@read -s -p "New admin password: " p; echo; docker exec pihole pihole setpassword "$$p"

update:
	docker compose pull
	docker compose up -d

client:
	bash scripts/02-client-dns.sh

client-remove:
	bash scripts/02-client-dns.sh --remove

ansible-clients:
	@test -f ansible/inventory.ini || (echo "Copy ansible/inventory.ini.example to ansible/inventory.ini first"; exit 1)
	ansible-playbook -i ansible/inventory.ini ansible/clients.yml
