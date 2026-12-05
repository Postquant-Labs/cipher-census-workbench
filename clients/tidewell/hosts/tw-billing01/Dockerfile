# tw-billing01: Tidewell Scheduling's old billing host, still running outside
# the cluster as legacy-billing.tidewell.test. Real nginx serving HTTPS.
#
# It is on the workbench network but in no access grant: the cluster grant
# does not reach it (it is not in the cluster) and it runs no sshd. The
# ingress certificate's SAN names it (T09), so the product reports it as a
# discovered target, and never touches it.
#
# Its key and certificate are committed (ADR-0002).
FROM nginx:1.29.8-alpine@sha256:5616878291a2eed594aee8db4dade5878cf7edcb475e59193904b198d9b830de

COPY clients/tidewell/hosts/tw-billing01/nginx.conf /etc/nginx/conf.d/default.conf
COPY clients/tidewell/throwaway-keys/tw-billing01/legacy-billing.tidewell.test.* /etc/nginx/tls/
COPY --chmod=755 clients/tidewell/hosts/tw-billing01/healthcheck /usr/local/bin/healthcheck
