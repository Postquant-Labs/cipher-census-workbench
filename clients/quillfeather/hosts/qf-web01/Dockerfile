# qf-web01: Quillfeather Florist's web host. Real nginx, with the planted
# problems in nginx.conf. Built with the repo root as context so it can copy
# the committed throwaway certificate.
FROM nginx:1.27.3

COPY clients/quillfeather/hosts/qf-web01/nginx.conf /etc/nginx/conf.d/default.conf
COPY clients/quillfeather/hosts/qf-web01/html/ /usr/share/nginx/html/
COPY clients/quillfeather/throwaway-keys/qf-web01/ /etc/nginx/tls/
