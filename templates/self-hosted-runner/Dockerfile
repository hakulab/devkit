FROM ghcr.io/actions/actions-runner:latest

USER root

RUN install -d -m 0755 /etc/apt/keyrings \
  && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
  && chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
  && printf 'deb [arch=%s signed-by=%s] https://cli.github.com/packages stable main\n' \
    "$(dpkg --print-architecture)" \
    /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    > /etc/apt/sources.list.d/github-cli.list

RUN apt-get update \
  && apt-get install \
    --yes \
    --no-install-recommends \
    gh \
    zstd \
  && rm -rf /var/lib/apt/lists/*

RUN install -d \
  -o runner \
  -g runner \
  /home/runner/.cargo /runner-data

COPY --chmod=755 entrypoint.sh /usr/local/bin/runner-entrypoint.sh

USER runner

ENTRYPOINT ["/usr/local/bin/runner-entrypoint.sh"]
