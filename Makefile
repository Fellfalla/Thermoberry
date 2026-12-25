# You can use .PHONY to tell make that we aren't building a target output file

SHELL := /bin/bash
UID := $(shell id -u)
GID := $(shell id -g)
# USER := $(USER)

test:
	@echo ${USER}

.PHONY: docker_install
docker_install:
	sudo curl -sSL https://get.docker.com | sh

.PHONY: docker_rootless
docker_rootless:
	sudo groupadd docker || true
	sudo usermod -aG docker ${USER} || true
	# newgrp docker
	echo "Please restart your machine!"

.PHONY: docker_verify
docker_verify:
	# Verify rootless installation
	docker run hello-world

.PHONY: docker_compose
docker_compose:
	sudo apt-get update
	sudo apt-get install docker-compose-plugin

.PHONY: reboot_service
reboot_service: # Installs the systemd units which reboot the host on request of the dashboard
reboot_service:
	for unit in reboot-request.path reboot-request.service; do \
		sed 's|@REQUEST_FILE@|$(CURDIR)/nodered/reboot-request|g' systemd/$$unit | sudo tee /etc/systemd/system/$$unit > /dev/null || exit 1; \
	done
	sudo systemctl daemon-reload
	sudo systemctl enable reboot-request.path
	sudo systemctl restart reboot-request.path

.PHONY: setup
setup:
	make docker_install
	make docker_rootless
	make docker_compose
	make reboot_service

.PHONY: run
run: # Runs the docker container with according environment variables and enables autostart
run:
	env UID=${UID} GID=${GID} docker compose -f docker-compose.yml up -d

.PHONY: stop
stop: # Runs the docker container with according environment variables
stop:
	env UID=${UID} GID=${GID} docker compose -f docker-compose.yml down

.PHONY: logs
logs: ## show the log output of the containers
logs:
	env UID=${UID} GID=${GID} docker compose logs

.PHONY: secret
secret: # create local secret
secret:
	echo "CREDENTIAL_FILE_KEY=$(shell gpg --gen-random --armor 1 18)" > .env.secret

.PHONY: image
image: # Builds the SD card image of a node, e.g. make image NODE=versorgung. Needs USER and PASSWORD in .env.local
image: check_node
	docker build --secret id=env,src=.env.local --build-arg NODE=$(NODE) --no-cache-filter build --output type=local,dest=image/build image

.PHONY: image_test
image_test: # Boots the image in an emulated Raspberry Pi 1 and checks it, including a power loss
image_test: check_node
	NODE=$(NODE) bash image/test.sh

.PHONY: flash
flash: # Writes the image to an SD card, e.g. make flash NODE=versorgung DEV=/dev/sda. Deletes everything on the card!
flash: check_node
	NODE=$(NODE) bash image/flash.sh $(DEV)

.PHONY: check_node
check_node:
	@[ -n "$(NODE)" ] && [ -d "image/nodes/$(NODE)" ] || { echo "NODE fehlt oder unbekannt. Vorhanden: $$(ls image/nodes)"; exit 1; }

.PHONY: help
help: # outputs help notifications about this file
help: 
	cat Makefile
