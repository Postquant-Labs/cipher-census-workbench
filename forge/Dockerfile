# forge: the Forgejo forge that holds the fictional clients' codebases, one
# organization per client. Configured through FORGEJO__* variables in
# compose.yaml; seeded by forge-seed (`make up`). Built with the repo root as
# context, like the hosts.
#
# It serves HTTPS only, with the committed certificate for
# forge.larkspur.test, which the workbench CA signed (throwaway-keys/README.md).
# The forge trusts that CA too: forge-seed and the healthcheck reach it by
# that name over HTTPS, verifying it, as the sweeper does.
FROM codeberg.org/forgejo/forgejo:15.0.12

RUN apk add --no-cache ca-certificates curl jq

COPY throwaway-keys/workbench-ca.crt /usr/local/share/ca-certificates/workbench-ca.crt
RUN update-ca-certificates

# Forgejo runs as the git user, which must read the key.
RUN install -d -o git -g git -m 755 /etc/forge-tls
COPY --chown=git:git --chmod=644 throwaway-keys/forge/forge.larkspur.test.crt /etc/forge-tls/
COPY --chown=git:git --chmod=600 throwaway-keys/forge/forge.larkspur.test.key /etc/forge-tls/

COPY --chmod=755 forge/forge-seed forge/healthcheck /usr/local/bin/
