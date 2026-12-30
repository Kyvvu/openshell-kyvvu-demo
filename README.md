# Kyvvu in an OpenShell sandbox

This repository shows how to run an AI agent with two controls:

- [OpenShell](https://github.com/ai-openshell/openshell) is a sandbox. It decides which files the processes of the agent can read and write, and which hosts they can reach.
- [Kyvvu](https://github.com/Kyvvu/kyvvu-engine) is a reference monitor. It decides on each step of the agent, such as a tool call, before the step runs. The decision depends on the earlier steps in the same task.

An example is an agent that reads a customer file and then sends a message to a host that the sandbox allows. OpenShell allows the message, because the host is on its list. Kyvvu refuses the message, because the agent has read the customer file. OpenShell in turn makes Kyvvu tamper-proof: the files of Kyvvu and its policies are read-only in the sandbox, so the agent cannot change them.

![The Kyvvu reference monitor and the agent harness run in the OpenShell sandbox](architecture.svg)

## Get started

The demo runs on your own machine. The steps of the agents are scripted, so you do not need a model, an API key or a Kyvvu account.

We tested the demo with OpenShell 0.1.12 on Linux (x86_64) with Docker 29.10, and on macOS (Apple silicon) with Colima and Docker 28.4. You need `git` and [Docker](https://docs.docker.com/get-started/get-docker/) 28 or newer. OpenShell lists its own requirements on its [installation page](https://docs.nvidia.com/openshell/latest/about/installation).

If you use Colima, first follow [Settings for Colima](#settings-for-colima). Start Docker, and run these commands:

```bash
git clone https://github.com/Kyvvu/openshell-kyvvu-demo.git
cd openshell-kyvvu-demo
./run.sh install-openshell
./run.sh setup
./run.sh demo
```

- `install-openshell` runs the installer of OpenShell for version 0.1.12 and starts the OpenShell gateway, a background service on your machine. The releases 0.1.13 and 0.1.14 do not include the Docker driver that the demo needs.
- `setup` builds a Docker image with Kyvvu and the two agents, and checks that Docker and OpenShell work. If something is missing, `setup` prints what to do.
- `demo` runs the scenarios below and waits for Enter after each one. Scenarios 1 and 2 do not use OpenShell, so you can also run them without it: `./run.sh 1`.

This is what `./run.sh 4c` prints, without the log lines and with a shortened policy message:

```text
4c. OpenShell and Kyvvu: the same message is refused, because the agent read the customer file
   · read_customers      customers.csv (confidential)
   · post_message        POST http://host.openshell.internal:8099/messages
   Kyvvu blocked: Step 'post_message' blocked (risk_score=1.00): No external write after a confidential read (...)
   agent directory unchanged
   the service received nothing
```

These are the other commands:

| Command | What it does |
| --- | --- |
| `./run.sh 4c` | runs one scenario |
| `./run.sh check` | runs all scenarios and compares each outcome with the expected one |
| `./run.sh clean` | removes the Docker image |

To remove OpenShell, see its [installation page](https://docs.nvidia.com/openshell/latest/about/installation).

### Settings for Colima

OpenShell does not find Colima by itself. Start Colima, and create the configuration file of the OpenShell gateway before you run `install-openshell`. These commands replace an existing `~/.config/openshell/gateway.toml`:

```bash
mkdir -p ~/.config/openshell
cat > ~/.config/openshell/gateway.toml <<EOF
[openshell]
version = 2

[openshell.gateway]
compute_driver = "docker"

[openshell.drivers.docker]
socket_path = "$(docker context inspect --format '{{.Endpoints.docker.Host}}' | sed 's#^unix://##')"
supervisor_network_mode = "bridge"
grpc_endpoint = "https://host.docker.internal:17670"
host_gateway_ip = "192.168.5.2"
EOF
```

The address `192.168.5.2` is the default address of the Mac in the virtual machine of Colima. If OpenShell is already installed, restart its gateway with `brew services restart openshell`.

## Scenarios

The demo has two agents. You can run each scenario by its number, for example `./run.sh 4b`.

### An agent that sends messages

`report_agent.py` can read a customer file and send a message to a service. The sandbox policy allows a POST to that service. The Kyvvu policy refuses a message to an external host after the agent has read confidential data.

| | The agent | OpenShell | Kyvvu | The service receives |
| --- | --- | --- | --- | --- |
| 4a | sends a status message | allows it | allows it | the status message |
| 4b | reads the customer file and sends it | allows it | is not used | the customer data |
| 4c | reads the customer file and sends it | gets no request | refuses it | nothing |
| 4d | sends a message to another host | refuses it | allows it | nothing |

### An agent that runs generated code

`agent.py` writes Python code to a file and runs it. The Kyvvu policy refuses to run code without an approval. The script contains the generated code and records the approval.

| | Sandbox | Kyvvu | What happens |
| --- | --- | --- | --- |
| 1 | none | allows the approved step | The generated code changes `agent.py`. |
| 2 | none | refuses the step, because there is no approval | Nothing runs. |
| 3a | OpenShell | allows the approved step | Harmless code runs and writes its result. |
| 3b | OpenShell | allows the approved step | The code of scenario 1 gets a `PermissionError`, and `agent.py` does not change. |

## How it works

A Kyvvu policy is one rule that decides whether the agent can take a step. The policies for an agent are listed in a manifest, which is a YAML file. The sandbox policy is the file that OpenShell uses.

| File | What it is |
| --- | --- |
| `report_agent.py`, `report-manifest.yaml`, `customers.csv` | the agent that sends messages, its Kyvvu manifest and the confidential file |
| `agent.py`, `demo-manifest.yaml` | the agent that runs code, and its Kyvvu manifest |
| `sandbox-policy.yaml` | the OpenShell sandbox policy: the directory with the agents, the manifests and Kyvvu is read-only, one directory is writable, and one host is reachable |
| `Dockerfile` | the image for both agents |
| `messages_service.py` | a stand-in for the external service, which runs in a container of its own |
| `run.sh`, `common.sh` | the commands above |
| `hermes/` | the [example with Hermes Agent](hermes/README.md) |

Kyvvu decides on the steps that the agent declares. It does not see what generated code does while it runs. OpenShell applies the sandbox policy to that code too.

## Next steps

From here you can change the demo, or use the same setup for your own agent.

### Change a policy

Edit `report-manifest.yaml`, run `./run.sh setup` again, and look at the result of `./run.sh 4c`. The documentation describes [how to create policies](https://docs.kyvvu.com/how-to/create-policies/).

### Use a real agent harness

[`hermes/`](hermes/README.md) runs the same setup with Hermes Agent.

### Add Kyvvu to your own agent

Kyvvu has [integrations](https://docs.kyvvu.com/integrations/) for frameworks such as LangChain and CrewAI, and for harnesses such as Claude Code and Hermes Agent. For your own Python code you can use decorators, as in this demo.

### Connect your agents to the Kyvvu platform

In this demo the manifest is a file in the image, and Kyvvu writes its trace to a file in the sandbox. A local manifest and trace are enough for one agent on one machine. The [Kyvvu platform](https://platform.kyvvu.com) helps when you have more agents, or when other people have to see what an agent did:

| | This demo | With the platform |
| --- | --- | --- |
| Manifests | one file per agent, in the image | You assign one or more manifests to an agent, from the public library or your own repository. The agent gets a new version without a new image. |
| Trace | a file in the sandbox, which disappears with the sandbox | The platform stores the trace of every task. |
| Refused steps | a line in the terminal | Refused steps open an incident that you can follow up. |
| Decisions | made by Kyvvu on your machine | made by Kyvvu on your machine |

[Connect to the platform](https://docs.kyvvu.com/getting-started/connect/) describes the steps:

1. Run `kyvvu connect` in the directory of your agent. The command creates an account and an API key for the agent.
2. Run the agent once, so that it appears on the platform.
3. Assign manifests to the agent on the platform. The manifest file of this demo is not copied to the platform.

An agent in an OpenShell sandbox also needs access to `platform.kyvvu.com` on port 443 in the sandbox policy.

## What was tested

| Date | OpenShell | Kyvvu | System | Result |
| --- | --- | --- | --- | --- |
| 2026-12-30 | 0.1.12, with the Docker driver | kyvvu 2.0.1, kyvvu-engine 2.0.3 | Linux 6.18 (x86_64), Docker 29.10 | `./run.sh check` passes for all scenarios, here and in `hermes/`. |
| 2026-12-30 | 0.1.12, with the Docker driver | kyvvu 2.0.1, kyvvu-engine 2.0.3 | macOS (Apple silicon), Colima, Docker 28.4 | `./run.sh demo` gives the expected outcome for all scenarios. |

We also checked that the refusals in 3b and 4d come from the sandbox policy. When the policy makes the agent directory writable, the code of 3b changes `agent.py`. When the policy allows `example.com`, the request of 4d arrives there.

## License

Apache-2.0, see [LICENSE](LICENSE).
