# hv-mail01: Harrow & Vale Logistics' mail host. Real Postfix, accepting mail
# on port 25 with STARTTLS (mail.harrowvale.test), and real sshd for the
# forced-command SSH grant. It is a container, not a VM.
#
# Its configuration changes between stages: on every start, stage-apply writes
# the sshd and Postfix settings for Harrow & Vale's current stage, read from
# the stages volume (compose.yaml). `make stage` restarts it to re-apply them.
#
# Ubuntu 26.04 for OpenSSH 10, whose sshd can offer mlkem768x25519-sha256 (H01
# from mid-migration on), as on hv-app01. Built with the repo root as context
# so it can copy the committed throwaway keys and the shared SSH-grant files.
FROM ubuntu:26.04

RUN apt-get update \
 && echo 'postfix postfix/main_mailer_type select Internet Site' | debconf-set-selections \
 && echo 'postfix postfix/mailname string mail.harrowvale.test' | debconf-set-selections \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      openssh-server postfix \
 && rm -rf /var/lib/apt/lists/* \
 # Drop the host keys the package generated; the committed one is used instead.
 && rm -f /etc/ssh/ssh_host_*

# Postfix: accepts mail for harrowvale.test and offers STARTTLS with the
# committed certificate. Logs go to the container's output (`make logs`), and
# nothing runs chrooted, so the container needs no copies of /etc files.
# H05's DH parameters are installed or removed by stage-apply, per stage; the
# committed file is kept here for it to install.
COPY --chmod=644 clients/harrow-vale/throwaway-keys/hv-mail01/smtpd.crt /etc/postfix/smtpd.crt
COPY --chmod=600 clients/harrow-vale/throwaway-keys/hv-mail01/smtpd.key /etc/postfix/smtpd.key
COPY --chmod=644 clients/harrow-vale/throwaway-keys/hv-mail01/dh1024.pem /usr/local/share/hv-mail01/dh1024.pem
RUN postconf -e \
      myhostname=mail.harrowvale.test \
      mydomain=harrowvale.test \
      'mydestination=$myhostname, $mydomain, localhost' \
      inet_interfaces=all \
      inet_protocols=ipv4 \
      maillog_file=/dev/stdout \
      smtpd_tls_cert_file=/etc/postfix/smtpd.crt \
      smtpd_tls_key_file=/etc/postfix/smtpd.key \
      smtpd_tls_security_level=may \
 && postconf -F '*/*/chroot = n'

# SSH access grants: the shared forced-command pattern (shared/ssh-grant/).
# H02: the only host key is the committed RSA one.
COPY --chmod=600 clients/harrow-vale/throwaway-keys/hv-mail01/ssh_host_rsa_key /etc/ssh/
COPY --chmod=644 clients/harrow-vale/throwaway-keys/hv-mail01/ssh_host_rsa_key.pub /etc/ssh/
COPY --chmod=644 shared/ssh-grant/sshd-grant.conf /etc/ssh/sshd_config.d/grant.conf
COPY --chmod=644 clients/harrow-vale/hosts/hv-mail01/sshd.conf /etc/ssh/sshd_config.d/hv-mail01.conf
COPY --chmod=755 shared/ssh-grant/cipher-census-collector shared/ssh-grant/sshd-healthy shared/ssh-grant/start-sshd /usr/local/bin/
COPY shared/ssh-grant/add-grant-account clients/harrow-vale/hosts/hv-mail01/authorized_keys /tmp/grant/
RUN sh /tmp/grant/add-grant-account /tmp/grant/authorized_keys && rm -r /tmp/grant

COPY --chmod=755 clients/harrow-vale/hosts/hv-mail01/stage-apply clients/harrow-vale/hosts/hv-mail01/start clients/harrow-vale/hosts/hv-mail01/healthcheck /usr/local/bin/
CMD ["start"]
