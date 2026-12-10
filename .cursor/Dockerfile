# Cloud Agents base image.
#
# The platform installs its exec-daemon with curl before any environment script
# runs, and the Swift image does not ship curl, so a build on the bare image
# fails with "curl: command not found". Everything else stays on the exact
# image CI uses.
#
# The FROM digest must match SWIFT_IMAGE in Tools/ci-images.env; bump both in
# one commit (see docs/agents/cloud-agents.md).
FROM docker.io/library/swift@sha256:2bc2056cd84d930f86b8a292858f7696b0e469e95d06cd74f4a542666dd32222

USER root
RUN apt-get update \
  && apt-get install -y --no-install-recommends curl ca-certificates \
  && rm -rf /var/lib/apt/lists/*
