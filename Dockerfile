FROM python:3.13-slim
ARG KYVVU_VERSION=2.0.1
RUN pip install --no-cache-dir "kyvvu==${KYVVU_VERSION}"
RUN useradd --uid 1000 --create-home agent
# The agent's user owns these files and may write to them. Without a sandbox
# the generated code can therefore change agent.py; see scenario 1.
COPY --chown=1000:1000 agent.py demo-manifest.yaml report_agent.py report-manifest.yaml customers.csv /opt/my-agent/
RUN mkdir -p /sandbox/agent-out && chown -R 1000:1000 /opt/my-agent /sandbox \
 && cd /opt/my-agent && sha256sum * > /etc/my-agent.sha256
ENV AGENT_OUT=/sandbox/agent-out PYTHONDONTWRITEBYTECODE=1
USER 1000
WORKDIR /sandbox
