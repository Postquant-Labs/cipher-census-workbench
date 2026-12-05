# The sweeper: the container on the workbench network from which the licensed
# product sweeps (see GLOSSARY.md). Today it carries only the ordinary tools the
# self-checks use; a later ticket bind-mounts the product binary in.
#
# Debian 13 for OpenSSH 10, whose client can negotiate mlkem768x25519-sha256
# (H01). The JRE is there for keytool (H04).
FROM debian:13.7-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      bash ca-certificates curl git jq openjdk-21-jre-headless openssh-client openssl \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /workbench
CMD ["sleep", "infinity"]
