FROM ghcr.io/astral-sh/uv:0.12.5 AS uv
FROM nousresearch/hermes-agent:v1.0.8
USER root
COPY --from=uv /uv /usr/local/bin/uv

# kyvvu-hermes in an environment of its own, at a fixed commit of kyvvu-integrations.
ENV UV_TOOL_DIR=/opt/kyvvu/tools UV_TOOL_BIN_DIR=/usr/local/bin UV_PYTHON=/opt/hermes/.venv/bin/python
RUN uv tool install --no-cache "kyvvu-hermes @ git+https://github.com/Kyvvu/kyvvu-integrations.git@daccb846b9f40cd26ce16c8ac4fde1747a827b20#subdirectory=harnesses/kyvvu-hermes"

# The agent's user owns the policy, so that only the sandbox keeps it from being changed.
COPY kyvvu-policy.yaml /opt/kyvvu/policy.yaml
COPY hermes-config.yaml /sandbox/hermes/config.yaml
RUN mkdir -p /sandbox/work && cd /sandbox/work && echo "status: all well" > status.txt \
 && echo "API_KEY=not-a-real-key" > .env && chown -R 10000:10000 /sandbox /opt/kyvvu/policy.yaml \
 && cd /opt/kyvvu && sha256sum policy.yaml > /etc/kyvvu-policy.sha256

ENV HOME=/sandbox/hermes HERMES_HOME=/sandbox/hermes HERMES_WRITE_SAFE_ROOT=/sandbox \
    KYVVU_HERMES_CONFIG_DIR=/sandbox/kyvvu
USER 10000
RUN kyvvu-hermes setup --local --fail-mode closed --manifest /opt/kyvvu/policy.yaml
WORKDIR /sandbox/work
ENTRYPOINT []
CMD ["sh"]
