# notify-svc's image: Tidewell Scheduling's notification service (Go), built
# by scripts/cluster from the tidewell/notify-svc codebase as the forge holds
# it at the client's stage, and loaded into the cluster (no registry).
#
# The build context is that codebase; this file is the workbench's. The
# webhook sealing it ships (T02) is the codebase's internal/webhook/seal.go at
# the stage: ECDH P-256, then X25519 + ML-KEM-768 (Go's crypto/mlkem) at
# migrated. So is its receipt signing (T12), internal/webhook/receipt.go:
# round-3 Dilithium from CIRCL, then ML-DSA-65 from the same CIRCL at
# migrated.
#
# It needs no lock of the workbench's, unlike booking-api: the codebase's
# go.mod and go.sum, the same at every stage, fix every module and its hash;
# `go build` refuses a module go.sum does not name (-mod=readonly, Go's
# default); and the image's GOTOOLCHAIN=local keeps the build on the pinned
# toolchain. So a stage builds the same notify-svc every time.
FROM golang:1.24.11-alpine@sha256:ef75fa8822a4c0fb53a390548b3dc1c39639339ec3373c58f5441117e1ff46ae AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -trimpath -o /notify-svc .

FROM scratch
# For the customers' HTTPS webhook endpoints.
COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/
COPY --from=build /notify-svc /notify-svc
USER 65532:65532
EXPOSE 8443
ENTRYPOINT ["/notify-svc"]
