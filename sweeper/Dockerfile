# The sweeper: the container on the workbench network from which the licensed
# product sweeps (see GLOSSARY.md). It carries only the ordinary tools the
# self-checks use; `make sweep` copies a locally built census in for a sweep
# (scripts/sweep, sweeper/sweep-run).
#
# Debian 13 for OpenSSH 10, whose client can negotiate mlkem768x25519-sha256
# (H01), and OpenSSL 3.5, whose client can offer X25519MLKEM768 (T04, T10).
# The JRE is there for keytool (H04), and Python 3 with the cryptography
# package to run the shop's own code, which signs an order-status link for the
# Q09 self-check to verify with openssl. Built with the repo root as context.
FROM debian:13.7-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      bash ca-certificates curl git jq openjdk-21-jre-headless openssh-client openssl \
      python3 python3-cryptography \
 && rm -rf /var/lib/apt/lists/*

# kubectl, for Tidewell's cluster (its grant is a kubeconfig, mounted at
# /workbench/kubeconfigs/tidewell). Pinned to the cluster's minor version and
# checked against dl.k8s.io's published SHA-256.
ARG TARGETARCH
ARG KUBECTL_VERSION=v1.35.8
RUN case "$TARGETARCH" in \
      amd64) sum=874d5e72dbb819f43cff16bcd1e4f8bac5b7f2361fe1e55049b0a6c676fb0cbf ;; \
      arm64) sum=cc749967b62f4422260bc9c0aa7a7c55f45175ae38cb8d95767b5d2b7e04c1fd ;; \
      *) echo "no pinned kubectl for $TARGETARCH" >&2; exit 1 ;; \
    esac \
 && curl -fsSL --retry 3 -o /usr/local/bin/kubectl \
      "https://dl.k8s.io/release/$KUBECTL_VERSION/bin/linux/$TARGETARCH/kubectl" \
 && echo "$sum  /usr/local/bin/kubectl" | sha256sum -c - \
 && chmod 755 /usr/local/bin/kubectl

# The workbench CA, which signed the forge's certificate: the sweeper trusts
# it, so git and curl reach https://forge.larkspur.test verifying it
# (throwaway-keys/README.md). It signs nothing a planted problem is in.
COPY throwaway-keys/workbench-ca.crt /usr/local/share/ca-certificates/workbench-ca.crt
RUN update-ca-certificates

WORKDIR /workbench
CMD ["sleep", "infinity"]
