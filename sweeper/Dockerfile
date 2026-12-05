# The sweeper: the container on the workbench network from which the licensed
# product sweeps (see GLOSSARY.md). Today it carries only the ordinary tools the
# self-checks use; a later ticket bind-mounts the product binary in.
FROM debian:12.8-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      bash ca-certificates curl git jq openssh-client openssl \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /workbench
CMD ["sleep", "infinity"]
