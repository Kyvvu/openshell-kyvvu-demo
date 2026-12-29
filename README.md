# Kyvvu in an OpenShell sandbox

This demo runs two small agents, governed by [Kyvvu](https://github.com/Kyvvu/kyvvu-engine), in an [OpenShell](https://github.com/ai-openshell/openshell) sandbox. It is the OpenShell version of [shadi-kyvvu-demo](https://github.com/Kyvvu/shadi-kyvvu-demo), with the same coding agent and the same Kyvvu policy, and it adds scenarios that use the network.

OpenShell decides which files the agent's processes can read and write, and which hosts they can reach. Kyvvu runs inside the agent and checks each step before it executes, given the steps the agent took earlier in the same task. The two complement each other:

- Kyvvu's code and policy have to be safe from the agent. OpenShell makes them read-only for everything that runs in the sandbox.
- OpenShell allows or refuses a request to a host, whatever the agent did before. Kyvvu can refuse the same request because the agent read a confidential file earlier.

The folder [`hermes/`](hermes/README.md) has a second example, with Hermes Agent instead of a scripted agent.

## Run it

You need Docker, Python 3, an SSH client, the `openshell` CLI and a running local gateway (see the [OpenShell installation page](https://docs.nvidia.com/openshell/latest/about/installation); set `OPENSHELL_VERSION=v0.1.12` for the release we tested). You do not need a Kyvvu account or a model.

```bash
./run.sh setup     # builds the image
./run.sh demo      # runs the scenarios below, pausing between them
./run.sh check     # runs them all and compares each outcome with the expected one
```

## Scenarios

The coding agent (`agent.py`) writes Python to a file and runs it. Its Kyvvu policy says that code may only run after an approval. The generated code is fixed in the script; no model is involved.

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
| `agent.py`, `demo-manifest.yaml` | the coding agent and its Kyvvu policy |
| `report_agent.py`, `report-manifest.yaml`, `customers.csv` | the second agent, its Kyvvu policy and the confidential file |
| `sandbox-policy.yaml` | the OpenShell policy: the agent directory is read-only, one directory is writable, one host is reachable |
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

**Not tested**

- **A model or a real harness.** Both agents are short scripts with fixed steps. The [Hermes example](hermes/README.md) uses a real harness. The approval in scenarios 1 and 3 is recorded by the script, not given by a person.
- **macOS and Windows**, and the Podman, MicroVM and Kubernetes drivers of OpenShell.
- **Newer OpenShell releases.** We used 0.1.12 because it is the last release in which we found a Docker driver to download for Linux. The releases 0.1.13 and 0.1.14 do not include one.
- **Attacks on Kyvvu or OpenShell.** The scenarios show what each policy decides. They are not a security test of either project.

## Limits of the setup

- Kyvvu checks the steps that the agent declares. What the generated code does while `run_code` runs is limited by OpenShell only.
- Kyvvu runs in the agent's own process. The sandbox protects its files, not the memory of that process.
- Kyvvu's trace is written to the directory the agent may write to, so the agent could change it.
- The labels "confidential" and "external" are set by hand in `report_agent.py`. Kyvvu does not inspect the content of the file or the message.

## License

Apache-2.0, see [LICENSE](LICENSE).
