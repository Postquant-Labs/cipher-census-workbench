# booking-api's image: Tidewell Scheduling's booking API (Node), built by
# scripts/cluster from the tidewell/booking-api codebase as the forge holds it
# at the client's stage, and loaded into the cluster (no registry).
#
# The build context is that codebase. This file is the workbench's, not the
# codebase's, so nothing in the repository names the Node release the image
# runs on (T11): NODE_BASE_IMAGE is the stage's
# (clients/tidewell/cluster/stages/<stage>/images). REVISION is the forge
# commit the image is built from, which booking-api reports at /version. The
# invite-link signing it ships (T13) is the codebase's src/invites.js: ECDSA
# P-256 through the global crypto, the same at every stage.
#
# Its dependencies are installed from the workbench's lock for the stage,
# clients/tidewell/images/booking-api/locks/<stage>/package-lock.json, which
# scripts/cluster passes as the `lock` build context (a BuildKit named
# context, `docker build --build-context`): the codebase has none,
# and a lock there would change what a repository sweep sees. `npm ci`
# installs exactly what the lock names, so a stage builds the same tree every
# time, and refuses to build if the lock is not in step with the codebase's
# package.json (clients/tidewell/images/locks --refresh STAGE).
ARG NODE_BASE_IMAGE
FROM ${NODE_BASE_IMAGE}

WORKDIR /srv/booking-api
COPY package.json ./
COPY --from=lock package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund
COPY src ./src

ARG REVISION
ENV NODE_ENV=production REVISION=${REVISION}
USER node
EXPOSE 8080
CMD ["node", "src/server.js"]
