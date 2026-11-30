#!/usr/bin/env python3
"""Summarize the two recorded Karpenter trials without contacting AWS."""

import json
import math
from pathlib import Path


def summarize(data):
    lines = []
    for trial in data["trials"]:
        before, after = trial["before"], trial["after"]
        original = set(before["steady_pods"])
        final = set(after["steady_pods"])
        if len(original) != 3 or len(final) != 3:
            raise ValueError("Expected three distinct steady Pods in each snapshot.")
        # A UID alias only survives if it still occurs after the scale-down.
        recreated = len(original - final)
        replaced = before["nodeclaim"] != after["nodeclaim"]
        claim_result = "NodeClaim replaced" if replaced else "same NodeClaim"
        lines.append(
            f"{trial['policy']}: {before['instance_type']} -> {after['instance_type']}"
            f" | {claim_result} | {recreated} of {len(original)} steady Pods recreated"
        )

    event = data["balanced_decision"]
    score = event["savings_fraction"] / event["disruption_fraction"]
    threshold = event["threshold"]
    if not math.isclose(score, event["score"], abs_tol=1e-9):
        raise ValueError("The score does not match the two fractions.")
    if event["approved"] != (score >= threshold):
        raise ValueError("The recorded decision does not match the threshold.")
    relation, verdict = (">=", "approved") if event["approved"] else ("<", "not approved")
    lines.append(f"Balanced {event['decision']} score: {score:.4f} {relation} {threshold:.2f} ({verdict})")
    return lines


def main():
    fixture = Path(__file__).resolve().parents[1] / "evidence" / "karpenter-balanced.json"
    for line in summarize(json.loads(fixture.read_text(encoding="utf-8"))):
        print(line)


if __name__ == "__main__":
    main()
