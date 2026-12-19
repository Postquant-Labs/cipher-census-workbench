# notify-svc's image: Tidewell Scheduling's notification service (Go), built
# by scripts/cluster from the tidewell/notify-svc codebase as the forge holds
# it at the client's stage, and loaded into the cluster (no registry).
#
# The build context is that codebase; this file is the workbench's. The
# webhook sealing it ships (T02) is the codebase's internal/webhook/seal.go at
# the stage: ECDH P-256, then X25519 + ML-KEM-768 (Go's crypto/mlkem) at
# migrated. So is its receipt signing (T12), internal/webhook/receipt.go:
# round-3 Dilithium from CIRCL, then ML-DSA-65 from the same CIRCL at
# migrated. And its delivery-log export (T17), internal/export/seal.go, the
# same at every stage: X25519 through golang.org/x/crypto/curve25519. And
# its SMS jobs (T18), internal/sms/seal.go, the same at every stage: HPKE
# with ML-KEM-768 + X25519 from the standard library's crypto/hpke, new in
# Go 1.26, so no module is added for it.
#
# It needs no lock of the workbench's, unlike booking-api: the codebase's
# go.mod and go.sum, the same at every stage, fix every module and its hash;
# `go build` refuses a module go.sum does not name (-mod=readonly, Go's
# default); and the image's GOTOOLCHAIN=local keeps the build on the pinned
# toolchain. So a stage builds the same notify-svc every time. `make lint`
# proves go.mod and go.sum are complete and tidy at every stage, in this
# image (clients/tidewell/images/locks --check).
#
# Go 1.26: golang.org/x/crypto v0.62.0 (T17) is past every x/crypto advisory
# in the Go vulnerability database (vuln.go.dev, read 2026-12-18): the latest
# fix any of them names is GO-2026-5932's, v0.58.1-0.20261009181718-2f1f834330b2,
# a commit v0.59.0 and later include; govulncheck finds none in x/crypto or
# x/sys. Every x/crypto release from v0.59.0 needs Go 1.26.0 or later, so
# go.mod says `go 1.26.0` and the image moved from Go 1.24.11 to 1.26.12, the
# newest 1.26 release that day. That moves T02 and T12's build too, and one
# thing besides T17 with it: Go 1.26's crypto/tls offers SecP256r1MLKEM768
# and SecP384r1MLKEM1024 by default, after X25519MLKEM768 (which Go 1.24
# already offered first), so notify-svc's own TLS listener (T06's) accepts
# those two groups too. Nothing negotiates them (its one caller, booking-api,
# offers X25519MLKEM768 or classical groups), and only the mesh reaches that
# port, so no planted problem or self-check changes.
FROM golang:1.26.12-alpine@sha256:4d2cf55d41880773be5cf6ad35fbdd53d3555d44e476a7892594482eac973bbe AS build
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
