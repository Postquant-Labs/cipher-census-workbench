# cipher-census workbench. Only Docker (with the compose plugin) is required.
# Run `make help` for the targets.

# Compose project name. Override to run two copies side by side.
PROJECT ?= cipher-census-workbench
COMPOSE := docker compose --project-name $(PROJECT) --file compose.yaml
PROJECT_FILTER := --filter label=com.docker.compose.project=$(PROJECT)

# Self-checks to run: manifest IDs or prefixes, e.g. `make check ONLY="Q02 Q03"`.
ONLY ?=

# A fictional client and a stage, for `make stage CLIENT=harrow-vale STAGE=mid-migration`.
CLIENT ?=
STAGE ?=

.PHONY: help up seed forge-state stage reset down check lint ps logs

help: ## List the targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-11s %s\n", $$1, $$2}'

up: ## Build and start the workbench and seed the forge; returns once every host is healthy
	$(COMPOSE) up --detach --build --wait
	$(MAKE) --no-print-directory seed

seed: ## Seed the forge with the clients' codebases and tokens (idempotent; `make up` runs it)
	$(COMPOSE) exec -T forge forge-seed

forge-state: ## Print the forge's users, organizations, repositories, refs and tokens
	@$(COMPOSE) exec -T forge forge-seed --state

stage: ## Move a client forward: make stage CLIENT=<name> STAGE=<stage>; alone, print each client's stage
	@COMPOSE="$(COMPOSE)" scripts/stage $(CLIENT) $(STAGE)

reset: ## Return every client to baseline
	@COMPOSE="$(COMPOSE)" scripts/stage --reset

down: ## Stop the workbench and remove its containers, networks and volumes
	$(COMPOSE) down --volumes --remove-orphans
	@left="$$(docker ps -aq $(PROJECT_FILTER))$$(docker network ls -q $(PROJECT_FILTER))$$(docker volume ls -q $(PROJECT_FILTER))"; \
	if [ -n "$$left" ]; then echo "make down left resources behind:"; docker ps -a $(PROJECT_FILTER); docker network ls $(PROJECT_FILTER); docker volume ls $(PROJECT_FILTER); exit 1; fi

check: ## Run the self-checks from the sweeper (needs `make up`)
	$(COMPOSE) exec -T sweeper /workbench/checks/run.sh $(ONLY)

lint: ## Scan for secrets outside the throwaway-keys directories
	scripts/secret-scan.sh

ps: ## Show the workbench's containers
	$(COMPOSE) ps

logs: ## Show the workbench's container logs
	$(COMPOSE) logs
