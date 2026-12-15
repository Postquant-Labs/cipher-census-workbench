# hv-app01: Harrow & Vale Logistics' application host. Real Tomcat (the
# dispatch service's endpoint, dispatch.harrowvale.test:8443) and real sshd for
# the forced-command SSH grant. It is a container, not a VM.
#
# Its configuration changes between stages: on every start, stage-apply writes
# the sshd and Tomcat settings for Harrow & Vale's current stage, read from the
# stages volume (compose.yaml). `make stage` restarts it to re-apply them.
#
# The Ubuntu 26.04 base carries OpenSSH 10, whose sshd can offer
# mlkem768x25519-sha256 (H01 from mid-migration on). Built with the repo root
# as context so it can copy the committed throwaway keys and the shared
# SSH-grant files.
FROM tomcat:10.1.61-jdk21-temurin-resolute

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl openssh-server \
 && rm -rf /var/lib/apt/lists/* \
 # Drop the host keys the package generated; the committed one is used instead.
 && rm -f /etc/ssh/ssh_host_*

# H03 needs the JVM to allow TLS 1.0 and 1.1, which the JDK disables by
# default: an administrator re-enabled them for old dispatch clients by taking
# them out of jdk.tls.disabledAlgorithms. They stay allowed at every stage;
# what changes at mid-migration is the connector's own list (server.xml).
RUN sed -i 's/^jdk.tls.disabledAlgorithms=SSLv3, TLSv1, TLSv1.1, /jdk.tls.disabledAlgorithms=SSLv3, /' \
      "$JAVA_HOME/conf/security/java.security" \
 && grep -q '^jdk.tls.disabledAlgorithms=SSLv3, DTLSv1.0,' "$JAVA_HOME/conf/security/java.security"

# H11 needs the JVM to allow the static-RSA cipher suites (TLS_RSA_*), which
# the JDK also disables by default: the same administrator took them out of
# jdk.tls.disabledAlgorithms for an old trading partner. They stay allowed at
# every stage; what changes at migrated is the connector's own cipher list
# (server.xml).
RUN sed -i 's/^    ECDH, TLS_RSA_\*, /    ECDH, /' "$JAVA_HOME/conf/security/java.security" \
 && grep -q '^    ECDH, rsa_pkcs1_sha1 usage HandshakeSignature,' "$JAVA_HOME/conf/security/java.security"

# Tomcat: the dispatch endpoint. server.xml is written by stage-apply from
# server.xml.template; H04's JKS keystore is the committed one.
COPY clients/harrow-vale/hosts/hv-app01/server.xml.template /usr/local/tomcat/conf/
COPY clients/harrow-vale/throwaway-keys/hv-app01/dispatch.jks /usr/local/tomcat/conf/
COPY clients/harrow-vale/hosts/hv-app01/webapps/ /usr/local/tomcat/webapps/

# SSH access grants: the shared forced-command pattern (shared/ssh-grant/).
# H02: the only host key is the committed RSA one.
COPY --chmod=600 clients/harrow-vale/throwaway-keys/hv-app01/ssh_host_rsa_key /etc/ssh/
COPY --chmod=644 clients/harrow-vale/throwaway-keys/hv-app01/ssh_host_rsa_key.pub /etc/ssh/
COPY --chmod=644 shared/ssh-grant/sshd-grant.conf /etc/ssh/sshd_config.d/grant.conf
COPY --chmod=644 clients/harrow-vale/hosts/hv-app01/sshd.conf /etc/ssh/sshd_config.d/hv-app01.conf
COPY --chmod=755 shared/ssh-grant/census shared/ssh-grant/sshd-healthy shared/ssh-grant/start-sshd /usr/local/bin/
COPY shared/ssh-grant/add-grant-account clients/harrow-vale/hosts/hv-app01/authorized_keys /tmp/grant/
RUN sh /tmp/grant/add-grant-account /tmp/grant/authorized_keys && rm -r /tmp/grant

# H10: the system-wide known_hosts names hv-ftp01, where an administrator once
# pushed dispatch files by SFTP and listed it for every account, as many real
# hosts do. It holds hv-ftp01's real host key (the committed one) and is
# world-readable, so the grant's account (larkspur) can read it; root has no
# known_hosts of its own. The healthcheck requires both.
COPY --chmod=644 clients/harrow-vale/hosts/hv-app01/ssh_known_hosts /etc/ssh/ssh_known_hosts

# H12: a vendor's agent, the Tallowquill print agent (a fictional vendor), is
# installed in the vendor's own directory with the vendor's own keystore: an
# RSA-2048 key and a certificate made by the vendor's CA (the committed one).
# The client neither made it nor can change it. Its installer left it
# world-readable, as many do, so the grant's account (larkspur) can read it;
# the healthcheck requires that. The agent is not started: it listens on
# nothing, so only the collector sees the keystore. (The directories are made
# first: COPY --chmod would give them the file's mode.)
RUN install -d -m 755 /opt/tallowquill/print-agent/conf
COPY --chmod=644 clients/harrow-vale/throwaway-keys/tallowquill/print-agent.jks /opt/tallowquill/print-agent/conf/

COPY --chmod=755 clients/harrow-vale/hosts/hv-app01/stage-apply clients/harrow-vale/hosts/hv-app01/start clients/harrow-vale/hosts/hv-app01/healthcheck /usr/local/bin/
CMD ["start"]
