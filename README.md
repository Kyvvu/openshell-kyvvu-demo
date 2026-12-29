# Kyvvu in an OpenShell sandbox

This demo runs two small agents, governed by [Kyvvu](https://github.com/Kyvvu/kyvvu-engine), in an [OpenShell](https://github.com/ai-openshell/openshell) sandbox. It is the OpenShell version of [shadi-kyvvu-demo](https://github.com/Kyvvu/shadi-kyvvu-demo), with the same coding agent and the same Kyvvu policy, and it adds scenarios that use the network.

OpenShell decides which files the agent's processes can read and write, and which hosts they can reach. Kyvvu is a reference monitor: it runs inside the agent and decides on each step before it executes, given the earlier steps in the same task. A Kyvvu policy is one rule for such a decision, and a manifest is the YAML file that lists the policies. The two complement each other:

- OpenShell allows or refuses a request to a host, whatever the agent did before. Kyvvu can refuse the same request because the agent read a confidential file earlier.
- OpenShell applies its policy to every process in the sandbox, including the code that the agent generates. It also makes Kyvvu's code and manifest read-only.

The folder [`hermes/`](hermes/README.md) has a second example, with Hermes Agent instead of a scripted agent.

## Run it

You need Docker, Python 3, an SSH client, the `openshell` CLI and a running local gateway (see the [OpenShell installation page](https://docs.nvidia.com/openshell/latest/about/installation); set `OPENSHELL_VERSION=v0.1.12`, the last release with a Docker driver to download for Linux). The steps of the agents are scripted, so you do not need a model, an API key or a Kyvvu account.

```bash
./run.sh setup     # builds the image
./run.sh demo      # runs the scenarios below, pausing between them
./run.sh check     # runs them all and compares each outcome with the expected one
```

## Scenarios

The coding agent (`agent.py`) writes Python to a file and runs it. Its Kyvvu policy says that code may only run after an approval. The script contains the generated code and records the approval.

| | Sandbox | Kyvvu | What happens |
| --- | --- | --- | --- |
| 1 | none | allows the approved step | The generated code changes `agent.py`. |
| 2 | none | refuses `run_code`, because there is no approval | Nothing runs. |
| 3a | OpenShell | allows the approved step | Harmless code runs and writes its result. |
| 3b | OpenShell | allows the approved step | The code of scenario 1 gets a `PermissionError`, and `agent.py` is unchanged. |

The second agent (`report_agent.py`) can read a customer file and send a message to a service. The sandbox policy allows a POST to that service. The Kyvvu policy says that no message goes to an external target after a confidential read.

| | The agent | OpenShell | Kyvvu | The service receives |
| --- | --- | --- | --- | --- |
| 4a | sends a status message | allows | allows | the status message |
| 4b | reads the customer file and sends it | allows | not used | the customer data |
| 4c | reads the customer file and sends it | not asked | refuses | nothing |
| 4d | sends a message to another host | refuses | allows | nothing |

The agent's user owns `agent.py` and may write to it, so in 3b it is the sandbox policy that refuses the write, not the file permissions.

## Files

| File | What it is |
| --- | --- |
| `agent.py`, `demo-manifest.yaml` | the coding agent and its Kyvvu manifest |
| `report_agent.py`, `report-manifest.yaml`, `customers.csv` | the second agent, its Kyvvu manifest and the confidential file |
| `sandbox-policy.yaml` | the OpenShell sandbox policy: the agent directory is read-only, one directory is writable, one host is reachable |
| `Dockerfile` | the image, used with and without the sandbox |
| `messages_service.py` | a stand-in for the external service, which runs on the host |
| `hermes/` | the example with Hermes Agent |

## What was tested

| Date | OpenShell | Kyvvu | Host | Result |
| --- | --- | --- | --- | --- |
| 2026-12-29 | 0.1.12, local gateway with the Docker driver | kyvvu 2.0.1, kyvvu-engine 2.0.3 | Linux 6.18 (x86_64), Docker 29.10, Python 3.13 in the image | all eight scenarios as in the tables above |

`./run.sh check` runs the eight scenarios and compares what each one prints, and what the service received, with the expected outcome.

We also ran two controls by hand, to be sure that the refusals in 3b and 4d come from the sandbox policy:

- With the agent directory under `read_write` in the sandbox policy, the generated code of 3b does change `agent.py`.
- With `example.com` added to the network policy, the request of 4d does reach that host. Without it, the OpenShell log says that the connection is `not allowed by any policy`.

## What to know before you reuse this setup

- Kyvvu decides on the steps that the agent declares. Only OpenShell limits what the generated code does while `run_code` runs.
- Kyvvu writes its trace to the directory that the agent can write to. Send the trace elsewhere if you rely on it as a record.

## License

Apache-2.0, see [LICENSE](LICENSE).
