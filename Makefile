# cipher-census workbench. Only Docker (with the compose plugin) is required:
# kind and the unplanted codebases are fetched, pinned, into .tools/
# (scripts/fetch), and kubectl runs inside the cluster's node and in the
# sweeper. Run `make help` for the targets.

# Compose project name. Override to run two copies side by side.
PROJECT ?= cipher-census-workbench
COMPOSE := docker compose --project-name $(PROJECT) --file compose.yaml
# A locally built census (the licensed product) to mount over the stub
# collector on every host with a minimal SSH grant, for a sweep through the
# real collector: `make up CENSUS_BIN=<path>` (compose.census.yaml). Pass it to
# each `make up`: one without it puts the stub back. `make sweep` needs it too:
# it copies it into the sweeper and sweeps with it (scripts/sweep).
CENSUS_BIN ?=
ifneq ($(CENSUS_BIN),)
export CENSUS_BIN_PATH := $(abspath $(CENSUS_BIN))
COMPOSE += --file compose.census.yaml
endif
# The licence file that census (the licensed product) runs under, for
# `make sweep CENSUS_LICENSE=<path>`: copied into the sweeper for that sweep
# only, and never committed (scripts/sweep).
CENSUS_LICENSE ?=
PROJECT_FILTER := --filter label=com.docker.compose.project=$(PROJECT)
# What the scripts need to find the workbench, and Tidewell's cluster
# (<project>-tidewell, scripts/cluster).
SCRIPT_ENV := COMPOSE="$(COMPOSE)" PROJECT="$(PROJECT)"

# Self-checks to run: manifest IDs or prefixes, e.g. `make check ONLY="Q02 Q03"`.
ONLY ?=

# A fictional client and a stage, for `make stage CLIENT=harrow-vale STAGE=mid-migration`
# and `make sweep`.
CLIENT ?=
STAGE ?=
# The number of the sweep in the sweep log whose reports `make excerpts`
# renders, into reports/sweep-<n>/.
SWEEP ?=

.PHONY: help up seed forge-state stage reset down check sweep excerpts lint ps logs

help: ## List the targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  make %-11s %s\n", $$1, $$2}'

up: ## Build and start the workbench, seed the forge, and bring up Tidewell's cluster; returns once all serve
	@# Before the forge starts: it mounts the clones (.tools/unplanted).
	@scripts/fetch unplanted >/dev/null
	@if [ -n "$(CENSUS_BIN)" ] && { [ ! -f "$(CENSUS_BIN_PATH)" ] || [ ! -x "$(CENSUS_BIN_PATH)" ]; }; then \
	  echo "CENSUS_BIN=$(CENSUS_BIN) is not an executable file (a locally built census)" >&2; exit 2; fi
	$(COMPOSE) up --detach --build --wait
	$(MAKE) --no-print-directory seed
	@# After seeding: the cluster runs Tidewell's services built from the forge.
	@$(SCRIPT_ENV) scripts/cluster up

seed: ## Seed the forge with the clients' codebases (unplanted ones included) and tokens (idempotent; `make up` runs it)
	@scripts/fetch unplanted >/dev/null
	$(COMPOSE) exec -T forge forge-seed

forge-state: ## Print the forge's users, organizations, repositories, refs and tokens
	@$(COMPOSE) exec -T forge forge-seed --state

stage: ## Move a client forward: make stage CLIENT=<name> STAGE=<stage>; alone, print each client's stage
	@$(SCRIPT_ENV) scripts/stage $(CLIENT) $(STAGE)

reset: ## Return every client to baseline
	@$(SCRIPT_ENV) scripts/stage --reset

down: ## Stop the workbench; remove its containers, networks, volumes and cluster
	@$(SCRIPT_ENV) scripts/cluster down
	$(COMPOSE) down --volumes --remove-orphans
	@left="$$(docker ps -aq $(PROJECT_FILTER))$$(docker network ls -q $(PROJECT_FILTER))$$(docker volume ls -q $(PROJECT_FILTER))$$($(SCRIPT_ENV) scripts/cluster leftovers)"; \
	if [ -n "$$left" ]; then echo "make down left resources behind:"; docker ps -a $(PROJECT_FILTER); docker network ls $(PROJECT_FILTER); docker volume ls $(PROJECT_FILTER); $(SCRIPT_ENV) scripts/cluster leftovers; exit 1; fi

check: ## Run the self-checks from the sweeper (needs `make up`)
	@# With an hour's token for the self-checks' own account in Tidewell's
	@# cluster (scripts/cluster self-check-token), in their environment only.
	@token=$$($(SCRIPT_ENV) scripts/cluster self-check-token) || exit 1; \
	echo '$(COMPOSE) exec -T -e TIDEWELL_SELF_CHECK_TOKEN sweeper /workbench/checks/run.sh $(ONLY)'; \
	TIDEWELL_SELF_CHECK_TOKEN="$$token" $(COMPOSE) exec -T -e TIDEWELL_SELF_CHECK_TOKEN sweeper /workbench/checks/run.sh $(ONLY)

sweep: ## Sweep a client with a locally built census: make sweep CLIENT=<name> [STAGE=<stage>] CENSUS_BIN=<path> CENSUS_LICENSE=<path>
	@$(SCRIPT_ENV) CENSUS_BIN_PATH="$(CENSUS_BIN_PATH)" CENSUS_LICENSE_PATH="$(if $(CENSUS_LICENSE),$(abspath $(CENSUS_LICENSE)))" scripts/sweep $(CLIENT) $(STAGE)

excerpts: ## Render a sweep's public excerpts into reports/: make excerpts SWEEP=<n> [CLIENT=<name>] [STAGE=<stage>] CENSUS_BIN=<path> CENSUS_LICENSE=<path>
	@$(SCRIPT_ENV) CENSUS_BIN_PATH="$(CENSUS_BIN_PATH)" CENSUS_LICENSE_PATH="$(if $(CENSUS_LICENSE),$(abspath $(CENSUS_LICENSE)))" scripts/excerpts "$(SWEEP)" "$(CLIENT)" "$(STAGE)"

lint: ## Scan for secrets outside the throwaway-keys directories (and make sweep's untracked census-out), for a published report that is not a public excerpt, for a README executive summary that is not its report's, for vendored upstream source, for a manifest gap without its product-gap issue, for a link to the private product repository, for a Tidewell image lock or Go module list (go.mod, go.sum) out of step with its stage, and for Tidewell's mesh manifests out of step with Istio's pinned charts
	scripts/secret-scan.sh
	scripts/readme-summary --check
	scripts/not-vendored
	scripts/manifest-gaps
	clients/tidewell/images/locks --check
	clients/tidewell/cluster/mesh/render --check

ps: ## Show the workbench's containers
	$(COMPOSE) ps

logs: ## Show the workbench's container logs, and the state of Tidewell's cluster
	$(COMPOSE) logs
	@$(SCRIPT_ENV) scripts/cluster status
