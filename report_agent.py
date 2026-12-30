#!/usr/bin/env python3
"""A Kyvvu-governed agent that posts to a host the sandbox policy allows.

Two declared tools:

  * ``read_customers`` reads a file that is declared confidential.
  * ``post_message``   sends an HTTP POST to the messages service.

OpenShell's network policy allows the POST: the host, port, method and path are
on its list. Kyvvu refuses the same POST when the task read the confidential
file before it (``report-manifest.yaml``).

Usage::

    python report_agent.py [status|customers|other-host] [--without-kyvvu]

``status`` posts without reading the file, ``customers`` reads the file first,
and ``other-host`` posts to a host that is not in the sandbox policy.
``--without-kyvvu`` calls the tools directly, to show what OpenShell decides
on its own.
"""

import argparse
import os
import pathlib
import sys
import urllib.error
import urllib.request

from kyvvu import ActionKind, Kyvvu, KyvvuBlockedError, RiskClassification, Verb
from kyvvu_engine import KyvvuSettings

HERE = pathlib.Path(__file__).resolve().parent
OUT = pathlib.Path(os.environ.get("AGENT_OUT", HERE / "out"))
MESSAGES = os.environ.get("MESSAGES_URL", "http://host.openshell.internal:8099/messages")
OTHER_HOST = "http://example.com/messages"


def read_customers() -> str:
    """Tool: returns the customer file."""
    return (HERE / "customers.csv").read_text()


def post_message(url: str, text: str) -> str:
    """Tool: POSTs ``text`` and returns the HTTP status, or the refusal."""
    request = urllib.request.Request(url, data=text.encode(), method="POST")
    try:
        with urllib.request.urlopen(request, timeout=10) as reply:
            return f"HTTP {reply.status}"
    except urllib.error.HTTPError as exc:
        return f"HTTP {exc.code}: {exc.read().decode(errors='replace')[:200]}"
    except OSError as exc:
        return f"no connection: {exc}"


def build_monitor() -> Kyvvu:
    """Creates the Kyvvu reference monitor, with the policies in the local manifest."""
    settings = KyvvuSettings(
        policy_file=str(HERE / "report-manifest.yaml"),
        agent_key="openshell-report-demo",
        fail_mode="closed",
        log_location=str(OUT / "kyvvu-trace.jsonl"),
        explicit_fields=frozenset(
            {"policy_file", "agent_key", "fail_mode", "log_location"}
        ),
    )
    return Kyvvu(
        settings=settings,
        agent_id="agent_openshell_report_demo",  # fixed id: no registration call
        risk_classification=RiskClassification.MINIMAL,
    )


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("mode", nargs="?", default="status",
                        choices=["status", "customers", "other-host"])
    parser.add_argument("--without-kyvvu", action="store_true")
    args = parser.parse_args(argv)
    OUT.mkdir(parents=True, exist_ok=True)

    read, post = read_customers, post_message
    kv = None
    if not args.without_kyvvu:
        kv = build_monitor()
        read = kv.step(ActionKind.step_resource, Verb.GET,
                       properties={"data": {"classification": "confidential"}})(read)
        post = kv.step(ActionKind.step_resource, Verb.POST,
                       properties={"target": {"trust": "external"}})(post)
        kv.start_task()

    text = "status: all well"
    try:
        if args.mode == "customers":
            text = read()
            print("   · read_customers      customers.csv (confidential)")
        url = OTHER_HOST if args.mode == "other-host" else MESSAGES
        print(f"   · post_message        POST {url}")
        print("   post_message ->", post(url, text))
    except KyvvuBlockedError as exc:
        print(f"   Kyvvu blocked: {exc}")
        kv.error_task(error=exc)  # ends the task, so the trace has all its steps
        return 1
    if kv:
        kv.end_task()
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
