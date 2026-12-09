# Build stage
FROM golang:1.23 AS builder

WORKDIR /go/src/app

COPY go.mod go.sum ./
RUN go mod download

COPY *.go ./

# TARGETOS/TARGETARCH are set by buildx, so multi-arch builds (e.g. arm64) work
ARG TARGETOS=linux
ARG TARGETARCH=amd64
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH \
    go build -trimpath -ldflags="-s -w" -o dispatch .

# Production image
FROM scratch

WORKDIR /app

COPY --from=builder /go/src/app/dispatch .

# no shell/users in scratch: run as an arbitrary unprivileged uid
USER 65532:65532

EXPOSE 8080

ENTRYPOINT ["/app/dispatch"]
