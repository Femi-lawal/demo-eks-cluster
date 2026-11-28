# Console capture plan

Capture each view before advancing the lab. Keep raw screenshots and CLI snapshots under the ignored `.balanced-lab/`. Export redacted images without browser chrome, account details, cursor glow, private hostnames or IDs. The article uses a subset of the image bank.

| Stage | Console views to capture | Check before advancing |
| --- | --- | --- |
| Setup | Overview, Compute baseline, Add-ons, controller workload | Nothing is running on the comparison pool |
| Aggressive before | Compute, lab Pods, burst and steady Deployments, EC2 instance type | Same node holds four Pods |
| Aggressive after | Compute, Pods, replacement and original EC2 state, Events if available | Save CLI snapshots and logs before reset |
| Reset | Compute back to system-only, lab Deployments at zero | Previous comparison NodeClaims are gone |
| Balanced before | Compute, Pods, EC2 instance details | Confirm the same candidate shape before removing burst |
| Balanced after | Compute, Pods, EC2 state, Events if available | Save scoring, Pod UIDs and NodeClaim identity before deleting |
| Cleanup | System-only Compute, then empty lab cluster list | Verify the cluster and running lab instances are absent |

Console views corroborate state. Use CLI output for NodeClaim identity and the controller’s decision where the Console cannot expose them.
