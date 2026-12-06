# booking-api's image: Tidewell Scheduling's booking API (Node), built by
# scripts/cluster from the tidewell/booking-api codebase as the forge holds it
# at the client's stage, and loaded into the cluster (no registry).
#
# The build context is that codebase. This file is the workbench's, not the
# codebase's, so nothing in the repository names the Node release the image
# runs on (T11): NODE_BASE_IMAGE is the stage's
# (clients/tidewell/cluster/stages/<stage>/images). REVISION is the forge
# commit the image is built from, which booking-api reports at /version.
ARG NODE_BASE_IMAGE
FROM ${NODE_BASE_IMAGE}

WORKDIR /srv/booking-api
COPY package.json ./
RUN npm install --omit=dev --no-audit --no-fund --no-package-lock
COPY src ./src

ARG REVISION
ENV NODE_ENV=production REVISION=${REVISION}
USER node
EXPOSE 8080
CMD ["node", "src/server.js"]
