# forge: the Forgejo forge that holds the fictional clients' codebases, one
# organization per client. Configured through FORGEJO__* variables in
# compose.yaml; seeded by forge-seed (`make up`). Built with the repo root as
# context, like the hosts.
FROM codeberg.org/forgejo/forgejo:15.0.12

RUN apk add --no-cache curl jq

COPY --chmod=755 forge/forge-seed forge/healthcheck /usr/local/bin/
