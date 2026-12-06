# hv-ftp01: Harrow & Vale Logistics' file-transfer host, where dispatch drops
# go by SFTP. Real sshd, with OpenSSH's SFTP server. It is a container, not a VM.
#
# It is on the workbench network but in no access grant: no `larkspur`
# account, no authorized_keys. hv-app01's system-wide known_hosts names it
# (H10), so the product reports it as a discovered target, and never touches
# it.
#
# Its host key is committed (ADR-0002), so the known_hosts entry on hv-app01
# holds the key it really serves.
FROM debian:13.7-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends openssh-server \
 && rm -rf /var/lib/apt/lists/* \
 # Drop the host keys the package generated; the committed one is used instead.
 && rm -f /etc/ssh/ssh_host_*

COPY --chmod=600 clients/harrow-vale/throwaway-keys/hv-ftp01/ssh_host_ed25519_key /etc/ssh/
COPY --chmod=644 clients/harrow-vale/throwaway-keys/hv-ftp01/ssh_host_ed25519_key.pub /etc/ssh/
COPY --chmod=644 clients/harrow-vale/hosts/hv-ftp01/sshd.conf /etc/ssh/sshd_config.d/hv-ftp01.conf
COPY --chmod=755 shared/ssh-grant/sshd-healthy /usr/local/bin/

# sshd is the container's main process, logging to its output (`make logs`).
CMD ["sh", "-c", "mkdir -p /run/sshd && /usr/sbin/sshd -t && exec /usr/sbin/sshd -D -e"]
