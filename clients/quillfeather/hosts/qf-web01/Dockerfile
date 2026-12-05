# qf-web01: Quillfeather Florist's web host. Real nginx, with the planted
# problems in nginx.conf, and real sshd for the SSH access grants (Q01).
# Built with the repo root as context so it can copy the committed throwaway
# keys and the shared SSH-grant files.
FROM nginx:1.27.3

RUN apt-get update \
 && apt-get install -y --no-install-recommends openssh-server \
 && rm -rf /var/lib/apt/lists/* \
 # Drop the host keys the package generated; the committed one is used instead.
 && rm -f /etc/ssh/ssh_host_*

COPY clients/quillfeather/hosts/qf-web01/nginx.conf /etc/nginx/conf.d/default.conf
COPY clients/quillfeather/hosts/qf-web01/html/ /usr/share/nginx/html/
COPY clients/quillfeather/throwaway-keys/qf-web01/shop.quillfeather.test.* /etc/nginx/tls/

# SSH access grants: the shared forced-command pattern (shared/ssh-grant/).
COPY --chmod=600 clients/quillfeather/throwaway-keys/qf-web01/ssh_host_ed25519_key /etc/ssh/
COPY --chmod=644 clients/quillfeather/throwaway-keys/qf-web01/ssh_host_ed25519_key.pub /etc/ssh/
COPY --chmod=644 shared/ssh-grant/sshd-grant.conf /etc/ssh/sshd_config.d/grant.conf
COPY --chmod=644 clients/quillfeather/hosts/qf-web01/sshd.conf /etc/ssh/sshd_config.d/qf-web01.conf
COPY --chmod=755 shared/ssh-grant/cipher-census-collector shared/ssh-grant/sshd-healthy /usr/local/bin/
COPY shared/ssh-grant/add-grant-account clients/quillfeather/hosts/qf-web01/authorized_keys /tmp/grant/
RUN sh /tmp/grant/add-grant-account /tmp/grant/authorized_keys && rm -r /tmp/grant
# nginx's entrypoint runs /docker-entrypoint.d/ hooks, then execs nginx.
COPY --chmod=755 shared/ssh-grant/start-sshd /docker-entrypoint.d/40-start-sshd.sh
COPY --chmod=755 clients/quillfeather/hosts/qf-web01/healthcheck /usr/local/bin/healthcheck
