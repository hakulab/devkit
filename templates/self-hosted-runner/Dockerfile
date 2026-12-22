FROM ghcr.io/actions/actions-runner:latest

USER root

RUN apt-get update \
  && apt-get install -y --no-install-recommends gh zstd \
  && rm -rf /var/lib/apt/lists/* \
  && install -d -o runner -g runner /home/runner/.cargo /runner-data

COPY --chmod=755 entrypoint.sh /usr/local/bin/runner-entrypoint.sh

USER runner

ENTRYPOINT ["/usr/local/bin/runner-entrypoint.sh"]
