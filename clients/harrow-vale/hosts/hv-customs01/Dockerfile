# hv-customs01: Harrow & Vale Logistics' customs-filing gateway. Real nginx
# (customs.harrowvale.test, HTTPS on 443) and real sshd for the
# forced-command SSH grant. It is a container, not a VM.
#
# H13: a customs authority requires the gateway to be "FIPS", so the host runs
# in FIPS mode: OpenSSL's system-wide configuration activates an OpenSSL FIPS
# provider and makes it the default for every program that loads that
# configuration, nginx and the openssl command among them. The provider is
# one an administrator built from OpenSSL 3.5.5's source, the version of
# Ubuntu 26.04's libssl when it was built (Ubuntu's archive has no FIPS
# provider package). No CMVP certificate
# covers that build (clients/harrow-vale/MANIFEST.md). Nothing changes between
# stages.
#
# Ubuntu 26.04, for its OpenSSL 3.5. Built with the repo root as context so it
# can copy the committed throwaway keys and the shared SSH-grant files. The
# base image is pinned by digest, the source tarball by SHA-256; the packages
# are the archive's current ones, so libssl may move to a later 3.5 release,
# which still loads a 3.5.5 FIPS provider.

# The FIPS provider, built from OpenSSL's own release tarball as its
# README-FIPS.md says: `enable-fips`, then `make install_fips`, which installs
# fips.so and runs `openssl fipsinstall` to write fipsmodule.cnf, the
# configuration that holds the module's integrity MAC.
FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd AS fips-provider

ARG OPENSSL_VERSION=3.5.5
ARG OPENSSL_SHA256=b28c91532a8b65a1f983b4c28b7488174e4a01008e29ce8e69bd789f28bc2a89

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl gcc libc6-dev make perl \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /src
RUN curl -fsSLo openssl.tar.gz \
      "https://github.com/openssl/openssl/releases/download/openssl-$OPENSSL_VERSION/openssl-$OPENSSL_VERSION.tar.gz" \
 && echo "$OPENSSL_SHA256  openssl.tar.gz" | sha256sum -c - \
 && tar -xzf openssl.tar.gz --strip-components=1 \
 && ./Configure enable-fips --prefix=/usr/local --openssldir=/usr/local/ssl --libdir=lib \
 && make -j"$(nproc)" build_sw \
 && make install_fips DESTDIR=/out

FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl nginx openssh-server openssl \
 && rm -rf /var/lib/apt/lists/* \
 # Drop the host keys the package generated; the committed one is used instead.
 && rm -f /etc/ssh/ssh_host_* \
 && rm -f /etc/nginx/sites-enabled/default

# H13: the FIPS provider goes where Ubuntu's libcrypto looks for providers
# (`openssl version -m`), beside its default and legacy ones, and its
# fipsmodule.cnf beside the system-wide openssl.cnf, which is replaced by one
# that includes it, activates the FIPS and base providers, and sets fips=yes
# as the default property, as OpenSSL's fips_module(7) gives it for making
# every application use the FIPS provider. Both are world-readable, so the
# grant's account (larkspur) can read them; the healthcheck requires that.
COPY --from=fips-provider /out/usr/local/lib/ossl-modules/fips.so /tmp/fips.so
COPY --from=fips-provider /out/usr/local/ssl/fipsmodule.cnf /etc/ssl/fipsmodule.cnf
RUN modules=$(openssl version -m | sed -n 's/^MODULESDIR: "\(.*\)"$/\1/p') \
 && [ -d "$modules" ] \
 && install -m 644 /tmp/fips.so "$modules/fips.so" \
 && rm /tmp/fips.so \
 && chmod 644 /etc/ssl/fipsmodule.cnf
COPY --chmod=644 clients/harrow-vale/hosts/hv-customs01/openssl.cnf /etc/ssl/openssl.cnf

# nginx: the customs-filing gateway. Its own TLS settings are nginx's
# defaults, so what it negotiates is what the FIPS provider allows.
COPY --chmod=644 clients/harrow-vale/hosts/hv-customs01/nginx.conf /etc/nginx/sites-enabled/customs.conf
COPY clients/harrow-vale/hosts/hv-customs01/html/ /var/www/customs/
COPY --chmod=644 clients/harrow-vale/throwaway-keys/hv-customs01/customs.harrowvale.test.crt /etc/nginx/tls/
COPY --chmod=600 clients/harrow-vale/throwaway-keys/hv-customs01/customs.harrowvale.test.key /etc/nginx/tls/

# SSH access grants: the shared forced-command pattern (shared/ssh-grant/).
# The only host key is the committed RSA one.
COPY --chmod=600 clients/harrow-vale/throwaway-keys/hv-customs01/ssh_host_rsa_key /etc/ssh/
COPY --chmod=644 clients/harrow-vale/throwaway-keys/hv-customs01/ssh_host_rsa_key.pub /etc/ssh/
COPY --chmod=644 shared/ssh-grant/sshd-grant.conf /etc/ssh/sshd_config.d/grant.conf
COPY --chmod=644 clients/harrow-vale/hosts/hv-customs01/sshd.conf /etc/ssh/sshd_config.d/hv-customs01.conf
COPY --chmod=755 shared/ssh-grant/census shared/ssh-grant/sshd-healthy shared/ssh-grant/start-sshd /usr/local/bin/
COPY shared/ssh-grant/add-grant-account clients/harrow-vale/hosts/hv-customs01/authorized_keys /tmp/grant/
RUN sh /tmp/grant/add-grant-account /tmp/grant/authorized_keys && rm -r /tmp/grant

COPY --chmod=755 clients/harrow-vale/hosts/hv-customs01/start clients/harrow-vale/hosts/hv-customs01/healthcheck /usr/local/bin/
CMD ["start"]
