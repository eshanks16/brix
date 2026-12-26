# Containerfile for Brix Pizza
#
# A two-stage build:
#
#   1. Build stage   - Red Hat UBI 10 Go Toolset. A full RHEL-based toolchain
#                      (Go, gcc, glibc headers) used only to compile the app.
#   2. Runtime stage - Red Hat Hardened Images (RHHI) core-runtime. A minimal
#                      glibc base with about 30 packages and no package
#                      manager, so nothing can be installed into it.
#
# Only the compiled binary and the web assets are copied into the final image,
# so nothing from the build stage (compilers, source code, Go modules) ships.
#
# Build:  podman build -t brix-pizza .
# Run:    podman run --rm -p 8080:8080 brix-pizza

# ---------------------------------------------------------------------------
# Stage 1: build with UBI 10 Go Toolset
# ---------------------------------------------------------------------------
FROM registry.access.redhat.com/ubi10/go-toolset:1.27.5 AS builder

# Download dependencies first so this layer is cached until go.mod changes.
COPY go.mod go.sum ./
RUN go mod download

COPY . .

# CGO is required by the SQLite driver. -ldflags="-w -s" strips debug info.
#
# Also prepare the directory for the SQLite database (used when DATABASE_URL
# is not set) here, so the runtime stage needs no RUN steps at all. Group 0
# write access lets OpenShift's arbitrary uids, which always run in group 0,
# write to it.
RUN CGO_ENABLED=1 go build -ldflags="-w -s" -o brix-pizza . && \
    mkdir -p /tmp/data/db && \
    chmod 775 /tmp/data/db

# ---------------------------------------------------------------------------
# Stage 2: run on Red Hat Hardened Images core-runtime
# ---------------------------------------------------------------------------
FROM registry.access.redhat.com/hi/core-runtime:2.43

WORKDIR /app

COPY --from=builder /opt/app-root/src/brix-pizza ./brix-pizza
COPY --from=builder --chown=65532:0 /tmp/data/ ./
COPY templates/ ./templates/
COPY static/ ./static/

# Run as the image's built-in non-root user.
USER 65532

EXPOSE 8080

ENTRYPOINT ["/app/brix-pizza"]
